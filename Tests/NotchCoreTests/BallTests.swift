import CoreGraphics
import NotchCore
import Testing

private let geometry = IslandGeometry(screen: ScreenMetrics(
    frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 83, width: 1440, height: 787),
    safeAreaTop: 0, auxLeftWidth: nil, auxRightWidth: nil))

@Test func ballsOnlyTakeTheirCircle() {
    let size = geometry.compactSize // ends at x 840, so the right ball spans 852...878
    #expect(geometry.ballContains(CGPoint(x: 865, y: 885), beside: size, on: .right))
    #expect(!geometry.ballContains(CGPoint(x: 846, y: 885), beside: size, on: .right))
    #expect(!geometry.ballContains(CGPoint(x: 853, y: 897), beside: size, on: .right))
    #expect(geometry.ballContains(CGPoint(x: 575, y: 885), beside: size, on: .left))
}

@Test func ballsFitThePanelBesideTheWidestClosedIsland() {
    let edge = geometry.ballOffset(beside: geometry.noticeSize, on: .right) + geometry.ballDiameter / 2
    #expect(edge <= geometry.panelFrame.width / 2)
}

@Test func islandOpenedFromABallWaitsForThePointer() {
    var state = IslandState()
    #expect(state.handle(.ballClicked) == .startGraceTimer)
    #expect(state.isExpanded)
    #expect(state.handle(.pointerEntered) == .cancelTimers)
    _ = state.handle(.collapseElapsed)
    #expect(state.isExpanded)

    state = IslandState()
    _ = state.handle(.ballClicked)
    _ = state.handle(.collapseElapsed)
    #expect(!state.isExpanded)
}
