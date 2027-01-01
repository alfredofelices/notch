import AppKit
import SwiftUI

/// Five-bar audio waveform driven by Core Animation layers so playing stays off the main thread.
struct WaveformView: NSViewRepresentable {
    var levels: [Float]?
    var isPlaying: Bool
    var barWidth: CGFloat = 2.5
    var barSpacing: CGFloat = 2.5
    var maxHeight: CGFloat = 16

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> WaveformNSView {
        WaveformNSView(barWidth: barWidth, barSpacing: barSpacing, maxHeight: maxHeight)
    }

    func updateNSView(_ view: WaveformNSView, context: Context) {
        view.color = Color.ink.resolve(in: context.environment).cgColor
        view.update(
            levels: levels,
            isPlaying: isPlaying,
            reduceMotion: reduceMotion,
            barWidth: barWidth,
            barSpacing: barSpacing,
            maxHeight: maxHeight
        )
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WaveformNSView, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}

@MainActor final class WaveformNSView: NSView {
    private static let barCount = 5
    private static let staticRatios: [CGFloat] = [0.42, 0.78, 1.0, 0.64, 0.36]
    private static let lowRatios: [CGFloat] = [0.22, 0.30, 0.34, 0.28, 0.20]
    private static let highRatios: [CGFloat] = [0.58, 0.88, 1.0, 0.76, 0.50]
    private static let durations: [CFTimeInterval] = [0.78, 0.56, 0.68, 0.52, 0.84]
    private static let phaseOffsets: [CFTimeInterval] = [0.0, 0.19, 0.08, 0.31, 0.14]

    private let bars: [CALayer]
    var color: CGColor? {
        didSet { if color != oldValue { bars.forEach { $0.backgroundColor = color } } }
    }
    private var barWidth: CGFloat
    private var barSpacing: CGFloat
    private var maxHeight: CGFloat

    private var currentLevels: [Float]?
    private var isPlaying = false
    private var reduceMotion = false
    private var isAnimatingIdle = false
    private var hasConfiguredOnce = false

    override var intrinsicContentSize: NSSize {
        let width = CGFloat(Self.barCount) * barWidth + CGFloat(Self.barCount - 1) * barSpacing
        return NSSize(width: width, height: maxHeight)
    }

    init(barWidth: CGFloat, barSpacing: CGFloat, maxHeight: CGFloat) {
        self.barWidth = barWidth
        self.barSpacing = barSpacing
        self.maxHeight = maxHeight
        self.bars = (0..<Self.barCount).map { _ in
            let layer = CALayer()
            layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer.actions = [
                "position": NSNull(),
                "bounds": NSNull(),
                "cornerRadius": NSNull(),
                "opacity": NSNull(),
                "backgroundColor": NSNull(),
            ]
            return layer
        }
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = false
        for bar in bars {
            bar.cornerRadius = barWidth / 2
            layer?.addSublayer(bar)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        let scale = window?.backingScaleFactor ?? 2
        layer?.contentsScale = scale
        for bar in bars {
            bar.contentsScale = scale
        }
    }

    /// Layers lose their animations when the view leaves its window.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        bars.forEach { $0.removeAnimation(forKey: "idlePulse") }
        isAnimatingIdle = false
        if window != nil, hasConfiguredOnce { applyState(animated: false) }
    }

    override func layout() {
        super.layout()
        positionBars()
    }

    func update(
        levels: [Float]?,
        isPlaying: Bool,
        reduceMotion: Bool,
        barWidth: CGFloat,
        barSpacing: CGFloat,
        maxHeight: CGFloat
    ) {
        let geometryChanged = self.barWidth != barWidth || self.barSpacing != barSpacing || self.maxHeight != maxHeight
        let stateChanged = !hasConfiguredOnce
            || self.levelsDiffer(levels)
            || self.isPlaying != isPlaying
            || self.reduceMotion != reduceMotion

        self.barWidth = barWidth
        self.barSpacing = barSpacing
        self.maxHeight = maxHeight
        self.currentLevels = levels
        self.isPlaying = isPlaying
        self.reduceMotion = reduceMotion

        if geometryChanged {
            invalidateIntrinsicContentSize()
            for bar in bars {
                bar.cornerRadius = barWidth / 2
            }
            positionBars()
        }

        guard stateChanged || geometryChanged else { return }
        let animateTransitions = hasConfiguredOnce && !reduceMotion
        hasConfiguredOnce = true

        applyState(animated: animateTransitions)
    }

    private func levelsDiffer(_ next: [Float]?) -> Bool {
        switch (currentLevels, next) {
        case (nil, nil):
            return false
        case let (a?, b?):
            return a != b
        default:
            return true
        }
    }

    private func targetHeight(for index: Int) -> CGFloat {
        guard isPlaying else { return barWidth }
        if let levels = currentLevels {
            let raw = index < levels.count ? levels[index] : 0
            let clamped = raw.isFinite ? min(max(raw, 0), 1) : 0
            return barWidth + CGFloat(clamped) * max(0, maxHeight - barWidth)
        }
        return barWidth + Self.staticRatios[index] * max(0, maxHeight - barWidth)
    }

    private func targetOpacity() -> Float {
        isPlaying ? 0.92 : 0.42
    }

    private func positionBars() {
        let totalWidth = CGFloat(Self.barCount) * barWidth + CGFloat(Self.barCount - 1) * barSpacing
        let startX = (bounds.width - totalWidth) / 2 + barWidth / 2
        let midY = bounds.height / 2
        for (index, bar) in bars.enumerated() {
            let x = startX + CGFloat(index) * (barWidth + barSpacing)
            bar.position = CGPoint(x: x, y: midY)
            if bar.bounds.width != barWidth || bar.bounds.height == 0 {
                let h = targetHeight(for: index)
                bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: h)
            }
        }
    }

    private func applyState(animated: Bool) {
        let shouldAnimateIdle = isPlaying && currentLevels == nil && !reduceMotion
        let opacity = targetOpacity()
        let capturedHeights = bars.map { ($0.presentation()?.bounds.height) ?? $0.bounds.height }
        let capturedOpacities = bars.map { ($0.presentation()?.opacity) ?? $0.opacity }

        if !shouldAnimateIdle && isAnimatingIdle {
            for bar in bars {
                bar.removeAnimation(forKey: "idlePulse")
            }
            isAnimatingIdle = false
        }

        for (index, bar) in bars.enumerated() {
            let height = targetHeight(for: index)
            let newBounds = CGRect(x: 0, y: 0, width: barWidth, height: height)

            if animated && !shouldAnimateIdle {
                let heightAnim = CABasicAnimation(keyPath: "bounds.size.height")
                heightAnim.fromValue = capturedHeights[index]
                heightAnim.toValue = height
                heightAnim.duration = currentLevels == nil ? 0.28 : 0.09
                heightAnim.timingFunction = CAMediaTimingFunction(name: .easeOut)
                bar.add(heightAnim, forKey: "settleHeight")

                let opAnim = CABasicAnimation(keyPath: "opacity")
                opAnim.fromValue = capturedOpacities[index]
                opAnim.toValue = opacity
                opAnim.duration = 0.22
                bar.add(opAnim, forKey: "settleOpacity")
            } else {
                bar.removeAnimation(forKey: "settleHeight")
                bar.removeAnimation(forKey: "settleOpacity")
            }

            // Always update the model layer so static snapshots capture the intended heights.
            bar.bounds = newBounds
            bar.opacity = opacity
        }

        if shouldAnimateIdle {
            if !isAnimatingIdle {
                startIdleAnimations()
                isAnimatingIdle = true
            } else if !hasValidIdleAnimations() {
                startIdleAnimations()
            }
        }
    }

    private func hasValidIdleAnimations() -> Bool {
        bars.allSatisfy { $0.animation(forKey: "idlePulse") != nil }
    }

    private func startIdleAnimations() {
        let usable = max(0, maxHeight - barWidth)
        let now = CACurrentMediaTime()
        for (index, bar) in bars.enumerated() {
            let pulse = CABasicAnimation(keyPath: "bounds.size.height")
            pulse.fromValue = barWidth + Self.lowRatios[index] * usable
            pulse.toValue = barWidth + Self.highRatios[index] * usable
            pulse.duration = Self.durations[index]
            pulse.autoreverses = true
            pulse.repeatCount = .infinity
            pulse.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            pulse.beginTime = now - Self.phaseOffsets[index]
            pulse.isRemovedOnCompletion = false
            bar.add(pulse, forKey: "idlePulse")
        }
    }
}
