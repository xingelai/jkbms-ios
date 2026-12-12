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
    @Published var isScanning = false

    var onSample: ((JKCellInfo) -> Void)?

    private let settings: AppSettings
    private var central: CBCentralManager!
    private var peripheralMap: [UUID: CBPeripheral] = [:]
    private var target: CBPeripheral?
    private var writeCharacteristic: CBCharacteristic?
    private var buffer: [UInt8] = []
    private var counter: UInt8 = 0
    private var pollTimer: Timer?
    private var scanTimer: Timer?
    private var connectTimer: Timer?
    private var autoIndex = 0
    private var lockedCommand: JKCommand?
    private var lastSentCommand: JKCommand = .cellInfoPrimary
    private var isAuthenticated = false
    private var reconnectAttempts = 0
    private var manualDisconnect = false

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
        peripheralMap.removeAll()
        isScanning = true
        phase = .scanning
        statusText = "正在扫描附近的蓝牙设备…"
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanTimer?.invalidate()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            self?.stopScan()
        }
    }

    func stopScan() {
        guard isScanning else { return }
        central.stopScan()
        isScanning = false
        if phase == .scanning {
            phase = .idle
            statusText = devices.isEmpty ? "没有发现设备，请靠近保护板后重试" : "扫描结束，选择一个设备连接"
        }
    }

    // MARK: - 连接

    func connect(_ device: JKDevice) {
        guard let peripheral = peripheralMap[device.id] else { return }
        stopScan()
        manualDisconnect = false
        target = peripheral
        peripheral.delegate = self
        phase = .connecting
        statusText = "正在连接 \(device.name)…"
        central.connect(peripheral, options: nil)
        connectTimer?.invalidate()
        connectTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.phase == .connecting {
                self.central.cancelPeripheralConnection(peripheral)
                self.phase = .failed
                self.statusText = "连接超时，请重试"
            }
        }
    }

    func disconnect() {
        manualDisconnect = true
        stopPolling()
        connectTimer?.invalidate()
        if let peripheral = target {
            central.cancelPeripheralConnection(peripheral)
        }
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
        target = peripheral
        peripheral.delegate = self
        phase = .connecting
        statusText = "正在重连 \(peripheral.name ?? settings.lastDeviceName)…"
        central.connect(peripheral, options: nil)
        connectTimer?.invalidate()
        connectTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: false) { [weak self] _ in
            guard let self, self.phase == .connecting else { return }
            self.phase = .failed
            self.statusText = "重连超时，请手动扫描"
        }
    }

    // MARK: - 数据请求

    private func startPolling() {
        stopPolling()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.pollTick()
        }
        pollTick()
    }

    private func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func pollTick() {
        guard isAuthenticated, target != nil, writeCharacteristic != nil else { return }
        if let last = lastFrameAt, Date().timeIntervalSince(last) > 6 {
            statusText = "数据中断，正在尝试恢复…"
            lastFrameAt = Date()
            send(command: pickCommand())
            return
        }
        send(command: pickCommand())
    }

    private func pickCommand() -> JKCommand {
        switch settings.commandMode {
        case .force096:
            return .cellInfoPrimary
        case .force092:
            return .cellInfoFallback
        case .automatic:
            if let locked = lockedCommand { return locked }
            autoIndex += 1
            return autoIndex % 2 == 0 ? .cellInfoFallback : .cellInfoPrimary
        }
    }

    private func send(command: JKCommand) {
        guard let peripheral = target, let characteristic = writeCharacteristic else { return }
        counter = counter &+ 1
        let payload = JKProtocol.makeCommand(command, counter: counter)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.writeWithoutResponse)
            ? .withoutResponse
            : .withResponse
        peripheral.writeValue(payload, for: characteristic, type: type)
        lastSentCommand = command
    }

    // MARK: - 收包

    private func ingest(_ bytes: [UInt8]) {
        buffer.append(contentsOf: bytes)
        if buffer.count > 2048 {
            buffer.removeAll(keepingCapacity: true)
        }
        var guardCounter = 0
        while guardCounter < 8 {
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
            connectedDeviceName = parsed.name.isEmpty ? "未知设备" : parsed.name
            verifyPassword(devicePasscode: parsed.passcode)
            return
        }

        if type == JKFrameType.cellInfo.rawValue {
            guard let info = JKProtocol.parseCellInfo(frame) else { return }
            if lockedCommand == nil {
                lockedCommand = lastSentCommand
            }
            onSample?(info)
            if phase == .ready {
                statusText = "已连接 · 数据正常"
            }
            return
        }
    }

    private func verifyPassword(devicePasscode: String) {
        let typed = settings.password.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.isEmpty {
            isAuthenticated = false
            phase = .waitingPassword
            statusText = "已连接 \(connectedDeviceName)，请输入设备密码"
            stopPolling()
            return
        }
        if typed == devicePasscode {
            isAuthenticated = true
            phase = .ready
            statusText = "密码校验通过 · 开始读取数据"
            if let peripheral = target {
                settings.lastDeviceID = peripheral.identifier.uuidString
                settings.lastDeviceName = connectedDeviceName
            }
            reconnectAttempts = 0
            send(command: .deviceInfo)
            startPolling()
        } else {
            isAuthenticated = false
            phase = .failed
            statusText = "密码不匹配，无法读取数据"
            stopPolling()
        }
    }

    func retryAuthentication() {
        guard let peripheral = target, peripheral.state == .connected else { return }
        phase = .connecting
        isAuthenticated = false
        lockedCommand = nil
        statusText = "重新校验密码…"
        send(command: .deviceInfo)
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
        if let index = devices.firstIndex(where: { $0.id == peripheral.identifier }) {
            devices[index].rssi = RSSI.intValue
        } else {
            devices.append(JKDevice(id: peripheral.identifier, name: name, rssi: RSSI.intValue))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connectTimer?.invalidate()
        connectedDeviceName = peripheral.name ?? settings.lastDeviceName
        phase = .connecting
        statusText = "已连接，正在发现服务…"
        peripheral.discoverServices([BLEManager.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        connectTimer?.invalidate()
        phase = .failed
        statusText = "连接失败：\(error?.localizedDescription ?? "未知错误")"
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        stopPolling()
        isAuthenticated = false
        lockedCommand = nil
        writeCharacteristic = nil
        buffer.removeAll(keepingCapacity: true)
        phase = .idle
        statusText = "连接已断开"
        if manualDisconnect { return }
        guard settings.autoReconnect, reconnectAttempts < 3 else { return }
        reconnectAttempts += 1
        statusText = "连接断开，第 \(reconnectAttempts) 次重连…"
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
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
        guard let services = peripheral.services else {
            phase = .failed
            statusText = "设备没有可用服务"
            return
        }
        let service = services.first(where: { $0.uuid == BLEManager.serviceUUID }) ?? services.first
        guard let service else {
            phase = .failed
            statusText = "设备没有可用服务"
            return
        }
        peripheral.discoverCharacteristics(nil, for: service)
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
        if characteristic.properties.contains(.notify) {
            peripheral.setNotifyValue(true, for: characteristic)
        } else {
            statusText = "该特征不支持通知，尝试直接读取密码"
            send(command: .deviceInfo)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if error == nil, characteristic.isNotifying {
            statusText = "通道已建立，正在读取设备信息…"
            send(command: .deviceInfo)
        } else if let error {
            phase = .failed
            statusText = "订阅通知失败：\(error.localizedDescription)"
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        ingest([UInt8](data))
    }
}
