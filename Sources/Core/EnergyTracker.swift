import Foundation
import Combine

/// 储能场景的电解算：只做 Wh 积分与充放电分解，不涉及里程。
struct EnergyState: Equatable {
    var sessionChargedKwh: Double = 0
    var sessionDischargedKwh: Double = 0
    var sessionNetKwh: Double = 0
    var totalChargedKwh: Double = 0
    var totalDischargedKwh: Double = 0
    var totalNetKwh: Double = 0
    var sessionChargedAh: Double = 0
    var sessionDischargedAh: Double = 0
    var sessionNetAh: Double = 0
    var chargePowerKw: Double = 0
    var dischargePowerKw: Double = 0
    var packVoltage: Double = 0
    var remainingKwh: Double?
    var fullKwh: Double?
    var minutesToFull: Double?
    var minutesToEmpty: Double?
    var cycleEnergyKwh: Double?
}

/// 用单调时钟把「电压 × 电流」积分成瓦时；正电流记为充入，负电流记为放出。
final class EnergyTracker: ObservableObject {

    private enum Limit {
        /// 两次样本间隔超过这个值就不积分，避免断线后补出离谱数字。
        static let maxGapMs = 4000.0
        /// 小于这个电流视为静置，不计入充放电。
        static let idleCurrentA = 0.08
        /// 持久化节流：累计值每变化这么多 kWh 才写一次磁盘。
        static let persistStepKwh = 0.01
    }

    @Published private(set) var state = EnergyState()

    private let settings: AppSettings

    private var lastSampleAtMs: Double?
    private var lastCurrentA: Double = 0
    private var lastVoltage: Double = 0

    private var sessionChargedWh = 0.0
    private var sessionDischargedWh = 0.0
    private var sessionChargedAh = 0.0
    private var sessionDischargedAh = 0.0

    private var totalChargedWh = 0.0
    private var totalDischargedWh = 0.0
    private var lastPersistedChargedKwh = 0.0
    private var lastPersistedDischargedKwh = 0.0

    private var packVoltage = 0.0
    private var remainingAh: Double?
    private var fullAh: Double?
    private var cycleCapacityAh: Double?
    private var currentA = 0.0
    private var voltage = 0.0

    init(settings: AppSettings) {
        self.settings = settings
        let totals = settings.savedEnergyTotals
        totalChargedWh = valid(totals.charged) * 1000.0
        totalDischargedWh = valid(totals.discharged) * 1000.0
        lastPersistedChargedKwh = totalChargedWh / 1000.0
        lastPersistedDischargedKwh = totalDischargedWh / 1000.0
        publish()
    }

    // MARK: - 输入

    func onBmsSample(_ info: JKCellInfo, nowMs: Double) {
        if info.totalVoltage.isFinite, info.totalVoltage > 1 {
            voltage = info.totalVoltage
            packVoltage = info.totalVoltage
        }
        if info.current.isFinite {
            currentA = info.current
        }
        if info.capacityRemainingAh.isFinite, info.capacityRemainingAh >= 0 {
            remainingAh = info.capacityRemainingAh
        }
        if info.fullChargeCapacityAh.isFinite, info.fullChargeCapacityAh > 0 {
            fullAh = info.fullChargeCapacityAh
        }
        if info.totalCycleCapacityAh.isFinite, info.totalCycleCapacityAh > 0 {
            cycleCapacityAh = info.totalCycleCapacityAh
        }

        if let previousAt = lastSampleAtMs {
            let gapMs = nowMs - previousAt
            if gapMs >= 1, gapMs <= Limit.maxGapMs, voltage > 1 {
                let hours = gapMs / 3_600_000.0
                let averageA = (lastCurrentA + currentA) * 0.5
                if abs(averageA) >= Limit.idleCurrentA {
                    let wh = voltage * averageA * hours
                    if wh >= 0 {
                        sessionChargedWh += wh
                        sessionChargedAh += averageA * hours
                        totalChargedWh += wh
                    } else {
                        sessionDischargedWh -= wh
                        sessionDischargedAh -= averageA * hours
                        totalDischargedWh -= wh
                    }
                }
            }
        }
        lastSampleAtMs = nowMs
        lastCurrentA = currentA
        lastVoltage = voltage
        persistIfNeeded()
        publish()
    }

    // MARK: - 清零

    func resetSession() {
        sessionChargedWh = 0
        sessionDischargedWh = 0
        sessionChargedAh = 0
        sessionDischargedAh = 0
        lastSampleAtMs = nil
        publish()
    }

    func clearTotal() {
        totalChargedWh = 0
        totalDischargedWh = 0
        lastPersistedChargedKwh = 0
        lastPersistedDischargedKwh = 0
        settings.clearEnergyTotals()
        publish()
    }

    // MARK: - 内部

    private func valid(_ value: Double) -> Double {
        value.isFinite && value >= 0 ? value : 0
    }

    private func persistIfNeeded() {
        let chargedKwh = totalChargedWh / 1000.0
        let dischargedKwh = totalDischargedWh / 1000.0
        if abs(chargedKwh - lastPersistedChargedKwh) >= Limit.persistStepKwh
            || abs(dischargedKwh - lastPersistedDischargedKwh) >= Limit.persistStepKwh {
            lastPersistedChargedKwh = chargedKwh
            lastPersistedDischargedKwh = dischargedKwh
            settings.saveEnergyTotals(charged: chargedKwh, discharged: dischargedKwh)
        }
    }

    private func publish() {
        var next = EnergyState()
        next.sessionChargedKwh = sessionChargedWh / 1000.0
        next.sessionDischargedKwh = sessionDischargedWh / 1000.0
        next.sessionNetKwh = next.sessionChargedKwh - next.sessionDischargedKwh
        next.totalChargedKwh = totalChargedWh / 1000.0
        next.totalDischargedKwh = totalDischargedWh / 1000.0
        next.totalNetKwh = next.totalChargedKwh - next.totalDischargedKwh
        next.sessionChargedAh = sessionChargedAh
        next.sessionDischargedAh = sessionDischargedAh
        next.sessionNetAh = sessionChargedAh - sessionDischargedAh
        next.packVoltage = packVoltage
        next.cycleEnergyKwh = cycleCapacityAh.map { $0 * (packVoltage > 1 ? packVoltage : 0) / 1000.0 }

        if currentA > Limit.idleCurrentA, packVoltage > 1 {
            next.chargePowerKw = packVoltage * currentA / 1000.0
        } else if currentA < -Limit.idleCurrentA, packVoltage > 1 {
            next.dischargePowerKw = packVoltage * abs(currentA) / 1000.0
        }

        if let remaining = remainingAh, packVoltage > 1 {
            next.remainingKwh = remaining * packVoltage / 1000.0
            if let full = fullAh, full > 0 {
                next.fullKwh = full * packVoltage / 1000.0
                let deficitAh = max(full - remaining, 0)
                if currentA > Limit.idleCurrentA, deficitAh > 0 {
                    next.minutesToFull = deficitAh / currentA * 60.0
                }
            }
            if currentA < -Limit.idleCurrentA, remaining > 0 {
                next.minutesToEmpty = remaining / abs(currentA) * 60.0
            }
        } else if packVoltage > 1, let full = fullAh {
            next.fullKwh = full * packVoltage / 1000.0
        }

        state = next
    }
}