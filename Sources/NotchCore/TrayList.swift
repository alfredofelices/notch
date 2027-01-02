import Foundation

/// A file kept in the island. Usually only a reference: the file stays where it is.
public struct TrayItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var path: String
    /// Finds the file again after it is moved or renamed.
    public var bookmark: Data?
    /// The file is Notch's own copy, because the original had no lasting place.
    public var isCopy: Bool
    /// PNG, saved so that the file need not be read again.
    public var thumbnail: Data?

    public init(id: UUID = UUID(), path: String, bookmark: Data? = nil, isCopy: Bool = false, thumbnail: Data? = nil) {
        self.id = id
        self.path = path
        self.bookmark = bookmark
        self.isCopy = isCopy
        self.thumbnail = thumbnail
    }

    public var url: URL { URL(filePath: path) }
    public var name: String { url.lastPathComponent }
}

/// The files in the tray, newest first. A file is in it once at most.
public struct TrayList: Codable, Equatable, Sendable {
    public private(set) var items: [TrayItem] = []

    public init() {}

    /// Returns the item that holds the file: the one already there, moved to the front, or the new one.
    @discardableResult public mutating func add(_ item: TrayItem) -> TrayItem {
        var kept = item
        if let index = items.firstIndex(where: { $0.path == item.path }) { kept = items.remove(at: index) }
        items.insert(kept, at: 0)
        return kept
    }

    @discardableResult public mutating func remove(_ id: TrayItem.ID) -> TrayItem? {
        items.firstIndex { $0.id == id }.map { items.remove(at: $0) }
    }

    public mutating func update(_ id: TrayItem.ID, _ change: (inout TrayItem) -> Void) {
        if let index = items.firstIndex(where: { $0.id == id }) { change(&items[index]) }
    }

    /// The tiles of a row with a limited number of places. The last place stands for everything that does not fit.
    public func row(places: Int) -> (shown: ArraySlice<TrayItem>, rest: ArraySlice<TrayItem>) {
        let count = items.count <= places ? items.count : max(0, places - 1)
        return (items.prefix(count), items.dropFirst(count))
    }

    /// Places that are emptied without the user doing it, such as the one a new screenshot is dragged from.
    public static func isTemporary(_ path: String) -> Bool {
        ["/private/var/folders/", "/var/folders/", "/private/tmp/", "/tmp/"].contains { path.hasPrefix($0) }
    }
}
