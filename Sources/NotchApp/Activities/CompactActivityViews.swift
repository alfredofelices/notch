import NotchCore
import SwiftUI

/// Closed island while a timer leads. Fills `IslandGeometry.wideCompactSize`.
struct CompactTimerView: View {
    let timer: ClockTimer
    let wingWidth: CGFloat

    var body: some View {
        TimerTicker(timer: timer) { now in
            ActivityWings(wingWidth: wingWidth) {
                TimerRing(timer: timer, now: now, lineWidth: 2.5)
                    .frame(width: 17, height: 17)
            } right: {
                WingText(text: PlaybackClock.label(timer.secondsLeft(at: now)),
                         color: timer.isFinished ? ActivityColor.timer : .ink.opacity(timer.isPaused ? 0.5 : 1))
            }
            .accessibilityLabel(timer.spokenStatus(at: now))
        }
    }
}

/// Closed island while a coding assistant leads. Fills `IslandGeometry.wideCompactSize`.
struct CompactAgentView: View {
    let session: AgentSession
    let wingWidth: CGFloat

    var body: some View {
        ActivityWings(wingWidth: wingWidth) {
            AgentBadge(session: session, size: 18)
        } right: {
            if session.phase == .needsInput {
                Image(systemName: "ellipsis.bubble.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(ActivityColor.amber)
            } else {
                WingText(text: ActivityFormat.tokens(session.tokens), color: .ink)
            }
        }
        .accessibilityLabel(session.spokenStatus)
    }
}

/// Content of a ball beside the island. The caller draws the black circle, `size` points wide, and clips to it.
struct TimerBall: View {
    let timer: ClockTimer
    let size: CGFloat

    var body: some View {
        TimerTicker(timer: timer) { now in
            ZStack {
                TimerRing(timer: timer, now: now, lineWidth: size * 0.08)
                if timer.isFinished {
                    Image(systemName: "bell.fill")
                        .font(.system(size: size * 0.33, weight: .semibold))
                        .foregroundStyle(ActivityColor.timer)
                } else {
                    Text(label(at: now))
                        .font(.system(size: size * 0.33, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.ink.opacity(timer.isPaused ? 0.5 : 1))
                        .fixedSize()
                }
            }
            .frame(width: size * 0.8, height: size * 0.8)
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(timer.spokenStatus(at: now))
        }
    }

    /// Hours, then minutes, then `:45` in the last minute.
    private func label(at now: Date) -> String {
        let seconds = Int(min(timer.secondsLeft(at: now), 359_999))
        if seconds >= 3600 { return "\(seconds / 3600)h" }
        if seconds >= 60 { return "\(seconds / 60)" }
        return seconds < 10 ? ":0\(seconds)" : ":\(seconds)"
    }
}

struct AgentBall: View {
    let session: AgentSession
    /// How many sessions are active in all.
    let count: Int
    let size: CGFloat

    var body: some View {
        AgentBadge(session: session, size: size * 0.8, lineWidth: size * 0.07, count: count)
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(count > 1 ? "\(session.spokenStatus). \(count) sessions" : session.spokenStatus)
    }
}

struct MusicBall: View {
    let source: any NowPlayingSource
    let size: CGFloat

    var body: some View {
        ZStack {
            if let image = source.artwork {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Color.ink.opacity(0.12)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.36, weight: .medium))
                    .foregroundStyle(.ink.opacity(0.7))
            }
        }
        .frame(width: size * 0.8, height: size * 0.8)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.ink.opacity(0.12), lineWidth: 0.5))
        .opacity(source.track?.isPlaying == true ? 1 : 0.55)
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(source.track.map { "\($0.title), \($0.isPlaying ? "playing" : "paused")" } ?? "Music")
    }
}

extension AgentSession {
    /// Read out for the closed island too, so it never names a step.
    var spokenStatus: String {
        let name = "\(kind.name) in \(project)"
        let plan = progress.map { ", \($0.done) of \($0.total) steps done" } ?? ""
        if phase == .needsInput { return "\(name) needs you\(plan)" }
        return "\(name), \(activity ?? "Working")\(plan), \(ActivityFormat.tokens(tokens)) tokens"
    }
}

/// Content at the outer ends, with an empty middle that a physical notch may hide.
struct ActivityWings<Left: View, Right: View>: View {
    let wingWidth: CGFloat
    @ViewBuilder let left: Left
    @ViewBuilder let right: Right

    var body: some View {
        HStack(spacing: 0) {
            left.padding(.leading, 9).frame(width: wingWidth, alignment: .leading)
            Spacer(minLength: 0)
            right.padding(.leading, 2).padding(.trailing, 9).frame(width: wingWidth, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
    }
}

struct WingText: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
    }
}
