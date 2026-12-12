import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ble: BLEManager

    private let twoColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private var info: JKCellInfo? { model.latest }
    private var state: EnergyState { model.energy.state }

    private var recent: [TrendSample] {
        let all = model.samples
        if all.count <= 80 { return all }
        return Array(all.suffix(80))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    heroCard
                    miniCards
                    cellsCard
                    stripCard
                    alarmCard
                    boardCard
                    if settings.gpsEnabled {
                        energyCard
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(ble.connectedDeviceName.isEmpty ? "信息" : ble.connectedDeviceName)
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

    // MARK: - 首屏

    private var heroCard: some View {
        let soc = info?.soc ?? 0
        return CardBox {
            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("总电压")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                        HeroNumber(
                            value: info.map { JKFormat.number($0.totalVoltage, digits: 2) } ?? "--",
                            unit: "V"
                        )
                        Text(cellSummary)
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                    Spacer(minLength: 0)
                    RingGauge(
                        fraction: Double(soc) / 100.0,
                        valueText: info == nil ? "--" : "\(soc)",
                        unit: "%",
                        color: GaugeData.socColor(soc)
                    )
                }

                Divider().overlay(Theme.track)

                HStack(alignment: .top, spacing: 10) {
                    energyBlock
                    Spacer(minLength: 6)
                    rangeBlock
                }
            }
        }
    }

    private var energyBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("剩余能量")
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(info.map { JKFormat.number($0.remainingEnergyKwh, digits: 2) } ?? "--")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accentAlt)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("kWh")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryLabel)
            }
            Text("满充 \(fullEnergyText) kWh · \(capacityText) Ah")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    private var rangeBlock: some View {
        VStack(alignment: .trailing, spacing: 3) {
            Text("预估续航")
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(state.estimatedRangeKm.map { JKFormat.number($0, digits: 0) } ?? "--")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("km")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryLabel)
            }
            Text(whPerKmText)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    // MARK: - 三张带走势的小卡

    private var miniCards: some View {
        HStack(spacing: 10) {
            miniMetric(
                title: "当前功率",
                value: info.map { JKFormat.number($0.power, digits: 0) } ?? "--",
                unit: "W",
                values: recent.map { $0.power },
                color: Theme.accent
            )
            miniMetric(
                title: "当前电流",
                value: info.map { JKFormat.number($0.current, digits: 2) } ?? "--",
                unit: "A",
                values: recent.map { $0.current },
                color: Theme.accentAlt
            )
            miniMetric(
                title: "实时压差",
                value: info.map { JKFormat.number($0.deltaCellVoltage * 1000, digits: 0) } ?? "--",
                unit: "mV",
                values: recent.map { $0.delta * 1000 },
                color: Theme.warning
            )
        }
    }

    private func miniMetric(title: String, value: String, unit: String, values: [Double], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(unit)
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.secondaryLabel)
            }
            Sparkline(values: values, color: color, height: 30)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 单串电压

    private var cellsCard: some View {
        let voltages = info?.cellVoltages ?? []
        let indices = info?.enabledCellIndices ?? []
        return CardBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("单串电压")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.label)
                    Spacer(minLength: 4)
                    Text(deltaSummary)
                        .font(.caption2)
                        .foregroundStyle(deltaColor)
                }

                if indices.isEmpty {
                    Text("暂无电芯数据")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryLabel)
                } else {
                    CellBars(
                        voltages: voltages,
                        indices: indices,
                        minIndex: info?.minCellIndex ?? 0,
                        maxIndex: info?.maxCellIndex ?? 0,
                        low: (info?.minCellVoltage ?? 3.0) - 0.04,
                        high: (info?.maxCellVoltage ?? 3.6) + 0.02
                    )
                    HStack(spacing: 10) {
                        Text("最低 #\(info?.minCellIndex ?? 0)  \(JKFormat.number(info?.minCellVoltage ?? 0, digits: 3)) V")
                            .font(.caption2)
                            .foregroundStyle(Theme.accentAlt)
                        Spacer(minLength: 4)
                        Text("最高 #\(info?.maxCellIndex ?? 0)  \(JKFormat.number(info?.maxCellVoltage ?? 0, digits: 3)) V")
                            .font(.caption2)
                            .foregroundStyle(Theme.danger)
                    }
                }
            }
        }
    }

    // MARK: - 一行状态条

    private var stripCard: some View {
        HStack(spacing: 0) {
            stripItem(title: "已放电", value: "\(JKFormat.number(state.tripDischargedAh, digits: 2)) Ah")
            stripSeparator
            stripItem(title: "循环", value: info.map { "\($0.cycleCount) 次" } ?? "--")
            stripSeparator
            stripItem(title: "剩余容量", value: "\(capacityText) Ah")
            stripSeparator
            stripItem(title: "MOS", value: info.map { JKFormat.temperature($0.mosTemperature) + "℃" } ?? "--")
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var stripSeparator: some View {
        Rectangle()
            .fill(Theme.track)
            .frame(width: 1, height: 22)
    }

    private func stripItem(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Theme.secondaryLabel)
            Text(value)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 告警

    private var alarmCard: some View {
        let alarms = info?.alarmLabels ?? []
        return CardBox("告警详情") {
            if alarms.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.success)
                    Text(info == nil ? "暂无数据" : "无")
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
                }
            }
        }
    }

    // MARK: - 板上指标

    private var boardCard: some View {
        CardBox("板上指标") {
            LazyVGrid(columns: twoColumns, spacing: 8) {
                MetricCell(
                    title: "压差",
                    value: info.map { JKFormat.number($0.deltaCellVoltage * 1000, digits: 0) + " mV" } ?? "--",
                    color: deltaColor
                )
                MetricCell(
                    title: "均衡电流",
                    value: info.map { JKFormat.number($0.balanceCurrent, digits: 3) + " A" } ?? "--"
                )
                MetricCell(
                    title: "平均单体",
                    value: info.map { JKFormat.number($0.avgCellVoltage, digits: 3) + " V" } ?? "--"
                )
                MetricCell(
                    title: "功率 MOS 温度",
                    value: info.map { JKFormat.temperature($0.mosTemperature) + " ℃" } ?? "--",
                    color: tempColor(info?.mosTemperature)
                )
                MetricCell(title: "电池温度 T1/T2", value: tempPair(info?.temp1, info?.temp2))
                MetricCell(title: "温度 T3/T4", value: tempPair(info?.temp3, info?.temp4))
                MetricCell(title: "循环次数", value: info.map { "\($0.cycleCount)" } ?? "--")
                MetricCell(
                    title: "满充容量",
                    value: info.map { JKFormat.number($0.fullChargeCapacityAh, digits: 1) + " Ah" } ?? "--"
                )
                MetricCell(title: "剩余容量", value: "\(capacityText) Ah")
                MetricCell(
                    title: "SOH 健康度",
                    value: info.map { "\($0.soh) %" } ?? "--",
                    color: sohColor
                )
                MetricCell(title: "电池类型", value: info?.chemistryLabel ?? "--")
                MetricCell(title: "总容量 kWh", value: "\(fullEnergyText) kWh")
                MetricCell(
                    title: "充电 MOS",
                    value: onOff(info?.chargingMosEnabled),
                    color: mosColor(info?.chargingMosEnabled)
                )
                MetricCell(
                    title: "放电 MOS",
                    value: onOff(info?.dischargingMosEnabled),
                    color: mosColor(info?.dischargingMosEnabled)
                )
                MetricCell(
                    title: "预充",
                    value: onOff(info?.prechargingEnabled),
                    color: mosColor(info?.prechargingEnabled)
                )
                MetricCell(
                    title: "均衡 MOS",
                    value: onOff(info?.balancingEnabled),
                    color: mosColor(info?.balancingEnabled)
                )
                MetricCell(
                    title: "加热",
                    value: onOff(info?.heatingEnabled),
                    color: mosColor(info?.heatingEnabled)
                )
                MetricCell(
                    title: "应急时间",
                    value: info.map { "\($0.emergencyCountdownSeconds) s" } ?? "--"
                )
                MetricCell(
                    title: "充电阶段 ID",
                    value: info.map { "\($0.chargeStatusId)" } ?? "--"
                )
                MetricCell(
                    title: "运行时间",
                    value: info.map { JKFormat.runtime($0.totalRuntimeSeconds) } ?? "--"
                )
                MetricCell(title: "告警掩码", value: maskText)
                MetricCell(
                    title: "电芯数量",
                    value: info.map { "\($0.enabledCellCount) 串" } ?? "--"
                )
            }
        }
    }

    // MARK: - 能效

    private var energyCard: some View {
        CardBox("能效估算") {
            LazyVGrid(columns: twoColumns, spacing: 8) {
                MetricCell(title: "本次里程", value: "\(JKFormat.number(state.tripDistanceKm, digits: 2)) km")
                MetricCell(title: "本次净耗电", value: "\(JKFormat.number(state.tripNetAh, digits: 2)) Ah")
                MetricCell(title: "本次耗能", value: "\(JKFormat.number(state.tripNetKwh, digits: 3)) kWh")
                MetricCell(title: "百公里能耗", value: whPerKmText)
                MetricCell(
                    title: "本次能效",
                    value: state.tripKmPerAh.map { JKFormat.number($0, digits: 2) + " km/Ah" } ?? "--"
                )
                MetricCell(
                    title: "预计里程",
                    value: state.estimatedRangeKm.map { JKFormat.number($0, digits: 1) + " km" } ?? "--"
                )
                MetricCell(title: "TOTAL 里程", value: "\(JKFormat.number(state.totalDistanceKm, digits: 1)) km")
                MetricCell(
                    title: "TOTAL 能效",
                    value: state.totalKmPerAh.map { JKFormat.number($0, digits: 2) + " km/Ah" } ?? "--"
                )
            }
            Text("GPS 速度：\(model.location.speedKmh.map { JKFormat.number($0, digits: 1) + " km/h" } ?? "--") · \(model.location.signal.rawValue)")
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }

    // MARK: - 文案

    private var cellSummary: String {
        guard let info else { return "-- 串 · 均值 -- V" }
        return "\(info.enabledCellCount) 串 · 均值 \(JKFormat.number(info.avgCellVoltage, digits: 3)) V"
    }

    private var capacityText: String {
        info.map { JKFormat.number($0.capacityRemainingAh, digits: 1) } ?? "--"
    }

    private var fullEnergyText: String {
        guard let info, info.totalVoltage > 1 else { return "--" }
        return JKFormat.number(info.fullChargeEnergyKwh, digits: 2)
    }

    private var whPerKmText: String {
        state.whPerKm.map { JKFormat.number($0, digits: 1) + " Wh/km" } ?? "-- Wh/km"
    }

    private var maskText: String {
        guard let info else { return "--" }
        return String(format: "0x%08X", info.errorsMask)
    }

    private var deltaColor: Color {
        guard let info else { return Theme.secondaryLabel }
        if info.deltaCellVoltage >= 0.08 { return Theme.danger }
        if info.deltaCellVoltage >= 0.04 { return Theme.warning }
        return Theme.secondaryLabel
    }

    private var deltaSummary: String {
        guard let info, !info.enabledCellIndices.isEmpty else { return "压差 --" }
        let average = info.avgCellVoltage
        var deviated = 0
        for index in info.enabledCellIndices where index < info.cellVoltages.count {
            if abs(info.cellVoltages[index] - average) >= 0.02 { deviated += 1 }
        }
        let millivolts = JKFormat.number(info.deltaCellVoltage * 1000, digits: 0)
        return "压差 \(millivolts) mV · 偏离 \(deviated) 只"
    }

    private var sohColor: Color {
        guard let info else { return Theme.label }
        if info.soh < 70 { return Theme.danger }
        if info.soh < 85 { return Theme.warning }
        return Theme.success
    }

    private func tempPair(_ first: Double?, _ second: Double?) -> String {
        let left = first.flatMap { $0 > -100 ? JKFormat.temperature($0) : nil } ?? "-"
        let right = second.flatMap { $0 > -100 ? JKFormat.temperature($0) : nil } ?? "-"
        return "\(left) / \(right) ℃"
    }

    private func tempColor(_ value: Double?) -> Color {
        guard let value, value > -100 else { return Theme.label }
        if value >= 75 { return Theme.danger }
        if value >= 60 { return Theme.warning }
        return Theme.label
    }

    private func onOff(_ value: Bool?) -> String {
        guard let value else { return "--" }
        return value ? "开" : "关"
    }

    private func mosColor(_ value: Bool?) -> Color {
        guard let value else { return Theme.secondaryLabel }
        return value ? Theme.success : Theme.secondaryLabel
    }
}
