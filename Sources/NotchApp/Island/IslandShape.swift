import SwiftUI

/// The island's outline. The body fills the rect; the inverse top curves flare out beyond its sides.
struct IslandShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { (topRadius, bottomRadius) = (newValue.first, newValue.second) }
    }

    /// How far a continuous corner reaches along each edge, per point of radius.
    private static let reach: CGFloat = 1.52866483

    func path(in rect: CGRect) -> Path {
        let top = max(0, min(topRadius, rect.height / 2))
        // Springs can overshoot, so keep the corners within the space that is left.
        let r = max(0, min(bottomRadius, (rect.height - top) / Self.reach, rect.width / 2 / Self.reach))
        let k = top * 0.44771525 // circular arc as a cubic curve

        // Points measured inwards from a bottom corner: `side` is -1 on the left, 1 on the right.
        func corner(_ side: CGFloat, _ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: (side < 0 ? rect.minX : rect.maxX) - side * x * r, y: rect.maxY - y * r)
        }

        var p = Path()
        p.move(to: CGPoint(x: rect.minX - top, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX + top, y: rect.minY))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + top),
                   control1: CGPoint(x: rect.maxX + k, y: rect.minY), control2: CGPoint(x: rect.maxX, y: rect.minY + k))

        p.addLine(to: corner(1, 0, Self.reach))
        p.addCurve(to: corner(1, 0.07491100, 0.63149399), control1: corner(1, 0, 1.08849299), control2: corner(1, 0, 0.86840701))
        p.addCurve(to: corner(1, 0.63149399, 0.07491100), control1: corner(1, 0.16906013, 0.37282401), control2: corner(1, 0.37282401, 0.16906013))
        p.addCurve(to: corner(1, Self.reach, 0), control1: corner(1, 0.86840701, 0), control2: corner(1, 1.08849299, 0))

        p.addLine(to: corner(-1, Self.reach, 0))
        p.addCurve(to: corner(-1, 0.63149399, 0.07491100), control1: corner(-1, 1.08849299, 0), control2: corner(-1, 0.86840701, 0))
        p.addCurve(to: corner(-1, 0.07491100, 0.63149399), control1: corner(-1, 0.37282401, 0.16906013), control2: corner(-1, 0.16906013, 0.37282401))
        p.addCurve(to: corner(-1, 0, Self.reach), control1: corner(-1, 0, 0.86840701), control2: corner(-1, 0, 1.08849299))

        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + top))
        p.addCurve(to: CGPoint(x: rect.minX - top, y: rect.minY),
                   control1: CGPoint(x: rect.minX, y: rect.minY + k), control2: CGPoint(x: rect.minX - k, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
