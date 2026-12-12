import Foundation
import Combine
import CoreBluetooth

enum BLEPhase: Equatable {
    case idle
    case unavailable
    case scanning
    case connecting
    case handshake
    case ready
    case failed
}

struct JKDevice: Identifiable, Equatable {
    let id: UUID
    let name: String
    var rssi: Int
}

final class BLEManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {

    static let serviceUUID = CBUUID(string: "0000FFE0-0000-1000-8000-00805F9B34FB")
    static let characteristicUUID = CBUUID(string: "0000FFE1-0000-1000-8000-00805F9B34FB")

    private enum Timing {
        static let requestTimeout: TimeInterval = 1.0
        static let minGap: TimeInterval = 0.05
        static let handshakeFallback: TimeInterval = 0.7
        static let probeSwitch: TimeInterval = 4.0
        static let reconnectDelay: TimeInterval = 1.5
        static let scanLimit: TimeInterval = 20.0
        static let connectLimit: TimeInterval = 15.0
        static let stallLimit: TimeInterval = 6.0
        static let recoveryCooldown: TimeInterval = 5.0
        static let writeReadyGrace: TimeInterval = 0.4
    }

    @Published private(set) var devices: [JKDevice] = []
    @Published private(set) var phase: BLEPhase = .idle
    @Published private(set) var statusText: String = "未连接"
    @Published private(set) var connectedDeviceName: String = ""
    @Published private(set) var cellFrameCount: Int = 0
    @Published private(set) var otherFrameCount: Int = 0
    @Published private(set) var txCount: Int = 0
    @Published private(set) var timeoutCount: Int = 0
    @Published private(set) var recoveryCount: Int = 0
    @Published private(set) var lastFrameAt: Date?
    @Published private(set) var lastSendAt: Date?
    @Published private(set) var framesPerSecond: Double = 0
    @Published private(set) var firstFrameLatencyMs: Int?
    @Published private(set) var passwordAccepted: Bool?
    @Published private(set) var activeCommand: String = "--"
    @Published private(set) var lastFrameTypeText: String = "--"
    @Published private(set) var lastFrameHeadText: String = "--"
    @Published private(set) var writeBlocked = false
    @Published var isScanning = false

    var frameCount: Int { cellFrameCount }

    var onSample: ((JKCellInfo) -> Void)?

    private let settings: AppSettings
    private var central: CBCentralManager!
    private var peripheralMap: [UUID: CBPeripheral] = [:]
    private var pendingDevices: [UUID: JKDevice] = [:]
    private var target: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var buffer: [UInt8] = []
    private var counter: UInt8 = 0

    private var heartbeat: DispatchSourceTimer?
    private var heartbeatTick = 0

    private var requestSentAt: Date?
    private var nextSendAt = Date.distantPast
    private var awaitingWriteReady = false
    private var writeBlockedSince: Date?
    private var commandInUse: JKCommand = .cellInfoPrimary
    private var lastCellCommand: JKCommand = .cellInfoPrimary
    private var lockedCommand: JKCommand?
    private var streamStartAt: Date?
    private var lastCellFrameAt: Date?
    private var lastProbeSwitchAt = Date.distantPast
    private var frameDates: [Date] = []

    private var consecutiveTimeouts = 0
    private var recovering = false
    private var lastRecoveryAt = Date.distantPast

    private var deviceInfoReceived = false
    private var deviceInfoSends = 0

    private var reconnectAttempts = 0
    private var manualDisconnect = false
    private var retriedServiceDiscovery = false

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - 扫描与连接

    func startScan() {
        guard central.state == .poweredOn else {
            statusText = "蓝牙不可用，请检查系统设置"
            phase = .unavailable
            return
        }
        devices.removeAll()
        pendingDevices.removeAll()
        peripheralMap.removeAll()
        isScanning = true
        phase = .scanning
        statusText = "正在扫描附近的蓝牙设备…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        startHeartbeat()
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.scanLimit) { [weak self] in
            self?.stopScan()
        }
    }

    func stopScan() {
        guard isScanning else { return }
        central.stopScan()
        isScanning = false
        flushDevices()
        if phase == .scanning {
            phase = .idle
            statusText = devices.isEmpty ? "没有发现设备，请靠近保护板后重试" : "扫描结束，选择一个设备连接"
        }
        if target == nil {
            stopHeartbeat()
        }
    }

    func connect(_ device: JKDevice) {
        guard let peripheral = peripheralMap[device.id] else { return }
        central.stopScan()
        isScanning = false
        manualDisconnect = false
        reconnectAttempts = 0
        target = peripheral
        peripheral.delegate = self
        phase = .connecting
        statusText = "正在连接 \(device.name)…"
        central.connect(peripheral, options: nil)
        startHeartbeat()
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.connectLimit) { [weak self] in
            guard let self, self.phase == .connecting, self.target === peripheral else { return }
            self.central.cancelPeripheralConnection(peripheral)
            self.phase = .failed
            self.statusText = "连接超时，请重试"
        }
    }

    func disconnect() {
        manualDisconnect = true
        resetStream()
        if let peripheral = target {
            central.cancelPeripheralConnection(peripheral)
        }
        stopHeartbeat()
        phase = .idle
        statusText = "已断开"
    }

    func forgetDevice() {
        disconnect()
        settings.lastDeviceID = ""
        settings.lastDeviceName = ""
        settings.password = ""
    }

    func reconnectSavedDevice() {
        guard !settings.lastDeviceID.isEmpty,
              let uuid = UUID(uuidString: settings.lastDeviceID) else {
            statusText = "还没有连接过设备，先扫描一次"
            startScan()
            return
        }
        let found = central.retrievePeripherals(withIdentifiers: [uuid])
        guard let peripheral = found.first else {
            statusText = "上次的设备不在附近，请重新扫描"
            return
        }
        manualDisconnect = false
        target = peripheral
        peripheral.delegate = self
        phase = .connecting
        statusText = "正在重连 \(peripheral.name ?? settings.lastDeviceName)…"
        central.connect(peripheral, options: nil)
        startHeartbeat()
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.connectLimit) { [weak self] in
            guard let self, self.phase == .connecting, self.target === peripheral else { return }
            self.phase = .failed
            self.statusText = "重连超时，请手动扫描"
        }
    }

    // MARK: - 心跳

    private func startHeartbeat() {
        guard heartbeat == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .milliseconds(40))
        timer.setEventHandler { [weak self] in
            self?.onHeartbeat()
        }
        timer.resume()
        heartbeat = timer
    }

    private func stopHeartbeat() {
        heartbeat?.cancel()
        heartbeat = nil
        heartbeatTick = 0
    }

    private func onHeartbeat() {
        heartbeatTick += 1
        if isScanning, heartbeatTick % 8 == 0 {
            flushDevices()
        }
        if heartbeatTick % 25 == 0 {
            refreshRate()
            checkStall()
        }
        drivePolling()
    }

    private func flushDevices() {
        guard !pendingDevices.isEmpty else { return }
        var merged = devices
        for (id, device) in pendingDevices {
            if let index = merged.firstIndex(where: { $0.id == id }) {
                merged[index].rssi = device.rssi
            } else {
                merged.append(device)
            }
        }
        pendingDevices.removeAll(keepingCapacity: true)
        devices = merged.sorted { $0.rssi > $1.rssi }
    }

    private func refreshRate() {
        let now = Date()
        frameDates.removeAll { now.timeIntervalSince($0) > 2.0 }
        framesPerSecond = Double(frameDates.count) / 2.0
    }

    // MARK: - 轮询

    private func drivePolling() {
        guard target != nil, writeCharacteristic != nil else { return }
        guard phase == .handshake || phase == .ready else { return }

        let now = Date()
        if let sentAt = requestSentAt, now.timeIntervalSince(sentAt) > Timing.requestTimeout {
            requestSentAt = nil
            timeoutCount += 1
            consecutiveTimeouts += 1
            noteProbeFailure(at: now)
            if consecutiveTimeouts >= 3 {
                recoverStream(reason: "连续 3 次请求无回包")
                return
            }
        }

        if awaitingWriteReady, let since = writeBlockedSince,
           now.timeIntervalSince(since) > Timing.writeReadyGrace {
            awaitingWriteReady = false
            writeBlocked = false
        }

        if requestSentAt != nil { return }
        guard now >= nextSendAt else { return }
        sendCellRequest()
    }

    private func noteProbeFailure(at now: Date) {
        guard settings.commandMode == .automatic, lockedCommand == nil else { return }
        guard now.timeIntervalSince(lastProbeSwitchAt) >= Timing.probeSwitch else { return }
        lastProbeSwitchAt = now
        commandInUse = commandInUse == .cellInfoPrimary ? .cellInfoFallback : .cellInfoPrimary
        statusText = "0x96 无回包，改用 0x92 再试…"
    }

    private func sendCellRequest() {
        let command: JKCommand
        if let locked = lockedCommand {
            command = locked
        } else {
            switch settings.commandMode {
            case .force096: command = .cellInfoPrimary
            case .force092: command = .cellInfoFallback
            case .automatic: command = commandInUse
            }
        }
        lastCellCommand = command
        send(command: command)
    }

    @discardableResult
    private func send(command: JKCommand) -> Bool {
        guard let peripheral = target, let characteristic = writeCharacteristic else { return false }
        let withoutResponse = characteristic.properties.contains(.writeWithoutResponse)
        if withoutResponse, !peripheral.canSendWriteWithoutResponse {
            awaitingWriteReady = true
            writeBlocked = true
            writeBlockedSince = Date()
            return false
        }
        counter = counter &+ 1
        let payload = JKProtocol.makeCommand(command, counter: counter)
        peripheral.writeValue(payload, for: characteristic, type: withoutResponse ? .withoutResponse : .withResponse)
        requestSentAt = Date()
        lastSendAt = requestSentAt
        txCount += 1
        let gap = max(Timing.minGap, settings.pollRate.seconds)
        nextSendAt = Date().addingTimeInterval(gap)
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        if command == .deviceInfo {
            deviceInfoSends += 1
        } else {
            activeCommand = command.title
        }
        return true
    }

    private func beginStream() {
        streamStartAt = Date()
        lastCellFrameAt = nil
        firstFrameLatencyMs = nil
        lockedCommand = nil
        requestSentAt = nil
        nextSendAt = .distantPast
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        consecutiveTimeouts = 0
        commandInUse = .cellInfoPrimary
        lastProbeSwitchAt = Date()
        lastCellCommand = .cellInfoPrimary
        deviceInfoReceived = false
        deviceInfoSends = 0
        framesPerSecond = 0
        frameDates.removeAll()
        buffer.removeAll(keepingCapacity: true)
        phase = .handshake
        statusText = "通道已建立，正在握手…"

        send(command: .deviceInfo)

        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.handshakeFallback) { [weak self] in
            guard let self, let peripheral = self.target, peripheral.state == .connected else { return }
            guard self.phase == .handshake || self.phase == .ready else { return }
            self.requestSentAt = nil
            self.sendCellRequest()
        }
    }

    private func recoverStream(reason: String) {
        guard !recovering else { return }
        guard let peripheral = target, peripheral.state == .connected, let characteristic = writeCharacteristic else { return }
        let now = Date()
        guard now.timeIntervalSince(lastRecoveryAt) > Timing.recoveryCooldown else { return }
        lastRecoveryAt = now
        recovering = true
        recoveryCount += 1
        statusText = "数据流停滞（\(reason)），正在重建通道…"
        requestSentAt = nil
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        consecutiveTimeouts = 0
        lockedCommand = nil
        buffer.removeAll(keepingCapacity: true)

        peripheral.setNotifyValue(false, for: characteristic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            self.recovering = false
            guard let p = self.target, p.state == .connected, let c = self.writeCharacteristic else { return }
            p.setNotifyValue(true, for: c)
        }
    }

    private func checkStall() {
        guard phase == .handshake || phase == .ready else { return }
        guard let peripheral = target, peripheral.state == .connected else { return }
        let base = lastCellFrameAt ?? streamStartAt ?? Date()
        if Date().timeIntervalSince(base) > Timing.stallLimit {
            recoverStream(reason: "超过 \(Int(Timing.stallLimit)) 秒没有电芯数据")
        }
    }

    private func resetStream() {
        lockedCommand = nil
        requestSentAt = nil
        nextSendAt = .distantPast
        awaitingWriteReady = false
        streamStartAt = nil
        lastCellFrameAt = nil
        firstFrameLatencyMs = nil
        frameDates.removeAll()
        framesPerSecond = 0
        cellFrameCount = 0
        otherFrameCount = 0
        txCount = 0
        timeoutCount = 0
        consecutiveTimeouts = 0
        deviceInfoReceived = false
        deviceInfoSends = 0
        passwordAccepted = nil
        activeCommand = "--"
        lastFrameTypeText = "--"
        lastFrameHeadText = "--"
        writeBlocked = false
        writeBlockedSince = nil
        buffer.removeAll(keepingCapacity: true)
        writeCharacteristic = nil
    }

    // MARK: - 收包

    private func ingest(_ bytes: [UInt8]) {
        if bytes.count >= 4, bytes[0] == 0x55, bytes[1] == 0xAA, bytes[2] == 0xEB, bytes[3] == 0x90 {
            buffer.removeAll(keepingCapacity: true)
        }
        buffer.append(contentsOf: bytes)
        if buffer.count > JKProtocol.frameLength * 6 {
            buffer.removeAll(keepingCapacity: true)
        }

        var guardCount = 0
        while guardCount < 8, buffer.count >= JKProtocol.frameLength {
            guardCount += 1
            guard let offset = headerOffset() else { return }
            if offset > 0 {
                buffer.removeFirst(offset)
            }
            guard buffer.count >= JKProtocol.frameLength else { return }
            let frame = Array(buffer.prefix(JKProtocol.frameLength))
            if frame[JKProtocol.frameLength - 1] == JKProtocol.checksum(frame, length: JKProtocol.frameLength - 1) {
                buffer.removeFirst(JKProtocol.frameLength)
                handle(frame: frame)
            } else {
                buffer.removeFirst(1)
            }
        }
    }

    private func headerOffset() -> Int? {
        guard buffer.count >= 4 else { return nil }
        let header = JKProtocol.header
        var index = 0
        while index + 4 <= buffer.count {
            if buffer[index] == header[0],
               buffer[index + 1] == header[1],
               buffer[index + 2] == header[2],
               buffer[index + 3] == header[3] {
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

        switch type {
        case JKFrameType.cellInfo.rawValue:
            requestSentAt = nil
            consecutiveTimeouts = 0
            guard let info = JKProtocol.parseCellInfo(frame) else {
                otherFrameCount += 1
                return
            }
            cellFrameCount += 1
            lastCellFrameAt = Date()
            if lockedCommand == nil {
                lockedCommand = lastCellCommand
                activeCommand = lastCellCommand.title
            }
            if firstFrameLatencyMs == nil, let start = streamStartAt {
                firstFrameLatencyMs = Int(max(0, Date().timeIntervalSince(start) * 1000))
            }
            if phase != .ready {
                phase = .ready
                if passwordAccepted == false {
                    statusText = "已连通 · 数据正常（密码与设备不一致）"
                } else {
                    statusText = "已连通 · 数据正常"
                }
            }
            frameDates.append(Date())
            if frameDates.count > 300 {
                frameDates.removeFirst(frameDates.count - 300)
            }
            onSample?(info)
            reconnectAttempts = 0

        case JKFrameType.deviceInfo.rawValue:
            requestSentAt = nil
            consecutiveTimeouts = 0
            otherFrameCount += 1
            guard let parsed = JKProtocol.parseDeviceInfo(frame) else { return }
            deviceInfoReceived = true
            if !parsed.name.isEmpty {
                connectedDeviceName = parsed.name
            }
            verifyPassword(devicePasscode: parsed.passcode)

        default:
            requestSentAt = nil
            consecutiveTimeouts = 0
            otherFrameCount += 1
        }
    }

    private func verifyPassword(devicePasscode: String) {
        let typed = settings.password.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        if typed.isEmpty {
            passwordAccepted = devicePasscode.isEmpty ? true : nil
            return
        }
        let match = typed == devicePasscode
        passwordAccepted = match
        if !match, phase == .ready {
            statusText = "已连通 · 数据正常（密码与设备不一致）"
        }
    }

    func retryAuthentication() {
        guard let peripheral = target, peripheral.state == .connected, writeCharacteristic != nil else { return }
        deviceInfoSends = 0
        requestSentAt = nil
        send(command: .deviceInfo)
    }

    func forceRecover() {
        lastRecoveryAt = .distantPast
        recoverStream(reason: "手动重建")
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if phase == .unavailable {
                phase = .idle
                statusText = "蓝牙已就绪"
            }
            if settings.autoReconnect, !settings.lastDeviceID.isEmpty, target == nil {
                reconnectSavedDevice()
            }
        case .poweredOff:
            phase = .unavailable
            statusText = "蓝牙已关闭，请在系统设置中打开"
        case .unauthorized:
            phase = .unavailable
            statusText = "未授权使用蓝牙，请在系统设置中允许"
        case .unsupported:
            phase = .unavailable
            statusText = "此设备不支持蓝牙低功耗"
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? "未知设备"
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let hasJKService = services.contains(BLEManager.serviceUUID)

        if settings.jkOnly, !hasJKService, !name.uppercased().contains("JK") {
            return
        }

        peripheralMap[peripheral.identifier] = peripheral
        pendingDevices[peripheral.identifier] = JKDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectedDeviceName = peripheral.name ?? settings.lastDeviceName
        settings.lastDeviceID = peripheral.identifier.uuidString
        settings.lastDeviceName = connectedDeviceName
        retriedServiceDiscovery = false
        resetStream()
        phase = .connecting
        statusText = "已连接，正在发现服务…"
        peripheral.discoverServices([BLEManager.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        phase = .failed
        statusText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
        stopHeartbeat()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        resetStream()
        phase = .idle
        if let error {
            statusText = "连接已断开：\(error.localizedDescription)"
        } else {
            statusText = "连接已断开"
        }
        if manualDisconnect {
            stopHeartbeat()
            return
        }
        guard settings.autoReconnect, reconnectAttempts < 5 else {
            stopHeartbeat()
            return
        }
        reconnectAttempts += 1
        statusText = "连接断开，第 \(reconnectAttempts) 次重连…"
        DispatchQueue.main.asyncAfter(deadline: .now() + Timing.reconnectDelay) { [weak self] in
            self?.reconnectSavedDevice()
        }
    }

    // MARK: - CBPeripheralDelegate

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

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        awaitingWriteReady = false
        writeBlocked = false
        writeBlockedSince = nil
        drivePolling()
    }
}
