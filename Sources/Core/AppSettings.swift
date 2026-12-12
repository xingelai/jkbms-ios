import Foundation
import SwiftUI

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, dark, light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "夜间"
        case .light: return "日间"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }
}

/// 轮询频率。纯储能场景电流变化慢，但用户要"看着实时"，所以给出三档。
enum PollRate: String, CaseIterable, Identifiable {
    case turbo, fast, standard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .turbo: return "极速"
        case .fast: return "流畅"
        case .standard: return "省电"
        }
    }

    var subtitle: String {
        switch self {
        case .turbo: return "约 10 次/秒"
        case .fast: return "约 4 次/秒"
        case .standard: return "约 2 次/秒"
        }
    }

    var seconds: Double {
        switch self {
        case .turbo: return 0.1
        case .fast: return 0.25
        case .standard: return 0.5
        }
    }
}

enum CommandMode: String, CaseIterable, Identifiable {
    case automatic, force096, force092

    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: return "自动"
        case .force096: return "0x96"
        case .force092: return "0x92"
        }
    }
}

enum ChartMetric: String, CaseIterable, Identifiable {
    case voltage, current, power, soc, capacity, delta, mosTemp, cellTemp, energy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .voltage: return "总电压"
        case .current: return "电流"
        case .power: return "功率"
        case .soc: return "电量"
        case .capacity: return "剩余容量"
        case .delta: return "压差"
        case .mosTemp: return "MOS 温度"
        case .cellTemp: return "电池温度"
        case .energy: return "剩余能量"
        }
    }

    var unit: String {
        switch self {
        case .voltage: return "V"
        case .current: return "A"
        case .power: return "W"
        case .soc: return "%"
        case .capacity: return "Ah"
        case .delta: return "mV"
        case .mosTemp, .cellTemp: return "℃"
        case .energy: return "kWh"
        }
    }

    /// 压差要以毫伏展示，绘制前需要放大。
    var scale: Double {
        self == .delta ? 1000 : 1
    }
}

final class AppSettings: ObservableObject {
    private enum Key {
        static let theme = "jk.theme"
        static let poll = "jk.poll"
        static let command = "jk.command"
        static let jkOnly = "jk.jkOnly"
        static let autoReconnect = "jk.autoReconnect"
        static let password = "jk.password"
        static let deviceID = "jk.deviceID"
        static let deviceName = "jk.deviceName"
        static let totalCharged = "jk2.totalCharged"
        static let totalDischarged = "jk2.totalDischarged"
    }

    private let store = UserDefaults.standard

    @Published var themeMode: ThemeMode {
        didSet { store.set(themeMode.rawValue, forKey: Key.theme) }
    }

    @Published var pollRate: PollRate {
        didSet { store.set(pollRate.rawValue, forKey: Key.poll) }
    }

    @Published var commandMode: CommandMode {
        didSet { store.set(commandMode.rawValue, forKey: Key.command) }
    }

    @Published var jkOnly: Bool {
        didSet { store.set(jkOnly, forKey: Key.jkOnly) }
    }

    @Published var autoReconnect: Bool {
        didSet { store.set(autoReconnect, forKey: Key.autoReconnect) }
    }

    @Published var password: String {
        didSet { store.set(password, forKey: Key.password) }
    }

    @Published var lastDeviceID: String {
        didSet { store.set(lastDeviceID, forKey: Key.deviceID) }
    }

    @Published var lastDeviceName: String {
        didSet { store.set(lastDeviceName, forKey: Key.deviceName) }
    }

    init() {
        themeMode = ThemeMode(rawValue: store.string(forKey: Key.theme) ?? "") ?? .system
        pollRate = PollRate(rawValue: store.string(forKey: Key.poll) ?? "") ?? .fast
        commandMode = CommandMode(rawValue: store.string(forKey: Key.command) ?? "") ?? .automatic
        jkOnly = store.object(forKey: Key.jkOnly) as? Bool ?? true
        autoReconnect = store.object(forKey: Key.autoReconnect) as? Bool ?? true
        password = store.string(forKey: Key.password) ?? ""
        lastDeviceID = store.string(forKey: Key.deviceID) ?? ""
        lastDeviceName = store.string(forKey: Key.deviceName) ?? ""
    }

    // MARK: - 累计充放电量（kWh）

    var savedEnergyTotals: (charged: Double, discharged: Double) {
        (
            store.double(forKey: Key.totalCharged),
            store.double(forKey: Key.totalDischarged)
        )
    }

    func saveEnergyTotals(charged: Double, discharged: Double) {
        store.set(charged, forKey: Key.totalCharged)
        store.set(discharged, forKey: Key.totalDischarged)
    }

    func clearEnergyTotals() {
        saveEnergyTotals(charged: 0, discharged: 0)
    }
}