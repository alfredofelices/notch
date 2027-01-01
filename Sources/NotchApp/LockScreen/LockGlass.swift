import SwiftUI

/// The glass behind everything on the lock screen, dimmed so that white text stays readable over a bright wallpaper.
struct LockGlass: View {
    let cornerRadius: CGFloat

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            shape.fill(Color(white: 0.11)).overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
        } else {
            GlassBackground(cornerRadius: cornerRadius)
                .overlay(shape.fill(.black.opacity(0.3)))
                .overlay(shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.06), .white.opacity(0.16)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75))
        }
    }
}

struct LockButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.88
    var hasHalo = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .background { if hasHalo { Circle().fill(.white.opacity(isPressed ? 0.16 : 0)) } }
            .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.25, dampingFraction: 0.7)) {
                $0.scaleEffect(isPressed && !reduceMotion ? pressedScale : 1).opacity(isPressed ? 0.8 : 1)
            }
    }
}

/// Draws nothing itself and only tells whether it is pressed.
struct PressReportingStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onChange(of: configuration.isPressed) { _, now in isPressed = now }
    }
}
