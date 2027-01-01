import SwiftUI

enum SystemStatusColor {
    static let green = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let amber = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)
}

/// Small drawn battery whose fill follows the percent: green when charging, red at 20% or less, otherwise white.
struct BatteryGlyph: View {
    let percent: Int
    var isCharging: Bool = false
    var isLowOverride: Bool? = nil
    var showsBolt: Bool = false
    var width: CGFloat = 24
    var height: CGFloat = 11

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var clampedPercent: Int {
        min(max(percent, 0), 100)
    }

    private var isLow: Bool {
        isLowOverride ?? (!isCharging && clampedPercent <= 20)
    }

    private var fillColor: Color {
        if isCharging { return SystemStatusColor.green }
        if isLow { return SystemStatusColor.red }
        return .ink
    }

    private var outlineColor: Color {
        if isCharging { return SystemStatusColor.green.opacity(0.55) }
        if isLow { return SystemStatusColor.red.opacity(0.6) }
        return Color.ink.opacity(0.45)
    }

    var body: some View {
        let gap = max(1.0, height * 0.12)
        let nubWidth = max(1.5, height * 0.16)
        let nubHeight = height * 0.42
        let strokeWidth = max(1.0, height * 0.085)
        let bodyWidth = max(0, width - gap - nubWidth)
        let outerRadius = height * 0.28
        let inset = strokeWidth + max(1.0, height * 0.1)
        let innerWidth = max(0, bodyWidth - inset * 2)
        let innerHeight = max(0, height - inset * 2)
        let innerRadius = max(1.0, outerRadius - inset * 0.7)
        let fillFraction = CGFloat(clampedPercent) / 100
        let fillWidth = clampedPercent > 0 ? max(min(innerWidth, 2), innerWidth * fillFraction) : 0

        HStack(spacing: gap) {
            ZStack {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                        .strokeBorder(outlineColor, lineWidth: strokeWidth)

                    RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                        .fill(fillColor)
                        .frame(width: fillWidth, height: innerHeight)
                        .padding(inset)
                        .mask(
                            RoundedRectangle(cornerRadius: innerRadius, style: .continuous)
                                .frame(width: innerWidth, height: innerHeight)
                                .padding(inset)
                        )
                        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: clampedPercent)
                }

                if showsBolt && isCharging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: height * 0.58, weight: .bold))
                        .foregroundStyle(.ink)
                        .shadow(color: Color(nsColor: .inkShadow).opacity(0.75), radius: 1.2, x: 0, y: 0)
                }
            }
            .frame(width: bodyWidth, height: height)

            UnevenRoundedRectangle(
                cornerRadii: .init(
                    topLeading: 0,
                    bottomLeading: 0,
                    bottomTrailing: nubWidth * 0.85,
                    topTrailing: nubWidth * 0.85
                ),
                style: .continuous
            )
            .fill(outlineColor)
            .frame(width: nubWidth, height: nubHeight)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}
