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
