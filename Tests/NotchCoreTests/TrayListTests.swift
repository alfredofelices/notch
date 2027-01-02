import Foundation
import NotchCore
import Testing

@Test func trayKeepsAFileOnceNewestFirst() {
    var list = TrayList()
    let first = list.add(TrayItem(path: "/a/one.txt"))
    list.add(TrayItem(path: "/a/two.txt"))
    let again = list.add(TrayItem(path: "/a/one.txt"))
    #expect(again.id == first.id)
    #expect(list.items.map(\.name) == ["one.txt", "two.txt"])
    #expect(list.remove(first.id)?.path == "/a/one.txt")
    #expect(list.remove(first.id) == nil)
    #expect(list.items.map(\.name) == ["two.txt"])
}

@Test func lastPlaceStandsForTheRest() {
    var list = TrayList()
    for i in 1...5 { list.add(TrayItem(path: "/a/\(i)")) }
    #expect(list.row(places: 5).shown.count == 5)
    #expect(list.row(places: 5).rest.isEmpty)
    list.add(TrayItem(path: "/a/6"))
    #expect(list.row(places: 5).shown.map(\.name) == ["6", "5", "4", "3"])
    #expect(list.row(places: 5).rest.map(\.name) == ["2", "1"])
}

@Test func traySurvivesSaving() throws {
    var list = TrayList()
    list.add(TrayItem(path: "/a/foto ñ.png", bookmark: Data([1]), isCopy: true, thumbnail: Data([2])))
    #expect(try JSONDecoder().decode(TrayList.self, from: JSONEncoder().encode(list)) == list)
}

@Test func temporaryPlaces() {
    #expect(TrayList.isTemporary("/var/folders/ab/T/TemporaryItems/shot.png"))
    #expect(!TrayList.isTemporary("/Users/me/Desktop/shot.png"))
}
