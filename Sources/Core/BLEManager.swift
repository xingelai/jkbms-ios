import Foundation
import CoreBluetooth
import Combine

struct JKDevice: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
}

enum BLEPhase {
    case idle
    case scanning
    case connecting
    case handshake
    case ready
    case failed
}

final class BLEManager: NSObject, ObservableObject {

    static let serviceUUID = CBUUID(string: "0000FFE0-0000-1000-8000-00805F9B34FB")
    static let characteristicUUID = CBUUID(string: "0000FFE1-0000-1000-8000-00805F9B34FB")

    private enum Timing {
        static let heartbeat: TimeInterval = 0.04
        static let requestTimeout: TimeInterval = 1.2
        static let staleLimit: TimeInterval = 8.0
        static let rebuildCooldown: TimeInterval = 6.0
        static let writeReadyGrace: TimeInterval = 0.4
        static let handshakeFallback: TimeInterval = 1.2
        static let probeWindow: TimeInterval = 4.5
        static let maxRebuildsPerStream = 2
    }

    /// 四档探测：命令字 × 写入方式。收到电芯帧就锁定那一档。
    private struct Stage {
        let command: JKCommand
        let withResponse: Bool
        let title: String
    }

    private let stages: [Stage] = [
        Stage(command: .cellInfoPrimary, withResponse: false, title: "0x96 · 无响应写入"),
        Stage(command: .cellInfoFallback, withResponse: false, title: "0x92 · 无响应写入"),
        Stage(command: .cellInfoPrimary, withResponse: true, title: "0x96 · 有响应写入"),
        Stage(command: .cellInfoFallback, withResponse: true, title: "0x92 · 有响应写入")
    ]

    // MARK: - 对 UI 暴露的状态

    @Published private(set) var phase: BLEPhase = .idle
    @Published private(set) var statusText = "未连接"
    @Published private(set) var devices: [JKDevice] = []
    @Published private(set) var isScanning = false
    @Published private(set) var connectedDeviceName = ""
    @Published private(set) var passwordAccepted: Bool?
    @Published private(set) var activeCommand = "--"
    @Published private(set) var cellFrameCount = 0
    @Published private(set) var otherFrameCount = 0
    @Published private(set) var settingsFrameCount = 0
    @Published private(set) var txCount = 0
    @Published private(set) var timeoutCount = 0
    @Published private(set) var recoveryCount = 0
    @Published private(set) var framesPerSecond = 0.0
    @Published private(set) var firstFrameLatencyMs: Int?
    @Published private(set) var lastFrameTypeText = "--"
    @Published private(set) var lastFrameHeadText = "--"
    @Published private(set) var lastFrameAt: Date?
    @Published private(set) var lastSendAt: Date?
    @Published private(set) var writeBlocked = false
    @Published private(set) var lastTxHex = "--"
    @Published private(set) var lastRxHex = "--"
    @Published private(set) var probeStageText = "待连接"
    @Published private(set) var writeTypeText = "--"

    var onSample: ((JKCellInfo) -> Void)?

    private let settings: AppSettings
    private var central: CBCentralManager!
    private var target: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var discovered: [UUID: CBPeripheral] = [:]

    private var heartbeat: Timer?
    private var buffer: [UInt8] = []
    private var frameDates: [Date] = []

    private var counter: UInt8 = 0
    private var nextSendAt = Date.distantPast
    private var awaitingWriteReady = false
    private var writeBlockedSince: Date?
    private var timeoutMarkedSend: Date?
    private var consecutiveTimeouts = 0

    private var streamStartAt: Date?
    private var lastCellFrameAt: Date?
    private var cellFramesInStream = 0
    private var lockedStage: Int?
    private var stageIndex = 0
    private var stageStartedAt = Date()
    private var rebuildsInStream = 0
    private var lastRebuildAt = Date.distantPast
    private var stalledNotified = false
    private var retriedServiceDiscovery = false
    private var stoppingIntentionally = false
    private var lastActiveCommand: JKCommand = .cellInfoPrimary

    private let savedKey = "jkbms.lastPeripheralUUID"

    // MARK: - 生命周期

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - 扫描与连接

    func startScan() {
        guard central.state == .poweredOn else {
            statusText = "蓝牙不可用：\(centralStateText)"
            phase = .failed
            return
        }
        devices.removeAll()
        discovered.removeAll()
        isScanning = true
        phase = .scanning
        statusText = settings.jkOnly ? "正在扫描 JK 设备…" : "正在扫描…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
        if phase == .scanning {
            phase = .idle
            statusText = "已停止扫描"
        }
    }

    func connect(_ device: JKDevice) {
        guard let peripheral = discovered[device.id] else {
            statusText = "设备不在附近了，请重新扫描"
            return
        }
        connectTo(peripheral)
    }

    func reconnectSavedDevice() {
        guard let text = UserDefaults.standard.string(forKey: savedKey), let uuid = UUID(uuidString: text) else {
            statusText = "还没有连接过设备，先扫描"
            startScan()
            return
        }
        if let peripheral = discovered[uuid] {
            connectTo(peripheral)
            return
        }
        let known = central.retrievePeripherals(withIdentifiers: [uuid])
        if let peripheral = known.first {
            connectTo(peripheral)
        } else {
            statusText = "系统里找不到上次的设备，重新扫描…"
            startScan()
        }
    }

    private func connectTo(_ peripheral: CBPeripheral) {
        central.stopScan()
        isScanning = false
        resetStream()
        stoppingIntentionally = false
        target = peripheral
        peripheral.delegate = self
        let name = peripheral.name ?? "JK 设备"
        connectedDeviceName = name
        phase = .connecting
        statusText = "正在连接 \(name)…"
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        stoppingIntentionally = true
        central.stopScan()
        isScanning = false
        heartbeat?.invalidate()
        heartbeat = nil
        if let target {
            central.cancelPeripheralConnection(target)
        }
        resetStream()
        phase = .idle
        statusText = "已断开"
    }

    func forgetDevice() {
        UserDefaults.standard.removeObject(forKey: savedKey)
        disconnect()
        connectedDeviceName = ""
        statusText = "已忘记上次的设备"
    }

    func retryAuthentication() {
        guard target != nil, writeCharacteristic != nil else { return }
        nextSendAt = Date()
        dispatch(.deviceInfo, withResponse: false)
        statusText = "已重发 0x97 握手"
    }

    func forceRecover() {
        rebuildsInStream = 0
        stalledNotified = false
        lastRebuildAt = Date.distantPast
        recoverStream(reason: "手动重建")
    }

    // MARK: - 心跳

    private func startHeartbeat() {
        heartbeat?.invalidate()
        let timer = Timer(timeInterval: Timing.heartbeat, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.onHeartbeat()
        }
        RunLoop.main.add(timer, forMode: .common)
        heartbeat = timer
    }

    private func onHeartbeat() {
        refreshRate()
        drivePolling()
        checkStall()
    }

    private func refreshRate() {
        let now = Date()
        frameDates.removeAll { now.timeIntervalSince($0) > 3.0 }
        let value = Double(frameDates.count) / 3.0
        framesPerSecond = (value * 10).rounded() / 10
    }

    // MARK: - 轮询（时间驱动，跟安卓一致）

    private var currentStage: Stage {
        if settings.commandMode == .force096 {
            return Stage(command: .cellInfoPrimary, withResponse: false, title: "0x96 · 无响应写入")
        }
        if settings.commandMode == .force092 {
            return Stage(command: .cellInfoFallback, withResponse: false, title: "0x92 · 无响应写入")
        }
        if let locked = lockedStage {
            return stages[Swift.min(locked, stages.count - 1)]
        }
        return stages[Swift.min(stageIndex, stages.count - 1)]
    }

    private func drivePolling() {
        guard let peripheral = target, peripheral.state == .connected, writeCharacteristic != nil else { return }
        guard phase == .handshake || phase == .ready else { return }

        let now = Date()

        if awaitingWriteReady, let since = writeBlockedSince, now.timeIntervalSince(since) > Timing.writeReadyGrace {
            awaitingWriteReady = false
            writeBlocked = false
            writeBlockedSince = nil
        }

        if let sent = lastSendAt, sent > (lastFrameAt ?? Date.distantPast),
           timeoutMarkedSend != sent, now.timeIntervalSince(sent) > Timing.requestTimeout {
            timeoutMarkedSend = sent
            timeoutCount += 1
            consecutiveTimeouts += 1
        }

        // 其它帧在进、就是没有电芯帧：换下一档组合再试
        if settings.commandMode == .automatic, lockedStage == nil, cellFramesInStream == 0,
           stageIndex < stages.count - 1, now.timeIntervalSince(stageStartedAt) > Timing.probeWindow {
            stageIndex += 1
            stageStartedAt = now
            consecutiveTimeouts = 0
            probeStageText = "试探 " + stages[stageIndex].title
            statusText = "没收到电芯帧，换 \(stages[stageIndex].title) 再试…"
            nextSendAt = Date()
        }

        guard now >= nextSendAt else { return }
        sendCellRequest()
    }

    private func sendCellRequest() {
        let stage = currentStage
        lastActiveCommand = stage.command
        activeCommand = stage.command.title
        probeStageText = lockedStage == nil ? "试探 " + stage.title : "锁定 " + stage.title
        dispatch(stage.command, withResponse: stage.withResponse)
    }

    @discardableResult
    private func dispatch(_ command: JKCommand, withResponse: Bool) -> Bool {
        guard let peripheral = target, let characteristic = writeCharacteristic else { return false }

        var useResponse = withResponse
        let supportsNoResponse = characteristic.properties.contains(.writeWithoutResponse)
        let supportsResponse = characteristic.properties.contains(.write)
        if useResponse && !supportsResponse { useResponse = false }
        if !useResponse && !supportsNoResponse { useResponse = true }

        if !useResponse, !peripheral.canSendWriteWithoutResponse {
            awaitingWriteReady = true
            writeBlocked = true
            if writeBlockedSince == nil { writeBlockedSince = Date() }
            return false
        }

        counter = counter &+ 1
        let payload = JKProtocol.makeCommand(command, counter: counter)
        lastTxHex = payload.map { String(format: "%02X", $0) }.joined(separator: " ")
        peripheral.writeValue(payload, for: characteristic, type: useResponse ? .withResponse : .withoutResponse)

        lastSendAt = Date()
        txCount += 1
        timeoutMarkedSend = nil
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        nextSendAt = Date().addingTimeInterval(max(0.2, settings.pollRate.seconds))
        writeTypeText = useResponse ? "有响应写入" : "无响应写入"
        if command == .deviceInfo {
            activeCommand = "0x97"
        } else {
            activeCommand = command.title
        }
        return true
    }

    // MARK: - 流控

    private func beginStream() {
        streamStartAt = Date()
        lastCellFrameAt = nil
        firstFrameLatencyMs = nil
        cellFramesInStream = 0
        lockedStage = nil
        stageIndex = 0
        stageStartedAt = Date()
        rebuildsInStream = 0
        stalledNotified = false
        consecutiveTimeouts = 0
        timeoutMarkedSend = nil
        framesPerSecond = 0
        frameDates.removeAll()
        buffer.removeAll(keepingCapacity: true)
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        phase = .handshake
        statusText = "通道已建立，正在握手…"
        probeStageText = "试探 " + stages[0].title
        nextSendAt = Date()
        dispatch(.deviceInfo, withResponse: false)
    }

    private func recoverStream(reason: String) {
        guard let peripheral = target, peripheral.state == .connected, let characteristic = writeCharacteristic else { return }
        let now = Date()
        guard rebuildsInStream < Timing.maxRebuildsPerStream else {
            if !stalledNotified {
                stalledNotified = true
                statusText = "数据流停滞（\(reason)），已停止自动重建，请点「强制重建通道」"
            }
            return
        }
        guard now.timeIntervalSince(lastRebuildAt) > Timing.rebuildCooldown else { return }
        lastRebuildAt = now
        rebuildsInStream += 1
        recoveryCount += 1
        statusText = "数据流停滞（\(reason)），正在重建通道…"
        buffer.removeAll(keepingCapacity: true)
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        peripheral.setNotifyValue(false, for: characteristic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, let p = self.target, p.state == .connected, let c = self.writeCharacteristic else { return }
            p.setNotifyValue(true, for: c)
        }
    }

    private func checkStall() {
        guard phase == .handshake || phase == .ready else { return }
        guard let peripheral = target, peripheral.state == .connected else { return }
        let base = lastCellFrameAt ?? streamStartAt ?? Date()
        guard Date().timeIntervalSince(base) > Timing.staleLimit else { return }
        recoverStream(reason: "\(Int(Timing.staleLimit)) 秒没有电芯数据")
    }

    private func resetStream() {
        lockedStage = nil
        stageIndex = 0
        cellFramesInStream = 0
        streamStartAt = nil
        lastCellFrameAt = nil
        firstFrameLatencyMs = nil
        rebuildsInStream = 0
        stalledNotified = false
        lastRebuildAt = Date.distantPast
        frameDates.removeAll()
        framesPerSecond = 0
        cellFrameCount = 0
        otherFrameCount = 0
        settingsFrameCount = 0
        txCount = 0
        timeoutCount = 0
        recoveryCount = 0
        consecutiveTimeouts = 0
        timeoutMarkedSend = nil
        passwordAccepted = nil
        activeCommand = "--"
        lastFrameTypeText = "--"
        lastFrameHeadText = "--"
        lastTxHex = "--"
        lastRxHex = "--"
        probeStageText = "待连接"
        writeTypeText = "--"
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        buffer.removeAll(keepingCapacity: true)
        writeCharacteristic = nil
        nextSendAt = Date.distantPast
    }

    // MARK: - 收包：滑窗找帧头 + 校验，绝不因为“块以帧头开头”就丢数据

    private func ingest(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
        let cap = JKProtocol.frameLength * 8
        if buffer.count > cap {
            buffer.removeFirst(buffer.count - cap)
        }

        var rounds = 0
        while rounds < 16 {
            rounds += 1
            guard let offset = headerOffset() else {
                if buffer.count > 3 { buffer.removeFirst(buffer.count - 3) }
                return
            }
            if offset > 0 { buffer.removeFirst(offset) }
            guard buffer.count >= JKProtocol.frameLength else { return }
            let frame = Array(buffer.prefix(JKProtocol.frameLength))
            let expected = JKProtocol.checksum(frame, length: JKProtocol.frameLength - 1)
            if frame[JKProtocol.frameLength - 1] == expected {
                buffer.removeFirst(JKProtocol.frameLength)
                handle(frame: frame)
            } else {
                lastRxHex = "校验错 " + frame.prefix(8).map { String(format: "%02X", $0) }.joined(separator: " ")
                buffer.removeFirst(1)
            }
        }
    }

    private func headerOffset() -> Int? {
        guard buffer.count >= 4 else { return nil }
        let header = JKProtocol.header
        var index = 0
        while index + 4 <= buffer.count {
            if buffer[index] == header[0], buffer[index + 1] == header[1],
               buffer[index + 2] == header[2], buffer[index + 3] == header[3] {
                return index
            }
            index += 1
        }
        return nil
    }

    private func handle(frame: [UInt8]) {
        lastFrameAt = Date()
        let type = frame[4]
        lastFrameTypeText = String(format: "0x%02X", type)
        lastFrameHeadText = frame.prefix(6).map { String(format: "%02X", $0) }.joined(separator: " ")
        lastRxHex = frame.prefix(10).map { String(format: "%02X", $0) }.joined(separator: " ")

        switch type {
        case JKFrameType.cellInfo.rawValue:
            guard let info = JKProtocol.parseCellInfo(frame) else {
                otherFrameCount += 1
                return
            }
            cellFrameCount += 1
            cellFramesInStream += 1
            consecutiveTimeouts = 0
            timeoutMarkedSend = nil
            lastCellFrameAt = Date()
            if lockedStage == nil, settings.commandMode == .automatic {
                lockedStage = stageIndex
                probeStageText = "锁定 " + stages[Swift.min(stageIndex, stages.count - 1)].title
            }
            if firstFrameLatencyMs == nil, let start = streamStartAt {
                firstFrameLatencyMs = Int(max(0, Date().timeIntervalSince(start) * 1000))
            }
            if phase != .ready {
                phase = .ready
                statusText = passwordAccepted == false ? "已连通 · 数据正常（密码与设备不一致）" : "已连通 · 数据正常"
            }
            frameDates.append(Date())
            if frameDates.count > 400 {
                frameDates.removeFirst(frameDates.count - 400)
            }
            onSample?(info)

        case JKFrameType.deviceInfo.rawValue:
            otherFrameCount += 1
            consecutiveTimeouts = 0
            timeoutMarkedSend = nil
            guard let parsed = JKProtocol.parseDeviceInfo(frame) else { return }
            if !parsed.name.isEmpty {
                connectedDeviceName = parsed.name
            }
            verifyPassword(devicePasscode: parsed.passcode)

        case JKFrameType.settings.rawValue:
            settingsFrameCount += 1
            otherFrameCount += 1

        default:
            otherFrameCount += 1
        }
    }

    private func verifyPassword(devicePasscode: String) {
        let typed = settings.password.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        let accepted = typed == devicePasscode
        passwordAccepted = accepted
        if !accepted {
            statusText = "已连通 · 密码与设备不一致"
        }
    }

    private var centralStateText: String {
        switch central.state {
        case .poweredOn: return "正常"
        case .poweredOff: return "蓝牙已关闭"
        case .unauthorized: return "无蓝牙权限"
        case .unsupported: return "设备不支持 BLE"
        case .resetting: return "蓝牙重启中"
        default: return "未知状态"
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BLEManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state != .poweredOn {
            phase = .failed
            statusText = "蓝牙不可用：\(centralStateText)"
        } else if phase == .failed {
            phase = .idle
            statusText = "蓝牙已就绪，可以扫描"
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let name = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? "未命名设备"
        let advertised = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        if settings.jkOnly {
            let looksLikeJK = name.uppercased().contains("JK") || advertised.contains(BLEManager.serviceUUID)
            guard looksLikeJK else { return }
        }
        discovered[peripheral.identifier] = peripheral
        let device = JKDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        if let index = devices.firstIndex(where: { $0.id == device.id }) {
            devices[index] = device
        } else {
            devices.append(device)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        phase = .connecting
        statusText = "已连接，正在发现服务…"
        retriedServiceDiscovery = false
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: savedKey)
        startHeartbeat()
        peripheral.discoverServices([BLEManager.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        phase = .failed
        statusText = "连接失败：\(error?.localizedDescription ?? "未知原因")"
        heartbeat?.invalidate()
        heartbeat = nil
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        heartbeat?.invalidate()
        heartbeat = nil
        let wasIntentional = stoppingIntentionally
        stoppingIntentionally = false
        resetStream()
        target = nil
        phase = .idle
        statusText = wasIntentional ? "已断开" : "连接已断开\(error.map { "：\($0.localizedDescription)" } ?? "")"
        guard !wasIntentional, settings.autoReconnect else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self, self.phase == .idle else { return }
            self.reconnectSavedDevice()
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BLEManager: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            phase = .failed
            statusText = "服务发现失败：\(error.localizedDescription)"
            return
        }
        let services = peripheral.services ?? []
        if let service = services.first(where: { $0.uuid == BLEManager.serviceUUID }) {
            peripheral.discoverCharacteristics(nil, for: service)
            return
        }
        if !retriedServiceDiscovery {
            retriedServiceDiscovery = true
            peripheral.discoverServices(nil)
            return
        }
        if let fallback = services.first {
            peripheral.discoverCharacteristics(nil, for: fallback)
        } else {
            phase = .failed
            statusText = "设备没有可用服务"
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else {
            phase = .failed
            statusText = "特征发现失败"
            return
        }
        let candidate = characteristics.first(where: { $0.uuid == BLEManager.characteristicUUID })
            ?? characteristics.first(where: { $0.properties.contains(.notify) || $0.properties.contains(.writeWithoutResponse) })
        guard let characteristic = candidate else {
            phase = .failed
            statusText = "未找到可用的通信特征"
            return
        }
        writeCharacteristic = characteristic
        statusText = "正在订阅数据通道…"
        if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
            peripheral.setNotifyValue(true, for: characteristic)
        } else {
            beginStream()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            phase = .failed
            statusText = "订阅通知失败：\(error.localizedDescription)"
            return
        }
        guard characteristic.isNotifying else { return }
        beginStream()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        ingest([UInt8](data))
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let error else { return }
        statusText = "写入失败：\(error.localizedDescription)"
        timedOutSendMark()
    }

    private func timedOutSendMark() {
        timeoutMarkedSend = nil
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        drivePolling()
    }
}
