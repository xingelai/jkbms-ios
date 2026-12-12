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

enum GaugeSource: String, CaseIterable, Identifiable {
    case current, power, soc, voltage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .current: return "电流"
        case .power: return "功率"
        case .soc: return "电量"
        case .voltage: return "电压"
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
    case voltage, current, power, soc, speed, energy

    var id: String { rawValue }

    var title: String {
        switch self {
        case .voltage: return "电压"
        case .current: return "电流"
        case .power: return "功率"
        case .soc: return "电量"
        case .speed: return "速度"
        case .energy: return "剩余能量"
        }
    }

    var unit: String {
        switch self {
        case .voltage: return "V"
        case .current: return "A"
        case .power: return "W"
        case .soc: return "%"
        case .speed: return "km/h"
        case .energy: return "kWh"
        }
    }
}

final class AppSettings: ObservableObject {
    private enum Key {
        static let theme = "jk.theme"
        static let gauge = "jk.gauge"
        static let command = "jk.command"
        static let jkOnly = "jk.jkOnly"
        static let autoReconnect = "jk.autoReconnect"
        static let gpsEnabled = "jk.gpsEnabled"
        static let password = "jk.password"
        static let deviceID = "jk.deviceID"
        static let deviceName = "jk.deviceName"
        static let totalDischarged = "jk.totalDischarged"
        static let totalRecovered = "jk.totalRecovered"
        static let totalDistance = "jk.totalDistance"
        static let tripDischarged = "jk.tripDischarged"
        static let tripRecovered = "jk.tripRecovered"
        static let tripDistance = "jk.tripDistance"
    }

    private let store = UserDefaults.standard

    @Published var themeMode: ThemeMode {
        didSet { store.set(themeMode.rawValue, forKey: Key.theme) }
    }

    @Published var gaugeSource: GaugeSource {
        didSet { store.set(gaugeSource.rawValue, forKey: Key.gauge) }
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

    @Published var gpsEnabled: Bool {
        didSet { store.set(gpsEnabled, forKey: Key.gpsEnabled) }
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
        gaugeSource = GaugeSource(rawValue: store.string(forKey: Key.gauge) ?? "") ?? .current
        commandMode = CommandMode(rawValue: store.string(forKey: Key.command) ?? "") ?? .automatic
        jkOnly = store.object(forKey: Key.jkOnly) as? Bool ?? true
        autoReconnect = store.object(forKey: Key.autoReconnect) as? Bool ?? true
        gpsEnabled = store.object(forKey: Key.gpsEnabled) as? Bool ?? false
        password = store.string(forKey: Key.password) ?? ""
        lastDeviceID = store.string(forKey: Key.deviceID) ?? ""
        lastDeviceName = store.string(forKey: Key.deviceName) ?? ""
    }

    var savedTotals: (discharged: Double, recovered: Double, distance: Double) {
        (
            store.double(forKey: Key.totalDischarged),
            store.double(forKey: Key.totalRecovered),
            store.double(forKey: Key.totalDistance)
        )
    }

    func saveTotals(discharged: Double, recovered: Double, distance: Double) {
        store.set(discharged, forKey: Key.totalDischarged)
        store.set(recovered, forKey: Key.totalRecovered)
        store.set(distance, forKey: Key.totalDistance)
    }

    func saveTrip(discharged: Double, recovered: Double, distance: Double) {
        store.set(discharged, forKey: Key.tripDischarged)
        store.set(recovered, forKey: Key.tripRecovered)
        store.set(distance, forKey: Key.tripDistance)
    }

    var savedTrip: (discharged: Double, recovered: Double, distance: Double) {
        (
            store.double(forKey: Key.tripDischarged),
            store.double(forKey: Key.tripRecovered),
            store.double(forKey: Key.tripDistance)
        )
    }

    func clearTotals() {
        saveTotals(discharged: 0, recovered: 0, distance: 0)
    }
}
