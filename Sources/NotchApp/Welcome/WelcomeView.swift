import NotchCore
import SwiftUI

private enum WelcomeStep: Int, CaseIterable {
    case hello, look, guide, done

    var title: String {
        switch self {
        case .hello: "Hello"
        case .look: "Pick a look"
        case .guide: "How it works"
        case .done: "You’re all set"
        }
    }
}

struct WelcomeView: View {
    static let size = CGSize(width: 560, height: 400)
    private static let cornerRadius: CGFloat = 30

    let preferences: Preferences
    let finish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var step = WelcomeStep.hello

    var body: some View {
        VStack(spacing: 0) {
            // Every step stays in place, so a change of direction halfway just turns the springs around.
            ZStack {
                page(.hello) { HelloView(isActive: step == .hello).frame(width: 400) }
                page(.look) { LookStep(preferences: preferences) }
                page(.guide) { GuideStep(isActive: step == .guide) }
                page(.done) { DoneStep() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .overlay(alignment: .topLeading) { closeButton }
        .background { background }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
        .contentShape(shape)
        .gesture(WindowDragGesture())
        .onChange(of: step) { AccessibilityNotification.Announcement(step.title).post() }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous) }

    @ViewBuilder private var background: some View {
        if reduceTransparency {
            Color(nsColor: .windowBackgroundColor)
        } else {
            GlassBackground(cornerRadius: Self.cornerRadius)
            Color(nsColor: .windowBackgroundColor).opacity(0.45)
        }
    }

    private func page(_ page: WelcomeStep, @ViewBuilder content: () -> some View) -> some View {
        let isCurrent = page == step
        return content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isCurrent ? 1 : 0)
            // The old step is nearly gone before the new one shows, so they never read as one muddle.
            .animation(isCurrent ? .easeOut(duration: 0.28).delay(0.07) : .easeOut(duration: 0.13), value: isCurrent)
            .offset(x: isCurrent || reduceMotion ? 0 : page.rawValue < step.rawValue ? -60 : 60)
            .disabled(!isCurrent)
            .allowsHitTesting(isCurrent)
            .accessibilityHidden(!isCurrent)
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(WelcomeStep.allCases, id: \.self) { dot in
                    Capsule()
                        .fill(.primary.opacity(dot == step ? 0.8 : 0.18))
                        .frame(width: dot == step ? 18 : 6, height: 6)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(WelcomeStep.allCases.count)")
            HStack {
                Button("Back") { move(by: -1) }
                    .buttonStyle(PillButtonStyle(isProminent: false))
                    .opacity(step == .hello ? 0 : 1)
                    .disabled(step == .hello)
                    .accessibilityHidden(step == .hello)
                Spacer()
                Button(step == .done ? "Done" : "Continue") { step == .done ? finish() : move(by: 1) }
                    .buttonStyle(PillButtonStyle(isProminent: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    private var closeButton: some View {
        Button(action: finish) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(.primary.opacity(0.07), in: .circle)
                .padding(5)
                .contentShape(.circle)
        }
        .buttonStyle(PressButtonStyle())
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Close")
        .padding(11)
    }

    private func move(by offset: Int) {
        guard let next = WelcomeStep(rawValue: step.rawValue + offset) else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 0.88)) { step = next }
    }
}

struct StepHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 26, weight: .bold)).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

private struct DoneStep: View {
    var body: some View {
        VStack(spacing: 30) {
            MiniScreen {
                HStack(spacing: 15) {
                    Image(systemName: "capsule.tophalf.filled")
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.3), in: .capsule)
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                    Text("9:41").monospacedDigit()
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .frame(height: 36)
                .background(.black.opacity(0.12))
            }
            .frame(width: 250, height: 104)
            .accessibilityHidden(true)
            StepHeader(title: "You’re all set", subtitle: "Settings are in the menu bar icon.")
        }
        .padding(.top, 20)
    }
}

struct PressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct PillButtonStyle: ButtonStyle {
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isProminent ? Color(nsColor: .windowBackgroundColor) : .primary)
            .frame(width: isProminent ? 104 : 76, height: 34)
            .background(.primary.opacity(isProminent ? 1 : 0.08), in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
