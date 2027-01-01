import Testing
@testable import NotchCore

@Test func swipeFiresOncePerGesture() {
    var swipe = SwipeDetector()
    swipe.begin()
    #expect(swipe.move(dx: -20, dy: 0) == nil)
    #expect(swipe.move(dx: -20, dy: 2) == .forward)
    #expect(swipe.move(dx: -200, dy: 0) == nil)
    swipe.begin()
    #expect(swipe.move(dx: 40, dy: 0) == .backward)
}

@Test func verticalScrollingIsNotASwipe() {
    var swipe = SwipeDetector()
    swipe.begin()
    #expect(swipe.move(dx: 40, dy: 80) == nil)
}
