import CoreGraphics
import Foundation
import Testing
@testable import NotchCore

private let air = ScreenMetrics(frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
                                visibleFrame: CGRect(x: 0, y: 83, width: 1440, height: 787),
                                safeAreaTop: 0, auxLeftWidth: nil, auxRightWidth: nil)

@Test func simulatedNotchMatchesMenuBar() {
    let g = IslandGeometry(screen: air)
    #expect(!g.hasPhysicalNotch)
    #expect(g.idleSize == CGSize(width: 180, height: 30))
    #expect(g.compactSize == CGSize(width: 240, height: 30))
    #expect(g.noticeSize == CGSize(width: 332, height: 30))
    #expect(g.wideCompactSize == CGSize(width: 292, height: 30))
    #expect(g.islandRect(for: g.idleSize) == CGRect(x: 630, y: 870, width: 180, height: 30))
    #expect(g.panelFrame == CGRect(x: 472, y: 710, width: 496, height: 190))
}

@Test func narrowIslandLeavesRoomForMenus() {
    let g = IslandGeometry(screen: air, drawnWidth: IslandWidth.narrow.points)
    #expect(g.idleSize.width == 100)
    #expect(g.wideCompactSize.width == 212)
}

@Test func physicalNotchUsesAuxiliaryAreas() {
    let g = IslandGeometry(screen: ScreenMetrics(frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                                 visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 944),
                                                 safeAreaTop: 38, auxLeftWidth: 656, auxRightWidth: 656), drawnWidth: 100)
    #expect(g.hasPhysicalNotch)
    #expect(g.idleSize == CGSize(width: 200, height: 38))
}

@Test func hiddenMenuBarFallsBackTo30() {
    var s = air
    s.visibleFrame = s.frame
    #expect(IslandGeometry(screen: s).idleSize.height == 30)
}

@Test func offsetDisplayUsesItsOwnOrigin() {
    var s = air
    s.frame.origin = CGPoint(x: -1440, y: 200)
    s.visibleFrame.origin = CGPoint(x: -1440, y: 283)
    #expect(IslandGeometry(screen: s).islandRect(for: CGSize(width: 180, height: 30)).origin == CGPoint(x: -810, y: 1070))
}

@Test func hitAreaIsOnlyTheIsland() {
    let g = IslandGeometry(screen: air)
    #expect(g.contains(CGPoint(x: 720, y: 900), size: g.idleSize))
    #expect(!g.contains(CGPoint(x: 600, y: 885), size: g.idleSize))
    #expect(!g.contains(CGPoint(x: 720, y: 800), size: g.idleSize))
    #expect(g.contains(CGPoint(x: 720, y: 800), size: IslandGeometry.expandedSize))
}

@Test func roundedCornersLetClicksThrough() {
    let g = IslandGeometry(screen: air)
    let size = IslandGeometry.expandedSize // 550...890 by 750...900
    #expect(!g.contains(CGPoint(x: 552, y: 752), size: size, cornerRadius: 24))
    #expect(!g.contains(CGPoint(x: 888, y: 752), size: size, cornerRadius: 24))
    #expect(g.contains(CGPoint(x: 574, y: 751), size: size, cornerRadius: 24))
    #expect(g.contains(CGPoint(x: 551, y: 774), size: size, cornerRadius: 24))
    #expect(g.contains(CGPoint(x: 551, y: 900), size: size, cornerRadius: 24))
}

@Test func clockAdvancesOnlyWhilePlayingAndClamps() {
    var t = Track(title: "A", bundleID: "x", isPlaying: true, duration: 200, elapsed: 10, timestamp: Date(timeIntervalSince1970: 1000))
    #expect(PlaybackClock.elapsed(of: t, at: Date(timeIntervalSince1970: 1005)) == 15)
    #expect(PlaybackClock.elapsed(of: t, at: Date(timeIntervalSince1970: 9999)) == 200)
    t.isPlaying = false
    #expect(PlaybackClock.elapsed(of: t, at: Date(timeIntervalSince1970: 1005)) == 10)
}

@Test func liveStreamHasNoProgress() {
    let t = Track(title: "Live", bundleID: "x", isPlaying: true, duration: 0, timestamp: .now)
    #expect(t.duration == nil)
    #expect(PlaybackClock.progress(of: t, at: .now) == nil)
}

@Test func timeLabels() {
    #expect(PlaybackClock.label(65) == "1:05")
    #expect(PlaybackClock.label(3723) == "1:02:03")
    #expect(PlaybackClock.label(.nan) == "0:00")
}
