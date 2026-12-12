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

    @State private var appeared = false
    @State private var showVoltageDetail = false
    @State private var showSocDetail = false
    @State private var showPowerDetail = false
    @State private var showCurrentDetail = false
    @State private var showDeltaDetail = false
    @State private var showTempDetail = false
    @State private var showCellsDetail = false
    @State private var showMoreMetrics = false
    @State private var energyUnitIsKwh = true

    private var info: JKCellInfo? { model.latest }
    private var state: EnergyState { energy.state }
    private var socValue: Int { info?.soc ?? 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    heroCard.reveal(0, appeared)
                    flowCard.reveal(1, appeared)
                    energyCard.reveal(2, appeared)
                    gaugeGrid.reveal(3, appeared)
                    cellsCard.reveal(4, appeared)
                    stripRow.reveal(5, appeared)
                    switchRow.reveal(6, appeared)
                    temperatureCard.reveal(7, appeared)
                    storageCard.reveal(8, appeared)
                    moreMetricsCard.reveal(9, appeared)
                    alarmCard.reveal(10, appeared)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .refreshable {
                Haptics.soft()
                ble.retryAuthentication()
            }
            .navigationTitle(ble.connectedDeviceName.isEmpty ? "储能监控" : ble.connectedDeviceName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ConnectionBadge()
                }
            }
            .onAppear {
                guard !appeared else { return }
                withAnimation { appeared = true }
            }
            .sheet(isPresented: $showSocDetail) {
                MetricDetailSheet(
                    title: "剩余电量",
                    unit: "%",
                    values: model.samples.map { $0.soc },
                    current: Double(socValue),
                    color: Theme.socColor(socValue),
                    digits: 0,
                    footnote: "按保护板上报的 SOC 计算，100% 对应满充容量。"
                )
            }
            .sheet(isPresented: $showVoltageDetail) {
                MetricDetailSheet(
                    title: "总电压",
                    unit: "V",
                    values: model.samples.map { $0.voltage },
                    current: info?.totalVoltage,
                    color: Theme.accent,
                    digits: 2,
                    footnote: "总电压 = 各串电压之和，采样直接来自电芯帧。"
                )
            }
            .sheet(isPresented: $showPowerDetail) {
                MetricDetailSheet(
                    title: "功率",
                    unit: "W",
                    values: model.samples.map { abs($0.power) },
                    current: info.map { abs($0.power) },
                    color: stateColor,
                    digits: 0
                )
            }
            .sheet(isPresented: $showCurrentDetail) {
                MetricDetailSheet(
                    title: "电流",
                    unit: "A",
                    values: model.samples.map { abs($0.current) },
                    current: info.map { abs($0.current) },
                    color: Theme.accentAlt,
                    digits: 2,
                    footnote: "充电为正、放电为负，这里统一显示绝对值。"
                )
            }
            .sheet(isPresented: $showDeltaDetail) {
                MetricDetailSheet(
                    title: "实时压差",
                    unit: "mV",
                    values: model.samples.map { $0.delta * 1000 },
                    current: info.map { $0.deltaCellVoltage * 1000 },
                    color: Theme.deltaColor(info?.deltaCellVoltage ?? 0),
                    digits: 0,
                    footnote: "最高串与最低串的差值，超过 30 mV 建议查均衡。"
                )
            }
            .sheet(isPresented: $showTempDetail) {
                MetricDetailSheet(
                    title: "温度",
                    unit: "℃",
                    values: model.samples.map { $0.cellTemp },
                    current: info?.hottestTemperature,
                    color: Theme.temperature(info?.hottestTemperature),
                    digits: 1
                )
            }
            .sheet(isPresented: $showCellsDetail) {
                CellDetailSheet(info: info)
            }
        }
    }

    // MARK: - 首屏双表盘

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
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.tap()
                        showSocDetail = true
                    }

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
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.tap()
                        showVoltageDetail = true
                    }
                }

                HStack(spacing: 8) {
                    PulseDot(color: stateColor)
                        .scaleEffect(0.7)
                        .frame(width: 20, height: 20)
                    Text(chargeStateText)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(stateColor)
                    Spacer(minLength: 4)
                    Text(cellSummary)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
        }
        .overlay(SheenOverlay(cornerRadius: 14))
    }

    // MARK: - 能量流动

    private var flowCard: some View {
        CardBox("能量流", trailing: flowCaption) {
            HStack(spacing: 10) {
                VStack(spacing: 3) {
                    Image(systemName: isCharging ? "powerplug.fill" : "leaf.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isCharging ? Theme.success : Theme.accentAlt)
                    Text(isCharging ? "输入" : "储能")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.secondaryLabel)
                }
                .frame(width: 54)

                VStack(spacing: 4) {
                    FlowStripes(
                        active: isCharging || isDischarging,
                        reverse: isDischarging,
                        color: stateColor
                    )
                    .frame(height: 16)
                    HStack(spacing: 6) {
                        Text(info.map { JKFormat.number(abs($0.power), digits: 0) } ?? "--")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(stateColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("W")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                }

                VStack(spacing: 3) {
                    Image(systemName: "battery.100")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.accentAlt)
                    Text("\(socValue)%")
                        .font(.system(size: 9))
                        .foregroundStyle(Theme.secondaryLabel)
                }
                .frame(width: 54)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            showPowerDetail = true
        }
    }

    private var isCharging: Bool { info?.charging ?? false }
    private var isDischarging: Bool { info?.discharging ?? false }

    private var flowCaption: String {
        guard let info else { return "--" }
        if info.charging { return "充入 \(JKFormat.number(info.current, digits: 2)) A" }
        if info.discharging { return "放出 \(JKFormat.number(abs(info.current), digits: 2)) A" }
        return "静置"
    }

    // MARK: - 剩余能量

    private var energyCard: some View {
        CardBox("剩余能量", trailing: energyUnitIsKwh ? "总 \(fullEnergyText) kWh" : "总 \(fullAhText) Ah") {
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(energyUnitIsKwh ? remainKwhShort : capacityText)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accentAlt)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(energyUnitIsKwh ? "kWh" : "Ah")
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

                Text(energyUnitIsKwh ? "点一下切换成 Ah" : "点一下切换成 kWh")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.soft()
            withAnimation(.easeInOut(duration: 0.25)) {
                energyUnitIsKwh.toggle()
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

    // MARK: - 四张表盘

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
            .onTapGesture {
                Haptics.tap()
                showPowerDetail = true
            }

            DialCard(
                title: "电流",
                valueText: info.map { JKFormat.number(abs($0.current), digits: 2) } ?? "--",
                unit: "A",
                fraction: currentFraction,
                color: Theme.accentAlt,
                caption: currentCaption,
                size: 104
            )
            .onTapGesture {
                Haptics.tap()
                showCurrentDetail = true
            }

            DialCard(
                title: "实时压差",
                valueText: info.map { JKFormat.number($0.deltaCellVoltage * 1000, digits: 0) } ?? "--",
                unit: "mV",
                fraction: deltaFraction,
                color: Theme.deltaColor(info?.deltaCellVoltage ?? 0),
                caption: deltaSummary,
                size: 104
            )
            .onTapGesture {
                Haptics.tap()
                showDeltaDetail = true
            }

            DialCard(
                title: "最高温度",
                valueText: info?.hottestTemperature.map { JKFormat.temperature($0) } ?? "--",
                unit: "℃",
                fraction: tempFraction(info?.hottestTemperature),
                color: Theme.temperature(info?.hottestTemperature),
                caption: temperatureCaption,
                size: 104
            )
            .onTapGesture {
                Haptics.tap()
                showTempDetail = true
            }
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
                HStack(spacing: 4) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 9))
                    Text("点开看每一串的偏差")
                        .font(.system(size: 9))
                }
                .foregroundStyle(Theme.secondaryLabel)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            showCellsDetail = true
        }
    }

    // MARK: - 一行四栏

    private var stripRow: some View {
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

    private var switchRow: some View {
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

    // MARK: - 温度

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
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.tap()
            showTempDetail = true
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
        CardBox("本次会话", trailing: "实时积分") {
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
                    value: powerText,
                    color: state.chargePowerKw > 0.005 ? Theme.success : Theme.secondaryLabel
                )
                MetricCell(title: "预计充满", value: duration(state.minutesToFull))
                MetricCell(title: "预计放空", value: duration(state.minutesToEmpty))
                MetricCell(title: "累计充入", value: kwh(state.totalChargedKwh))
                MetricCell(title: "累计放出", value: kwh(state.totalDischargedKwh))
            }
        }
    }

    private var powerText: String {
        if state.chargePowerKw > 0.005 {
            return JKFormat.number(state.chargePowerKw, digits: 2) + " kW"
        }
        if state.dischargePowerKw > 0.005 {
            return "-" + JKFormat.number(state.dischargePowerKw, digits: 2) + " kW"
        }
        return "0.00 kW"
    }

    // MARK: - 更多指标（可展开）

    private var moreMetricsCard: some View {
        VStack(spacing: 12) {
            Button {
                Haptics.soft()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    showMoreMetrics.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.grid.2x2")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                    Text(showMoreMetrics ? "收起板上指标" : "展开板上指标")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.label)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.secondaryLabel)
                        .rotationEffect(.degrees(showMoreMetrics ? 180 : 0))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            if showMoreMetrics {
                boardCard
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .move(edge: .top)),
                        removal: .opacity
                    ))
            }
        }
    }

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
                MetricCell(title: "满充容量", value: info.map { JKFormat.number($0.fullChargeCapacityAh, digits: 1) + " Ah" } ?? "--")
                MetricCell(title: "满电能量", value: "\(fullEnergyText) kWh")
                MetricCell(title: "循环次数", value: info.map { "\($0.cycleCount) 次" } ?? "--")
                MetricCell(title: "累计循环容量", value: info.map { JKFormat.number($0.totalCycleCapacityAh, digits: 0) + " Ah" } ?? "--")
                MetricCell(title: "SOH 健康度", value: info.map { "\($0.soh) %" } ?? "--", color: Theme.sohColor(info?.soh ?? 100))
                MetricCell(title: "运行时间", value: info.map { JKFormat.runtime($0.totalRuntimeSeconds) } ?? "--")
                MetricCell(title: "充电阶段", value: info.map { "\($0.chargeStatusId)" } ?? "--")
                MetricCell(title: "应急倒计时", value: info.map { "\($0.emergencyCountdownSeconds) s" } ?? "--")
                MetricCell(title: "本次净充安时", value: info.map { _ in JKFormat.number(state.sessionNetAh, digits: 2) + " Ah" } ?? "--")
                MetricCell(title: "告警掩码", value: maskText)
            }
        }
    }

    // MARK: - 告警

    private var alarmCard: some View {
        let alarms = info?.alarmLabels ?? []
        return CardBox("告警详情", trailing: alarms.isEmpty ? nil : "\(alarms.count) 项") {
            if alarms.isEmpty {
                HStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(Theme.success.opacity(0.14))
                            .frame(width: 28, height: 28)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Theme.success)
                    }
                    Text(info == nil ? "暂无数据" : "无告警")
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondaryLabel)
                    Spacer(minLength: 4)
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

    // MARK: - 量程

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
