import Testing
@testable import NotchCore

@Suite struct IslandStateTests {
    private func expanded() -> IslandState {
        var s = IslandState()
        _ = s.handle(.clicked)
        return s
    }

    @Test func hoverOpensAfterDelay() {
        var s = IslandState()
        #expect(s.handle(.pointerEntered) == .startHoverTimer)
        #expect(!s.isExpanded)
        #expect(s.handle(.hoverElapsed) == .none)
        #expect(s.isExpanded)
    }

    @Test func skimmingNeverOpens() {
        var s = IslandState()
        _ = s.handle(.pointerEntered)
        #expect(s.handle(.pointerExited) == .cancelTimers)
        _ = s.handle(.hoverElapsed) // late timer
        #expect(s.phase == .closed)
    }

    @Test func clickOpensAtOnce() {
        var s = IslandState()
        _ = s.handle(.pointerEntered)
        #expect(s.handle(.clicked) == .cancelTimers)
        #expect(s.phase == .expanded)
    }

    @Test func returningCancelsCollapse() {
        var s = expanded()
        #expect(s.handle(.pointerExited) == .startCollapseTimer)
        #expect(s.isExpanded)
        #expect(s.handle(.pointerEntered) == .cancelTimers)
        _ = s.handle(.collapseElapsed) // late timer
        #expect(s.phase == .expanded)
    }

    @Test func collapseCloses() {
        var s = expanded()
        _ = s.handle(.pointerExited)
        _ = s.handle(.collapseElapsed)
        #expect(s.phase == .closed)
    }

    @Test func draggingOutsideKeepsItOpen() {
        var s = expanded()
        #expect(s.handle(.interactionBegan) == .none)
        #expect(s.handle(.pointerExited) == .none)
        #expect(s.handle(.collapseElapsed) == .none)
        #expect(s.phase == .expanded)
    }

    @Test func releasingOutsideStartsCollapse() {
        var s = expanded()
        _ = s.handle(.interactionBegan)
        _ = s.handle(.pointerExited)
        #expect(s.handle(.interactionEnded(pointerInside: false)) == .startCollapseTimer)
        #expect(s.phase == .collapsing)
        _ = s.handle(.collapseElapsed)
        #expect(s.phase == .closed)
    }

    @Test func releasingInsideStaysOpenAndRestoresNormalExit() {
        var s = expanded()
        _ = s.handle(.interactionBegan)
        #expect(s.handle(.interactionEnded(pointerInside: true)) == .none)
        #expect(s.phase == .expanded)
        #expect(s.handle(.pointerExited) == .startCollapseTimer)
    }

    @Test func interactionDuringCollapseReopens() {
        var s = expanded()
        _ = s.handle(.pointerExited)
        #expect(s.handle(.interactionBegan) == .cancelTimers)
        _ = s.handle(.collapseElapsed) // late timer
        #expect(s.phase == .expanded)
    }

    @Test func strayInteractionEventsChangeNothing() {
        var s = IslandState()
        #expect(s.handle(.interactionBegan) == .none)
        #expect(s.handle(.interactionEnded(pointerInside: false)) == .none)
        #expect(s == IslandState())
        var open = expanded()
        #expect(open.handle(.interactionEnded(pointerInside: false)) == .none)
        #expect(open.phase == .expanded)
    }

    @Test func lateTimersAreIgnoredInEveryOtherPhase() {
        var s = IslandState()
        #expect(s.handle(.collapseElapsed) == .none)
        #expect(s.phase == .closed)
        _ = s.handle(.pointerEntered)
        #expect(s.handle(.collapseElapsed) == .none)
        #expect(s.phase == .hovering)
        _ = s.handle(.clicked)
        _ = s.handle(.pointerExited)
        #expect(s.handle(.hoverElapsed) == .none)
        #expect(s.phase == .collapsing)
    }
}

@Test func swipingKeepsTheIslandClosed() {
    var state = IslandState()
    #expect(state.handle(.swipeBegan) == .none)
    _ = state.handle(.pointerEntered)
    #expect(state.handle(.swipeBegan) == .cancelTimers)
    #expect(state.handle(.hoverElapsed) == .none)
    #expect(state.handle(.swipeEnded(changedSong: true)) == .none)
    #expect(!state.isExpanded)
    // Leaving and coming back opens it as usual.
    _ = state.handle(.pointerExited)
    #expect(state.handle(.pointerEntered) == .startHoverTimer)
}

@Test func restingFingersOnlyDelayOpening() {
    var state = IslandState()
    _ = state.handle(.pointerEntered)
    _ = state.handle(.swipeBegan)
    #expect(state.handle(.swipeEnded(changedSong: false)) == .startHoverTimer)
    _ = state.handle(.hoverElapsed)
    #expect(state.isExpanded)
    // In the open island a swipe changes page, and opening or closing does not depend on it.
    #expect(state.handle(.swipeBegan) == .none)
    #expect(state.phase == .expanded)
}

@Test func clickOpensAHeldIsland() {
    var state = IslandState()
    _ = state.handle(.pointerEntered)
    _ = state.handle(.swipeBegan)
    #expect(state.handle(.clicked) == .cancelTimers)
    #expect(state.isExpanded)
}

@Test func requestsOpenTheIslandForAWhile() {
    var state = IslandState()
    #expect(state.handle(.requestArrived) == .startRequestTimer)
    #expect(state.isExpanded)
    _ = state.handle(.collapseElapsed)
    #expect(!state.isExpanded)
    // Pointing at it keeps it open, and the answer closes it under the pointer.
    _ = state.handle(.requestArrived)
    #expect(state.handle(.pointerEntered) == .cancelTimers)
    #expect(state.handle(.requestArrived) == .none)
    #expect(state.handle(.requestsAnswered) == .cancelTimers)
    #expect(state.phase == .closed)
}
