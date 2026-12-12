import Foundation
import Combine

struct TrendSample: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let voltage: Double
    let current: Double
    let power: Double
    let soc: Double
    let speed: Double?
    let delta: Double
    let energy: Double
}

final class AppModel: ObservableObject {

    let settings: AppSettings
    let ble: BLEManager
    let energy: EnergyTracker
    let location: LocationProvider

    @Published private(set) var latest: JKCellInfo?
    @Published private(set) var samples: [TrendSample] = []

    private var lastSpeedKmh: Double = 0

    private var uptimeMs: Double { ProcessInfo.processInfo.systemUptime * 1000.0 }

    init() {
        let settings = AppSettings()
        self.settings = settings
        self.ble = BLEManager(settings: settings)
        self.energy = EnergyTracker(settings: settings)
        self.location = LocationProvider()
        self.ble.onSample = { [weak self] info in
            self?.handleSample(info)
        }
        self.location.onSpeed = { [weak self] kmh in
            self?.handleSpeed(kmh)
        }
        if settings.gpsEnabled {
            energy.setCollecting(true)
        }
    }

    func setGPSEnabled(_ enabled: Bool) {
        settings.gpsEnabled = enabled
        if enabled {
            energy.setCollecting(true)
            location.start()
        } else {
            location.stop()
            energy.setCollecting(false)
            energy.invalidateContinuity()
        }
    }

    func clearSamples() {
        samples.removeAll()
    }

    private func handleSample(_ info: JKCellInfo) {
        latest = info
        let speed = settings.gpsEnabled ? lastSpeedKmh : nil
        let sample = TrendSample(
            date: info.timestamp,
            voltage: info.totalVoltage,
            current: info.current,
            power: info.power,
            soc: Double(info.soc),
            speed: speed,
            delta: info.deltaCellVoltage,
            energy: info.remainingEnergyKwh
        )
        samples.append(sample)
        if samples.count > 7200 {
            samples.removeFirst(samples.count - 7200)
        }
        if settings.gpsEnabled {
            energy.onBmsSample(currentA: info.current,
                               capacityRemainingAh: info.capacityRemainingAh,
                               totalVoltage: info.totalVoltage,
                               nowMs: uptimeMs)
        }
    }

    private func handleSpeed(_ kmh: Double) {
        lastSpeedKmh = kmh
        guard settings.gpsEnabled else { return }
        energy.onSpeedSample(speedKmh: kmh, nowMs: uptimeMs)
    }
}
