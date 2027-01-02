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

    /// Brings a window that belongs to the desktops only to the fullscreen space on screen.
    /// macOS ignores a new behaviour there unless the window is put on screen again and is not stationary.
    func joinFullscreen() {
        orderOut(nil)
        showsInFullscreen = true
        collectionBehavior.remove(.stationary)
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
    /// Two fingers were put on the trackpad, or lifted after changing something or nothing.
    var onSwipeTouch: ((IslandEvent) -> Void)?
    /// Files from another app are over the panel, at a point on the screen. Returns whether they may be dropped here.
    var onFilesOver: ((CGPoint, NSPasteboard) -> Bool)?
    var onFilesGone: (() -> Void)?
    var onFilesDropped: ((NSPasteboard) -> Bool)?
    private var swipe = SwipeDetector()
    private var hasSwiped = false

    required init(rootView: IslandView) {
        super.init(rootView: rootView)
        sizingOptions = []
        registerForDraggedTypes(TrayService.acceptedTypes)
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
        switch event.phase {
        case .mayBegin:
            hasSwiped = false
            onSwipeTouch?(.swipeBegan)
        case .began:
            swipe.begin()
            hasSwiped = false
            onSwipeTouch?(.swipeBegan)
        case .ended, .cancelled: onSwipeTouch?(.swipeEnded(changedSong: hasSwiped))
        default: break
        }
        guard event.phase == .began || event.phase == .changed else { return }
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        if let direction = swipe.move(dx: event.scrollingDeltaX * sign, dy: event.scrollingDeltaY) {
            hasSwiped = true
            onSwipe?(direction)
        }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
        onPointerMoved?()
        // What was dragged out of the island has no reason to come back.
        guard sender.draggingSource == nil, TrayService.holdsFiles(sender.draggingPasteboard) else { return [] }
        return onFilesOver?(NSEvent.mouseLocation, sender.draggingPasteboard) == true ? .copy : []
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        onFilesGone?()
        onPointerMoved?()
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        onFilesGone?()
        onPointerMoved?()
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool { onFilesDropped?(sender.draggingPasteboard) ?? false }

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
