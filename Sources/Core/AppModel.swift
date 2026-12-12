import Foundation
import Combine

struct TrendSample: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let voltage: Double
    let current: Double
    let power: Double
    let soc: Double
    let capacity: Double
    let delta: Double
    let mosTemp: Double
    let cellTemp: Double
    let energy: Double
}

final class AppModel: ObservableObject {

    let settings: AppSettings
    let ble: BLEManager
    let energy: EnergyTracker

    @Published private(set) var latest: JKCellInfo?
    @Published private(set) var samples: [TrendSample] = []

    private let maxSamples = 7200
    private var lastPublishAt = Date.distantPast
    private var lastTrendAt = Date.distantPast

    private var uptimeMs: Double { ProcessInfo.processInfo.systemUptime * 1000.0 }

    init() {
        let settings = AppSettings()
        self.settings = settings
        self.ble = BLEManager(settings: settings)
        self.energy = EnergyTracker(settings: settings)
        self.ble.onSample = { [weak self] info in
            self?.handleSample(info)
        }
    }

    func clearSamples() {
        samples.removeAll()
    }

    private func handleSample(_ info: JKCellInfo) {
        let now = Date()

        // 首帧立刻上屏，之后最多 13 Hz 刷新，避免 10 fps 轮询把整页视图反复重算。
        if latest == nil || now.timeIntervalSince(lastPublishAt) >= 0.075 {
            lastPublishAt = now
            latest = info
        }

        energy.onBmsSample(info, nowMs: uptimeMs)

        // 曲线按 1 Hz 记点就够了，7200 点仍然覆盖两小时。
        if now.timeIntervalSince(lastTrendAt) >= 0.9 {
            lastTrendAt = now
            let sample = TrendSample(
                date: info.timestamp,
                voltage: info.totalVoltage,
                current: info.current,
                power: info.power,
                soc: Double(info.soc),
                capacity: info.capacityRemainingAh,
                delta: info.deltaCellVoltage,
                mosTemp: info.mosTemperature,
                cellTemp: info.averageTemperature ?? 0,
                energy: info.remainingEnergyKwh
            )
            samples.append(sample)
            if samples.count > maxSamples + 200 {
                samples.removeFirst(samples.count - maxSamples)
            }
        }
    }
}