import SwiftUI
import Charts

struct ChartPoint: Identifiable {
    let id: UUID
    let date: Date
    let value: Double
}

struct MetricChart: View {
    let points: [ChartPoint]
    let metric: ChartMetric

    private var domain: ClosedRange<Double> {
        let values = points.map { $0.value }
        guard let minimum = values.min(), let maximum = values.max() else { return 0...1 }
        if maximum - minimum < 0.001 {
            let base = max(abs(maximum), 1.0)
            return (minimum - base * 0.1)...(maximum + base * 0.1)
        }
        let padding = (maximum - minimum) * 0.12
        return (minimum - padding)...(maximum + padding)
    }

    var body: some View {
        Chart(points) { point in
            AreaMark(
                x: .value("时间", point.date),
                y: .value(metric.title, point.value)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [Theme.accent.opacity(0.28), Theme.accent.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            LineMark(
                x: .value("时间", point.date),
                y: .value(metric.title, point.value)
            )
            .interpolationMethod(.catmullRom)
            .foregroundStyle(Theme.accent)
        }
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let raw = value.as(Double.self) {
                        Text(JKFormat.number(raw, digits: abs(raw) >= 100 ? 0 : 2))
                    }
                }
            }
        }
        .frame(height: 210)
    }
}

struct ChartsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var metric: ChartMetric = .voltage
    @State private var secondMetric: ChartMetric = .power
    @State private var showAll = false
    @State private var windowMinutes = 5

    private var visibleSamples: [TrendSample] {
        if showAll { return model.samples }
        let cutoff = Date().addingTimeInterval(-Double(windowMinutes) * 60)
        return model.samples.filter { $0.date >= cutoff }
    }

    private func points(for metric: ChartMetric) -> [ChartPoint] {
        visibleSamples.compactMap { sample -> ChartPoint? in
            guard let value = value(sample, metric) else { return nil }
            return ChartPoint(id: sample.id, date: sample.date, value: value)
        }
    }

    private func value(_ sample: TrendSample, _ metric: ChartMetric) -> Double? {
        switch metric {
        case .voltage: return sample.voltage
        case .current: return sample.current
        case .power: return sample.power
        case .soc: return sample.soc
        case .capacity: return sample.capacity
        case .delta: return sample.delta * 1000
        case .mosTemp: return sample.mosTemp
        case .cellTemp: return sample.cellTemp
        case .energy: return sample.energy
        }
    }

    private func chips(_ selection: Binding<ChartMetric>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ChartMetric.allCases) { item in
                    Button {
                        selection.wrappedValue = item
                    } label: {
                        Text(item.title)
                            .font(.caption)
                            .foregroundStyle(selection.wrappedValue == item ? Theme.accent : Theme.secondaryLabel)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                selection.wrappedValue == item
                                    ? Theme.accent.opacity(0.16)
                                    : Theme.track.opacity(0.3),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 1)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CardBox("主指标", trailing: metric.unit) {
                        chips($metric)
                        MetricChart(points: points(for: metric), metric: metric)
                        Text("样本 \(points(for: metric).count) 个 · 共记录 \(model.samples.count) 个")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }

                    CardBox("副指标", trailing: secondMetric.unit) {
                        chips($secondMetric)
                        MetricChart(points: points(for: secondMetric), metric: secondMetric)
                    }

                    CardBox("记录") {
                        Picker("时间窗口", selection: $windowMinutes) {
                            Text("1 分钟").tag(1)
                            Text("5 分钟").tag(5)
                            Text("30 分钟").tag(30)
                        }
                        .pickerStyle(.segmented)

                        Toggle("显示全程（最多 7200 个样本）", isOn: $showAll)

                        Button(role: .destructive) {
                            model.clearSamples()
                        } label: {
                            Text("清空曲线记录")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("图表")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}