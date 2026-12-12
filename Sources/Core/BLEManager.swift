import Foundation
import Combine
import CoreBluetooth

enum BLEPhase: Equatable {
    case idle
    case unavailable
    case scanning
    case connecting
    case waitingPassword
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

    @Published private(set) var devices: [JKDevice] = []
    @Published private(set) var phase: BLEPhase = .idle
    @Published private(set) var statusText: String = "未连接"
    @Published private(set) var connectedDeviceName: String = ""
    @Published private(set) var frameCount: Int = 0
    @Published private(set) var lastFrameAt: Date?
    @Published private(set) var framesPerSecond: Double = 0
    @Published private(set) var firstFrameLatencyMs: Int?
    @Published private(set) var passwordAccepted: Bool?
    @Published private(set) var activeCommand: String = "--"
    @Published var isScanning = false

    var onSample: ((JKCellInfo) -> Void)?

    private let settings: AppSettings
    private var central: CBCentralManager!
    private var peripheralMap: [UUID: CBPeripheral] = [:]
    private var pendingDevices: [UUID: JKDevice] = [:]
    private var target: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var buffer: [UInt8] = []
    private var counter: UInt8 = 0

    /// 单一定时器：扫描时刷新设备列表，连接时拉数据。用 DispatchSource 而不是 Timer，
    /// 这样手指按住列表滚动时不会被 RunLoop 的 tracking 模式暂停。
    private var heartbeat: DispatchSourceTimer?
    private var heartbeatTick = 0

    private var lastSendAt = Date.distantPast
    private var lastCellCommand: JKCommand = .cellInfoPrimary
    private var pendingAck = false
    private var probeHigh = true
    private var lockedCommand: JKCommand?
    private var streamStartAt: Date?
    private var frameTimestamps: [Date] = []
    private var deviceInfoReceived = false
    private var deviceInfoAttempts = 0

    private var reconnectAttempts = 0
    private var manualDisconnect = false
    private var retriedServiceDiscovery = false

    init(settings: AppSettings) {
        self.settings = settings
        super.init()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    // MARK: - 扫描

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
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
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

    // MARK: - 连接

    func connect(_ device: JKDevice) {
        guard let peripheral = peripheralMap[device.id] else { return }
        central.stopScan()
        isScanning = false
        manualDisconnect = false
        target = peripheral
        peripheral.delegate = self
        phase = .connecting
        statusText = "正在连接 \(device.name)…"
        central.connect(peripheral, options: nil)
        startHeartbeat()
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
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
    }

    func forgetDevice() {
        disconnect()
        settings.lastDeviceID = ""
        settings.lastDeviceName = ""
        settings.password = ""
    }

    func reconnectSavedDevice() {
        guard !settings.lastDeviceID.isEmpty,
              let uuid = UUID(uuidString: settings.lastDeviceID) else { return }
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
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
        }
        pollTick()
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
        frameTimestamps.removeAll { now.timeIntervalSince($0) > 2.0 }
        framesPerSecond = Double(frameTimestamps.count) / 2.0
    }

    // MARK: - 数据请求

    private func pollTick() {
        guard target != nil, writeCharacteristic != nil else { return }
        guard phase != .failed, phase != .waitingPassword else { return }

        let now = Date()
        let interval = lockedCommand == nil ? 0.22 : settings.pollRate.seconds
        let sinceSend = now.timeIntervalSince(lastSendAt)
        guard sinceSend >= interval else { return }
        // 上一次请求还没回包时，最多再等一个周期就补发，既不像原来那样丢包后干等，也不会把板子问崩。
        if pendingAck, sinceSend < interval * 1.8 { return }

        let command: JKCommand
        if let locked = lockedCommand {
            command = locked
        } else {
            switch settings.commandMode {
            case .force096:
                command = .cellInfoPrimary
            case .force092:
                command = .cellInfoFallback
            case .automatic:
                // 先在 0x96 / 0x92 之间快速探测，谁先回数据就锁谁。
                command = probeHigh ? .cellInfoPrimary : .cellInfoFallback
                probeHigh.toggle()
            }
        }
        send(command: command)
    }

    private func send(command: JKCommand) {
        guard let peripheral = target, let characteristic = writeCharacteristic else { return }
        counter = counter &+ 1
        let payload = JKProtocol.makeCommand(command, counter: counter)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse
        peripheral.writeValue(payload, for: characteristic, type: type)
        lastSendAt = Date()
        pendingAck = true
        if command != .deviceInfo {
            lastCellCommand = command
            activeCommand = command.title
        }
    }

    private func requestDeviceInfo() {
        guard target != nil, writeCharacteristic != nil else { return }
        guard !deviceInfoReceived, deviceInfoAttempts < 3 else { return }
        deviceInfoAttempts += 1
        send(command: .deviceInfo)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, !self.deviceInfoReceived else { return }
            self.requestDeviceInfo()
        }
    }

    private func beginStream() {
        streamStartAt = Date()
        firstFrameLatencyMs = nil
        lockedCommand = nil
        pendingAck = false
        lastSendAt = .distantPast
        probeHigh = true
        frameTimestamps.removeAll()
        startHeartbeat()
        // 先把电芯数据请求打出去，设备信息帧随后补，别让用户等密码那条链路。
        pollTick()
        requestDeviceInfo()
    }

    private func resetStream() {
        lockedCommand = nil
        pendingAck = false
        lastSendAt = .distantPast
        streamStartAt = nil
        firstFrameLatencyMs = nil
        frameTimestamps.removeAll()
        framesPerSecond = 0
        frameCount = 0
        deviceInfoReceived = false
        deviceInfoAttempts = 0
        passwordAccepted = nil
        activeCommand = "--"
        buffer.removeAll(keepingCapacity: true)
        writeCharacteristic = nil
    }

    // MARK: - 收包

    private func ingest(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
        if buffer.count > 4096 {
            buffer.removeAll(keepingCapacity: true)
        }
        var guardCounter = 0
        while guardCounter < 12 {
            guardCounter += 1
            guard let offset = headerOffset() else {
                if buffer.count > JKProtocol.frameLength {
                    buffer.removeAll(keepingCapacity: true)
                }
                return
            }
            if offset > 0 {
                buffer.removeFirst(offset)
            }
            guard buffer.count >= JKProtocol.frameLength else { return }
            let frame = Array(buffer[0..<JKProtocol.frameLength])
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
        frameCount += 1

        let type = frame[4]
        if type == JKFrameType.deviceInfo.rawValue {
            guard let parsed = JKProtocol.parseDeviceInfo(frame) else { return }
            deviceInfoReceived = true
            connectedDeviceName = parsed.name.isEmpty ? "未知设备" : parsed.name
            verifyPassword(devicePasscode: parsed.passcode)
            return
        }

        if type == JKFrameType.cellInfo.rawValue {
            guard let info = JKProtocol.parseCellInfo(frame) else { return }

            pendingAck = false
            if lockedCommand == nil {
                // 锁定真正回包的那条命令，后续只发这一条。
                lockedCommand = settings.commandMode == .automatic ? lastCellCommand : lockedCommandFromMode()
                activeCommand = (lockedCommand ?? lastCellCommand).title
            }
            if firstFrameLatencyMs == nil, let start = streamStartAt {
                firstFrameLatencyMs = Int(Date().timeIntervalSince(start) * 1000)
            }
            if phase != .ready {
                phase = .ready
                if passwordAccepted == false {
                    statusText = "已连通 · 数据正常（密码与设备不一致）"
                } else {
                    statusText = "已连通 · 数据正常"
                }
            }
            frameTimestamps.append(Date())
            if frameTimestamps.count > 240 {
                frameTimestamps.removeFirst(frameTimestamps.count - 240)
            }
            onSample?(info)
            reconnectAttempts = 0
            return
        }
    }

    private func lockedCommandFromMode() -> JKCommand {
        switch settings.commandMode {
        case .force096: return .cellInfoPrimary
        case .force092: return .cellInfoFallback
        case .automatic: return lastCellCommand
        }
    }

    /// 密码只用于提示与后续写入校验，不再阻断只读数据流。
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
        guard let peripheral = target, peripheral.state == .connected else { return }
        deviceInfoAttempts = 0
        deviceInfoReceived = false
        requestDeviceInfo()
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
        // 广播回调一秒几十次，这里只进缓冲，由心跳统一刷新列表，避免主线程被打爆。
        pendingDevices[peripheral.identifier] = JKDevice(
            id: peripheral.identifier,
            name: name,
            rssi: RSSI.intValue
        )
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

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        phase = .failed
        statusText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
        stopHeartbeat()
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        resetStream()
        phase = .idle
        statusText = "连接已断开"
        if manualDisconnect {
            stopHeartbeat()
            return
        }
        guard settings.autoReconnect, reconnectAttempts < 3 else {
            stopHeartbeat()
            return
        }
        reconnectAttempts += 1
        statusText = "连接断开，第 \(reconnectAttempts) 次重连…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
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
        // 有些固件不在广播里带 FFE0，过滤式发现会返回空，这里退回全量发现一次。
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

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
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
        if characteristic.properties.contains(.notify) {
            peripheral.setNotifyValue(true, for: characteristic)
        } else {
            beginStream()
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            phase = .failed
            statusText = "订阅通知失败：\(error.localizedDescription)"
            return
        }
        guard characteristic.isNotifying else { return }
        statusText = "通道已建立，正在请求数据…"
        beginStream()
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        ingest([UInt8](data))
    }
}