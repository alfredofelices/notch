import AppKit
import NotchCore
import SwiftUI

enum ActivityColor {
    static let timer = Color(red: 1.0, green: 0.58, blue: 0.0)
    /// For text and thin strokes, which need to be darker on the light look.
    static let timerText = onLight(0.72, 0.36, 0, else: timer)
    static let amberText = onLight(0.6, 0.4, 0, else: amber)

    private static func onLight(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, else dark: Color) -> Color {
        let light = NSColor(red: red, green: green, blue: blue, alpha: 1), dark = NSColor(dark)
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? light : dark })
    }

    static let amber = Color(red: 1.0, green: 0.76, blue: 0.16)

    static func agent(_ kind: AgentKind) -> Color {
        switch kind {
        case .claudeCode: Color(red: 0.96, green: 0.51, blue: 0.36)
        case .codex: Color(nsColor: NSColor(name: nil) {
            $0.bestMatch(from: [.aqua, .darkAqua]) == .aqua
                ? NSColor(red: 0.25, green: 0.32, blue: 0.5, alpha: 1) : NSColor(red: 0.86, green: 0.91, blue: 1, alpha: 1)
        })
        }
    }
}

/// A ring that empties or fills. Core Animation moves it, so nothing runs in the app between updates.
struct RingView: NSViewRepresentable {
    enum Motion: Equatable {
        case none
        /// Eases to each new fraction.
        case eased
        /// Reaches `fraction` one second from now.
        case gliding(to: Double)
    }

    var fraction: Double
    var color: Color
    var lineWidth: CGFloat
    var motion: Motion = .none
    var isPulsing = false

    func makeNSView(context: Context) -> RingNSView { RingNSView() }

    func updateNSView(_ view: RingNSView, context: Context) {
        view.update(fraction: fraction, color: color.resolve(in: context.environment).cgColor, lineWidth: lineWidth, motion: motion)
        view.isPulsing = isPulsing && !context.environment.accessibilityReduceMotion
    }
}

/// An agent's own simple mark: a six-armed burst for Claude Code, a prompt for Codex.
struct AgentMark: NSViewRepresentable {
    let kind: AgentKind
    var color: Color?
    /// Breathes slowly to say that work goes on.
    var isPulsing = false

    func makeNSView(context: Context) -> AgentMarkNSView { AgentMarkNSView() }

    func updateNSView(_ view: AgentMarkNSView, context: Context) {
        view.update(kind: kind, color: (color ?? ActivityColor.agent(kind)).resolve(in: context.environment).cgColor)
        view.isPulsing = isPulsing && !context.environment.accessibilityReduceMotion
    }
}

/// Fades its layer in and out while `isPulsing`, at a low frame rate because it can run for hours.
@MainActor class PulsingNSView: NSView {
    var isPulsing = false {
        didSet { if isPulsing != oldValue { refreshPulse() } }
    }
    var pulseLow: Float { 0.45 }
    var pulseDuration: CFTimeInterval { 1.5 }
    let content = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Layers lose their animations when the view leaves its window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshPulse()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        content.sublayers?.forEach { $0.contentsScale = window?.backingScaleFactor ?? 2 }
    }

    override func layout() {
        super.layout()
        withoutActions {
            content.frame = bounds
            draw(in: bounds)
        }
    }

    func draw(in rect: CGRect) {}

    func withoutActions(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }

    private func refreshPulse() {
        content.removeAnimation(forKey: "pulse")
        guard isPulsing, window != nil else { return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = pulseLow
        pulse.duration = pulseDuration
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 10, maximum: 30, preferred: 20)
        content.add(pulse, forKey: "pulse")
    }
}

final class RingNSView: PulsingNSView {
    private let track = CAShapeLayer()
    private let arc = CAShapeLayer()
    private var fraction: Double?
    private var motion = RingView.Motion.none

    override var pulseLow: Float { 0.3 }
    override var pulseDuration: CFTimeInterval { 0.8 }

    override init() {
        super.init()
        for shape in [track, arc] {
            shape.fillColor = nil
            content.addSublayer(shape)
        }
        track.opacity = 0.25
        arc.lineCap = .round
    }

    func update(fraction: Double, color: CGColor, lineWidth: CGFloat, motion: RingView.Motion) {
        withoutActions {
            track.strokeColor = color
            arc.strokeColor = color
            if arc.lineWidth != lineWidth {
                track.lineWidth = lineWidth
                arc.lineWidth = lineWidth
                needsLayout = true
            }
        }
        guard fraction != self.fraction || motion != self.motion else { return }
        let old = arc.presentation()?.strokeEnd ?? arc.strokeEnd
        let isFirst = self.fraction == nil
        self.fraction = fraction
        self.motion = motion
        arc.removeAnimation(forKey: "move")

        let move = CABasicAnimation(keyPath: "strokeEnd")
        var end = fraction
        switch motion {
        case .none: break
        case .eased where isFirst: break
        case .eased:
            move.fromValue = old
            move.duration = 0.35
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        case .gliding(let next):
            end = next
            move.fromValue = fraction
            move.duration = 1
        }
        withoutActions { arc.strokeEnd = end }
        if move.fromValue != nil { arc.add(move, forKey: "move") }
    }

    override func draw(in rect: CGRect) {
        let path = CGMutablePath()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.midY),
                    radius: max(0, (min(rect.width, rect.height) - arc.lineWidth) / 2),
                    startAngle: .pi / 2, endAngle: -.pi * 3 / 2, clockwise: true)
        for shape in [track, arc] {
            shape.frame = rect
            shape.path = path
        }
    }
}

final class AgentMarkNSView: PulsingNSView {
    private let shape = CAShapeLayer()
    private var kind = AgentKind.claudeCode

    override init() {
        super.init()
        shape.fillColor = nil
        shape.lineCap = .round
        shape.lineJoin = .round
        content.addSublayer(shape)
    }

    func update(kind: AgentKind, color: CGColor) {
        withoutActions { shape.strokeColor = color }
        if kind != self.kind {
            self.kind = kind
            needsLayout = true
        }
    }

    override func draw(in rect: CGRect) {
        let side = min(rect.width, rect.height)
        let path = CGMutablePath()
        switch kind {
        case .claudeCode:
            shape.lineWidth = side * 0.17
            let reach = side * 0.415
            for arm in 0..<6 {
                let angle = CGFloat.pi / 2 + CGFloat(arm) * .pi / 3
                path.move(to: CGPoint(x: rect.midX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.midX + cos(angle) * reach, y: rect.midY + sin(angle) * reach))
            }
        case .codex:
            shape.lineWidth = side * 0.15
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: rect.midX + x * side, y: rect.midY + y * side)
            }
            path.addLines(between: [point(-0.37, 0.3), point(-0.07, 0), point(-0.37, -0.3)])
            path.addLines(between: [point(0.08, -0.3), point(0.38, -0.3)])
        }
        shape.frame = rect
        shape.path = path
    }
}
