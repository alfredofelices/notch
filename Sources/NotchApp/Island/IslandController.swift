import AppKit
import NotchCore
import SwiftUI

/// Owns one display's panel, state and timers.
@MainActor final class IslandController {
    let geometry: IslandGeometry
    private var panel: IslandPanel
    private let model = IslandModel()
    private let pointer: PointerTracker
    private let source: any NowPlayingSource
    private let system: SystemServices
    private let music: MusicPresence
    private var state = IslandState()
    private var timer: Task<Void, Never>?
    private var isClosed = false
    /// Set by a click on a ball, for the next time the island opens.
    private var requestedPage: IslandPage?
    /// A fullscreen app is showing, without the island.
    private var isAway = false
    private var requestIDs: [AgentRequest.ID] = []

    init(screen: NSScreen, source: any NowPlayingSource, system: SystemServices, music: MusicPresence) {
        self.source = source
        self.music = music
        self.system = system
        geometry = IslandGeometry(screen: ScreenMetrics(screen), drawnWidth: system.preferences.width.points)
        panel = IslandPanel(frame: geometry.panelFrame)
        pointer = PointerTracker(panel: panel)

        let host = IslandHostingView(rootView: IslandView(model: model, source: source, system: system, geometry: geometry))
        host.onPointerMoved = { [weak pointer] in pointer?.evaluate() }
        host.onSwipe = { [weak self] in self?.swipe($0) }
        host.onSwipeTouch = { [weak self] in self?.send($0) }
        host.onFilesOver = { [weak self] in self?.filesOver(at: $0, $1) ?? false }
        host.onFilesGone = { [weak self] in self?.model.drop = nil }
        host.onFilesDropped = { [model, tray = system.tray] pasteboard in
            guard model.drop?.isOverAirDrop == true else { return tray.receive(pasteboard) }
            let files = TrayService.files(in: pasteboard)
            // On the next turn, so that the app the files come from can finish its drag.
            Task { tray.airDrop(files) }
            return !files.isEmpty
        }
        panel.contentView = host
        panel.setFrame(geometry.panelFrame, display: false)
        panel.onLeftMouseDown = { [weak self] in self?.leftMouseDown(at: $0) ?? false }

        pointer.hitTest = { [geometry, model] in 
            geometry.contains($0, size: model.presentation.size(in: geometry), cornerRadius: model.presentation.bottomRadius)
        }
        pointer.ballTest = { [weak self] in self?.ball(at: $0) != nil }
        pointer.dropTest = { [weak self] in self?.acceptsFiles(at: $0) ?? false }
        pointer.onFilesEntered = { [weak self] in
            self?.requestedPage = .tray
            self?.model.keptPages.insert(.tray)
            self?.send(.clicked)
        }
        model.onOwnDrag = { [weak pointer] phase in
            if phase == .began { pointer?.releasePress() }
            pointer?.evaluate()
        }
        pointer.onChange = { [weak self] isInside in
            guard let self else { return }
            // Returning to an island that is about to close always keeps it open.
            if isInside, !state.isExpanded, !system.preferences.opensOnHover { return }
            send(isInside ? .pointerEntered : .pointerExited)
        }
        // Covers a drag gesture that was cancelled and never reported its end.
        pointer.onRelease = { [weak model] in model?.isInteracting = false }
        model.onInteractionChange = { [weak self] in self?.interactionChanged($0) }

        observe()
        panel.showsInFullscreen = showsInFullscreen
        panel.orderFrontRegardless()
        pointer.start()
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        reset()
        panel.onLeftMouseDown = nil
        panel.contentView = nil
        panel.close()
    }

    /// The pointer must not open an island that is not there.
    func spaceChanged() {
        guard !isClosed else { return }
        if !requestIDs.isEmpty, !panel.isInCurrentSpace {
            // The request goes wherever the user goes. Getting there takes a moment, so look again then.
            panel.joinFullscreen()
            panel.orderFrontRegardless()
            return
        }
        let isAway = !panel.isInCurrentSpace
        defer { pointer.evaluate() }
        guard isAway != self.isAway else { return }
        self.isAway = isAway
        if isAway {
            reset()
            updatePresentation()
        } else {
            pointer.start()
        }
    }

    /// Puts the panel back in place and catches up with a pointer that moved unseen, such as during sleep.
    func refresh() {
        guard !isClosed else { return }
        if panel.showsInFullscreen != showsInFullscreen {
            panel.showsInFullscreen = showsInFullscreen
            if !showsInFullscreen { leaveFullscreen() }
        }
        if panel.frame != geometry.panelFrame { panel.setFrame(geometry.panelFrame, display: true) }
        panel.orderFrontRegardless()
        spaceChanged()
    }

    /// A window cannot leave the fullscreen space it is in, but a new one never gets there.
    private func leaveFullscreen() {
        let replacement = IslandPanel(frame: geometry.panelFrame)
        replacement.showsInFullscreen = false
        replacement.orderFrontRegardless()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.3))
            guard let self, !isClosed, !showsInFullscreen, !replacement.isInCurrentSpace else { return replacement.close() }
            let old = panel
            let host = old.contentView
            old.contentView = nil
            replacement.contentView = host
            replacement.onLeftMouseDown = old.onLeftMouseDown
            panel = replacement
            pointer.panel = replacement
            old.onLeftMouseDown = nil
            old.close()
            spaceChanged()
        }
    }

    /// A request is worth showing over a fullscreen app too.
    private var showsInFullscreen: Bool { !system.preferences.hidesInFullscreen || !requestIDs.isEmpty }

    private func requestsChanged(to requests: [AgentRequest]) {
        let ids = requests.map(\.id)
        guard ids != requestIDs else { return }
        let hasNew = ids.contains { !requestIDs.contains($0) }
        requestIDs = ids
        if !ids.isEmpty { refresh() }
        if hasNew {
            model.keptPages.insert(.requests)
            requestedPage = .requests
            send(.requestArrived)
            if model.page != .requests, !model.isInteracting { withAnimation(IslandMotion.open) { model.page = .requests } }
        } else if ids.isEmpty {
            if model.page == .requests { send(.requestsAnswered) }
        }
        // Joining a fullscreen space takes a moment, and the island has to close before it leaves one.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.6))
            self?.refresh()
        }
    }

    private func reset() {
        pointer.stop()
        cancelTimer()
        state = IslandState()
        model.isInteracting = false
    }

    private func leftMouseDown(at point: CGPoint) -> Bool {
        pointer.pressBegan() // So an island that opens under a resting pointer counts as entered.
        if let ball = ball(at: point) {
            requestedPage = IslandPage(ball)
            send(.ballClicked)
            return true
        }
        pointer.evaluate()
        guard pointer.isInside else { return true }
        guard !state.isExpanded else { return false }
        // Consumed, so the click that opens the island cannot also press a button in it.
        send(.clicked)
        return true
    }

    private func interactionChanged(_ isInteracting: Bool) {
        send(isInteracting ? .interactionBegan : .interactionEnded(pointerInside: pointer.isInside))
    }

    private func send(_ event: IslandEvent) {
        switch state.handle(event) {
        case .none: break
        case .cancelTimers: cancelTimer()
        case .startHoverTimer: startTimer(canSwipeSongs ? IslandState.swipeableHoverDelay : IslandState.hoverDelay, then: .hoverElapsed)
        case .startRequestTimer: startTimer(IslandState.requestDelay, then: .collapseElapsed)
        case .startGraceTimer: startTimer(IslandState.graceDelay, then: .collapseElapsed)
        case .startCollapseTimer: startTimer(IslandState.collapseDelay, then: .collapseElapsed)
        }
        updatePresentation()
    }

    private func startTimer(_ delay: TimeInterval, then event: IslandEvent) {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            pointer.evaluate() // The pointer may have left or returned without an event.
            send(event)
        }
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
    }

    private var canSwipeSongs: Bool { system.preferences.swipesSongs && music.isShown && source.track != nil }

    private func swipe(_ direction: SwipeDetector.Direction) {
        guard state.isExpanded else {
            guard canSwipeSongs else { return }
            Haptics.tap(system.preferences.haptics)
            return direction == .forward ? source.next() : source.previous()
        }
        guard !model.isInteracting else { return }
        let pages = IslandPage.available(source: source, system: system, kept: model.keptPages)
        let index = (pages.firstIndex(of: model.page) ?? 0) + (direction == .forward ? 1 : -1)
        guard pages.indices.contains(index) else { return }
        Haptics.tap(system.preferences.haptics)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? IslandMotion.reduced : IslandMotion.open) {
            model.page = pages[index]
        }
    }

    /// A little larger than the island, which is a small target for a drag.
    private func acceptsFiles(at point: CGPoint) -> Bool {
        guard system.preferences.showsTray else { return false }
        let size = model.presentation.size(in: geometry)
        return geometry.islandRect(for: size).insetBy(dx: -24, dy: -14).contains(point) || geometry.contains(point, size: size)
    }

    private func filesOver(at point: CGPoint, _ pasteboard: NSPasteboard) -> Bool {
        guard system.preferences.showsTray, state.isExpanded, pointer.isInside else {
            model.drop = nil
            return false
        }
        let canAirDrop = pasteboard.availableType(from: [.fileURL]) != nil
        let drop = DropTargets(canAirDrop: canAirDrop, isOverAirDrop: canAirDrop && point.x > geometry.panelFrame.midX)
        if drop != model.drop { model.drop = drop }
        if model.page != .tray || !model.keptPages.contains(.tray) {
            model.keptPages.insert(.tray)
            withAnimation(IslandMotion.open) { model.page = .tray }
        }
        return true
    }

    /// Observation reports only the next change, and before it happens, so read again on the next turn.
    private func observe() {
        guard !isClosed else { return }
        let (notice, timer, agent, recordingSince, requests, _) = withObservationTracking {
            (system.notices.current, system.timers.timers.first, ActivityArbiter.leading(system.agents.sessions),
             system.recorder.startedAt, system.requests.requests, (system.preferences.showsBalls, music.isShown))
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        if let notice { model.notice = notice }
        if let timer, timer != model.timer { model.timer = timer }
        if let agent, agent != model.agent { model.agent = agent }
        if let request = requests.first, request != model.request { model.request = request }
        if let recordingSince { model.recordingSince = recordingSince }
        requestsChanged(to: requests)
        updatePresentation()
    }

    private var ranking: [LiveActivity] {
        // A session that asks is shown once, as its request.
        let asking = Set(system.requests.requests.map(\.sessionID))
        return ActivityArbiter.ranking(
            hasMusic: music.isShown, timers: system.timers.timers, agents: system.agents.sessions.filter { !asking.contains($0.id) },
            isRecording: system.recorder.isRecording, hasRequest: !asking.isEmpty)
    }

    private var fallbackPage: IslandPage {
        if system.preferences.showsTray, !system.tray.list.items.isEmpty { return .tray }
        return source.track == nil ? .status : .player
    }

    private func ball(at point: CGPoint) -> LiveActivity? {
        let size = model.presentation.size(in: geometry)
        return zip(model.balls, [IslandGeometry.Side.right, .left])
            .first { geometry.ballContains(point, beside: size, on: $0.1) }?.0
    }

    private func updatePresentation() {
        let ranking = ranking
        let closed: IslandPresentation = system.notices.current != nil ? .notice : ranking.first.map { .compact($0) } ?? .idle
        let next = state.isExpanded ? .expanded : closed
        let balls = state.isExpanded || !system.preferences.showsBalls ? [] : Array(ranking.dropFirst().prefix(2))
        guard next != model.presentation || balls != model.balls else { return }
        if next == .expanded, model.presentation != .expanded {
            Haptics.tap(system.preferences.haptics)
            model.page = requestedPage ?? ranking.first.map { IslandPage($0) } ?? fallbackPage
        }
        requestedPage = nil
        let grows = next.size(in: geometry).width > model.presentation.size(in: geometry).width
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        withAnimation(reduceMotion ? IslandMotion.reduced : grows ? IslandMotion.open : IslandMotion.close) {
            model.presentation = next
            model.balls = balls
            if next != .expanded { (model.keptPages, model.drop) = ([], nil) }
        }
        pointer.evaluate() // The hit area just changed under a pointer that may not move.
    }
}

extension ScreenMetrics {
    @MainActor init(_ screen: NSScreen) {
        self.init(frame: screen.frame, visibleFrame: screen.visibleFrame, safeAreaTop: screen.safeAreaInsets.top,
                  auxLeftWidth: screen.auxiliaryTopLeftArea?.width, auxRightWidth: screen.auxiliaryTopRightArea?.width)
    }
}
