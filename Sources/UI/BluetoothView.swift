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
                    linkCard
                    passwordCard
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

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                MetricCell(title: "设备", value: ble.connectedDeviceName.isEmpty ? "--" : ble.connectedDeviceName)
                MetricCell(title: "数据命令", value: ble.activeCommand)
                MetricCell(title: "实时帧率", value: JKFormat.number(ble.framesPerSecond, digits: 1) + " fps")
                MetricCell(
                    title: "首帧延迟",
                    value: ble.firstFrameLatencyMs.map { "\($0) ms" } ?? "--"
                )
                MetricCell(title: "累计数据帧", value: "\(ble.frameCount)")
                MetricCell(
                    title: "密码校验",
                    value: passwordText,
                    color: ble.passwordAccepted == false ? Theme.warning : Theme.label
                )
            }

            if let last = ble.lastFrameAt {
                Text("最后数据：\(last.formatted(date: .omitted, time: .standard))")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
    }

    private var passwordText: String {
        switch ble.passwordAccepted {
        case .some(true): return "通过"
        case .some(false): return "不一致"
        case .none: return "未校验"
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
        CardBox("附近的设备", trailing: "\(ble.devices.count) 台") {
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

    private var linkCard: some View {
        CardBox("数据刷新") {
            Picker("轮询频率", selection: $settings.pollRate) {
                ForEach(PollRate.allCases) { rate in
                    Text(rate.title).tag(rate)
                }
            }
            .pickerStyle(.segmented)
            Text("\(settings.pollRate.title)：\(settings.pollRate.subtitle)。极速档数据最跟手，耗电略高；省电档适合长期挂机看储能。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)

            Picker("数据命令", selection: $settings.commandMode) {
                ForEach(CommandMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            Text("自动模式会先用 0x96 探测，200 ms 内没回包立刻换 0x92，收到数据后锁定可用命令，不再逐帧来回切。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)

            Toggle("断开后自动重连", isOn: $settings.autoReconnect)
                .font(.footnote)
        }
    }

    private var passwordCard: some View {
        CardBox("设备密码") {
            HStack(spacing: 10) {
                TextField("保护板密码（可留空）", text: $passwordDraft)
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
            Text("密码只做本地比对，用于提示是否与保护板一致；只读的电池数据不依赖密码，连上就会出数。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}