#if DEBUG
import AppKit
import NotchCore
import SwiftUI

/// Renders each state of the music, system status and live activity views to 2x PNGs on pure black.
enum Snapshots {
    @MainActor static func write(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let compactSize = CGSize(width: 240, height: 30)
        let noticeSize = CGSize(width: 332, height: 30)
        let noticeNotch38Size = CGSize(width: 352, height: 38)
        let noticeCompactWingSize = CGSize(width: 280, height: 30)
        let expandedSize = IslandGeometry.expandedSize
        let now = Date.now

        let normalPlaying = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 0)
        let normalPaused = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 0)
        normalPaused.togglePlayPause()

        let longTitle = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 1)
        let noArt = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 2)
        let live = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 3)
        let empty = DemoSource.empty(health: .healthy)
        let unavailable = DemoSource.empty(health: .unavailable)

        let clearDay = WeatherReport(city: "Madrid", temperature: 21.4, high: 24.2, low: 12.8, condition: .clear, isDay: true, fetchedAt: now)
        let partlyCloudyNight = WeatherReport(city: "Tokyo", temperature: 14.1, high: 17.6, low: 10.2, condition: .partlyCloudy, isDay: false, fetchedAt: now)
        let rain = WeatherReport(city: "London", temperature: 9.7, high: 12.0, low: 7.3, condition: .rain, isDay: true, fetchedAt: now)
        let snowNegative = WeatherReport(city: "Reykjavík", temperature: -6.2, high: -1.4, low: -11.8, condition: .snow, isDay: true, fetchedAt: now)
        let thunderstormLongCity = WeatherReport(city: "Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", temperature: 16.0, high: 18.5, low: 11.1, condition: .thunderstorm, isDay: true, fetchedAt: now)
        let fog = WeatherReport(city: "San Francisco", temperature: 13.0, high: 15.2, low: 10.6, condition: .fog, isDay: true, fetchedAt: now)
        let drizzleLongCity = WeatherReport(city: "Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", temperature: 11.2, high: 13.0, low: 8.4, condition: .drizzle, isDay: true, fetchedAt: now)
        let clearNight = WeatherReport(city: "Lisbon", temperature: 17.8, high: 22.0, low: 14.5, condition: .clear, isDay: false, fetchedAt: now)

        let charging72 = BatteryStatus(percent: 72, isPluggedIn: true, isCharging: true)
        let onBattery64 = BatteryStatus(percent: 64, isPluggedIn: false, isCharging: false)
        let pluggedIn100 = BatteryStatus(percent: 100, isPluggedIn: true, isCharging: false)
        let lowBattery14 = BatteryStatus(percent: 14, isPluggedIn: false, isCharging: false)
        let onBattery55 = BatteryStatus(percent: 55, isPluggedIn: false, isCharging: false)
        let onBattery80 = BatteryStatus(percent: 80, isPluggedIn: false, isCharging: false)

        let items: [(name: String, size: CGSize, view: AnyView)] = [
            ("compact-playing", compactSize, AnyView(CompactSnapshotHost(source: normalPlaying, wingWidth: 30))),
            ("compact-paused", compactSize, AnyView(CompactSnapshotHost(source: normalPaused, wingWidth: 30))),
            ("compact-no-art", compactSize, AnyView(CompactSnapshotHost(source: noArt, wingWidth: 30))),
            ("player-normal-playing", expandedSize, AnyView(PlayerSnapshotHost(source: normalPlaying, topInset: 0))),
            ("player-normal-paused", expandedSize, AnyView(PlayerSnapshotHost(source: normalPaused, topInset: 0))),
            ("player-long-title", expandedSize, AnyView(PlayerSnapshotHost(source: longTitle, topInset: 0))),
            ("player-no-art", expandedSize, AnyView(PlayerSnapshotHost(source: noArt, topInset: 0))),
            ("player-live", expandedSize, AnyView(PlayerSnapshotHost(source: live, topInset: 0))),
            ("player-empty", expandedSize, AnyView(PlayerSnapshotHost(source: empty, topInset: 0))),
            ("player-unavailable", expandedSize, AnyView(PlayerSnapshotHost(source: unavailable, topInset: 0))),
            ("player-notch38-normal", expandedSize, AnyView(PlayerSnapshotHost(source: normalPlaying, topInset: 38))),
            ("player-notch38-long-title", expandedSize, AnyView(PlayerSnapshotHost(source: longTitle, topInset: 38))),
            ("player-notch38-no-art", expandedSize, AnyView(PlayerSnapshotHost(source: noArt, topInset: 38))),
            ("player-notch38-live", expandedSize, AnyView(PlayerSnapshotHost(source: live, topInset: 38))),

            // Notice views
            ("notice-charging", noticeSize, AnyView(NoticeView(notice: .charging(percent: 64), wingWidth: 76))),
            ("notice-charging-100", noticeSize, AnyView(NoticeView(notice: .charging(percent: 100), wingWidth: 76))),
            ("notice-charging-narrow-wing", noticeCompactWingSize, AnyView(NoticeView(notice: .charging(percent: 64), wingWidth: 50))),
            ("notice-low-battery", noticeSize, AnyView(NoticeView(notice: .lowBattery(percent: 15), wingWidth: 76))),
            ("notice-headphones-airpods", noticeSize, AnyView(NoticeView(notice: .headphones(.init(name: "AirPods", kind: .airPods, percent: 84)), wingWidth: 76))),
            ("notice-headphones-airpodspro-low", noticeSize, AnyView(NoticeView(notice: .headphones(.init(name: "AirPods Pro", kind: .airPodsPro, percent: 18)), wingWidth: 76))),
            ("notice-headphones-airpodsmax", noticeSize, AnyView(NoticeView(notice: .headphones(.init(name: "AirPods Max", kind: .airPodsMax, percent: 100)), wingWidth: 76))),
            ("notice-headphones-other-no-percent", noticeSize, AnyView(NoticeView(notice: .headphones(.init(name: "Studio Headphones", kind: .other, percent: nil)), wingWidth: 76))),
            ("notice-volume-zero", noticeSize, AnyView(NoticeView(notice: .volume(level: 0.0, isMuted: false), wingWidth: 76))),
            ("notice-volume-muted", noticeSize, AnyView(NoticeView(notice: .volume(level: 0.45, isMuted: true), wingWidth: 76))),
            ("notice-volume-low", noticeSize, AnyView(NoticeView(notice: .volume(level: 0.2, isMuted: false), wingWidth: 76))),
            ("notice-volume-mid", noticeSize, AnyView(NoticeView(notice: .volume(level: 0.55, isMuted: false), wingWidth: 76))),
            ("notice-volume-high", noticeSize, AnyView(NoticeView(notice: .volume(level: 0.9, isMuted: false), wingWidth: 76))),
            ("notice-brightness-low", noticeSize, AnyView(NoticeView(notice: .brightness(level: 0.25), wingWidth: 76))),
            ("notice-brightness-high", noticeSize, AnyView(NoticeView(notice: .brightness(level: 0.85), wingWidth: 76))),
            ("notice-notch38-charging", noticeNotch38Size, AnyView(NoticeView(notice: .charging(percent: 64), wingWidth: 76))),

            // Status page views (simulated notch: topInset 0)
            ("status-clear-day-charging", expandedSize, AnyView(StatusPageView(battery: charging72, weather: clearDay, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-partly-cloudy-night-battery", expandedSize, AnyView(StatusPageView(battery: onBattery64, weather: partlyCloudyNight, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-rain-plugged-in-100", expandedSize, AnyView(StatusPageView(battery: pluggedIn100, weather: rain, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-snow-low-battery-negative", expandedSize, AnyView(StatusPageView(battery: lowBattery14, weather: snowNegative, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-thunderstorm-long-city", expandedSize, AnyView(StatusPageView(battery: onBattery55, weather: thunderstormLongCity, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-fog-no-battery", expandedSize, AnyView(StatusPageView(battery: nil, weather: fog, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-drizzle-no-battery-long-city", expandedSize, AnyView(StatusPageView(battery: nil, weather: drizzleLongCity, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-no-city", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: false, isWeatherUnavailable: false, topInset: 0))),
            ("status-no-city-no-battery", expandedSize, AnyView(StatusPageView(battery: nil, weather: nil, hasCity: false, isWeatherUnavailable: false, topInset: 0))),
            ("status-loading", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: true, isWeatherUnavailable: false, topInset: 0))),
            ("status-unavailable", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: true, isWeatherUnavailable: true, topInset: 0))),

            // Status page views (physical notch: topInset 38)
            ("status-notch38-clear-day-charging", expandedSize, AnyView(StatusPageView(battery: charging72, weather: clearDay, hasCity: true, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-snow-low-battery-negative", expandedSize, AnyView(StatusPageView(battery: lowBattery14, weather: snowNegative, hasCity: true, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-long-city", expandedSize, AnyView(StatusPageView(battery: onBattery55, weather: thunderstormLongCity, hasCity: true, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-no-battery", expandedSize, AnyView(StatusPageView(battery: nil, weather: clearNight, hasCity: true, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-no-city", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: false, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-loading", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: true, isWeatherUnavailable: false, topInset: 38))),
            ("status-notch38-unavailable", expandedSize, AnyView(StatusPageView(battery: onBattery80, weather: nil, hasCity: true, isWeatherUnavailable: true, topInset: 38))),
        ]

        for item in items + activityItems(now: now) + planItems(now: now) + metricItems(now: now) + fileItems(now: now) + requestItems() {
            let data = try renderPNG(view: item.view, size: item.size, scale: 2)
            let url = directory.appendingPathComponent("\(item.name).png")
            try data.write(to: url)
        }
    }

    @MainActor private static func metricItems(now: Date) -> [(name: String, size: CGSize, view: AnyView)] {
        let claude = [182_000, 96_000, 0, 340_000, 221_000, 408_000, 264_300], codex = [20_000, 0, 0, 84_000, 130_000, 45_000, 61_200]
        func week(withCodex: Bool) -> [DayUsage] {
            (0..<7).map { i in
                var day = DayUsage(day: now.addingTimeInterval(Double(i - 6) * 86_400))
                day.add(TokenUsage(written: claude[i], read: claude[i] * 140), by: .claudeCode)
                if withCodex { day.add(TokenUsage(written: codex[i], read: codex[i] * 90), by: .codex) }
                return day
            }
        }
        let size = IslandGeometry.expandedSize
        return [("", 0), ("-notch38", 38)].flatMap { suffix, inset in [
            ("usage\(suffix)", size, AnyView(UsagePageView(week: week(withCodex: true), topInset: inset))),
            ("usage\(suffix)-one", size, AnyView(UsagePageView(week: week(withCodex: false), topInset: inset))),
            ("usage\(suffix)-loading", size, AnyView(UsagePageView(week: [], topInset: inset))),
            ("mac\(suffix)", size, AnyView(MacPageView(
                processor: .init(fraction: 0.23, detail: "8 cores"), memory: .init(fraction: 0.71, detail: "5.7 GB"),
                disk: .init(fraction: 0.93, detail: "19 GB free"), topInset: inset))),
        ] }
    }

    /// The plan of an assistant in the open island and, as numbers only, on the lock screen.
    @MainActor private static func planItems(now: Date) -> [(name: String, size: CGSize, view: AnyView)] {
        func agent(_ kind: AgentKind, _ project: String, _ elapsed: TimeInterval, steps: [String], done: Int,
                   phase: AgentSession.Phase = .working) -> AgentSession {
            var session = AgentSession(id: project, kind: kind, project: project, phase: phase,
                                       startedAt: now.addingTimeInterval(-elapsed), tokens: 48_200, activity: "Editing files")
            session.setPlan(steps.enumerated().map {
                .init(title: $0.element, state: $0.offset < done ? .done : $0.offset == done ? .inProgress : .pending)
            })
            return session
        }
        let short = ["Read the parser", "Plan the change", "Sketch the layout", "Writing the parser tests", "Update the snapshots", "Check the build", "Tidy up"]
        let long = ["Read the parser", "Moving every one of the remaining settings screens over to the new layout without losing any state",
                    "Compare the snapshots of all displays with the ones from before the change, one by one", "Tidy up"]
        let working = agent(.claudeCode, "notch", 252, steps: short, done: 3)
        let last = agent(.codex, "api-server", 3_905, steps: short, done: 6)
        let finished = agent(.claudeCode, "notch", 300, steps: short, done: 7)
        let longSteps = agent(.codex, "a-project-with-a-really-long-folder-name", 36_060, steps: long, done: 1)
        let waiting = agent(.claudeCode, "website", 731, steps: short, done: 3, phase: .needsInput)
        let waitingLong = agent(.claudeCode, "another-project-with-a-really-long-folder-name", 731, steps: long, done: 1, phase: .needsInput)
        let free = agent(.claudeCode, "dotfiles", 20, steps: [], done: 0)
        let waitingFree = agent(.codex, "dotfiles", 90, steps: [], done: 0, phase: .needsInput)

        var items: [(name: String, size: CGSize, view: AnyView)] = []
        let pages: [(String, [AgentSession])] = [
            ("one", [working]), ("one-last", [last]), ("one-finished", [finished]), ("one-long", [longSteps]),
            ("one-waiting", [waiting]), ("one-waiting-long", [waitingLong]),
            ("two", [waiting, working]), ("three", [waitingLong, longSteps, working]), ("four", [waiting, longSteps, working, free]),
        ]
        for (suffix, inset) in [("", 0), ("-notch38", 38)] as [(String, CGFloat)] {
            for (name, sessions) in pages {
                items.append(("agent-steps\(suffix)-\(name)", IslandGeometry.expandedSize,
                              AnyView(AgentPageView(sessions: sessions, topInset: inset) { _ in })))
            }
        }

        let city = WeatherReport(city: "Llanfairpwllgwyngyllgogerychwyrndrobwllllantysiliogogogoch", temperature: -26, high: -21, low: -28,
                                 condition: .thunderstorm, isDay: true, fetchedAt: now)
        let battery = BatteryStatus(percent: 100, isPluggedIn: true, isCharging: true)
        let timer = ClockTimer(id: "lock", title: "Slow roasted shoulder of lamb", duration: 36_000, phase: .running(endsAt: now.addingTimeInterval(35_999)))
        let wide = agent(.claudeCode, "notch", 36_060, steps: Array(repeating: "Step", count: 48), done: 12, phase: .needsInput)
        let widgets: [(String, WeatherReport?, BatteryStatus?, ClockTimer?, [AgentSession])] = [
            ("agent", nil, nil, nil, [working]), ("agent-free", nil, nil, nil, [free]),
            ("agent-codex", nil, nil, nil, [last]), ("agent-waiting", nil, nil, nil, [waiting]),
            ("agent-waiting-free", nil, nil, nil, [waitingFree]),
            ("agents", nil, nil, nil, [working, last, free]), ("agents-waiting", nil, nil, nil, [working, last, waiting]),
            ("all", city, battery, timer, [wide]),
        ]
        for (name, weather, battery, timer, agents) in widgets {
            let row = LockWidgetsRow(weather: weather, battery: battery, timer: timer, agents: agents)
            items.append(("lock-widgets-\(name)", LockWidgetsView.maxSize, AnyView(row.environment(\.colorScheme, .dark))))
        }
        return items
    }

    @MainActor private static func activityItems(now: Date) -> [(name: String, size: CGSize, view: AnyView)] {
        func timer(_ title: String?, _ duration: TimeInterval, left: TimeInterval) -> ClockTimer {
            ClockTimer(id: "\(title ?? "")\(duration)", title: title, duration: duration, phase: .running(endsAt: now.addingTimeInterval(left)))
        }
        func agent(_ kind: AgentKind, _ project: String, _ elapsed: TimeInterval, tokens: Int, plan: (Int, Int)? = nil,
                   activity: String? = nil, phase: AgentSession.Phase = .working) -> AgentSession {
            AgentSession(id: project, kind: kind, project: project, phase: phase, startedAt: now.addingTimeInterval(-elapsed),
                         tokens: tokens, progress: plan.map { .init(done: $0.0, total: $0.1) }, activity: activity)
        }

        // Ends are far enough away that the time rendering takes does not matter to the layout.
        let pasta = timer("Pasta", 600, left: 452)
        let unnamed = timer(nil, 5400, left: 3783)
        let long = timer("Slow roasted shoulder of lamb with potatoes", 36_000, left: 35_999)
        let paused = ClockTimer(id: "paused", title: "Tea", duration: 240, phase: .paused(remaining: 95))
        let finished = ClockTimer(id: "finished", title: nil, duration: 300, phase: .finished(at: now))

        let claude = agent(.claudeCode, "notch", 252, tokens: 12_430, plan: (3, 7), activity: "Editing files")
        let claudeFree = agent(.claudeCode, "website", 18, tokens: 843, activity: "Reading")
        let codex = agent(.codex, "api-server", 3_905, tokens: 1_240_000, plan: (5, 6), activity: "Running a command")
        let codexFree = agent(.codex, "dotfiles", 64, tokens: 999_999)
        let waiting = agent(.claudeCode, "a-project-with-a-really-long-folder-name", 731, tokens: 48_200, plan: (1, 4), phase: .needsInput)
        let waitingCodex = agent(.codex, "dotfiles", 731, tokens: 48_200, phase: .needsInput)

        let timers = [("running", pasta), ("hours", unnamed), ("ten-hours", long), ("paused", paused), ("finished", finished)]
        let agents = [("claude-plan", claude), ("claude", claudeFree), ("codex-plan", codex), ("codex", codexFree),
                      ("claude-waiting", waiting), ("codex-waiting", waitingCodex)]
        let music = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 0)
        let pausedMusic = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 0)
        pausedMusic.togglePlayPause()
        let noArt = DemoSource(entries: DemoSource.defaultEntries(now: now), startIndex: 2)

        let notices: [(String, Notice)] = [
            ("claude-done", .agentDone(.claudeCode, took: 252)), ("codex-done", .agentDone(.codex, took: 3_905)),
            ("done-longest", .agentDone(.claudeCode, took: 3_599)),
            ("claude-needs-input", .agentNeedsInput(.claudeCode)), ("codex-needs-input", .agentNeedsInput(.codex)),
        ]
        let timerPages: [(String, [ClockTimer])] = [
            ("one", [pasta]), ("one-long", [long]), ("one-finished", [finished]), ("two", [unnamed, paused]),
            ("five", [finished, long, pasta, paused, unnamed]),
        ]
        let agentPages: [(String, [AgentSession])] = [
            ("one", [claude]), ("one-free", [claudeFree]), ("one-waiting", [waiting]), ("two", [codex, claudeFree]),
            ("three", [waiting, claude, codex]), ("five", [waiting, claude, codex, claudeFree, codexFree]),
        ]

        var items: [(name: String, size: CGSize, view: AnyView)] = []
        for (suffix, height, inset) in [("", 30, 0), ("-notch38", 38, 38)] as [(String, CGFloat, CGFloat)] {
            let compact = CGSize(width: height == 38 ? 312 : 292, height: height)
            let wide = CGSize(width: compact.width + 40, height: height)
            for (name, timer) in timers {
                items.append(("timer\(suffix)-\(name)", compact, AnyView(CompactTimerView(timer: timer, wingWidth: 56))))
            }
            for (name, agent) in agents {
                items.append(("agent\(suffix)-\(name)", compact, AnyView(CompactAgentView(session: agent, wingWidth: 56))))
            }
            for (name, notice) in notices {
                items.append(("notice\(suffix)-\(name)", wide, AnyView(NoticeView(notice: notice, wingWidth: 76))))
            }
            for (name, timers) in timerPages {
                items.append(("timer-page\(suffix)-\(name)", IslandGeometry.expandedSize, AnyView(TimerPageView(timers: timers, topInset: inset) {})))
            }
            for (name, sessions) in agentPages {
                items.append(("agent-page\(suffix)-\(name)", IslandGeometry.expandedSize, AnyView(AgentPageView(sessions: sessions, topInset: inset) { _ in })))
            }
        }

        var balls = (timers.map(\.1) + [timer(nil, 60, left: 42)]).map { AnyView(TimerBall(timer: $0, size: 30)) }
        balls += agents.map { AnyView(AgentBall(session: $0.1, count: 1, size: 30)) }
        balls += [claude, codexFree, waiting].map { AnyView(AgentBall(session: $0, count: 3, size: 30)) }
        balls.append(AnyView(AgentBall(session: claude, count: 12, size: 30)))
        balls += [music, pausedMusic, noArt].map { AnyView(MusicBall(source: $0, size: 30)) }
        let ballRow = HStack(spacing: 8) {
            ForEach(balls.indices, id: \.self) { balls[$0].background(.black).clipShape(Circle()) }
        }
        items.append(("balls", CGSize(width: balls.count * 38 + 8, height: 46),
                      AnyView(ballRow.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.35)))))
        return items
    }

    @MainActor private static func renderPNG<V: View>(view: V, size: CGSize, scale: Int) throws -> Data {
        let root = view
            .frame(width: size.width, height: size.height)
            .background(Color.black)

        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -10_000, y: -10_000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .black
        window.isOpaque = true

        let host = NSHostingView(rootView: root)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = NSRect(origin: .zero, size: size)
        host.wantsLayer = true
        window.contentView = host

        // Let SwiftUI run layout and flush geometry-driven @State (e.g. TrackTitleView overflow mask).
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        host.layoutSubtreeIfNeeded()

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width) * scale,
            pixelsHigh: Int(size.height) * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw SnapshotError.bitmapCreationFailed
        }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw SnapshotError.pngEncodingFailed
        }
        return png
    }

    private enum SnapshotError: Error {
        case bitmapCreationFailed
        case pngEncodingFailed
    }
}

private struct CompactSnapshotHost: View {
    let source: any NowPlayingSource
    let wingWidth: CGFloat
    @Namespace private var namespace

    var body: some View {
        CompactMusicView(source: source, wingWidth: wingWidth, namespace: namespace)
    }
}

private struct PlayerSnapshotHost: View {
    let source: any NowPlayingSource
    let topInset: CGFloat
    @Namespace private var namespace
    @State private var isInteracting = false

    var body: some View {
        PlayerView(
            source: source,
            topInset: topInset,
            namespace: namespace,
            isInteracting: $isInteracting
        )
    }
}
#endif
