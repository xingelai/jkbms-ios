import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings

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
                    gaugeCard
                    locationCard
                    dataCard
                    aboutCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .alert("清除 TOTAL 统计？", isPresented: $showClearTotalAlert) {
                Button("取消", role: .cancel) { }
                Button("清除", role: .destructive) {
                    model.energy.clearTotal()
                }
            } message: {
                Text("会清零累计里程、累计耗电与回收，当前行程保留。")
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

    private var gaugeCard: some View {
        CardBox("仪表") {
            Picker("仪表数据源", selection: $settings.gaugeSource) {
                ForEach(GaugeSource.allCases) { source in
                    Text(source.title).tag(source)
                }
            }
            .pickerStyle(.segmented)
            Text("首页大仪表显示的数据源，量程会按当前数值自动缩放。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    private var locationCard: some View {
        CardBox("GPS 与能效") {
            Toggle("启用 GPS 测速与能耗估算", isOn: Binding(
                get: { settings.gpsEnabled },
                set: { model.setGPSEnabled($0) }
            ))
            .font(.footnote)

            if settings.gpsEnabled {
                HStack(spacing: 16) {
                    Text("信号：\(model.location.signal.rawValue)")
                    Text("速度：\(model.location.speedKmh.map { JKFormat.number($0, digits: 1) + " km/h" } ?? "--")")
                }
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
            }

            Text("开启后会持续使用定位，测速并积分电流估算 km/Ah 与剩余里程。纯储能场景建议关闭以省电。")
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
                    Text("重置本次行程")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    showClearTotalAlert = true
                } label: {
                    Text("清除 TOTAL")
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
            Text("界面与算法移植自开源项目 mazemingw/JKBMS-Android（Apache-2.0），iOS 端使用 SwiftUI、CoreBluetooth 与 Swift Charts 重写，不采集、不上传任何数据。")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}
