import AppKit

/// Makes the panel accept the mouse only while the pointer is over the visible island.
/// Mouse monitors, unlike keyboard ones, need no Accessibility permission.
@MainActor final class PointerTracker {
    private(set) var isInside = false
    /// Reports whether a point, in screen coordinates, is over the visible island.
    var hitTest: (CGPoint) -> Bool = { _ in false }
    /// Reports whether a point is over something beside the island that takes clicks but does not open on hover.
    var ballTest: (CGPoint) -> Bool = { _ in false }
    var onChange: (Bool) -> Void = { _ in }
    /// A press that began on the island has ended, wherever the pointer is now.
    var onRelease: () -> Void = {}

    private let panel: NSPanel
    private var monitors: [Any] = []
    private var isPressed = false
    private var lastLocation = CGPoint.zero

    init(panel: NSPanel) { self.panel = panel }

    func start() {
        guard monitors.isEmpty else { return }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in self?.evaluate() }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            if event.type == .leftMouseUp {
                // Local monitors run first; let the control that is being released finish its own work.
                Task { self?.evaluate() }
            } else {
                self?.evaluate()
            }
            return event
        }
        monitors = [global, local].compactMap { $0 }
        lastLocation = NSEvent.mouseLocation
        evaluate()
    }

    /// Stops tracking and lets every click through. Sends no events.
    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        isInside = false
        isPressed = false
        panel.ignoresMouseEvents = true
    }

    func pressBegan() { isPressed = true }

    /// Runs on every mouse move, so it only does work when something changed.
    func evaluate() {
        guard !monitors.isEmpty else { return }
        let released = isPressed && NSEvent.pressedMouseButtons & 1 == 0
        if released { isPressed = false }

        // Something dragged in from another app, such as a file or a window, must not open the island.
        let isForeignDrag = !isPressed && !isInside && NSEvent.pressedMouseButtons & 1 != 0
        let location = NSEvent.mouseLocation
        let hasMoved = location != lastLocation
        lastLocation = location
        let inside = !isForeignDrag && hitTest(location)
        // A drag that leaves the island still belongs to it until the button is released.
        let ignores = !inside && !isPressed && (isForeignDrag || !ballTest(location))
        if panel.ignoresMouseEvents != ignores { panel.ignoresMouseEvents = ignores }

        // An island that grows under a resting pointer takes clicks, but only moving or clicking enters it.
        if inside != isInside, !inside || hasMoved || isPressed {
            isInside = inside
            onChange(inside)
        }
        if released { onRelease() }
    }
}
