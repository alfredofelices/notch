import SwiftUI

/// "hello" in one pen stroke, drawn up to `progress`.
struct HelloShape: Shape {
    var progress: CGFloat = 1

    /// Relative to the height of an "x", which is 100.
    static let lineWidth: CGFloat = 14
    static let aspectRatio = bounds.width / bounds.height

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    static func scale(in size: CGSize) -> CGFloat { min(size.width / bounds.width, size.height / bounds.height) }

    func path(in rect: CGRect) -> Path {
        let scale = Self.scale(in: rect.size)
        let centred = CGAffineTransform(translationX: rect.midX, y: rect.midY)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -Self.bounds.midX, y: -Self.bounds.midY)
        return Self.stroke.trimmedPath(from: 0, to: min(max(progress, 0), 1)).applying(centred)
    }

    /// A point the pen passes, upright and with y up, and its heading there in degrees.
    /// The pen doubles back where it leaves on another heading.
    private struct Knot {
        let point: CGPoint, arrival: Angle, departure: Angle

        init(_ x: CGFloat, _ y: CGFloat, _ heading: Double, leaving: Double? = nil) {
            point = CGPoint(x: x, y: y)
            arrival = .degrees(heading)
            departure = .degrees(leaving ?? heading)
        }
    }

    private static let knots = [
        // h
        Knot(-80, 12, -4), Knot(0, 88, 48), Knot(47, 192, 86), Knot(22, 240, 180), Knot(0, 186, 270),
        Knot(0, 0, 270, leaving: 90), Knot(50, 102, 0), Knot(85, 54, 270), Knot(114, 0, 0),
        // e
        Knot(152, 26, 46), Knot(208, 76, 86), Knot(180, 103, 180), Knot(138, 50, 270), Knot(184, 0, 0),
        // l
        Knot(238, 76, 56), Knot(285, 192, 86), Knot(260, 240, 180), Knot(238, 186, 270), Knot(238, 50, 270), Knot(272, 0, 0),
        // l
        Knot(326, 76, 56), Knot(373, 192, 86), Knot(348, 240, 180), Knot(326, 186, 270), Knot(326, 50, 270), Knot(360, 0, 0),
        // o
        Knot(406, 56, 76), Knot(452, 103, 0, leaving: 180), Knot(406, 56, 256), Knot(446, 0, 0), Knot(496, 54, 90),
        Knot(458, 103, 180), Knot(442, 86, 270), Knot(474, 66, 4), Knot(544, 100, 34),
    ]

    /// Slanted after it is drawn, so that every letter leans the same.
    private static let stroke: Path = {
        var path = Path()
        path.move(to: knots[0].point)
        for (from, to) in zip(knots, knots.dropFirst()) {
            let dx = to.point.x - from.point.x, dy = to.point.y - from.point.y
            let length = hypot(dx, dy), chord = atan2(dy, dx)
            let out = from.departure.radians, into = to.arrival.radians
            let a = reach(out - chord, chord - into) * length, b = reach(chord - into, out - chord) * length
            path.addCurve(to: to.point,
                          control1: CGPoint(x: from.point.x + cos(out) * a, y: from.point.y + sin(out) * a),
                          control2: CGPoint(x: to.point.x - cos(into) * b, y: to.point.y - sin(into) * b))
        }
        return path.applying(CGAffineTransform(a: 1, b: 0, c: 0.32, d: -1, tx: 0, ty: 0))
    }()

    private static let bounds = stroke.boundingRect.insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)

    /// John Hobby's rule for the handles of a pleasing curve, from how far each end turns away from the chord.
    private static func reach(_ near: Double, _ far: Double) -> Double {
        let bend = 2.0.squareRoot() * (sin(near) - sin(far) / 16) * (sin(far) - sin(near) / 16) * (cos(near) - cos(far))
        let root = 5.0.squareRoot()
        return (2 + bend) / (3 * (1 + (root - 1) / 2 * cos(near) + (3 - root) / 2 * cos(far)))
    }
}

/// Writes itself the first time it appears.
struct HelloView: View {
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0
    @State private var isShown = false

    private static let hues = [
        Color(red: 0.22, green: 0.47, blue: 1.00), Color(red: 0.50, green: 0.36, blue: 0.98),
        Color(red: 0.91, green: 0.33, blue: 0.72), Color(red: 1.00, green: 0.48, blue: 0.38),
        Color(red: 0.98, green: 0.63, blue: 0.22), Color(red: 0.20, green: 0.72, blue: 0.72),
    ]
    private static let secondsPerCycle = 14.0

    var body: some View {
        VisibleTimeline(schedule: .animation(minimumInterval: 1 / 30, paused: !isActive || reduceMotion)) { now in
            let phase = reduceMotion ? 0 : now.timeIntervalSinceReferenceDate.remainder(dividingBy: Self.secondsPerCycle) / Self.secondsPerCycle + 0.5
            // Two cycles, each half as wide again as the word, so the colours never run out.
            LinearGradient(colors: Self.hues + Self.hues + [Self.hues[0]],
                           startPoint: UnitPoint(x: -1.5 * phase, y: 0), endPoint: UnitPoint(x: 3 - 1.5 * phase, y: 0.5))
        }
        .mask {
            GeometryReader { proxy in
                HelloShape(progress: reduceMotion ? 1 : progress)
                    .stroke(style: StrokeStyle(lineWidth: HelloShape.lineWidth * HelloShape.scale(in: proxy.size), lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(HelloShape.aspectRatio, contentMode: .fit)
        .opacity(isShown ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.3)) { isShown = true }
            withAnimation(.timingCurve(0.42, 0.05, 0.30, 1, duration: 3.2).delay(0.25)) { progress = 1 }
        }
        .accessibilityElement()
        .accessibilityLabel("Hello")
        .accessibilityAddTraits(.isHeader)
    }
}
