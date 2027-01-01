import NotchCore
import Testing

@Test func onlyARecentSystemKeyCounts() {
    #expect(SystemKeyPress.isRecent(systemEventAge: 0.1, clickAges: [30, 29.9]))
    #expect(!SystemKeyPress.isRecent(systemEventAge: 5, clickAges: [30, 29.9]))
    #expect(!SystemKeyPress.isRecent(systemEventAge: 0.1, clickAges: [0.2, 0.101]))
}
