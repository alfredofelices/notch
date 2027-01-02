import NotchCore
import SwiftUI

/// Draws the island at the top centre of its panel.
struct IslandView: View {
    @Bindable var model: IslandModel
    let source: any NowPlayingSource
    let system: SystemServices
    let geometry: IslandGeometry

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Namespace private var music
    @Namespace private var unmatched

    var body: some View {
        ZStack(alignment: .top) {
            if reduceMotion {
                // Stays opaque underneath, so the crossfade never lets the desktop show through the notch.
                IslandShape(topRadius: 6, bottomRadius: 10).fill(.black)
                    .frame(width: geometry.idleSize.width, height: geometry.idleSize.height)
                island.id(model.presentation).transition(.opacity)
            } else {
                island
            }
            balls
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var look: IslandLook { system.preferences.look }
    private var isGlass: Bool { (look == .glass || look == .clearGlass) && !reduceTransparency }

    private var island: some View {
        let size = model.presentation.size(in: geometry)
        let isExpanded = model.presentation == .expanded
        let shape = IslandShape(topRadius: isExpanded ? 10 : 6, bottomRadius: model.presentation.bottomRadius)
        return ZStack(alignment: .top) { content }
            .frame(width: size.width, height: size.height, alignment: .top)
            .clipShape(shape)
            .background {
                ZStack {
                    if isExpanded, isGlass { glass.transition(.opacity) }
                    shape.fill(isExpanded && look == .light ? .white : .black)
                        .opacity(isExpanded && isGlass ? 0 : 1)
                        .shadow(color: .black.opacity(isExpanded ? 0.45 : 0), radius: isExpanded ? 14 : 0, y: isExpanded ? 6 : 0)
                }
            }
    }

    /// Reaches above the screen, so that only its bottom corners show.
    private var glass: some View {
        let radius = IslandPresentation.expanded.bottomRadius
        return GlassBackground(isClear: look == .clearGlass, cornerRadius: radius)
            .overlay {
                // White text has to stay readable on a bright window.
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.black.opacity(look == .clearGlass ? 0.3 : 0.35))
            }
            .padding(.top, -radius * 2)
    }

    /// Each view keeps its final size while the shape moves around it, so text never reflows.
    @ViewBuilder private var content: some View {
        switch model.presentation {
        case .idle:
            Color.clear
        case .compact(.music):
            CompactMusicView(source: source, wingWidth: (geometry.compactSize.width - geometry.idleSize.width) / 2, namespace: music)
                .frame(width: geometry.compactSize.width, height: geometry.compactSize.height)
                .transition(.opacity)
        case .compact(.timer):
            if let timer = model.timer {
                CompactTimerView(timer: timer, wingWidth: IslandGeometry.wideWingWidth)
                    .frame(width: geometry.wideCompactSize.width, height: geometry.wideCompactSize.height)
                    .transition(.opacity)
            }
        case .compact(.agent):
            if let agent = model.agent {
                CompactAgentView(session: agent, wingWidth: IslandGeometry.wideWingWidth)
                    .frame(width: geometry.wideCompactSize.width, height: geometry.wideCompactSize.height)
                    .transition(.opacity)
            }
        case .compact(.request):
            if let request = model.request {
                CompactRequestView(request: request, wingWidth: IslandGeometry.wideWingWidth)
                    .frame(width: geometry.wideCompactSize.width, height: geometry.wideCompactSize.height)
                    .transition(.opacity)
            }
        case .compact(.recording):
            if let since = model.recordingSince {
                CompactRecordingView(startedAt: since, wingWidth: IslandGeometry.wideWingWidth)
                    .frame(width: geometry.wideCompactSize.width, height: geometry.wideCompactSize.height)
                    .transition(.opacity)
            }
        case .notice:
            if let notice = model.notice {
                NoticeView(notice: notice, wingWidth: IslandGeometry.noticeWingWidth)
                    .frame(width: geometry.noticeSize.width, height: geometry.noticeSize.height)
                    .transition(.opacity)
            }
        case .expanded:
            expanded
                .frame(width: IslandGeometry.expandedSize.width, height: IslandGeometry.expandedSize.height)
                .environment(\.colorScheme, look == .light ? .light : .dark)
                .transition(.opacity)
        }
    }

    private var balls: some View {
        let size = model.presentation.size(in: geometry)
        let diameter = geometry.ballDiameter
        return ZStack {
            ForEach(Array(zip(model.balls, [IslandGeometry.Side.right, .left])), id: \.0) { activity, side in
                ball(activity, size: diameter)
                    .frame(width: diameter, height: diameter)
                    .background(.black)
                    .clipShape(Circle())
                    // Grows out of the island's edge.
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity)
                        .combined(with: .offset(x: (side == .left ? 1 : -1) * (IslandGeometry.ballGap + diameter))))
                    .offset(x: geometry.ballOffset(beside: size, on: side))
                    // With Reduce Motion a ball that moves fades out and in instead.
                    .id(reduceMotion ? geometry.ballOffset(beside: size, on: side) : 0)
            }
        }
        .frame(height: geometry.idleSize.height)
    }

    @ViewBuilder private func ball(_ activity: LiveActivity, size: CGFloat) -> some View {
        switch activity {
        case .music: MusicBall(source: source, size: size)
        case .timer: if let timer = model.timer { TimerBall(timer: timer, size: size) }
        case .agent: if let agent = model.agent { AgentBall(session: agent, count: system.agents.sessions.count, size: size) }
        case .request: if let request = model.request { RequestBall(request: request, count: system.requests.requests.count, size: size) }
        case .recording: RecordingDot().frame(width: size * 0.4, height: size * 0.4).accessibilityLabel("Recording")
        }
    }

    private var topInset: CGFloat { geometry.hasPhysicalNotch ? geometry.idleSize.height : 0 }

    private var expanded: some View {
        let pages = IslandPage.available(source: source, system: system, isDropTarget: model.isDropTarget)
        let current = pages.contains(model.page) ? model.page : pages[0]
        let size = IslandGeometry.expandedSize
        return Group {
            if reduceMotion {
                ZStack { page(current).id(current).transition(.opacity) }
            } else {
                // Side by side like cards, so each page comes from the side its dot is on.
                HStack(spacing: 0) {
                    ForEach(pages, id: \.self) { item in
                        page(item)
                            .frame(width: size.width, height: size.height)
                            .opacity(item == current ? 1 : 0)
                            .allowsHitTesting(item == current)
                            .accessibilityHidden(item != current)
                    }
                }
                .offset(x: -CGFloat(pages.firstIndex(of: current) ?? 0) * size.width)
                .frame(width: size.width, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.onOwnDrag) { model.onOwnDrag($0) }
        .onChange(of: pages) { if !pages.contains(model.page) { model.page = pages[0] } }
        .task(id: [current.hashValue, system.recorder.isRecording ? 1 : 0]) { await follow(current) }
        .onChange(of: current, initial: true) { if current == .status { system.weather.refreshIfStale() } }
        .overlay(alignment: .bottom) {
            if pages.count > 1 { PageDots(pages: pages, current: current) { model.page = $0 } }
        }
    }

    @ViewBuilder private func page(_ page: IslandPage) -> some View {
        switch page {
        case .requests:
            RequestPageView(requests: system.requests.requests, topInset: topInset,
                            answer: { system.requests.answer($0, with: $1) }, leave: { system.requests.leave($0) })
        case .player: player
        case .timers: TimerPageView(timers: system.timers.timers, topInset: topInset) { Self.openClock() }
        case .agents: AgentPageView(sessions: system.agents.sessions, topInset: topInset) { system.agents.openHost(of: $0) }
        case .tray: TrayPageView(tray: system.tray, drop: model.drop, topInset: topInset)
        case .recorder: recorder
        case .usage: UsagePageView(week: system.usage.week, topInset: topInset)
        case .mac: MacPageView(processor: system.mac.processor, memory: system.mac.memory, disk: system.mac.disk, topInset: topInset)
        case .status: status
        }
    }

    /// Measures only what is on screen, and for as long as it is.
    private func follow(_ page: IslandPage) async {
        switch page {
        case .tray: system.tray.refresh()
        case .recorder:
            await system.recorder.reload()
            while !Task.isCancelled, system.recorder.isRecording {
                system.recorder.measure()
                try? await Task.sleep(for: .milliseconds(80))
            }
        case .usage:
            while !Task.isCancelled {
                await system.usage.refresh()
                try? await Task.sleep(for: .seconds(15))
            }
        case .mac:
            system.mac.forgetProcessor()
            system.mac.refresh()
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                system.mac.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        default: break
        }
    }

    private static func openClock() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.clock") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    @ViewBuilder private var player: some View {
        if source.track != nil {
            // With Reduce Motion the artwork must not fly between the two views, so it gets no partner.
            PlayerView(source: source, topInset: topInset, namespace: reduceMotion ? unmatched : music, isInteracting: $model.isInteracting)
        } else {
            Text("Music access unavailable")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.ink.opacity(0.55))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, topInset)
        }
    }

    private var recorder: some View {
        let recorder = system.recorder
        return RecorderPageView(
            content: .init(startedAt: recorder.startedAt, levels: recorder.levels, recordings: recorder.recordings,
                           playing: recorder.playing, problem: recorder.problem, isDenied: recorder.isDenied),
            topInset: topInset, toggle: recorder.toggle, play: recorder.togglePlaying, delete: recorder.delete,
            showFolder: recorder.showFolder, openPrivacySettings: recorder.openPrivacySettings)
    }

    private var status: some View {
        StatusPageView(battery: system.power.battery, weather: system.weather.report, hasCity: system.weather.city != nil,
                       isWeatherUnavailable: system.weather.isUnavailable, topInset: topInset)
    }
}

private struct PageDots: View {
    let pages: [IslandPage]
    let current: IslandPage
    let select: (IslandPage) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(pages, id: \.self) { dot($0) }
        }
    }

    private func dot(_ target: IslandPage) -> some View {
        let label = switch target {
        case .requests: "Waiting for your answer"
        case .player: "Player"
        case .timers: "Timers"
        case .agents: "Coding assistants"
        case .tray: "Files"
        case .recorder: "Voice recorder"
        case .usage: "Token usage"
        case .mac: "This Mac"
        case .status: "Weather and battery"
        }
        return Button {
            withAnimation(reduceMotion ? IslandMotion.reduced : IslandMotion.open) { select(target) }
        } label: {
            Circle().fill(.ink.opacity(target == current ? 0.8 : 0.25))
                .frame(width: 4, height: 4)
                .frame(width: 16, height: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(target == current ? .isSelected : [])
    }
}
