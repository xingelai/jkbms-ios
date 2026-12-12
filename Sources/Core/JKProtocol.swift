import Foundation

// MARK: - 帧类型

enum JKFrameType: UInt8 {
    case settings = 0x01
    case cellInfo = 0x02
    case deviceInfo = 0x03
}

// MARK: - 请求命令

enum JKCommand: UInt8 {
    case cellInfoPrimary = 0x96
    case cellInfoFallback = 0x92
    case deviceInfo = 0x97

    var title: String {
        switch self {
        case .cellInfoPrimary: return "0x96"
        case .cellInfoFallback: return "0x92"
        case .deviceInfo: return "0x97"
        }
    }
}

// MARK: - 小端字节读取

extension Array where Element == UInt8 {
    func jkUInt8(_ offset: Int) -> Int {
        guard offset >= 0, offset < count else { return 0 }
        return Int(self[offset])
    }

    func jkUInt16(_ offset: Int) -> Int {
        guard offset >= 0, offset + 1 < count else { return 0 }
        return Int(self[offset]) | (Int(self[offset + 1]) << 8)
    }

    func jkInt16(_ offset: Int) -> Int {
        let raw = jkUInt16(offset)
        return raw >= 0x8000 ? raw - 0x10000 : raw
    }

    func jkUInt32(_ offset: Int) -> UInt32 {
        guard offset >= 0, offset + 3 < count else { return 0 }
        return UInt32(self[offset])
            | (UInt32(self[offset + 1]) << 8)
            | (UInt32(self[offset + 2]) << 16)
            | (UInt32(self[offset + 3]) << 24)
    }

    func jkInt32(_ offset: Int) -> Int32 {
        return Int32(bitPattern: jkUInt32(offset))
    }

    func jkCString(_ start: Int, _ length: Int) -> String {
        guard start >= 0, start < count else { return "" }
        let end = Swift.min(start + length, count)
        var bytes = Array(self[start..<end])
        if let zero = bytes.firstIndex(of: 0) {
            bytes = Array(bytes[0..<zero])
        }
        let text = String(bytes: bytes, encoding: .utf8) ?? ""
        return text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
    }
}

// MARK: - 电池数据

struct JKCellInfo: Equatable {
    var timestamp: Date = Date()
    var totalVoltage: Double = 0
    var current: Double = 0
    var power: Double = 0
    var soc: Int = 0
    var soh: Int = 0
    var mosTemperature: Double = 0
    var temp1: Double = 0
    var temp2: Double = 0
    var temp3: Double = 0
    var temp4: Double = 0
    var temp5: Double = 0
    var balanceCurrent: Double = 0
    var capacityRemainingAh: Double = 0
    var fullChargeCapacityAh: Double = 0
    var cycleCount: UInt32 = 0
    var totalCycleCapacityAh: Double = 0
    var totalRuntimeSeconds: UInt32 = 0
    var emergencyCountdownSeconds: Int = 0
    var chargeStatusId: Int = 0
    var chargingMosEnabled: Bool = false
    var dischargingMosEnabled: Bool = false
    var prechargingEnabled: Bool = false
    var balancingEnabled: Bool = false
    var heatingEnabled: Bool = false
    var cellVoltages: [Double] = []
    var enabledCellIndices: [Int] = []
    var minCellVoltage: Double = 0
    var maxCellVoltage: Double = 0
    var avgCellVoltage: Double = 0
    var deltaCellVoltage: Double = 0
    var minCellIndex: Int = 0
    var maxCellIndex: Int = 0
    var errorsMask: UInt32 = 0

    var enabledCellCount: Int { enabledCellIndices.count }

    var alarmLabels: [String] { JKAlarm.activeLabels(errorsMask) }

    var charging: Bool { current > 0.05 }
    var discharging: Bool { current < -0.05 }

    /// 剩余容量按当前总电压实时折算成功瓦时：Ah × V ÷ 1000。
    var remainingEnergyKwh: Double {
        Swift.max(capacityRemainingAh, 0) * totalVoltage / 1000.0
    }

    var fullChargeEnergyKwh: Double {
        Swift.max(fullChargeCapacityAh, 0) * totalVoltage / 1000.0
    }

    var chemistryLabel: String {
        guard maxCellVoltage > 0.5 else { return "--" }
        if maxCellVoltage < 3.55 { return "铁锂" }
        if maxCellVoltage > 4.0 { return "高压锂" }
        return "三元"
    }

    var powerKw: Double { power / 1000.0 }

    var chargeStateText: String {
        if charging { return "充电中" }
        if discharging { return "放电中" }
        return "静置"
    }

    /// 只把有效的温度（> -100 ℃）算进最高/平均，没接的探头会是 -100 以下。
    var validTemperatures: [Double] {
        [temp1, temp2, temp3, temp4, temp5].filter { $0.isFinite && $0 > -100 }
    }

    var hottestTemperature: Double? { validTemperatures.max() }

    var coolestTemperature: Double? { validTemperatures.min() }

    var averageTemperature: Double? {
        let list = validTemperatures
        guard !list.isEmpty else { return nil }
        return list.reduce(0, +) / Double(list.count)
    }
}

// MARK: - 告警位定义

enum JKAlarm {
    static let allLabels: [String] = [
        "线阻异常", "MOS过温", "电芯数量与设置不符", "", "电池满充", "整包过压", "充电过流", "充电短路",
        "充电过温", "充电低温", "协处理器通信异常", "单体欠压", "整包欠压", "放电过流", "放电短路", "放电过温",
        "充电MOS异常", "放电MOS异常", "GPS断开", "需修改密码", "放电打开失败", "电池过温", "温度传感器异常",
        "PCL模块异常", "SCP释放失败", "放电OCP II", "放电OCP III", "放电低温告警", "GPS远程锁定", "", "", ""
    ]

    static func activeLabels(_ mask: UInt32) -> [String] {
        guard mask != 0 else { return [] }
        var result: [String] = []
        for (index, label) in allLabels.enumerated() {
            guard index < 32 else { break }
            if (mask >> UInt32(index)) & 1 == 1, !label.isEmpty {
                result.append(label)
            }
        }
        return result
    }
}

// MARK: - 协议实现

enum JKProtocol {
    static let frameLength = 300
    static let header: [UInt8] = [0x55, 0xAA, 0xEB, 0x90]

    static func checksum(_ bytes: [UInt8], length: Int) -> UInt8 {
        var sum: UInt8 = 0
        var index = 0
        let limit = min(length, bytes.count)
        while index < limit {
            sum = sum &+ bytes[index]
            index += 1
        }
        return sum
    }

    static func makeCommand(_ command: JKCommand, counter: UInt8) -> Data {
        var frame = [UInt8](repeating: 0, count: 20)
        frame[0] = 0xAA
        frame[1] = 0x55
        frame[2] = 0x90
        frame[3] = 0xEB
        frame[4] = command.rawValue
        frame[5] = 0x00
        frame[16] = counter
        frame[19] = checksum(frame, length: 19)
        return Data(frame)
    }

    static func parseCellInfo(_ frame: [UInt8]) -> JKCellInfo? {
        guard frame.count >= frameLength, frame[4] == JKFrameType.cellInfo.rawValue else { return nil }

        var info = JKCellInfo()
        info.timestamp = Date()

        let enabledMask = frame.jkUInt32(70)
        var voltages = [Double](repeating: 0, count: 32)
        for index in 0..<32 {
            voltages[index] = Double(frame.jkUInt16(6 + index * 2)) / 1000.0
        }

        var enabledIndices: [Int] = []
        for index in 0..<32 {
            let enabled = enabledMask != 0
                ? ((enabledMask >> UInt32(index)) & 1) == 1
                : voltages[index] > 0
            if enabled { enabledIndices.append(index) }
        }
        info.cellVoltages = voltages
        info.enabledCellIndices = enabledIndices

        if !enabledIndices.isEmpty {
            var minimum = Double.greatestFiniteMagnitude
            var maximum = 0.0
            var sum = 0.0
            var minIndex = 0
            var maxIndex = 0
            for index in enabledIndices {
                let value = voltages[index]
                sum += value
                if value < minimum {
                    minimum = value
                    minIndex = index + 1
                }
                if value > maximum {
                    maximum = value
                    maxIndex = index + 1
                }
            }
            info.minCellVoltage = minimum
            info.maxCellVoltage = maximum
            info.avgCellVoltage = sum / Double(enabledIndices.count)
            info.deltaCellVoltage = abs(maximum - minimum)
            info.minCellIndex = minIndex
            info.maxCellIndex = maxIndex
        }

        let minFromFrame = frame.jkUInt8(79)
        let maxFromFrame = frame.jkUInt8(78)
        if minFromFrame > 0 { info.minCellIndex = minFromFrame }
        if maxFromFrame > 0 { info.maxCellIndex = maxFromFrame }

        info.totalVoltage = Double(frame.jkUInt32(150)) / 1000.0
        info.current = Double(frame.jkInt32(158)) / 1000.0
        info.power = info.totalVoltage * info.current
        info.soc = frame.jkUInt8(173)
        info.soh = frame.jkUInt8(190)
        info.mosTemperature = Double(frame.jkInt16(144)) / 10.0
        info.temp1 = Double(frame.jkInt16(162)) / 10.0
        info.temp2 = Double(frame.jkInt16(164)) / 10.0
        info.temp3 = Double(frame.jkInt16(258)) / 10.0
        info.temp4 = Double(frame.jkInt16(256)) / 10.0
        info.temp5 = Double(frame.jkInt16(254)) / 10.0
        info.errorsMask = frame.jkUInt32(166)
        info.balanceCurrent = Double(frame.jkInt16(170)) / 1000.0
        info.capacityRemainingAh = Double(frame.jkUInt32(174)) / 1000.0
        info.fullChargeCapacityAh = Double(frame.jkUInt32(178)) / 1000.0
        info.cycleCount = frame.jkUInt32(182)
        info.totalCycleCapacityAh = Double(frame.jkUInt32(186)) / 1000.0
        info.totalRuntimeSeconds = frame.jkUInt32(194)
        info.chargingMosEnabled = frame.jkUInt8(198) == 1
        info.dischargingMosEnabled = frame.jkUInt8(199) == 1
        info.prechargingEnabled = frame.jkUInt8(200) == 1
        info.balancingEnabled = frame.jkUInt8(201) == 1
        info.heatingEnabled = frame.jkUInt8(215) == 1
        info.emergencyCountdownSeconds = frame.jkUInt16(218)
        info.chargeStatusId = frame.jkUInt8(280)
        return info
    }

    static func parseDeviceInfo(_ frame: [UInt8]) -> (name: String, passcode: String)? {
        guard frame.count >= frameLength, frame[4] == JKFrameType.deviceInfo.rawValue else { return nil }
        let name = frame.jkCString(46, 16)
        let passcode = frame.jkCString(62, 16)
        return (name, passcode)
    }
}

// MARK: - 格式化工具

enum JKFormat {
    static func runtime(_ seconds: UInt32) -> String {
        let total = Int(seconds)
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if days > 0 { return "\(days)天\(hours)小时" }
        if hours > 0 { return "\(hours)小时\(minutes)分" }
        return "\(minutes)分"
    }

    static func number(_ value: Double, digits: Int = 2) -> String {
        guard value.isFinite else { return "--" }
        return String(format: "%.\(digits)f", value)
    }

    static func temperature(_ value: Double) -> String {
        guard value.isFinite, value > -100 else { return "--" }
        return String(format: "%.1f", value)
    }
}