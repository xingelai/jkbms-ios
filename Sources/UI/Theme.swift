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

/// 速度表盘：底弧 + 进度弧 + 刻度 + 指针，中间下方只留数值。
/// 240° 开口朝下，240° 位置对应 0，480° 位置对应满量程。
struct DialGauge: View {
    let fraction: Double
    let valueText: String
    var unit: String = ""
    var color: Color = Theme.accent
    var size: CGFloat = 140
    var showsTicks: Bool = true

    private var startClock: Double { 240 }
    private var sweep: Double { 240 }

    private var clamped: Double {
        guard fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }

    private var lineWidth: CGFloat { max(5, size * 0.065) }

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: sweep / 360)
                .stroke(Theme.track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(startClock - 90))
                .padding(lineWidth / 2)

            Circle()
                .trim(from: 0, to: sweep / 360 * clamped)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(startClock - 90))
                .padding(lineWidth / 2)

            if showsTicks {
                ForEach(0..<11, id: \.self) { index in
                    Capsule()
                        .fill(Theme.secondaryLabel.opacity(index % 5 == 0 ? 0.50 : 0.22))
                        .frame(
                            width: max(1, size * 0.010),
                            height: index % 5 == 0 ? size * 0.075 : size * 0.045
                        )
                        .offset(y: -(size / 2 - lineWidth - size * 0.055))
                        .rotationEffect(.degrees(startClock + sweep * Double(index) / 10.0))
                }
            }

            Capsule()
                .fill(color)
                .frame(width: max(2, size * 0.016), height: size * 0.29)
                .offset(y: -size * 0.145)
                .rotationEffect(.degrees(startClock + sweep * clamped))
                .animation(.easeOut(duration: 0.18), value: clamped)

            Circle()
                .fill(Theme.card)
                .frame(width: size * 0.10, height: size * 0.10)
                .overlay(
                    Circle().stroke(color.opacity(0.85), lineWidth: max(1.5, size * 0.012))
                )

            VStack(spacing: 0) {
                Text(valueText)
                    .font(.system(size: size * 0.19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: size * 0.080, weight: .medium))
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
            .offset(y: size * 0.235)
        }
        .frame(width: size, height: size)
    }
}

/// 表盘小卡：标题 + 指针盘 + 说明。
struct DialCard: View {
    let title: String
    let valueText: String
    var unit: String = ""
    let fraction: Double
    var color: Color = Theme.accent
    var caption: String? = nil
    var size: CGFloat = 108

    var body: some View {
        CardBox(title) {
            VStack(spacing: 4) {
                DialGauge(fraction: fraction, valueText: valueText, unit: unit, color: color, size: size)
                Text(caption ?? " ")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// 手机电量条：内部分 100 格，一格就是 1%。
struct BatteryBar: View {
    let fraction: Double
    var color: Color = Theme.success
    var height: CGFloat = 54
    var segments: Int = 100

    private var clamped: Double {
        guard fraction.isFinite else { return 0 }
        return min(max(fraction, 0), 1)
    }

    var body: some View {
        Canvas { context, size in
            let nubWidth = size.height * 0.13
            let nubHeight = size.height * 0.36
            let bodyWidth = size.width - nubWidth - 2
            let strokeWidth: CGFloat = 2
            let shellRect = CGRect(x: 1, y: 1, width: bodyWidth, height: size.height - 2)
            let shell = Path(roundedRect: shellRect, cornerRadius: size.height * 0.24)
            context.stroke(shell, with: .color(Theme.secondaryLabel.opacity(0.45)), lineWidth: strokeWidth)

            let nubRect = CGRect(
                x: bodyWidth + 2,
                y: (size.height - nubHeight) / 2,
                width: nubWidth,
                height: nubHeight
            )
            context.fill(Path(roundedRect: nubRect, cornerRadius: nubHeight * 0.35),
                         with: .color(Theme.secondaryLabel.opacity(0.45)))

            let inset: CGFloat = 5
            let inner = CGRect(
                x: shellRect.minX + inset,
                y: shellRect.minY + inset,
                width: shellRect.width - inset * 2,
                height: shellRect.height - inset * 2
            )
            guard inner.width > 4, inner.height > 2 else { return }
            let gap: CGFloat = 1.2
            let count = max(segments, 1)
            let segWidth = max((inner.width - gap * CGFloat(count - 1)) / CGFloat(count), 0.5)
            let filled = Int((clamped * Double(count)).rounded())

            for index in 0..<count {
                let rect = CGRect(
                    x: inner.minX + CGFloat(index) * (segWidth + gap),
                    y: inner.minY,
                    width: segWidth,
                    height: inner.height
                )
                let fill = index < filled ? color : Theme.track.opacity(0.55)
                context.fill(Path(roundedRect: rect, cornerRadius: segWidth * 0.4), with: .color(fill))
            }
        }
        .frame(height: height)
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

/// 板上指标用的一行式小格子。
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
