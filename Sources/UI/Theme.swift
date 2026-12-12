import SwiftUI

enum Theme {
    static let accent = Color(red: 0.24, green: 0.60, blue: 0.98)
    static let accentAlt = Color(red: 0.33, green: 0.84, blue: 0.76)
    static let warning = Color(red: 0.98, green: 0.65, blue: 0.30)
    static let danger = Color(red: 0.96, green: 0.35, blue: 0.36)
    static let success = Color(red: 0.30, green: 0.80, blue: 0.52)

    static var background: Color { Color(uiColor: .systemGroupedBackground) }
    static var card: Color { Color(uiColor: .secondarySystemGroupedBackground) }
    static var track: Color { Color(uiColor: .tertiarySystemFill) }
    static var label: Color { Color(uiColor: .label) }
    static var secondaryLabel: Color { Color(uiColor: .secondaryLabel) }
}

struct CardBox<Content: View>: View {
    private let title: String?
    private let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.secondaryLabel)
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

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: 36, weight: .bold, design: .rounded))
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

struct StateChip: View {
    let title: String
    let active: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(active ? Theme.success : Theme.track)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.caption)
                .foregroundStyle(active ? Theme.label : Theme.secondaryLabel)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Theme.card, in: Capsule())
    }
}

/// 半环仪表，保留给需要指针感的数据源。
struct ArcGauge: View {
    let fraction: Double
    let valueText: String
    let unit: String
    let caption: String
    let color: Color

    private var clamped: Double {
        guard fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }

    var body: some View {
        ZStack {
            ZStack {
                Circle()
                    .trim(from: 0.12, to: 0.88)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                Circle()
                    .trim(from: 0.12, to: 0.12 + 0.76 * clamped)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [color.opacity(0.55), color]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 18, lineCap: .round)
                    )
            }
            .rotationEffect(.degrees(90))
            VStack(spacing: 2) {
                Text(valueText)
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(unit)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryLabel)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
        .frame(width: 210, height: 210)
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
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(valueText)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(unit)
                    .font(.caption2)
            }
            .foregroundStyle(Theme.label)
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

enum GaugeData {
    static func make(source: GaugeSource, info: JKCellInfo?) -> (fraction: Double, value: String, unit: String, caption: String, color: Color) {
        guard let info else {
            return (fraction: 0, value: "--", unit: "", caption: "未连接", color: Theme.accent)
        }
        switch source {
        case .current:
            let reference = max(50.0, abs(info.current) * 1.2)
            let caption = info.current < -0.05 ? "放电" : (info.current > 0.05 ? "充电" : "静置")
            return (fraction: abs(info.current) / reference, value: JKFormat.number(info.current, digits: 2), unit: "A", caption: caption, color: info.current < 0 ? Theme.warning : Theme.success)
        case .power:
            let reference = max(500.0, abs(info.power) * 1.2)
            let caption = info.power < 0 ? "输出" : (info.power > 0 ? "输入" : "静置")
            return (fraction: abs(info.power) / reference, value: JKFormat.number(info.power, digits: 0), unit: "W", caption: caption, color: info.power < 0 ? Theme.warning : Theme.success)
        case .soc:
            return (fraction: Double(info.soc) / 100.0, value: "\(info.soc)", unit: "%", caption: "剩余电量", color: socColor(info.soc))
        case .voltage:
            let cellCount = max(info.enabledCellCount, 1)
            let reference = Double(cellCount) * 3.65
            return (fraction: info.totalVoltage / reference, value: JKFormat.number(info.totalVoltage, digits: 2), unit: "V", caption: "总电压", color: Theme.accent)
        }
    }

    static func socColor(_ soc: Int) -> Color {
        if soc <= 15 { return Theme.danger }
        if soc <= 35 { return Theme.warning }
        return Theme.success
    }
}
