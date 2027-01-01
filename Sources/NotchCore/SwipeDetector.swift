import CoreGraphics

/// Turns two-finger scrolling into at most one page change per gesture.
public struct SwipeDetector: Sendable {
    public enum Direction: Sendable { case forward, backward }

    public static let threshold: CGFloat = 36

    private var travel = CGSize.zero
    private var hasFired = false

    public init() {}

    public mutating func begin() { self = Self() }

    /// Deltas follow the fingers: moving them left is negative and goes forward.
    public mutating func move(dx: CGFloat, dy: CGFloat) -> Direction? {
        guard !hasFired else { return nil }
        travel.width += dx
        travel.height += dy
        guard abs(travel.width) >= Self.threshold, abs(travel.width) > 1.5 * abs(travel.height) else { return nil }
        hasFired = true
        return travel.width < 0 ? .forward : .backward
    }
}
