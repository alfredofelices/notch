import Foundation
import NotchCore
import SwiftUI

/// Whatever there is of weather, battery, the leading timer and the coding assistants, side by side.
struct LockWidgetsRow: View {
    let weather: WeatherReport?
    let battery: BatteryStatus?
    let timer: ClockTimer?
    let agents: [AgentSession]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let height: CGFloat = 68

    var body: some View {
        HStack(spacing: 10) {
            if let weather { LockWeatherWidget(report: weather).transition(.opacity) }
            if let battery { LockBatteryWidget(battery: battery).transition(.opacity) }
            if let timer { LockTimerWidget(timer: timer).transition(.opacity) }
            if let agent = ActivityArbiter.leading(agents) {
                LockAgentWidget(session: agent, count: agents.count).transition(.opacity)
            }
        }
        .frame(height: Self.height)
        .animation(reduceMotion ? IslandMotion.reduced : IslandMotion.close, value: [weather == nil, battery == nil, timer == nil, agents.isEmpty])
    }
}

private struct LockWeatherWidget: View {
    let report: WeatherReport

    @Environment(\.locale) private var locale

    var body: some View {
        let (now, high, low) = (degrees(report.temperature), degrees(report.high), degrees(report.low))
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 23))
                .frame(width: 32)
            Text(now)
                .font(.system(size: 30, weight: .regular, design: .rounded).monospacedDigit())
            VStack(alignment: .leading, spacing: 2) {
                Text(report.city)
                    .font(.system(size: 13, weight: .semibold))
                    .truncationMode(.tail)
                    .frame(maxWidth: 100, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                Text("H:\(high) L:\(low)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.leading, 14)
        .padding(.trailing, 20)
        .frame(height: LockWidgetsRow.height)
        .background { LockGlass(cornerRadius: LockWidgetsRow.height / 2) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(report.city), \(name), \(now), high \(high), low \(low)")
    }

    private var symbol: String {
        switch report.condition {
        case .clear: report.isDay ? "sun.max.fill" : "moon.stars.fill"
        case .partlyCloudy: report.isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        }
    }

    private var name: String { report.condition == .partlyCloudy ? "partly cloudy" : "\(report.condition)" }

    private func degrees(_ celsius: Double) -> String {
        let value = Measurement(value: celsius, unit: UnitTemperature.celsius)
            .converted(to: UnitTemperature(forLocale: locale, usage: .weather)).value.rounded()
        return Int(exactly: value).map { "\($0)°" } ?? "–"
    }
}

private struct LockBatteryWidget: View {
    let battery: BatteryStatus

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var color: Color {
        if battery.isCharging { return SystemStatusColor.green }
        return battery.percent <= 20 ? SystemStatusColor.red : .white
    }

    var body: some View {
        RingView(fraction: Double(battery.percent) / 100, color: color, lineWidth: 4.5, motion: reduceMotion ? .none : .eased)
            .frame(width: 52, height: 52)
            .overlay {
                VStack(spacing: -1) {
                    if battery.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(color)
                    }
                    Text("\(battery.percent)")
                        .font(.system(size: battery.percent == 100 ? 15 : 17, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                }
            }
            .frame(width: LockWidgetsRow.height, height: LockWidgetsRow.height)
            .background { LockGlass(cornerRadius: LockWidgetsRow.height / 2) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Battery \(battery.percent) percent\(battery.isCharging ? ", charging" : "")")
    }
}

private struct LockTimerWidget: View {
    let timer: ClockTimer

    var body: some View {
        TimerTicker(timer: timer) { now in
            HStack(spacing: 11) {
                TimerRing(timer: timer, now: now, lineWidth: 4.5)
                    .frame(width: 40, height: 40)
                    .overlay {
                        Image(systemName: timer.isFinished ? "bell.fill" : timer.isPaused ? "pause.fill" : "timer")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ActivityColor.timerText)
                    }
                VStack(alignment: .leading, spacing: 0) {
                    Text(timer.isFinished ? "Done" : PlaybackClock.label(timer.secondsLeft(at: now)))
                        .font(.system(size: 21, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(timer.isPaused ? 0.6 : 1))
                    Text(timer.title ?? "Timer")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(maxWidth: 90, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .lineLimit(1)
            }
            .padding(.leading, 14)
            .padding(.trailing, 20)
            .frame(height: LockWidgetsRow.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(timer.spokenStatus(at: now))
        }
        .background { LockGlass(cornerRadius: LockWidgetsRow.height / 2) }
    }
}

/// Anyone can read a locked screen, so this tells neither the project nor the plan, only how far it is.
private struct LockAgentWidget: View {
    let session: AgentSession
    let count: Int

    private var title: String { count > 1 ? "\(count) assistants" : session.kind.name }

    var body: some View {
        HStack(spacing: 11) {
            AgentBadge(session: session, size: 40, lineWidth: 4, isPulsing: false)
            // Changes with each whole minute of the turn.
            VisibleTimeline(schedule: .periodic(from: session.startedAt, by: 60)) { now in
                let minutes = max(0, (now.timeIntervalSince(session.startedAt) / 60 + 0.01).rounded(.down))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    status(minutes: minutes)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                }
                .lineLimit(1)
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(minutes: minutes))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 20)
        .frame(height: LockWidgetsRow.height)
        .background { LockGlass(cornerRadius: LockWidgetsRow.height / 2) }
    }

    private func status(minutes: Double) -> Text {
        let plan = session.progress.map { "\($0.done) of \($0.total)" }
        if session.phase == .needsInput {
            let note = Text("Needs you").fontWeight(.semibold).foregroundStyle(ActivityColor.amber)
            return plan.map { Text("\(note) · \($0)") } ?? note
        }
        return Text("\(plan ?? "Working") · \(minutes < 1 ? "<1m" : ActivityFormat.short(minutes * 60))")
    }

    private func spoken(minutes: Double) -> String {
        let plan = session.progress.map { ", \($0.done) of \($0.total) steps done" } ?? ""
        if session.phase == .needsInput { return "\(title), needs you\(plan)" }
        return "\(title), working\(plan), \(minutes < 1 ? "less than a minute" : ActivityFormat.spoken(minutes * 60))"
    }
}
