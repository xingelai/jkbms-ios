import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ble: BLEManager

    private let twoColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    gaugeCard
                    statusGrid
                    alarmCard
                    mosCard
                    temperatureCard
                    cellsCard
                    if settings.gpsEnabled {
                        energyCard
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(ble.phase == .ready ? Theme.success : Theme.track)
                            .frame(width: 8, height: 8)
                        Text(ble.phase == .ready ? "在线" : "离线")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                }
            }
        }
    }

    private var gaugeCard: some View {
        let gauge = GaugeData.make(source: settings.gaugeSource, info: model.latest)
        return CardBox {
            VStack(spacing: 10) {
                ArcGauge(
                    fraction: gauge.fraction,
                    valueText: gauge.value,
                    unit: gauge.unit,
                    caption: gauge.caption,
                    color: gauge.color
                )
                HStack(spacing: 20) {
                    footerItem(title: "总电压", value: model.latest.map { JKFormat.number($0.totalVoltage, digits: 2) + " V" } ?? "--")
                    footerItem(title: "电流", value: model.latest.map { JKFormat.number($0.current, digits: 2) + " A" } ?? "--")
                    footerItem(title: "功率", value: model.latest.map { JKFormat.number($0.power, digits: 0) + " W" } ?? "--")
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func footerItem(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.label)
        }
    }

    private var statusGrid: some View {
        let info = model.latest
        return LazyVGrid(columns: twoColumns, spacing: 10) {
            StatTile(title: "剩余电量 SOC", value: info.map { "\($0.soc)" } ?? "--", unit: "%",
                     valueColor: info.map { GaugeData.socColor($0.soc) } ?? Theme.label)
            StatTile(title: "健康度 SOH", value: info.map { "\($0.soh)" } ?? "--", unit: "%")
            StatTile(title: "剩余容量", value: info.map { JKFormat.number($0.capacityRemainingAh, digits: 1) } ?? "--", unit: "Ah")
            StatTile(title: "满充容量", value: info.map { JKFormat.number($0.fullChargeCapacityAh, digits: 1) } ?? "--", unit: "Ah")
            StatTile(title: "循环次数", value: info.map { "\($0.cycleCount)" } ?? "--", unit: "次")
            StatTile(title: "运行时间", value: info.map { JKFormat.runtime($0.totalRuntimeSeconds) } ?? "--")
            StatTile(title: "压差", value: info.map { JKFormat.number($0.deltaCellVoltage * 1000, digits: 0) } ?? "--", unit: "mV",
                     valueColor: deltaColor(info?.deltaCellVoltage ?? 0))
            StatTile(title: "电芯数量", value: info.map { "\($0.enabledCellCount)" } ?? "--", unit: "串")
        }
    }

    private func deltaColor(_ delta: Double) -> Color {
        if delta >= 0.08 { return Theme.danger }
        if delta >= 0.04 { return Theme.warning }
        return Theme.label
    }

    private var alarmCard: some View {
        let alarms = model.latest?.alarmLabels ?? []
        let mask = model.latest?.errorsMask ?? 0
        return CardBox("告警") {
            if alarms.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.success)
                    Text(model.latest == nil ? "暂无数据" : "无告警")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(alarms, id: \.self) { label in
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.danger)
                            Text(label)
                                .font(.subheadline)
                                .foregroundStyle(Theme.label)
                        }
                    }
                    Text(String(format: "掩码 0x%08X", mask))
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
        }
    }

    private var mosCard: some View {
        let info = model.latest
        return CardBox("开关状态") {
            HStack(spacing: 8) {
                StateChip(title: "充电 MOS", active: info?.chargingMosEnabled ?? false)
                StateChip(title: "放电 MOS", active: info?.dischargingMosEnabled ?? false)
                StateChip(title: "预充", active: info?.prechargingEnabled ?? false)
            }
            HStack(spacing: 8) {
                StateChip(title: "均衡", active: info?.balancingEnabled ?? false)
                StateChip(title: "加热", active: info?.heatingEnabled ?? false)
                if let info, info.emergencyCountdownSeconds > 0 {
                    StateChip(title: "倒计时 \(info.emergencyCountdownSeconds)s", active: true)
                }
            }
        }
    }

    private var temperatureCard: some View {
        let info = model.latest
        return CardBox("温度") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tempItem("MOS", info?.mosTemperature)
                tempItem("T1", info?.temp1)
                tempItem("T2", info?.temp2)
                tempItem("T3", info?.temp3)
                tempItem("T4", info?.temp4)
                tempItem("T5", info?.temp5)
            }
        }
    }

    private func tempItem(_ title: String, _ value: Double?) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
            Text(value.map { JKFormat.temperature($0) + "℃" } ?? "--")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(tempColor(value))
        }
        .frame(maxWidth: .infinity)
    }

    private func tempColor(_ value: Double?) -> Color {
        guard let value, value > -100 else { return Theme.label }
        if value >= 75 { return Theme.danger }
        if value >= 60 { return Theme.warning }
        return Theme.label
    }

    private var cellsCard: some View {
        let info = model.latest
        let indices = info?.enabledCellIndices ?? []
        let columns = [GridItem(.adaptive(minimum: 68), spacing: 8)]
        return CardBox("电芯电压") {
            if let info, !indices.isEmpty {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(indices, id: \.self) { index in
                        cellChip(info: info, index: index)
                    }
                }
                HStack(spacing: 14) {
                    Text("最高 \(JKFormat.number(info.maxCellVoltage, digits: 3))V (#\(info.maxCellIndex))")
                        .font(.caption2)
                        .foregroundStyle(Theme.danger)
                    Text("最低 \(JKFormat.number(info.minCellVoltage, digits: 3))V (#\(info.minCellIndex))")
                        .font(.caption2)
                        .foregroundStyle(Theme.accentAlt)
                }
            } else {
                Text("暂无电芯数据")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
    }

    private func cellChip(info: JKCellInfo, index: Int) -> some View {
        let voltage = info.cellVoltages.count > index ? info.cellVoltages[index] : 0
        var color = Theme.label
        if voltage <= info.minCellVoltage + 0.0005 { color = Theme.accentAlt }
        if voltage >= info.maxCellVoltage - 0.0005 { color = Theme.danger }
        return VStack(spacing: 1) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 9))
                .foregroundStyle(Theme.secondaryLabel)
            Text(String(format: "%.3f", voltage))
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(Theme.track.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var energyCard: some View {
        let state = model.energy.state
        return CardBox("能效估算") {
            LazyVGrid(columns: twoColumns, spacing: 10) {
                StatTile(title: "本次能效", value: state.tripKmPerAh.map { JKFormat.number($0, digits: 2) } ?? "--", unit: "km/Ah")
                StatTile(title: "预计里程", value: state.estimatedRangeKm.map { JKFormat.number($0, digits: 1) } ?? "--", unit: "km")
                StatTile(title: "本次里程", value: JKFormat.number(state.tripDistanceKm, digits: 2), unit: "km")
                StatTile(title: "本次净耗电", value: JKFormat.number(state.tripNetAh, digits: 2), unit: "Ah")
                StatTile(title: "TOTAL 里程", value: JKFormat.number(state.totalDistanceKm, digits: 1), unit: "km")
                StatTile(title: "TOTAL 能效", value: state.totalKmPerAh.map { JKFormat.number($0, digits: 2) } ?? "--", unit: "km/Ah")
            }
            Text("GPS 速度：\(model.location.speedKmh.map { JKFormat.number($0, digits: 1) + " km/h" } ?? "--") · \(model.location.signal.rawValue)")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}
