import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var ble: BLEManager
    @EnvironmentObject private var energy: EnergyTracker

    private let twoColumns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    private let threeColumns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    private var info: JKCellInfo? { model.latest }
    private var state: EnergyState { energy.state }
    private var socValue: Int { info?.soc ?? 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    heroCard
                    energyCard
                    gaugeGrid
                    cellsCard
                    statusStrip
                    mosCard
                    temperatureCard
                    storageCard
                    alarmCard
                    boardCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(ble.connectedDeviceName.isEmpty ? "储能监控" : ble.connectedDeviceName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(ble.phase == .ready ? Theme.success : Theme.track)
                            .frame(width: 8, height: 8)
                        Text(ble.phase == .ready ? "\(JKFormat.number(ble.framesPerSecond, digits: 1)) fps" : "离线")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                }
            }
        }
    }

    // MARK: - 首屏：左电量表盘、右电压表盘

    private var heroCard: some View {
        CardBox {
            VStack(spacing: 10) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 2) {
                        DialGauge(
                            fraction: Double(socValue) / 100.0,
                            valueText: info == nil ? "--" : "\(socValue)",
                            unit: "%",
                            color: Theme.socColor(socValue),
                            size: 146
                        )
                        Text("剩余电量")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 2) {
                        DialGauge(
                            fraction: voltageFraction,
                            valueText: info.map { JKFormat.number($0.totalVoltage, digits: 2) } ?? "--",
                            unit: "V",
                            color: Theme.accent,
                            size: 146
                        )
                        Text("总电压")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity)
                }

                HStack(spacing: 8) {
                    Text(cellSummary)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                    Spacer(minLength: 4)
                    Text(chargeStateText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(stateColor)
                }
            }
        }
    }

    // MARK: - 剩余能量：手机电量条

    private var energyCard: some View {
        CardBox("剩余能量", trailing: "总 \(fullEnergyText) kWh") {
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(info.map { JKFormat.number($0.remainingEnergyKwh, digits: 2) } ?? "--")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accentAlt)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("kWh")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryLabel)
                    Spacer(minLength: 4)
                    Text(info == nil ? "-- %" : "\(socValue) %")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.socColor(socValue))
                }

                BatteryBar(fraction: Double(socValue) / 100.0, color: Theme.socColor(socValue), height: 56)

                HStack(spacing: 0) {
                    energyColumn(title: "剩余容量", value: "\(capacityText) Ah")
                    energyColumn(title: "总容量", value: "\(fullAhText) Ah")
                    energyColumn(title: "满电能量", value: "\(fullEnergyText) kWh")
                    energyColumn(title: "剩余能量", value: "\(remainKwhShort) kWh")
                }
            }
        }
    }

    private func energyColumn(title: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.label)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 四个指针卡

    private var gaugeGrid: some View {
        LazyVGrid(columns: twoColumns, spacing: 10) {
            DialCard(
                title: "功率",
                valueText: info.map { JKFormat.number(abs($0.power), digits: 0) } ?? "--",
                unit: "W",
                fraction: powerFraction,
                color: stateColor,
                caption: chargeStateText,
                size: 104
            )
            DialCard(
                title: "电流",
                valueText: info.map { JKFormat.number(abs($0.current), digits: 2) } ?? "--",
                unit: "A",
                fraction: currentFraction,
                color: Theme.accentAlt,
                caption: currentCaption,
                size: 104
            )
            DialCard(
                title: "实时压差",
                valueText: info.map { JKFormat.number($0.deltaCellVoltage * 1000, digits: 0) } ?? "--",
                unit: "mV",
                fraction: deltaFraction,
                color: Theme.deltaColor(info?.deltaCellVoltage ?? 0),
                caption: deltaSummary,
                size: 104
            )
            DialCard(
                title: "最高温度",
                valueText: info?.hottestTemperature.map { JKFormat.temperature($0) } ?? "--",
                unit: "℃",
                fraction: tempFraction(info?.hottestTemperature),
                color: Theme.temperature(info?.hottestTemperature),
                caption: temperatureCaption,
                size: 104
            )
        }
    }

    // MARK: - 单串电压

    private var cellsCard: some View {
        let voltages = info?.cellVoltages ?? []
        let indices = info?.enabledCellIndices ?? []
        return CardBox("单串电压", trailing: deltaSummary) {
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

    // MARK: - 一行状态条

    private var statusStrip: some View {
        HStack(spacing: 0) {
            stripItem(title: "剩余容量", value: "\(capacityText) Ah")
            stripSeparator
            stripItem(title: "满充容量", value: fullAhText.isEmpty ? "--" : "\(fullAhText) Ah")
            stripSeparator
            stripItem(title: "循环", value: info.map { "\($0.cycleCount) 次" } ?? "--")
            stripSeparator
            stripItem(title: "SOH", value: info.map { "\($0.soh)%" } ?? "--")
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

    // MARK: - 开关状态

    private var mosCard: some View {
        CardBox("开关状态") {
            HStack(spacing: 6) {
                StateChip(title: "充电", active: info?.chargingMosEnabled ?? false)
                StateChip(title: "放电", active: info?.dischargingMosEnabled ?? false)
                StateChip(title: "预充", active: info?.prechargingEnabled ?? false, activeColor: Theme.warning)
                StateChip(title: "均衡", active: info?.balancingEnabled ?? false, activeColor: Theme.accent)
                StateChip(title: "加热", active: info?.heatingEnabled ?? false, activeColor: Theme.danger)
            }
        }
    }

    // MARK: - 温度：六只小指针盘

    private var temperatureCard: some View {
        CardBox("温度", trailing: hottestText) {
            LazyVGrid(columns: threeColumns, spacing: 8) {
                miniTempDial(title: "MOS", value: info?.mosTemperature)
                miniTempDial(title: "T1", value: info?.temp1)
                miniTempDial(title: "T2", value: info?.temp2)
                miniTempDial(title: "T3", value: info?.temp3)
                miniTempDial(title: "T4", value: info?.temp4)
                miniTempDial(title: "T5", value: info?.temp5)
            }
        }
    }

    private func miniTempDial(title: String, value: Double?) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Theme.secondaryLabel)
            DialGauge(
                fraction: tempFraction(value),
                valueText: (value != nil && (value ?? 0) > -100) ? JKFormat.temperature(value ?? 0) : "--",
                unit: "",
                color: Theme.temperature(value),
                size: 72,
                showsTicks: false
            )
        }
    }

    // MARK: - 充放电统计

    private var storageCard: some View {
        CardBox("充放电统计", trailing: "实时积分") {
            LazyVGrid(columns: twoColumns, spacing: 8) {
                MetricCell(title: "本次充入", value: kwh(state.sessionChargedKwh))
                MetricCell(title: "本次放出", value: kwh(state.sessionDischargedKwh))
                MetricCell(
                    title: "本次净充",
                    value: signedKwh(state.sessionNetKwh),
                    color: state.sessionNetKwh >= 0 ? Theme.success : Theme.warning
                )
                MetricCell(
                    title: "充电功率",
                    value: state.chargePowerKw > 0.005
                        ? JKFormat.number(state.chargePowerKw, digits: 2) + " kW"
                        : (state.dischargePowerKw > 0.005 ? "-" + JKFormat.number(state.dischargePowerKw, digits: 2) + " kW" : "0.00 kW"),
                    color: state.chargePowerKw > 0.005 ? Theme.success : Theme.secondaryLabel
                )
                MetricCell(title: "预计充满", value: duration(state.minutesToFull))
                MetricCell(title: "预计放空", value: duration(state.minutesToEmpty))
                MetricCell(title: "累计充入", value: kwh(state.totalChargedKwh))
                MetricCell(title: "累计放出", value: kwh(state.totalDischargedKwh))
            }
        }
    }

    // MARK: - 告警

    private var alarmCard: some View {
        let alarms = info?.alarmLabels ?? []
        let trailingText: String? = alarms.isEmpty ? nil : "\(alarms.count) 项"
        return CardBox("告警详情", trailing: trailingText) {
            if alarms.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(Theme.success)
                    Text(info == nil ? "暂无数据" : "无告警")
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
                    color: Theme.deltaColor(info?.deltaCellVoltage ?? 0)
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
                    title: "最高单体",
                    value: info.map { JKFormat.number($0.maxCellVoltage, digits: 3) + " V" } ?? "--",
                    color: Theme.danger
                )
                MetricCell(
                    title: "最低单体",
                    value: info.map { JKFormat.number($0.minCellVoltage, digits: 3) + " V" } ?? "--",
                    color: Theme.accentAlt
                )
                MetricCell(
                    title: "电芯温度均值",
                    value: info?.averageTemperature.map { JKFormat.temperature($0) + " ℃" } ?? "--"
                )
                MetricCell(title: "电芯数量", value: info.map { "\($0.enabledCellCount) 串" } ?? "--")
                MetricCell(title: "电池类型", value: info?.chemistryLabel ?? "--")
                MetricCell(title: "剩余容量", value: "\(capacityText) Ah")
                MetricCell(
                    title: "满充容量",
                    value: info.map { JKFormat.number($0.fullChargeCapacityAh, digits: 1) + " Ah" } ?? "--"
                )
                MetricCell(title: "满电能量", value: "\(fullEnergyText) kWh")
                MetricCell(
                    title: "剩余能量",
                    value: info.map { JKFormat.number($0.remainingEnergyKwh, digits: 2) + " kWh" } ?? "--"
                )
                MetricCell(title: "循环次数", value: info.map { "\($0.cycleCount) 次" } ?? "--")
                MetricCell(
                    title: "累计循环容量",
                    value: info.map { JKFormat.number($0.totalCycleCapacityAh, digits: 0) + " Ah" } ?? "--"
                )
                MetricCell(
                    title: "SOH 健康度",
                    value: info.map { "\($0.soh) %" } ?? "--",
                    color: Theme.sohColor(info?.soh ?? 100)
                )
                MetricCell(title: "运行时间", value: info.map { JKFormat.runtime($0.totalRuntimeSeconds) } ?? "--")
                MetricCell(title: "充电阶段", value: info.map { "\($0.chargeStatusId)" } ?? "--")
                MetricCell(title: "应急倒计时", value: info.map { "\($0.emergencyCountdownSeconds) s" } ?? "--")
                MetricCell(
                    title: "本次净充安时",
                    value: info.map { _ in JKFormat.number(state.sessionNetAh, digits: 2) + " Ah" } ?? "--"
                )
                MetricCell(title: "告警掩码", value: maskText)
            }
        }
    }

    // MARK: - 量程换算

    private func clampFraction(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    private var voltageFraction: Double {
        guard let info, info.totalVoltage > 1 else { return 0 }
        let full = Double(max(info.enabledCellCount, 1)) * 3.65
        return clampFraction(info.totalVoltage / max(full, 1))
    }

    private var powerFraction: Double {
        clampFraction(abs(info?.power ?? 0) / 5000.0)
    }

    private var currentFraction: Double {
        clampFraction(abs(info?.current ?? 0) / 100.0)
    }

    private var deltaFraction: Double {
        clampFraction(((info?.deltaCellVoltage ?? 0) * 1000) / 100.0)
    }

    private func tempFraction(_ value: Double?) -> Double {
        guard let value, value > -100 else { return 0 }
        return clampFraction((value + 10) / 80.0)
    }

    // MARK: - 文案

    private var cellSummary: String {
        guard let info else { return "-- 串 · 均值 -- V" }
        return "\(info.enabledCellCount) 串 · 均值 \(JKFormat.number(info.avgCellVoltage, digits: 3)) V"
    }

    private var capacityText: String {
        info.map { JKFormat.number($0.capacityRemainingAh, digits: 1) } ?? "--"
    }

    private var fullAhText: String {
        info.map { JKFormat.number($0.fullChargeCapacityAh, digits: 1) } ?? "--"
    }

    private var fullEnergyText: String {
        guard let info, info.totalVoltage > 1 else { return "--" }
        return JKFormat.number(info.fullChargeEnergyKwh, digits: 2)
    }

    private var remainKwhShort: String {
        info.map { JKFormat.number($0.remainingEnergyKwh, digits: 2) } ?? "--"
    }

    private var chargeStateText: String {
        guard let info else { return "未连接" }
        if info.charging { return "充电中 · 输入" }
        if info.discharging { return "放电中 · 输出" }
        return "静置"
    }

    private var currentCaption: String {
        guard let info else { return "--" }
        if info.charging { return "充入电流" }
        if info.discharging { return "放出电流" }
        return "静置"
    }

    private var stateColor: Color {
        guard let info else { return Theme.secondaryLabel }
        if info.charging { return Theme.success }
        if info.discharging { return Theme.warning }
        return Theme.accent
    }

    private var temperatureCaption: String {
        guard let info, let hot = info.hottestTemperature else { return "--" }
        if let avg = info.averageTemperature {
            return "均 \(JKFormat.temperature(avg)) ℃"
        }
        return "最高 \(JKFormat.temperature(hot)) ℃"
    }

    private var maskText: String {
        guard let info else { return "--" }
        return String(format: "0x%08X", info.errorsMask)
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

    private var hottestText: String {
        guard let info, let hottest = info.hottestTemperature else { return "--" }
        return "最高 \(JKFormat.temperature(hottest)) ℃"
    }

    private func kwh(_ value: Double) -> String {
        guard value.isFinite else { return "-- kWh" }
        return JKFormat.number(value, digits: 3) + " kWh"
    }

    private func signedKwh(_ value: Double) -> String {
        guard value.isFinite else { return "-- kWh" }
        let sign = value >= 0 ? "+" : "-"
        return sign + JKFormat.number(abs(value), digits: 3) + " kWh"
    }

    private func duration(_ minutes: Double?) -> String {
        guard let minutes, minutes.isFinite, minutes > 0, minutes < 60 * 24 * 30 else { return "--" }
        let total = Int(minutes.rounded())
        let hours = total / 60
        let mins = total % 60
        if hours >= 24 { return "\(hours / 24) 天 \(hours % 24) 时" }
        if hours > 0 { return "\(hours) 时 \(mins) 分" }
        return "\(mins) 分"
    }
}
