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
                AxisValueLabel(format: .dateTime.hour().minute().second())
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
    @State private var secondsMetric: ChartMetric = .current
    @State private var showAll = false

    private var visibleSamples: [TrendSample] {
        if showAll { return model.samples }
        let cutoff = Date().addingTimeInterval(-60)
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
        case .speed: return sample.speed
        case .energy: return sample.energy
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CardBox("主指标") {
                        Picker("主指标", selection: $metric) {
                            ForEach(ChartMetric.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        MetricChart(points: points(for: metric), metric: metric)
                        Text("单位：\(metric.unit) · 样本 \(points(for: metric).count) / 共 \(model.samples.count)")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }

                    CardBox("副指标") {
                        Picker("副指标", selection: $secondsMetric) {
                            ForEach(ChartMetric.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        MetricChart(points: points(for: secondsMetric), metric: secondsMetric)
                    }

                    CardBox("记录") {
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
