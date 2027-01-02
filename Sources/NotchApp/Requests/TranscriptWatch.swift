import Foundation
import NotchCore

final class TranscriptWatch: @unchecked Sendable {
    private let path: String
    private let request: AgentRequest
    private let queue: DispatchQueue
    private let finished: @Sendable () -> Void
    private var source: DispatchSourceFileSystemObject?
    private var parser: RequestTranscript
    private var offset: Int64 = 0

    init(path: String, request: AgentRequest, queue: DispatchQueue, finished: @escaping @Sendable () -> Void) {
        self.path = path
        self.request = request
        self.queue = queue
        self.finished = finished
        parser = RequestTranscript(request)
    }

    deinit { source?.cancel() }

    func start() {
        source?.cancel()
        let fd = open(path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW)
        guard fd >= 0 else {
            guard errno == ENOENT else { return }
            let parent = open((path as NSString).deletingLastPathComponent, O_EVTONLY | O_DIRECTORY)
            guard parent >= 0 else { return }
            watch(FileHandle(fileDescriptor: parent, closeOnDealloc: true)) { [weak self] in self?.start() }
            if access(path, F_OK) == 0 { start() }
            return
        }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return }
        parser = RequestTranscript(request)
        offset = 0
        watch(file) { [weak self] in
            guard let self, let source else { return }
            if !source.data.intersection([.rename, .delete]).isEmpty { start() }
            else { read(file, initial: false) }
        }
        read(file, initial: true)
    }

    private func watch(_ file: FileHandle, changed: @escaping @Sendable () -> Void) {
        let events = DispatchSource.makeFileSystemObjectSource(fileDescriptor: file.fileDescriptor, eventMask: [.write, .rename, .delete], queue: queue)
        events.setCancelHandler { _ = file }
        events.setEventHandler(handler: changed)
        source = events
        events.resume()
    }

    private func read(_ file: FileHandle, initial: Bool) {
        var info = stat()
        guard fstat(file.fileDescriptor, &info) == 0 else { return }
        if info.st_size < offset { parser = RequestTranscript(request); offset = 0 }
        let start = max(offset, info.st_size - 2_097_152)
        do {
            try file.seek(toOffset: UInt64(start))
            guard var data = try file.read(upToCount: Int(info.st_size - start)), !data.isEmpty else { return }
            let skipped = start > offset
            offset = start + Int64(data.count)
            if skipped { data = data.drop(while: { $0 != 10 }).dropFirst() }
            parser.feed(data, initial: initial)
            if parser.finished { finished() }
        } catch { source?.cancel() }
    }
}
