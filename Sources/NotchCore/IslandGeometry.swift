import CoreGraphics

public struct ScreenMetrics: Equatable, Sendable {
    public var frame: CGRect
    public var visibleFrame: CGRect
    public var safeAreaTop: CGFloat
    public var auxLeftWidth: CGFloat?
    public var auxRightWidth: CGFloat?

    public init(frame: CGRect, visibleFrame: CGRect, safeAreaTop: CGFloat, auxLeftWidth: CGFloat?, auxRightWidth: CGFloat?) {
        self.frame = frame
        self.visibleFrame = visibleFrame
        self.safeAreaTop = safeAreaTop
        self.auxLeftWidth = auxLeftWidth
        self.auxRightWidth = auxRightWidth
    }
}

/// Sizes and positions of the island on one display, in AppKit screen coordinates.
public struct IslandGeometry: Equatable, Sendable {
    public static let expandedSize = CGSize(width: 340, height: 150)
    public static let shadowMargin: CGFloat = 40
    public static let noticeWingWidth: CGFloat = 76
    public static let wideWingWidth: CGFloat = 56
    /// Space between the island and a ball.
    public static let ballGap: CGFloat = 12

    public let hasPhysicalNotch: Bool
    public let idleSize: CGSize
    public let compactSize: CGSize
    /// For activities that show text beside the notch.
    public let wideCompactSize: CGSize
    public let noticeSize: CGSize
    public let panelFrame: CGRect
    private let screenFrame: CGRect

    /// `drawnWidth` is the width of the idle island on a display without a notch.
    public init(screen: ScreenMetrics, drawnWidth: CGFloat = 180) {
        screenFrame = screen.frame
        if screen.safeAreaTop > 0, let left = screen.auxLeftWidth, let right = screen.auxRightWidth {
            hasPhysicalNotch = true
            idleSize = CGSize(width: screen.frame.width - left - right, height: screen.safeAreaTop)
        } else {
            hasPhysicalNotch = false
            let menuBar = screen.frame.maxY - screen.visibleFrame.maxY
            idleSize = CGSize(width: drawnWidth, height: menuBar < 20 ? 30 : menuBar)
        }
        compactSize = CGSize(width: idleSize.width + 2 * idleSize.height, height: idleSize.height)
        wideCompactSize = CGSize(width: idleSize.width + 2 * Self.wideWingWidth, height: idleSize.height)
        noticeSize = CGSize(width: idleSize.width + 2 * Self.noticeWingWidth, height: idleSize.height)
        let widestClosed = noticeSize.width + 2 * (Self.ballGap + idleSize.height)
        let width = max(Self.expandedSize.width, widestClosed) + 2 * Self.shadowMargin
        let height = Self.expandedSize.height + Self.shadowMargin
        panelFrame = CGRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height, width: width, height: height)
    }

    public func islandRect(for size: CGSize) -> CGRect {
        CGRect(x: screenFrame.midX - size.width / 2, y: screenFrame.maxY - size.height, width: size.width, height: size.height)
    }

    public enum Side: Sendable { case left, right }

    /// A ball sits beside an island of the given size, with the same space above and below.
    public var ballDiameter: CGFloat { idleSize.height - 4 }

    /// Distance from the centre of the screen to the centre of a ball.
    public func ballOffset(beside size: CGSize, on side: Side) -> CGFloat {
        let distance = size.width / 2 + Self.ballGap + ballDiameter / 2
        return side == .left ? -distance : distance
    }

    public func ballContains(_ point: CGPoint, beside size: CGSize, on side: Side) -> Bool {
        let x = screenFrame.midX + ballOffset(beside: size, on: side), y = screenFrame.maxY - idleSize.height / 2
        return hypot(point.x - x, point.y - y) <= ballDiameter / 2
    }

    /// The top edge counts as inside: a pointer pushed against it reports `y == maxY`.
    /// The rounded bottom corners are transparent, so they count as outside.
    public func contains(_ point: CGPoint, size: CGSize, cornerRadius: CGFloat = 0) -> Bool {
        let r = islandRect(for: size)
        guard point.x >= r.minX, point.x <= r.maxX, point.y >= r.minY, point.y <= r.maxY else { return false }
        let dx = max(r.minX + cornerRadius - point.x, point.x - (r.maxX - cornerRadius), 0)
        let dy = max(r.minY + cornerRadius - point.y, 0)
        return dx * dx + dy * dy <= cornerRadius * cornerRadius || dx == 0 || dy == 0
    }
}
