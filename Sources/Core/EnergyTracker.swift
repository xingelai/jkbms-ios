import Foundation
import Combine

enum TripMotion: String {
    case idle, moving, paused
}

struct EnergyState: Equatable {
    var motion: TripMotion = .idle
    var historical = false
    var tripDischargedAh: Double = 0
    var tripRecoveredAh: Double = 0
    var tripDistanceKm: Double = 0
    var tripNetAh: Double = 0
    var tripKmPerAh: Double?
    var sessionDischargedAh: Double = 0
    var sessionRecoveredAh: Double = 0
    var sessionDistanceKm: Double = 0
    var sessionKmPerAh: Double?
    var totalDischargedAh: Double = 0
    var totalRecoveredAh: Double = 0
    var totalDistanceKm: Double = 0
    var totalKmPerAh: Double?
    var remainingAh: Double?
    var packVoltage: Double = 0
    var remainingKwh: Double?
    var tripNetKwh: Double = 0
    var totalNetKwh: Double = 0
    var whPerKm: Double?
    var estimatedRangeKm: Double?
}

/// JK 的电流方向：负数放电，正数充电或回收。
/// 这里用单调时钟把电流积分成安时、把 GPS 速度积分成里程，再算 km/Ah 与 Wh/km。
final class EnergyTracker: ObservableObject {

    private struct Bucket {
        var dischargedAh = 0.0
        var recoveredAh = 0.0
        var distanceKm = 0.0

        mutating func clear() {
            dischargedAh = 0
            recoveredAh = 0
            distanceKm = 0
        }
    }

    @Published private(set) var state = EnergyState()

    private let settings: AppSettings

    private var collecting = false
    private var integrationEnabled = false
    private var motion: TripMotion = .idle
    private var startCandidateAtMs: Double?
    private var stationarySinceMs: Double?

    private var lastCurrentA: Double?
    private var lastCurrentAtMs: Double?
    private var lastSpeedMps: Double?
    private var lastSpeedAtMs: Double?
    private var lastValidLocationAtMs: Double?
    private var consecutiveFixes = 0

    private var remainingAh: Double?
    private var packVoltage: Double = 0
    private var tripDischargedAh = 0.0
    private var tripRecoveredAh = 0.0
    private var tripDistanceKm = 0.0
    private var sessionDischargedAh = 0.0
    private var sessionRecoveredAh = 0.0
    private var sessionDistanceKm = 0.0
    private var totalDischargedAh = 0.0
    private var totalRecoveredAh = 0.0
    private var totalDistanceKm = 0.0
    private var historical = false
    private var totalsRestored = false

    private var pendingStart = Bucket()
    private var pendingPause = Bucket()

    private enum Limit {
        static let startSpeedKmh = 3.0
        static let stopSpeedKmh = 1.0
        static let stopSpeedMps = stopSpeedKmh / 3.6
        static let startConfirmMs = 3000.0
        static let pauseConfirmMs = 15000.0
        static let tripEndMs = 180000.0
        static let maxIntegrationGapMs = 10000.0
        static let maxLocationGapMs = 5000.0
        static let fixesToResume = 2
        static let minNetAh = 0.01
        static let minTripDistanceKm = 0.1
        static let minSessionDistanceKm = 0.5
        static let minTotalDistanceKm = 0.1
    }

    init(settings: AppSettings) {
        self.settings = settings
        restoreTotals()
        restoreTrip()
    }

    // MARK: - 外部输入

    func setCollecting(_ enabled: Bool) {
        if collecting == enabled { return }
        collecting = enabled
        integrationEnabled = false
        lastCurrentA = nil
        lastCurrentAtMs = nil
        lastSpeedMps = nil
        lastSpeedAtMs = nil
        lastValidLocationAtMs = nil
        consecutiveFixes = 0
        if !enabled {
            startCandidateAtMs = nil
            if stationarySinceMs != nil, motion == .moving {
                commitPendingPause()
                stationarySinceMs = nil
            }
        }
        publish()
    }

    func onBmsSample(currentA: Double, capacityRemainingAh: Double?, totalVoltage: Double, nowMs: Double) {
        if let capacity = capacityRemainingAh, capacity.isFinite, capacity >= 0 {
            remainingAh = capacity
        }
        if totalVoltage.isFinite, totalVoltage > 1 {
            packVoltage = totalVoltage
        }
        guard collecting, integrationEnabled, currentA.isFinite else {
            lastCurrentA = nil
            lastCurrentAtMs = nil
            publish()
            return
        }
        if let previousA = lastCurrentA, let previousAt = lastCurrentAtMs {
            let dtMs = nowMs - previousAt
            if dtMs >= 1, dtMs <= Limit.maxIntegrationGapMs {
                let hours = dtMs / 3_600_000.0
                let discharged = (max(-previousA, 0) + max(-currentA, 0)) * 0.5 * hours
                let recovered = (max(previousA, 0) + max(currentA, 0)) * 0.5 * hours
                addEnergy(discharged: discharged, recovered: recovered)
            }
        }
        lastCurrentA = currentA
        lastCurrentAtMs = nowMs
        publish()
    }

    func onSpeedSample(speedKmh: Double, nowMs: Double) {
        guard collecting, speedKmh.isFinite else { return }
        let speedMps = max(speedKmh, 0) / 3.6

        let continuous: Bool
        if let previousAt = lastValidLocationAtMs {
            let gap = nowMs - previousAt
            continuous = gap >= 1 && gap <= Limit.maxLocationGapMs
        } else {
            continuous = false
        }
        if !continuous {
            lastSpeedMps = nil
            lastSpeedAtMs = nil
            consecutiveFixes = 0
            setIntegration(false)
        }
        lastValidLocationAtMs = nowMs
        consecutiveFixes += 1

        updateMotion(speedKmh: speedKmh, nowMs: nowMs)
        setIntegration(consecutiveFixes >= Limit.fixesToResume
            && speedKmh >= Limit.stopSpeedKmh
            && stationarySinceMs == nil
            && (motion == .moving || startCandidateAtMs != nil))

        if let previousSpeed = lastSpeedMps, let previousAt = lastSpeedAtMs {
            let dtMs = nowMs - previousAt
            if dtMs >= 1, dtMs <= Limit.maxLocationGapMs {
                let distanceKm: Double
                if previousSpeed < Limit.stopSpeedMps, speedMps < Limit.stopSpeedMps {
                    distanceKm = 0
                } else {
                    distanceKm = (previousSpeed + speedMps) * 0.5 * (dtMs / 1000.0) / 1000.0
                }
                addDistance(distanceKm)
            }
        }
        lastSpeedMps = speedMps
        lastSpeedAtMs = nowMs
        publish()
    }

    func invalidateLocation(nowMs: Double? = nil) {
        lastSpeedMps = nil
        lastSpeedAtMs = nil
        lastValidLocationAtMs = nil
        consecutiveFixes = 0
        setIntegration(false)
        if collecting, let nowMs {
            updateMotion(speedKmh: 0, nowMs: nowMs)
        }
        publish()
    }

    func invalidateContinuity() {
        lastCurrentA = nil
        lastCurrentAtMs = nil
        invalidateLocation()
    }

    func resetSession() {
        motion = .idle
        integrationEnabled = false
        startCandidateAtMs = nil
        stationarySinceMs = nil
        lastCurrentA = nil
        lastCurrentAtMs = nil
        lastSpeedMps = nil
        lastSpeedAtMs = nil
        lastValidLocationAtMs = nil
        consecutiveFixes = 0
        tripDischargedAh = 0
        tripRecoveredAh = 0
        tripDistanceKm = 0
        sessionDischargedAh = 0
        sessionRecoveredAh = 0
        sessionDistanceKm = 0
        pendingStart.clear()
        pendingPause.clear()
        historical = false
        settings.saveTrip(discharged: 0, recovered: 0, distance: 0)
        publish()
    }

    func clearTotal() {
        totalDischargedAh = 0
        totalRecoveredAh = 0
        totalDistanceKm = 0
        totalsRestored = true
        settings.clearTotals()
        publish()
    }

    // MARK: - 内部

    private func restoreTotals() {
        let totals = settings.savedTotals
        totalDischargedAh = validTotal(totals.discharged)
        totalRecoveredAh = validTotal(totals.recovered)
        totalDistanceKm = validTotal(totals.distance)
        totalsRestored = true
    }

    private func restoreTrip() {
        let trip = settings.savedTrip
        tripDischargedAh = validTotal(trip.discharged)
        tripRecoveredAh = validTotal(trip.recovered)
        tripDistanceKm = validTotal(trip.distance)
        historical = tripDistanceKm > 0 || tripDischargedAh > 0 || tripRecoveredAh > 0
    }

    private func validTotal(_ value: Double) -> Double {
        value.isFinite && value >= 0 ? value : 0
    }

    private func updateMotion(speedKmh: Double, nowMs: Double) {
        switch motion {
        case .idle:
            if speedKmh >= Limit.startSpeedKmh {
                if let candidateAt = startCandidateAtMs {
                    if nowMs - candidateAt >= Limit.startConfirmMs {
                        beginTrip()
                    }
                } else {
                    startCandidateAtMs = nowMs
                    pendingStart.clear()
                }
            } else if speedKmh < Limit.stopSpeedKmh {
                startCandidateAtMs = nil
                pendingStart.clear()
            }
        case .moving:
            if speedKmh < Limit.stopSpeedKmh {
                if let stoppedAt = stationarySinceMs {
                    if nowMs - stoppedAt >= Limit.pauseConfirmMs {
                        motion = .paused
                    }
                } else {
                    stationarySinceMs = nowMs
                    pendingPause.clear()
                }
            } else if speedKmh >= Limit.startSpeedKmh, stationarySinceMs != nil {
                commitPendingPause()
                stationarySinceMs = nil
            }
        case .paused:
            let stoppedAt: Double
            if let existing = stationarySinceMs {
                stoppedAt = existing
            } else {
                stationarySinceMs = nowMs
                stoppedAt = nowMs
            }
            if speedKmh >= Limit.startSpeedKmh {
                commitPendingPause()
                stationarySinceMs = nil
                motion = .moving
            } else if nowMs - stoppedAt >= Limit.tripEndMs {
                finishTrip()
            }
        }
    }

    private func beginTrip() {
        if historical {
            sessionDischargedAh = pendingStart.dischargedAh
            sessionRecoveredAh = pendingStart.recoveredAh
            sessionDistanceKm = pendingStart.distanceKm
            historical = false
        }
        tripDischargedAh = pendingStart.dischargedAh
        tripRecoveredAh = pendingStart.recoveredAh
        tripDistanceKm = pendingStart.distanceKm
        totalDischargedAh += pendingStart.dischargedAh
        totalRecoveredAh += pendingStart.recoveredAh
        totalDistanceKm += pendingStart.distanceKm
        pendingStart.clear()
        pendingPause.clear()
        stationarySinceMs = nil
        startCandidateAtMs = nil
        motion = .moving
        persistTotals()
    }

    private func finishTrip() {
        pendingPause.clear()
        stationarySinceMs = nil
        startCandidateAtMs = nil
        motion = .idle
        lastSpeedMps = nil
        lastSpeedAtMs = nil
    }

    private func commitPendingPause() {
        tripDischargedAh += pendingPause.dischargedAh
        tripRecoveredAh += pendingPause.recoveredAh
        tripDistanceKm += pendingPause.distanceKm
        totalDischargedAh += pendingPause.dischargedAh
        totalRecoveredAh += pendingPause.recoveredAh
        totalDistanceKm += pendingPause.distanceKm
        pendingPause.clear()
        persistTotals()
    }

    private func setIntegration(_ enabled: Bool) {
        if integrationEnabled == enabled { return }
        integrationEnabled = enabled
        lastCurrentA = nil
        lastCurrentAtMs = nil
    }

    private func addEnergy(discharged: Double, recovered: Double) {
        sessionDischargedAh += discharged
        sessionRecoveredAh += recovered
        if motion == .idle, startCandidateAtMs != nil {
            pendingStart.dischargedAh += discharged
            pendingStart.recoveredAh += recovered
        } else if motion == .moving {
            tripDischargedAh += discharged
            tripRecoveredAh += recovered
            totalDischargedAh += discharged
            totalRecoveredAh += recovered
            persistTotals()
        }
    }

    private func addDistance(_ distanceKm: Double) {
        guard distanceKm > 0 else { return }
        sessionDistanceKm += distanceKm
        if motion == .idle, startCandidateAtMs != nil {
            pendingStart.distanceKm += distanceKm
        } else if stationarySinceMs != nil {
            pendingPause.distanceKm += distanceKm
        } else if motion == .moving {
            tripDistanceKm += distanceKm
            totalDistanceKm += distanceKm
            persistTotals()
        }
    }

    private func persistTotals() {
        guard totalsRestored else { return }
        settings.saveTotals(discharged: totalDischargedAh, recovered: totalRecoveredAh, distance: totalDistanceKm)
        settings.saveTrip(discharged: tripDischargedAh, recovered: tripRecoveredAh, distance: tripDistanceKm)
    }

    private func efficiency(distanceKm: Double, netAh: Double, minDistance: Double) -> Double? {
        guard distanceKm >= minDistance, netAh >= Limit.minNetAh else { return nil }
        let value = distanceKm / netAh
        guard value.isFinite, value >= 0.05, value <= 100 else { return nil }
        return value
    }

    private func publish() {
        var next = EnergyState()
        let visibleDischarged = tripDischargedAh + (stationarySinceMs != nil ? pendingPause.dischargedAh : 0)
        let visibleRecovered = tripRecoveredAh + (stationarySinceMs != nil ? pendingPause.recoveredAh : 0)
        let visibleDistance = tripDistanceKm + (stationarySinceMs != nil ? pendingPause.distanceKm : 0)
        let tripNet = visibleDischarged - visibleRecovered
        let sessionNet = sessionDischargedAh - sessionRecoveredAh
        let totalNet = totalDischargedAh - totalRecoveredAh
        let tripEfficiency = efficiency(distanceKm: visibleDistance, netAh: tripNet, minDistance: Limit.minTripDistanceKm)
        let sessionEfficiency = efficiency(distanceKm: sessionDistanceKm, netAh: sessionNet, minDistance: Limit.minSessionDistanceKm)
        let totalEfficiency = efficiency(distanceKm: totalDistanceKm, netAh: totalNet, minDistance: Limit.minTotalDistanceKm)
        let rangeEfficiency = tripEfficiency ?? totalEfficiency ?? sessionEfficiency

        next.motion = motion
        next.historical = historical
        next.tripDischargedAh = visibleDischarged
        next.tripRecoveredAh = visibleRecovered
        next.tripDistanceKm = visibleDistance
        next.tripNetAh = tripNet
        next.tripKmPerAh = tripEfficiency
        next.sessionDischargedAh = sessionDischargedAh
        next.sessionRecoveredAh = sessionRecoveredAh
        next.sessionDistanceKm = sessionDistanceKm
        next.sessionKmPerAh = sessionEfficiency
        next.totalDischargedAh = totalDischargedAh
        next.totalRecoveredAh = totalRecoveredAh
        next.totalDistanceKm = totalDistanceKm
        next.totalKmPerAh = totalEfficiency
        next.remainingAh = remainingAh
        next.packVoltage = packVoltage
        let volts = packVoltage > 1 ? packVoltage : 0
        next.tripNetKwh = volts * tripNet / 1000.0
        next.totalNetKwh = volts * totalNet / 1000.0
        if let remaining = remainingAh, volts > 0 {
            next.remainingKwh = remaining * volts / 1000.0
            if let efficiencyValue = rangeEfficiency {
                next.estimatedRangeKm = max(remaining * efficiencyValue, 0)
            }
        }
        if visibleDistance >= 0.1, tripNet > 0.005, volts > 0 {
            next.whPerKm = volts * tripNet / visibleDistance
        }
        state = next
    }
}
