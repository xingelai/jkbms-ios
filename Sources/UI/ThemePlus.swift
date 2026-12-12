import SwiftUI
import UIKit

// MARK: - 触觉反馈

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

// MARK: - 入场动画

struct RevealModifier: ViewModifier {
    var index: Int
    var appeared: Bool

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 16)
            .animation(.easeOut(duration: 0.45).delay(Double(index) * 0.045), value: appeared)
    }
}

extension View {
    func reveal(_ index: Int, _ appeared: Bool) -> some View {
        modifier(RevealModifier(index: index, appeared: appeared))
    }
}

// MARK: - 扫光

struct SheenOverlay: View {
    var cornerRadius: CGFloat = 14

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 10.0)) { context in
            let raw = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6.0)
            let progress = CGFloat(raw / 6.0)
            GeometryReader { geo in
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.12), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: geo.size.width * 0.55, height: geo.size.height * 1.4)
                .offset(x: -geo.size.width * 0.6 + geo.size.width * 1.7 * progress)
                .blur(radius: 10)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .allowsHitTesting(false)
        }
    }
}

// MARK: - 能量流动条纹

struct FlowStripes: View {
    var active: Bool
    var reverse: Bool = false
    var color: Color = Theme.success

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 18.0, paused: !active)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let gap: CGFloat = 16
                let y = size.height / 2
                let phase = CGFloat((time * 46).truncatingRemainder(dividingBy: Double(gap)))
                var x = reverse ? size.width + gap - phase : -gap + phase
                var steps = 0
                while steps < 40 {
                    steps += 1
                    var path = Path()
                    if reverse {
                        path.move(to: CGPoint(x: x, y: y - 5))
                        path.addLine(to: CGPoint(x: x - 5, y: y))
                        path.addLine(to: CGPoint(x: x, y: y + 5))
                    } else {
                        path.move(to: CGPoint(x: x, y: y - 5))
                        path.addLine(to: CGPoint(x: x + 5, y: y))
                        path.addLine(to: CGPoint(x: x, y: y + 5))
                    }
                    ctx.stroke(
                        path,
                        with: .color(color.opacity(active ? 0.9 : 0.18)),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
                    x += reverse ? -gap : gap
                    if x > size.width + gap || x < -gap { break }
                }
            }
        }
    }
}

// MARK: - 呼吸点

struct PulseDot: View {
    var color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { context in
            let raw = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8)
            let progress = CGFloat(raw / 1.8)
            ZStack {
                Circle()
                    .fill(color.opacity(0.30 * (1 - progress)))
                    .frame(width: 9 + 15 * progress, height: 9 + 15 * progress)
                Circle()
                    .fill(color)
                    .frame(width: 9, height: 9)
            }
            .frame(width: 26, height: 26)
        }
    }
}

// MARK: - 迷你走线

struct Sparkline: View {
    var values: [Double]
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let pts = points(in: geo.size)
            ZStack {
                if pts.count > 1 {
                    Path { path in
                        path.addLines(pts)
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    Path { path in
                        path.addLines(pts)
                        path.addLine(to: CGPoint(x: pts[pts.count - 1].x, y: geo.size.height))
                        path.addLine(to: CGPoint(x: pts[0].x, y: geo.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.30), color.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                } else {
                    Text("数据积累中…")
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
        }
    }

    private func points(in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let low = values.min() ?? 0
        let high = values.max() ?? 1
        let span = max(high - low, 0.0001)
        var result: [CGPoint] = []
        result.reserveCapacity(values.count)
        for (index, value) in values.enumerated() {
            let x = size.width * CGFloat(index) / CGFloat(values.count - 1)
            let y = size.height * (1 - CGFloat((value - low) / span))
            result.append(CGPoint(x: x, y: y))
        }
        return result
    }
}

// MARK: - 胶囊小标签

struct StatPill: View {
    let title: String
    let value: String
    var color: Color = Theme.label

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9))
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - 环形进度

struct RingBadge: View {
    var fraction: Double
    var color: Color
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: 5)
            Circle()
                .trim(from: 0, to: min(max(fraction.isFinite ? fraction : 0, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.45, dampingFraction: 0.8), value: fraction)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 指标详情弹层

struct MetricDetailSheet: View {
    let title: String
    let unit: String
    let values: [Double]
    let current: Double?
    let color: Color
    var digits: Int = 2
    var footnote: String? = nil

    @Environment(\.dismiss) private var dismiss

    private var stats: (min: Double, max: Double, avg: Double) {
        guard !values.isEmpty else { return (0, 0, 0) }
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let sum = values.reduce(0, +)
        return (low, high, sum / Double(values.count))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    CardBox(title) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(current.map { JKFormat.number($0, digits: digits) } ?? "--")
                                .font(.system(size: 40, weight: .bold, design: .rounded))
                                .foregroundStyle(color)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Text(unit)
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryLabel)
                        }
                        Sparkline(values: values, color: color)
                            .frame(height: 120)
                        Text("最近 \(values.count) 个采样点走势")
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }

                    CardBox("区间统计") {
                        HStack(spacing: 0) {
                            StatPill(title: "最小", value: JKFormat.number(stats.min, digits: digits) + " " + unit, color: Theme.accentAlt)
                            StatPill(title: "平均", value: JKFormat.number(stats.avg, digits: digits) + " " + unit)
                            StatPill(title: "最大", value: JKFormat.number(stats.max, digits: digits) + " " + unit, color: Theme.danger)
                        }
                    }

                    if let footnote {
                        Text(footnote)
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .tint(Theme.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - 电芯详情弹层

struct CellDetailSheet: View {
    let info: JKCellInfo?
    @Environment(\.dismiss) private var dismiss

    private var cells: [(index: Int, voltage: Double)] {
        guard let info else { return [] }
        var result: [(index: Int, voltage: Double)] = []
        for index in info.enabledCellIndices where index < info.cellVoltages.count {
            result.append((index + 1, info.cellVoltages[index]))
        }
        return result
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CardBox("电池串明细", trailing: info.map { "\($0.enabledCellCount) 串" }) {
                        if cells.isEmpty {
                            Text("暂无电芯数据")
                                .font(.subheadline)
                                .foregroundStyle(Theme.secondaryLabel)
                        } else {
                            ForEach(cells, id: \.index) { cell in
                                HStack(spacing: 10) {
                                    Text("#\(cell.index)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(Theme.secondaryLabel)
                                        .frame(width: 30, alignment: .leading)
                                    Text(JKFormat.number(cell.voltage, digits: 3) + " V")
                                        .font(.system(size: 13, weight: .medium, design: .rounded))
                                        .foregroundStyle(Theme.label)
                                    Spacer(minLength: 4)
                                    deviationBar(cell.voltage)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                    if let info {
                        CardBox("极值") {
                            HStack(spacing: 0) {
                                StatPill(title: "最低 #\(info.minCellIndex)", value: JKFormat.number(info.minCellVoltage, digits: 3) + " V", color: Theme.accentAlt)
                                StatPill(title: "平均", value: JKFormat.number(info.avgCellVoltage, digits: 3) + " V")
                                StatPill(title: "最高 #\(info.maxCellIndex)", value: JKFormat.number(info.maxCellVoltage, digits: 3) + " V", color: Theme.danger)
                            }
                            Text("压差 \(JKFormat.number(info.deltaCellVoltage * 1000, digits: 0)) mV")
                                .font(.caption2)
                                .foregroundStyle(Theme.secondaryLabel)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("电芯")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .tint(Theme.accent)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func deviationBar(_ voltage: Double) -> some View {
        let base = info?.avgCellVoltage ?? voltage
        let diff = (voltage - base) * 1000
        let clamped = min(abs(diff) / 60, 1)
        return ZStack(alignment: .center) {
            Capsule()
                .fill(Theme.track.opacity(0.5))
                .frame(width: 90, height: 6)
            HStack(spacing: 0) {
                if diff < 0 {
                    Spacer(minLength: 0)
                    Capsule()
                        .fill(Theme.accentAlt)
                        .frame(width: max(3, 45 * clamped), height: 6)
                } else {
                    Capsule()
                        .fill(Theme.danger)
                        .frame(width: max(3, 45 * clamped), height: 6)
                    Spacer(minLength: 0)
                }
            }
            .frame(width: 90)
        }
        .frame(width: 90)
    }
}
