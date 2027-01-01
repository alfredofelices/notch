import SwiftUI

/// Three little demos that play in turn.
struct GuideStep: View {
    let isActive: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        VStack(spacing: 28) {
            StepHeader(title: "How it works", subtitle: "Everything happens at the top of the screen.")
            VisibleTimeline(schedule: .animation(minimumInterval: nil, paused: !isActive || reduceMotion)) { now in
                let time = max(0, now.timeIntervalSince(start)).truncatingRemainder(dividingBy: Demo.length * Double(Demo.allCases.count))
                HStack(alignment: .top, spacing: 16) {
                    ForEach(Demo.allCases, id: \.self) { demo in
                        VStack(spacing: 12) {
                            DemoScreen(demo: demo, time: reduceMotion ? demo.tellingMoment : time - Demo.length * Double(demo.rawValue))
                                .frame(width: 158, height: 104)
                                .accessibilityHidden(true)
                            Text(demo.caption)
                                .font(.system(size: 12.5))
                                .multilineTextAlignment(.center)
                                .lineSpacing(1)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: 150, height: 34, alignment: .top)
                        }
                    }
                }
            }
        }
        .padding(.top, 20)
        .onChange(of: isActive) { if isActive { start = .now.addingTimeInterval(0.4) } }
    }
}

private enum Demo: Int, CaseIterable {
    case point, swipe, ball

    static let length = 3.4

    var caption: String {
        switch self {
        case .point: "Point at the island\nto open it"
        case .swipe: "Swipe with two fingers\nto change page"
        case .ball: "Click a ball\nto open that activity"
        }
    }

    /// What Reduce Motion shows instead.
    var tellingMoment: Double { self == .swipe ? 0.62 : 1.8 }
}

/// One moment of a demo. Everything is worked out from the time, so there is no state to stop or reset.
private struct DemoScreen: View {
    let demo: Demo
    let time: Double

    private static let closed = CGSize(width: 54, height: 13)
    private static let ballOffset: CGFloat = 38

    /// 0 before `begin`, then springs to 1, and back to 0 from `end`.
    private func spring(from begin: Double, to end: Double, response: Double = 0.42, damping: Double = 0.82) -> Double {
        func value(_ elapsed: Double, _ spring: Spring) -> Double { elapsed > 0 ? spring.value(target: 1, time: elapsed) : 0 }
        return value(time - begin, Spring(response: response, dampingRatio: damping)) - value(time - end, Spring(response: response, dampingRatio: 1))
    }

    private var openness: Double { demo == .swipe ? 1 : spring(from: 0.85, to: 2.6) }
    private var reach: Double { spring(from: 0.1, to: 2.4, response: 0.75, damping: 1) }
    private var press: Double { demo == .ball ? spring(from: 0.72, to: 0.86, response: 0.14, damping: 1) : 0 }
    private var swipe: Double { spring(from: 0.5, to: 1.9, response: 0.5, damping: 1) }

    var body: some View {
        MiniScreen {
            if demo == .ball { ball }
            island
            if demo == .swipe { fingers } else { pointer }
        }
    }

    private var island: some View {
        let open = openness, full = MiniPlayer.size
        let size = CGSize(width: Self.closed.width + (full.width - Self.closed.width) * open,
                          height: Self.closed.height + (full.height - Self.closed.height) * open)
        return ZStack(alignment: .top) {
            switch demo {
            case .point: MiniPlayer()
            case .ball: MiniTimer()
            case .swipe:
                HStack(spacing: 0) {
                    MiniPlayer()
                    MiniTimer()
                }
                .offset(x: full.width * (0.5 - swipe))
            }
        }
        .opacity(min(max(open * 2 - 1, 0), 1))
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(IslandShape(topRadius: 0, bottomRadius: 5 + 9 * open))
        .background {
            IslandShape(topRadius: 3 + open, bottomRadius: 5 + 9 * open)
                .fill(.black)
                .shadow(color: .black.opacity(0.3 * min(max(open, 0), 1)), radius: 6, y: 3)
        }
    }

    private var ball: some View {
        let open = min(max(openness, 0), 1)
        return Circle().fill(.black)
            .overlay { Circle().trim(from: 0, to: 0.7).stroke(.orange, style: StrokeStyle(lineWidth: 1.5, lineCap: .round)).rotationEffect(.degrees(-90)).padding(3) }
            .frame(width: Self.closed.height, height: Self.closed.height)
            .scaleEffect(1 - 0.18 * press - 0.5 * open)
            .opacity(1 - open)
            .offset(x: Self.ballOffset * (1 - 0.5 * open), y: 1)
    }

    private var pointer: some View {
        let target = demo == .ball ? CGPoint(x: Self.ballOffset + 4, y: 7) : CGPoint(x: 10, y: 8)
        let rest = CGPoint(x: 52, y: 74)
        return PointerShape().fill(.black)
            .background { PointerShape().stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineJoin: .round)) }
            .frame(width: 10, height: 15)
            .shadow(color: .black.opacity(0.3), radius: 1.5, y: 1)
            .scaleEffect(1 - 0.14 * press, anchor: .topLeading)
            .offset(x: rest.x + (target.x - rest.x) * reach, y: rest.y + (target.y - rest.y) * reach)
    }

    private var fingers: some View {
        HStack(spacing: 5) {
            ForEach(0..<2, id: \.self) { _ in
                Circle().fill(.white.opacity(0.75))
                    .overlay { Circle().strokeBorder(.white, lineWidth: 1) }
                    .frame(width: 13, height: 13)
            }
        }
        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
        .offset(x: 22 - 44 * swipe, y: 74)
        .opacity(0.45 + 0.55 * spring(from: 0.2, to: 2.7, damping: 1))
    }
}

private struct PointerShape: Shape {
    func path(in rect: CGRect) -> Path {
        let corners: [(CGFloat, CGFloat)] = [(0, 0), (0, 0.88), (0.29, 0.69), (0.48, 1), (0.66, 0.93), (0.48, 0.63), (0.95, 0.6)]
        var path = Path()
        path.addLines(corners.map { CGPoint(x: rect.minX + $0.0 * rect.width, y: rect.minY + $0.1 * rect.height) })
        path.closeSubpath()
        return path
    }
}

private struct MiniTimer: View {
    var body: some View {
        HStack(spacing: 9) {
            Circle().stroke(.orange.opacity(0.25), lineWidth: 3)
                .overlay { Circle().trim(from: 0, to: 0.7).stroke(.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)) }
                .frame(width: 24, height: 24)
            Text("4:12").font(.system(size: 17, weight: .semibold).monospacedDigit()).foregroundStyle(.white)
        }
        .frame(width: MiniPlayer.size.width, height: MiniPlayer.size.height)
    }
}
