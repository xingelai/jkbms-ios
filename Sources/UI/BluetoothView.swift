import SwiftUI

struct BluetoothView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ble: BLEManager

    @State private var passwordDraft: String = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    statusCard
                    actionCard
                    if !ble.devices.isEmpty {
                        deviceCard
                    }
                    passwordCard
                    linkCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("蓝牙")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                passwordDraft = settings.password
            }
        }
    }

    private var statusCard: some View {
        CardBox("连接状态") {
            HStack(spacing: 10) {
                Circle()
                    .fill(phaseColor)
                    .frame(width: 10, height: 10)
                Text(ble.statusText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.label)
            }
            HStack(spacing: 16) {
                infoPair("设备", ble.connectedDeviceName.isEmpty ? "--" : ble.connectedDeviceName)
                infoPair("数据帧", "\(ble.frameCount)")
            }
            if let last = ble.lastFrameAt {
                Text("最后数据：\(last.formatted(date: .omitted, time: .standard))")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
    }

    private var phaseColor: Color {
        switch ble.phase {
        case .ready: return Theme.success
        case .failed: return Theme.danger
        case .connecting, .waitingPassword: return Theme.warning
        default: return Theme.track
        }
    }

    private func infoPair(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
            Text(value)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.label)
                .lineLimit(1)
        }
    }

    private var actionCard: some View {
        CardBox("操作") {
            HStack(spacing: 10) {
                Button {
                    if ble.isScanning {
                        ble.stopScan()
                    } else {
                        ble.startScan()
                    }
                } label: {
                    Text(ble.isScanning ? "停止扫描" : "扫描设备")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)

                Button {
                    ble.reconnectSavedDevice()
                } label: {
                    Text("重连上次")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(settings.lastDeviceID.isEmpty)

                Button(role: .destructive) {
                    ble.disconnect()
                } label: {
                    Text("断开")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Toggle("只显示 JK 设备（名称含 JK 或广播 FFE0）", isOn: $settings.jkOnly)
                .font(.footnote)
        }
    }

    private var deviceCard: some View {
        CardBox("附近的设备（\(ble.devices.count)）") {
            VStack(spacing: 8) {
                ForEach(ble.devices) { device in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(device.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Theme.label)
                                .lineLimit(1)
                            Text("信号 \(device.rssi) dBm")
                                .font(.caption2)
                                .foregroundStyle(Theme.secondaryLabel)
                        }
                        Spacer()
                        Button("连接") {
                            ble.connect(device)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.accent)
                    }
                    Divider()
                }
            }
        }
    }

    private var passwordCard: some View {
        CardBox("设备密码") {
            HStack(spacing: 10) {
                TextField("请输入保护板密码", text: $passwordDraft)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("保存") {
                    settings.password = passwordDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    ble.retryAuthentication()
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
            Text("连接后应用会读取设备信息帧并比对密码，验证通过才会开始拉取电池数据。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    private var linkCard: some View {
        CardBox("连接偏好") {
            Picker("数据命令", selection: $settings.commandMode) {
                ForEach(CommandMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            Text("极空固件对 0x96 / 0x92 的响应不完全一致：自动模式会交替尝试，收到数据后锁定可用命令。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)

            Toggle("断开后自动重连", isOn: $settings.autoReconnect)
                .font(.footnote)

            Button(role: .destructive) {
                ble.forgetDevice()
                passwordDraft = ""
            } label: {
                Text("忘记此设备与密码")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }
}
