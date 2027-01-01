import AppKit

/// Two small black masks that round the bottom corners of one display.
@MainActor final class ScreenCorners {
    private static let radius: CGFloat = 10
    private let panels: [NSPanel]

    init(screen: NSScreen) {
        let size = NSSize(width: Self.radius, height: Self.radius)
        panels = [false, true].map { isRight in
            let origin = NSPoint(x: isRight ? screen.frame.maxX - Self.radius : screen.frame.minX, y: screen.frame.minY)
            let panel = CornerPanel(contentRect: NSRect(origin: origin, size: size),
                                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.canHide = false
            panel.ignoresMouseEvents = true

            let mask = CAShapeLayer()
            let path = CGMutablePath()
            path.addRect(CGRect(origin: .zero, size: size))
            path.addEllipse(in: CGRect(x: isRight ? -Self.radius : 0, y: 0, width: 2 * Self.radius, height: 2 * Self.radius))
            mask.path = path
            mask.fillRule = .evenOdd
            mask.fillColor = NSColor.black.cgColor
            mask.contentsScale = screen.backingScaleFactor
            let view = NSView(frame: NSRect(origin: .zero, size: size))
            view.wantsLayer = true
            view.layer?.masksToBounds = true
            view.layer?.addSublayer(mask)
            panel.contentView = view
            panel.orderFrontRegardless()
            return panel
        }
    }

    func close() { panels.forEach { $0.close() } }
}

private final class CornerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    /// AppKit would otherwise keep the window above the Dock.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
