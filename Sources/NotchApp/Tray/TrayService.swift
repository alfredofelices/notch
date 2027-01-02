import AppKit
import NotchCore
import Observation
@preconcurrency import QuickLookThumbnailing

/// Keeps the files dropped on the island, also after Notch is opened again.
@MainActor @Observable final class TrayService {
    private(set) var list = TrayList()
    private(set) var missing: Set<TrayItem.ID> = []
    @ObservationIgnored private var images: [TrayItem.ID: NSImage] = [:]
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let promises = OperationQueue()

    static let acceptedTypes: [NSPasteboard.PasteboardType] =
        [.fileURL] + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    init(folder: URL = .applicationSupportDirectory.appending(path: "Notch/Tray")) {
        self.folder = folder
        if let data = try? Data(contentsOf: index), let saved = try? JSONDecoder().decode(TrayList.self, from: data) { list = saved }
    }

    private var index: URL { folder.appending(path: "tray.json") }
    /// What can be dragged out or sent now.
    var files: [URL] { list.items.filter { !missing.contains($0.id) }.map(\.url) }

    /// Only looks at the kinds of data, never at the data itself.
    static func holdsFiles(_ pasteboard: NSPasteboard) -> Bool { pasteboard.availableType(from: acceptedTypes) != nil }

    static func files(in pasteboard: NSPasteboard) -> [URL] {
        pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    func receive(_ pasteboard: NSPasteboard) -> Bool {
        let urls = Self.files(in: pasteboard)
        if !urls.isEmpty {
            // Reversed, so that the first file of the group ends up first.
            for url in urls.reversed() { add(url) }
            return true
        }
        // Mail, Photos and browsers promise a file, and write it only once it is dropped.
        let receivers = pasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver] ?? []
        for receiver in receivers {
            guard let place = try? makePlace() else { return false }
            receiver.receivePromisedFiles(atDestination: place, options: [:], operationQueue: promises) { @Sendable [weak self] url, error in
                guard error == nil else { return NSLog("A promised file did not arrive: %@", String(describing: error)) }
                Task { @MainActor in self?.keep(url, isCopy: true) }
            }
        }
        return !receivers.isEmpty
    }

    private func add(_ url: URL) {
        guard TrayList.isTemporary(url.path) else { return keep(url, isCopy: false) }
        guard let place = try? makePlace() else { return }
        Task {
            do {
                let copy = place.appending(path: url.lastPathComponent)
                try await Task.detached { try FileManager.default.copyItem(at: url, to: copy) }.value
                keep(copy, isCopy: true)
            } catch {
                NSLog("Could not keep a temporary file: %@", String(describing: error))
            }
        }
    }

    /// A folder of its own for each copy, so that names never clash.
    private func makePlace() throws -> URL {
        let place = folder.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        return place
    }

    private func keep(_ url: URL, isCopy: Bool) {
        let item = list.add(TrayItem(path: url.path, bookmark: try? url.bookmarkData(), isCopy: isCopy))
        missing.remove(item.id)
        save()
        Task { await loadThumbnail(of: item) }
    }

    /// Made once, when the file is dropped: reading it again later could make macOS ask for permission.
    private func loadThumbnail(of item: TrayItem) async {
        let request = QLThumbnailGenerator.Request(fileAt: item.url, size: CGSize(width: 48, height: 48), scale: 2,
                                                   representationTypes: .thumbnail)
        guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return }
        images[item.id] = nil
        list.update(item.id) { $0.thumbnail = png }
        save()
    }

    func image(of item: TrayItem) -> NSImage {
        if let image = images[item.id] { return image }
        let image = item.thumbnail.flatMap(NSImage.init(data:)) ?? NSWorkspace.shared.icon(forFile: item.path)
        images[item.id] = image
        return image
    }

    /// Follows files that were moved or renamed, and marks those that are gone.
    func refresh() {
        var gone: Set<TrayItem.ID> = [], moved = false
        for item in list.items where !FileManager.default.fileExists(atPath: item.path) {
            var isStale = false
            let url = item.bookmark.flatMap {
                try? URL(resolvingBookmarkData: $0, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &isStale)
            }
            if let url, FileManager.default.fileExists(atPath: url.path), !url.pathComponents.contains(".Trash") {
                list.update(item.id) { $0.path = url.path }
                moved = true
            } else {
                gone.insert(item.id)
            }
        }
        if moved { save() }
        if gone != missing { missing = gone }
    }

    func remove(_ item: TrayItem) {
        guard let item = list.remove(item.id) else { return }
        images[item.id] = nil
        missing.remove(item.id)
        save()
        // Only ever Notch's own copy, and it can still be taken back from the Trash.
        if item.isCopy { try? FileManager.default.trashItem(at: item.url, resultingItemURL: nil) }
    }

    func clear() {
        for item in list.items { remove(item) }
    }

    func open(_ item: TrayItem) { NSWorkspace.shared.open(item.url) }

    func airDrop(_ urls: [URL]) {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: urls) else { return NSSound.beep() }
        NSApp.activate() // Its window would otherwise open behind the others.
        service.perform(withItems: urls)
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(list).write(to: index, options: .atomic)
        } catch {
            NSLog("Could not save the tray: %@", String(describing: error))
        }
    }
}
