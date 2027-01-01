import NotchCore
import Testing

@Test func backoffCapsAndResets() {
    var delay = RestartBackoff()
    let values = (0..<7).map { _ in delay.next() }
    #expect(values == [1, 2, 4, 8, 16, 30, 30])
    delay.reset()
    #expect(delay.next() == 1)
}
