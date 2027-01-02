import Foundation
import NotchCore
import SwiftUI

enum ActivityFormat {
    /// 843, 12.4k, 1.2M. Rounds down, so it never shows 1000k.
    static func tokens(_ count: Int) -> String {
        func short(_ unit: Int, _ suffix: String) -> String {
            let tenths = count / (unit / 10)
            return tenths < 1000 && tenths % 10 > 0 ? "\(tenths / 10).\(tenths % 10)\(suffix)" : "\(tenths / 10)\(suffix)"
        }
        return switch count {
        case ..<1000: "\(max(0, count))"
        case ..<1_000_000: short(1000, "k")
        default: short(1_000_000, "M")
        }
    }

    /// 18s, 4m 12s, 1h 5m.
    static func short(_ seconds: TimeInterval) -> String {
        let (h, m, s) = parts(seconds)
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        if m > 0 { return s > 0 ? "\(m)m \(s)s" : "\(m)m" }
        return "\(s)s"
    }

    /// 45 sec, 10 min, 1 hr 30 min.
    static func length(_ seconds: TimeInterval) -> String {
        let (h, m, s) = parts(seconds)
        return [(h, "hr"), (m, "min"), (s, "sec")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " ")
    }

    static func spoken(_ seconds: TimeInterval) -> String {
        let (h, m, s) = parts(seconds)
        let words = [(h, "hour"), (m, "minute"), (s, "second")].filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
        return words.isEmpty ? "0 seconds" : words.joined(separator: " ")
    }

    private static func parts(_ seconds: TimeInterval) -> (Int, Int, Int) {
        let total = seconds.isFinite ? Int(min(max(0, seconds.rounded()), 359_999)) : 0
        return (total / 3600, total / 60 % 60, total % 60)
    }
}

/// One entry for each whole second left. SwiftUI does not show the last entry, so there is one after zero.
private struct CountdownSchedule: TimelineSchedule {
    let endsAt: Date

    func entries(from start: Date, mode: Mode) -> LazyMapSequence<StrideThrough<Int>, Date> {
        let seconds = Int(min(max(0, endsAt.timeIntervalSince(start).rounded(.up)), 1e9))
        return stride(from: seconds, through: -1, by: -1).lazy.map { endsAt.addingTimeInterval(-Double($0)) }
    }
}

extension ClockTimer {
    var isPaused: Bool { if case .paused = phase { true } else { false } }
    var isFinished: Bool { if case .finished = phase { true } else { false } }

    /// Whole seconds left, rounded up so that it reaches 0 when the timer ends.
    func secondsLeft(at now: Date) -> TimeInterval { (remaining(at: now) - 0.01).rounded(.up) }

    func spokenStatus(at now: Date) -> String {
        let name = title.map { "\($0) timer" } ?? "\(ActivityFormat.length(duration)) timer"
        if isFinished { return "\(name), done" }
        return "\(name), \(isPaused ? "paused, " : "")\(ActivityFormat.spoken(secondsLeft(at: now))) left"
    }
}

/// A timeline that stops while its window is hidden, which `TimelineView` alone does not.
struct VisibleTimeline<Schedule: TimelineSchedule, Content: View>: View {
    let schedule: Schedule
    @ViewBuilder let content: (Date) -> Content

    @State private var isVisible = true

    var body: some View {
        ZStack {
            if isVisible {
                TimelineView(schedule) { content($0.date) }
            } else {
                content(.now)
            }
        }
        .background { WindowVisibilityReader(isVisible: $isVisible) }
    }
}

private struct WindowVisibilityReader: NSViewRepresentable {
    @Binding var isVisible: Bool

    func makeNSView(context: Context) -> ReaderView { ReaderView() }
    func updateNSView(_ view: ReaderView, context: Context) { view.report = { isVisible = $0 } }

    final class ReaderView: NSView {
        var report: (Bool) -> Void = { _ in }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            NotificationCenter.default.removeObserver(self)
            guard let newWindow else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                                   name: NSWindow.didChangeOcclusionStateNotification, object: newWindow)
        }

        /// A window that starts hidden or covered sends no change. Deferred, as this can run during a view update.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            Task { [weak self] in self?.occlusionChanged() }
        }

        @objc private func occlusionChanged() {
            if let window { report(window.occlusionState.contains(.visible)) }
        }
    }
}

/// Redraws its content once a second while the timer runs, and never otherwise.
struct TimerTicker<Content: View>: View {
    let timer: ClockTimer
    @ViewBuilder let content: (Date) -> Content

    var body: some View {
        if case .running(let endsAt) = timer.phase {
            VisibleTimeline(schedule: CountdownSchedule(endsAt: endsAt), content: content)
        } else {
            content(.now)
        }
    }
}

struct TimerRing: View {
    let timer: ClockTimer
    let now: Date
    let lineWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A short timer moves far enough each second for steps to show.
    private var motion: RingView.Motion {
        guard case .running = timer.phase, timer.duration <= 180, !reduceMotion else { return .none }
        return .gliding(to: timer.fraction(at: now.addingTimeInterval(1)))
    }

    var body: some View {
        RingView(fraction: timer.isFinished ? 1 : timer.fraction(at: now), color: ActivityColor.timer,
                 lineWidth: lineWidth, motion: motion, isPulsing: timer.isFinished)
            .opacity(timer.isPaused ? 0.5 : 1)
    }
}

/// An agent's mark, in a ring when it keeps a plan. Turns into a filled amber disc when it waits for the user.
struct AgentBadge: View {
    let session: AgentSession
    let size: CGFloat
    var lineWidth: CGFloat = 2
    /// Shown beside the mark when above 1.
    var count = 1
    var isPulsing = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var needsInput: Bool { session.phase == .needsInput }
    private var hasRing: Bool { session.progress != nil && !needsInput }
    private var markSize: CGFloat {
        if count > 1 { return size * 0.36 }
        return size * (hasRing ? 0.5 : needsInput ? 0.62 : 0.8)
    }

    var body: some View {
        ZStack {
            if needsInput {
                Circle().fill(ActivityColor.amber)
            } else if let progress = session.progress {
                RingView(fraction: progress.fraction, color: ActivityColor.agent(session.kind), lineWidth: lineWidth,
                         motion: reduceMotion ? .none : .eased)
            }
            HStack(spacing: size * 0.05) {
                AgentMark(kind: session.kind, color: needsInput ? .black : nil, isPulsing: isPulsing && !needsInput)
                    .frame(width: markSize, height: markSize)
                if count > 1 {
                    Text(count > 9 ? "9+" : "\(count)")
                        .font(.system(size: size * (count > 9 ? 0.32 : 0.42), weight: .bold, design: .rounded))
                        .foregroundStyle(needsInput ? .black : .ink)
                        .fixedSize()
                }
            }
        }
        .frame(width: size, height: size)
    }
}
