import NotchCore
import SwiftUI

/// Page of the expanded island. Fills `IslandGeometry.expandedSize`; page dots cover the bottom 12 points.
struct TimerPageView: View {
    /// Never empty, most important first.
    let timers: [ClockTimer]
    let topInset: CGFloat
    let openClock: () -> Void

    var body: some View {
        ActivityPage(topInset: topInset, hidden: timers.count - 2) {
            ForEach(timers.prefix(2)) { timer in
                Button(action: openClock) {
                    TimerTicker(timer: timer) { now in
                        TimerRow(timer: timer, now: now, isLarge: timers.count == 1)
                    }
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityHint("Opens Clock")
            }
        }
    }
}

struct AgentPageView: View {
    /// Never empty, most important first.
    let sessions: [AgentSession]
    let topInset: CGFloat
    let open: (AgentSession) -> Void

    /// Below a real notch there is no room for three rows and the "more" line.
    private var rows: Int { topInset > 0 && sessions.count > 3 ? 2 : 3 }

    var body: some View {
        ActivityPage(topInset: topInset, hidden: sessions.count - rows) {
            ForEach(sessions.prefix(rows)) { session in
                Button { open(session) } label: {
                    VisibleTimeline(schedule: .periodic(from: session.startedAt, by: 1)) { now in
                        let elapsed = now.timeIntervalSince(session.startedAt)
                        Group {
                            if sessions.count == 1 {
                                AgentHero(session: session, elapsed: elapsed, showsNextStep: topInset == 0)
                            } else {
                                AgentRow(session: session, elapsed: elapsed)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(session.spokenStatus)\(session.currentTitle.map { ", step: \($0)" } ?? ""), \(ActivityFormat.spoken(elapsed))")
                    }
                }
                .buttonStyle(RowButtonStyle())
                .accessibilityHint("Opens its app")
            }
        }
    }
}

private struct TimerRow: View {
    let timer: ClockTimer
    let now: Date
    let isLarge: Bool

    private var timeSize: CGFloat {
        guard isLarge else { return 26 }
        return timer.secondsLeft(at: now) < 3600 ? 40 : 32
    }

    private var status: String {
        if timer.isFinished { return "Done" }
        if timer.isPaused { return "Paused" }
        return timer.title == nil ? "Timer" : ActivityFormat.length(timer.duration)
    }

    var body: some View {
        HStack(spacing: isLarge ? 14 : 11) {
            TimerRing(timer: timer, now: now, lineWidth: isLarge ? 5 : 3.5)
                .frame(width: isLarge ? 54 : 30, height: isLarge ? 54 : 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(timer.title ?? ActivityFormat.length(timer.duration))
                    .font(.system(size: isLarge ? 15 : 13, weight: .semibold))
                    .foregroundStyle(.ink)
                Text(status)
                    .font(.system(size: isLarge ? 12 : 11, weight: .medium))
                    .foregroundStyle(timer.isFinished ? ActivityColor.timerText : .ink.opacity(0.55))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            Text(PlaybackClock.label(timer.secondsLeft(at: now)))
                .font(.system(size: timeSize, weight: .light).monospacedDigit())
                .foregroundStyle(timer.isFinished ? ActivityColor.timerText : .ink.opacity(timer.isPaused ? 0.5 : 1))
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(timer.spokenStatus(at: now))
    }
}

private struct AgentRow: View {
    let session: AgentSession
    let elapsed: TimeInterval

    var body: some View {
        HStack(spacing: 10) {
            AgentBadge(session: session, size: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(session.project)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.ink)
                RowStatus(session: session)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if let progress = session.progress {
                // The same two line heights as the text on both sides.
                VStack(alignment: .trailing, spacing: 0) {
                    PlanText(progress: progress).frame(height: 15)
                    PlanBar(session: session, progress: progress).frame(width: 44, height: 13)
                }
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(PlaybackClock.label(elapsed))
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink)
                Text(ActivityFormat.tokens(session.tokens))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink.opacity(0.55))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(width: 50, alignment: .trailing)
        }
    }
}

private struct AgentHero: View {
    let session: AgentSession
    let elapsed: TimeInterval
    /// There is no room for it below a real notch.
    let showsNextStep: Bool

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 12) {
                AgentBadge(session: session, size: 40, lineWidth: 3.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(session.project)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.ink)
                    if session.phase == .needsInput {
                        Text("Needs you")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 7)
                            .frame(height: 16)
                            .background(ActivityColor.amber, in: .capsule)
                    } else {
                        Text(session.activity ?? "Working")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.ink.opacity(0.55))
                            .frame(height: 16)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(PlaybackClock.label(elapsed))
                        .font(.system(size: 24, weight: .light).monospacedDigit())
                        .foregroundStyle(.ink)
                    Text("\(ActivityFormat.tokens(session.tokens)) tokens")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.ink.opacity(0.55))
                }
                .lineLimit(1)
                .fixedSize()
            }
            if session.showsSteps {
                // Both lines are there from the first step to the last, so nothing moves in between.
                VStack(alignment: .leading, spacing: 2) {
                    StepLine(label: "Now", title: session.currentStep == nil ? "Finishing up" : session.currentTitle ?? session.activity ?? "Working", size: 13, opacity: 1)
                    if showsNextStep {
                        StepLine(label: "Next", title: session.nextStep == nil ? "Nothing more" : session.nextTitle ?? "Another step", size: 12, opacity: 0.55)
                    }
                }
            }
            if let progress = session.progress {
                HStack(spacing: 10) {
                    PlanBar(session: session, progress: progress)
                    PlanText(progress: progress)
                }
            }
        }
    }
}

private extension AgentSession {
    var currentTitle: String? { currentStep.flatMap { $0.title.isEmpty ? nil : $0.title } }
    var nextTitle: String? { nextStep.flatMap { $0.title.isEmpty ? nil : $0.title } }
    /// Not when the transcript does not tell the titles.
    var showsSteps: Bool { steps.contains { !$0.title.isEmpty } }
}

private struct StepLine: View {
    let label: String
    let title: String
    let size: CGFloat
    let opacity: Double

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.ink.opacity(0.45))
                .frame(width: 26, alignment: .leading)
            Text(title)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(.ink.opacity(opacity))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1)
    }
}

/// "Needs you" comes first, so that a long step never pushes it out.
private struct RowStatus: View {
    let session: AgentSession

    var body: some View {
        let needsYou = Text("Needs you").fontWeight(.semibold).foregroundStyle(ActivityColor.amberText)
        Group {
            switch (session.phase, session.currentTitle) {
            case (.needsInput, let title?): Text("\(needsYou) · \(title)")
            case (.needsInput, nil): needsYou
            case (.working, let title): Text(title ?? session.activity ?? "Working")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.ink.opacity(0.55))
    }
}

private struct PlanText: View {
    let progress: AgentSession.Progress

    var body: some View {
        Text("\(progress.done) of \(progress.total)")
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.ink.opacity(0.55))
            .lineLimit(1)
            .fixedSize()
    }
}

private struct PlanBar: View {
    let session: AgentSession
    let progress: AgentSession.Progress

    var body: some View {
        Capsule().fill(.ink.opacity(0.18))
            .overlay {
                GeometryReader { bar in
                    Capsule().fill(session.phase == .needsInput ? ActivityColor.amberText : ActivityColor.agent(session.kind))
                        .frame(width: bar.size.width * progress.fraction)
                }
            }
            .clipShape(Capsule())
            .frame(height: 3)
    }
}

/// Rows centred between the notch and the page dots, with a line for what does not fit.
private struct ActivityPage<Rows: View>: View {
    let topInset: CGFloat
    let hidden: Int
    @ViewBuilder let rows: Rows

    var body: some View {
        VStack(spacing: 0) {
            rows.frame(maxHeight: .infinity)
            if hidden > 0 {
                Text("+\(hidden) more")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.ink.opacity(0.45))
                    .frame(height: 14)
            }
        }
        .padding(.top, topInset > 0 ? topInset + 2 : 12)
        .padding(.bottom, 14)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.ink.opacity(configuration.isPressed ? 0.1 : 0), in: .rect(cornerRadius: 10, style: .continuous))
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
