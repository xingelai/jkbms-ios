import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ble: BLEManager

    @State private var showClearTotalAlert = false

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    appearanceCard
                    refreshCard
                    dataCard
                    deviceCard
                    aboutCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .alert("清除累计充放电量？", isPresented: $showClearTotalAlert) {
                Button("取消", role: .cancel) { }
                Button("清除", role: .destructive) {
                    model.energy.clearTotal()
                }
            } message: {
                Text("只会清零界面上的累计充入/放出，保护板自身的循环数据不动。")
            }
        }
    }

    private var appearanceCard: some View {
        CardBox("外观") {
            Picker("主题", selection: $settings.themeMode) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var refreshCard: some View {
        CardBox("数据刷新") {
            Picker("轮询频率", selection: $settings.pollRate) {
                ForEach(PollRate.allCases) { rate in
                    Text(rate.title).tag(rate)
                }
            }
            .pickerStyle(.segmented)
            Text("\(settings.pollRate.title)档：\(settings.pollRate.subtitle)，每帧固定 300 字节。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    private var dataCard: some View {
        CardBox("数据") {
            HStack(spacing: 10) {
                Button {
                    model.energy.resetSession()
                } label: {
                    Text("清零本次统计")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    showClearTotalAlert = true
                } label: {
                    Text("清除累计量")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Button(role: .destructive) {
                model.clearSamples()
            } label: {
                Text("清空曲线记录")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Toggle("允许自动重连", isOn: $settings.autoReconnect)
                .font(.footnote)

            Toggle("扫描时只显示 JK 设备", isOn: $settings.jkOnly)
                .font(.footnote)
        }
    }

    private var deviceCard: some View {
        CardBox("设备") {
            HStack {
                Text("已记住")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Text(settings.lastDeviceName.isEmpty ? "--" : settings.lastDeviceName)
                    .font(.footnote)
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
            }
            Button(role: .destructive) {
                ble.forgetDevice()
            } label: {
                Text("忘记此设备与密码")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private var aboutCard: some View {
        CardBox("关于") {
            HStack {
                Text("版本")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Text(appVersion)
                    .font(.footnote)
                    .foregroundStyle(Theme.label)
            }
            HStack {
                Text("协议")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryLabel)
                Spacer()
                Text("JK BMS BLE · FFE0/FFE1")
                    .font(.caption2)
                    .foregroundStyle(Theme.label)
            }
            Text("1.1.0：改为储能布局，去掉 GPS 与里程；数据轮询改为回包驱动（最高约 10 帧/秒），连接后不再等密码校验才出数；新增本次/累计充放电量、充电功率、预计充满/放空时间。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
            Text("界面与协议解析移植自开源项目 mazemingw/JKBMS-Android（Apache-2.0），iOS 端使用 SwiftUI、CoreBluetooth 与 Swift Charts 重写，数据不采集、不上传。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}