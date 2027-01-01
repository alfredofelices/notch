import AppKit
import NotchCore
import SwiftUI

/// Transparent, fixed-size window that hosts the island. Only its content animates.
final class IslandPanel: NSPanel {
    /// Called with the screen location before a left click is delivered. Return true to consume it.
    var onLeftMouseDown: ((CGPoint) -> Bool)?

    init(frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        animationBehavior = .none
        isMovable = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
    }

    /// With `fullScreenNone` the window belongs to the desktops only, and macOS slides it in and out with them.
    /// Hiding it from here instead would always come too early or too late.
    var showsInFullscreen = true {
        didSet {
            collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, showsInFullscreen ? .fullScreenAuxiliary : .fullScreenNone]
        }
    }

    /// Whether the space on screen has this window.
    var isInCurrentSpace: Bool {
        let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(windowNumber)) as? [[String: Any]]
        return info?.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// AppKit would otherwise push the window below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, onLeftMouseDown?(convertPoint(toScreen: event.locationInWindow)) == true { return }
        super.sendEvent(event)
    }
}

final class IslandHostingView: NSHostingView<IslandView> {
    /// Called for pointer movement over the panel, which event monitors can miss while another app is active.
    var onPointerMoved: (() -> Void)?
    var onSwipe: ((SwipeDetector.Direction) -> Void)?
    private var swipe = SwipeDetector()

    required init(rootView: IslandView) {
        super.init(rootView: rootView)
        sizingOptions = []
        safeAreaRegions = [] // A physical notch would push the content down.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Lets buttons react to the first click although the panel is never key.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func scrollWheel(with event: NSEvent) {
        // Only trackpad gestures have phases. What follows lifting the fingers is momentum, not intent.
        guard event.momentumPhase.isEmpty else { return }
        if event.phase == .began { swipe.begin() }
        guard event.phase == .began || event.phase == .changed else { return }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        if let direction = swipe.move(dx: event.scrollingDeltaX * sign, dy: event.scrollingDeltaY) { onSwipe?(direction) }
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        onPointerMoved?()
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onPointerMoved?()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onPointerMoved?()
    }
}
