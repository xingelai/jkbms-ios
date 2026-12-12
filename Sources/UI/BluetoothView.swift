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
                MetricCell(title: "电芯帧", value: "\(ble.cellFrameCount)")
                MetricCell(title: "其它帧", value: "\(ble.otherFrameCount)")
                MetricCell(title: "设置帧", value: "\(ble.settingsFrameCount)")
                MetricCell(title: "已发请求", value: "\(ble.txCount)")
                MetricCell(
                    title: "无回包",
                    value: "\(ble.timeoutCount)",
                    color: ble.timeoutCount > 0 ? Theme.warning : Theme.label
                )
                MetricCell(title: "电芯帧率", value: JKFormat.number(ble.framesPerSecond, digits: 1) + " /s")
                MetricCell(
                    title: "首帧延迟",
                    value: ble.firstFrameLatencyMs.map { "\($0) ms" } ?? "--"
                )
                MetricCell(title: "最后帧类型", value: ble.lastFrameTypeText)
                MetricCell(title: "密码校验", value: passwordText, color: ble.passwordAccepted == false ? Theme.warning : Theme.label)
                MetricCell(
                    title: "自动重建",
                    value: "\(ble.recoveryCount) 次",
                    color: ble.recoveryCount > 0 ? Theme.warning : Theme.label
                )
                MetricCell(title: "探测档位", value: ble.probeStageText)
                MetricCell(title: "写入方式", value: ble.writeTypeText)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("最后发送：\(ble.lastTxHex)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Theme.secondaryLabel)
                    .lineLimit(2)
                Text("最后接收：\(ble.lastRxHex)")
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Theme.secondaryLabel)
                    .lineLimit(2)
                if let last = ble.lastFrameAt {
                    Text("最后数据：\(last.formatted(date: .omitted, time: .standard))")
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
                if let sent = ble.lastSendAt {
                    Text("最后发送：\(sent.formatted(date: .omitted, time: .standard))")
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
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
        case .connecting, .handshake: return Theme.warning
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

                Button(role: .destructive) {
                    ble.disconnect()
                } label: {
                    Text("断开")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            Button {
                ble.forceRecover()
            } label: {
                Text("强制重建通道")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.warning)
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
            Text("当前：\(settings.pollRate.subtitle)。按固定节奏发请求，不因单次没回包就停手。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)

            Picker("数据命令", selection: $settings.commandMode) {
                ForEach(CommandMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            Text("自动：按 0x96/无响应 → 0x92/无响应 → 0x96/有响应 → 0x92/有响应 逐档试，哪一档最先出电芯帧就锁死哪一档。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)

            Toggle("断开后自动重连", isOn: $settings.autoReconnect)
                .font(.footnote)

            Button {
                ble.retryAuthentication()
            } label: {
                Text("重新握手（重发 0x97）")
                    .font(.footnote)
            }
            .buttonStyle(.borderless)
            .tint(Theme.accent)

            Text("8 秒没有电芯数据会重建一次通道；每个连接最多自动重建 2 次，之后不再自动折腾。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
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
            Text("密码只做本地比对（读设备信息帧里的密码字段），只读的电芯数据不靠密码。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}
