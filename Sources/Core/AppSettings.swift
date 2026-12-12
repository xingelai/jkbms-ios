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
        case .turbo: return "约 5 次/秒"
        case .fast: return "约 2 次/秒（安卓原版节奏）"
        case .standard: return "约 1 次/秒"
        }
    }

    var seconds: Double {
        switch self {
        case .turbo: return 0.2
        case .fast: return 0.5
        case .standard: return 1.0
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
        static let migratedV2 = "jk.migrated.v2"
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
        let defaults = UserDefaults.standard
        themeMode = ThemeMode(rawValue: defaults.string(forKey: Key.theme) ?? "") ?? .system
        pollRate = PollRate(rawValue: defaults.string(forKey: Key.poll) ?? "") ?? .fast

        // 1.2.1 实测：这块固件只认 0x92 + 无响应写入。
        // 老版本存的是“自动”（会先用 0x96 试 4.5 秒），这里一次性迁移成 0x92，首帧不再等 5 秒。
        var command = CommandMode(rawValue: defaults.string(forKey: Key.command) ?? "") ?? .force092
        if !defaults.bool(forKey: Key.migratedV2) {
            if command == .automatic {
                command = .force092
                defaults.set(command.rawValue, forKey: Key.command)
            }
            defaults.set(true, forKey: Key.migratedV2)
        }
        commandMode = command

        jkOnly = defaults.object(forKey: Key.jkOnly) as? Bool ?? true
        autoReconnect = defaults.object(forKey: Key.autoReconnect) as? Bool ?? true
        password = defaults.string(forKey: Key.password) ?? ""
        lastDeviceID = defaults.string(forKey: Key.deviceID) ?? ""
        lastDeviceName = defaults.string(forKey: Key.deviceName) ?? ""
    }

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
