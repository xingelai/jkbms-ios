import SwiftUI

enum Theme {
    static let accent = Color(red: 0.24, green: 0.60, blue: 0.98)
    static let accentAlt = Color(red: 0.33, green: 0.84, blue: 0.76)
    static let warning = Color(red: 0.98, green: 0.65, blue: 0.30)
    static let danger = Color(red: 0.96, green: 0.35, blue: 0.36)
    static let success = Color(red: 0.30, green: 0.80, blue: 0.52)
    static let violet = Color(red: 0.62, green: 0.52, blue: 0.98)

    static var background: Color { Color(uiColor: .systemGroupedBackground) }
    static var card: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    static var track: Color { Color(uiColor: .tertiarySystemFill) }
    static var label: Color { Color(uiColor: .label) }
    static var secondaryLabel: Color { Color(uiColor: .secondaryLabel) }

    static func socColor(_ soc: Int) -> Color {
        if soc <= 15 { return danger }
        if soc <= 35 { return warning }
        return success
    }

    static func temperature(_ value: Double?) -> Color {
        guard let value, value > -100 else { return secondaryLabel }
        if value >= 75 { return danger }
        if value >= 60 { return warning }
        return label
    }

    static func deltaColor(_ delta: Double) -> Color {
        if delta >= 0.08 { return danger }
        if delta >= 0.04 { return warning }
        return secondaryLabel
    }

    static func sohColor(_ soh: Int) -> Color {
        if soh < 70 { return danger }
        if soh < 85 { return warning }
        return success
    }
}

struct CardBox<Content: View>: View {
    private let title: String?
    private let trailing: String?
    private let content: Content

    init(_ title: String? = nil, trailing: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.secondaryLabel)
                    Spacer(minLength: 4)
                    if let trailing {
                        Text(trailing)
                            .font(.caption2)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                }
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 大号数字 + 小号单位，用来放首屏主指标。
struct HeroNumber: View {
    let value: String
    let unit: String
    var color: Color = Theme.label
    var size: CGFloat = 36

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: size, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(unit)
                .font(.footnote)
                .foregroundStyle(Theme.secondaryLabel)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var unit: String = ""
    var valueColor: Color = Theme.label

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption2)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 板上指标用的一行式小格子：左边名称，右边数值。
struct MetricCell: View {
    let title: String
    let value: String
    var color: Color = Theme.label

    var body: some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.track.opacity(0.35), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// 带实时走势线的小卡，首页一格一个指标。
struct MiniTrendCard: View {
    let title: String
    let value: String
    let unit: String
    let values: [Double]
    var color: Color = Theme.accent
    var sparklineHeight: CGFloat = 32

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.secondaryLabel)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(unit)
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.secondaryLabel)
            }
            Sparkline(values: values, color: color, height: sparklineHeight)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct StateChip: View {
    let title: String
    let active: Bool
    var activeColor: Color = Theme.success

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? activeColor : Theme.track)
                .frame(width: 6, height: 6)
            Text(title)
                .font(.caption2)
                .foregroundStyle(active ? Theme.label : Theme.secondaryLabel)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(Theme.track.opacity(0.35), in: Capsule())
    }
}

/// 整圆环，首屏放 SOC 用。
struct RingGauge: View {
    let fraction: Double
    let valueText: String
    let unit: String
    var color: Color = Theme.accent
    var size: CGFloat = 96
    var lineWidth: CGFloat = 11

    private var clamped: CGFloat {
        guard fraction.isFinite else { return 0 }
        return CGFloat(min(max(fraction, 0), 1))
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(valueText)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text(unit)
                        .font(.caption2)
                }
                .foregroundStyle(Theme.label)
            }
        }
        .frame(width: size, height: size)
    }
}

/// 轻量走势线，不依赖 Charts，用来放小卡片的实时趋势。
struct Sparkline: View {
    let values: [Double]
    var color: Color = Theme.accent
    var height: CGFloat = 34

    var body: some View {
        GeometryReader { geo in
            let points = normalized(in: geo.size)
            ZStack {
                if points.count > 1 {
                    fillPath(points, height: geo.size.height)
                        .fill(
                            LinearGradient(
                                colors: [color.opacity(0.32), color.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    linePath(points)
                        .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                } else {
                    Rectangle()
                        .fill(Theme.track.opacity(0.4))
                        .frame(height: 1)
                }
            }
        }
        .frame(height: height)
    }

    private func normalized(in size: CGSize) -> [CGPoint] {
        guard values.count > 1, size.width > 0, size.height > 0 else { return [] }
        var low = Double.greatestFiniteMagnitude
        var high = -Double.greatestFiniteMagnitude
        var valid = 0
        for value in values where value.isFinite {
            valid += 1
            if value < low { low = value }
            if value > high { high = value }
        }
        guard valid > 1 else { return [] }
        if high - low < 0.0001 {
            low -= 1
            high += 1
        }
        let span = high - low
        let stepX = size.width / CGFloat(values.count - 1)
        var result: [CGPoint] = []
        result.reserveCapacity(values.count)
        for (index, value) in values.enumerated() {
            let safe = value.isFinite ? value : low
            let ratio = (safe - low) / span
            let y = size.height - 2 - CGFloat(ratio) * (size.height - 4)
            result.append(CGPoint(x: CGFloat(index) * stepX, y: y))
        }
        return result
    }

    private func linePath(_ points: [CGPoint]) -> Path {
        var path = Path()
        if points.isEmpty { return path }
        path.move(to: points[0])
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }

    private func fillPath(_ points: [CGPoint], height: CGFloat) -> Path {
        var path = linePath(points)
        guard let first = points.first, let last = points.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

/// 单串电压柱状图，最低/最高串单独染色。
struct CellBars: View {
    let voltages: [Double]
    let indices: [Int]
    let minIndex: Int
    let maxIndex: Int
    let low: Double
    let high: Double

    private func value(at index: Int) -> Double {
        guard index >= 0, index < voltages.count else { return 0 }
        return voltages[index]
    }

    private func ratio(_ value: Double) -> Double {
        let span = max(high - low, 0.02)
        let raw = (value - low) / span
        return min(max(raw, 0.12), 1.0)
    }

    private func barColor(_ index: Int) -> Color {
        if index + 1 == maxIndex { return Theme.danger }
        if index + 1 == minIndex { return Theme.accentAlt }
        return Theme.accent.opacity(0.7)
    }

    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(indices, id: \.self) { index in
                    Capsule()
                        .fill(barColor(index))
                        .frame(height: max(8, geo.size.height * CGFloat(ratio(value(at: index)))))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 104)
    }
}