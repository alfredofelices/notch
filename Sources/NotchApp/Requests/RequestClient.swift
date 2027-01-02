import Foundation
import NotchCore

/// One POST per connection. Leave the read source active while the user decides to catch curl exiting.
final class RequestClient: @unchecked Sendable {
    let id = UUID()
    private let queue: DispatchQueue
    private let file: FileHandle
    private let reader: DispatchSourceRead
    private var writer: DispatchSourceWrite?
    private let accepted = DispatchTime.now()
    private let timer: DispatchSourceTimer
    private var buffer = Data()
    private var length: Int?
    private var kind: AgentKind = .claudeCode
    private var waiting = false
    private let changed: @Sendable (RequestClient, AgentRequest?) -> Void
    var transcript: TranscriptWatch?

    init(fd: Int32, queue: DispatchQueue, changed: @escaping @Sendable (RequestClient, AgentRequest?) -> Void) {
        self.queue = queue
        self.changed = changed
        file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        timer = DispatchSource.makeTimerSource(queue: queue)
        reader.setCancelHandler { [file] in _ = file }
        reader.setEventHandler { [weak self] in self?.read() }
        reader.resume()
        timer.setEventHandler { [weak self] in self?.close() }
        timer.schedule(deadline: .now() + 10)
        timer.resume()
    }

    deinit { reader.cancel(); writer?.cancel(); timer.cancel() }

    private func close() {
        changed(self, nil)
    }

    private func read() {
        var bytes = [UInt8](repeating: 0, count: 65536)
        let count = recv(file.fileDescriptor, &bytes, bytes.count, 0)
        if count < 0 && (errno == EAGAIN || errno == EINTR) { return }
        guard count > 0, !waiting else { close(); return }
        buffer.append(contentsOf: bytes.prefix(count))
        if length == nil {
            guard let end = buffer.range(of: Data("\r\n\r\n".utf8)) else {
                if buffer.count > 16384 { reply(nil) }
                return
            }
            guard end.lowerBound <= 16384, let (endpoint, size) = Self.header(buffer[..<end.lowerBound]),
                  (1...8_388_608).contains(size) else { reply(nil); return }
            kind = endpoint
            length = size
            buffer.removeSubrange(..<end.upperBound)
        }
        guard let length, buffer.count >= length else { return }
        guard buffer.count == length, let request = AgentRequest(hook: buffer, kind: kind, id: id)
        else { reply(nil); return }
        buffer = Data()
        waiting = true
        // Codex only presents its own dialog after this hook exits.
        timer.setEventHandler { [weak self] in self?.reply(nil) }
        timer.schedule(deadline: accepted + (kind == .codex ? 28 : 575))
        changed(self, request)
    }

    private static func header(_ header: Data) -> (AgentKind, Int)? {
        let lines = String(decoding: header, as: UTF8.self).components(separatedBy: "\r\n")
        let kind: AgentKind
        switch lines.first {
        case "POST /claude HTTP/1.1": kind = .claudeCode
        case "POST /codex HTTP/1.1": kind = .codex
        default: return nil
        }
        var length: Int?
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, pair[0].lowercased() != "transfer-encoding" else { return nil }
            if pair[0].lowercased() == "content-length" {
                guard length == nil, let size = Int(pair[1].trimmingCharacters(in: .whitespaces)) else { return nil }
                length = size
            }
        }
        return length.map { (kind, $0) }
    }

    func reply(_ body: Data?) {
        guard writer == nil else { return }
        transcript = nil
        reader.cancel()
        buffer = Data("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: \(body?.count ?? 0)\r\nConnection: close\r\n\r\n".utf8)
        if let body { buffer.append(body) }
        timer.setEventHandler { [weak self] in self?.close() }
        timer.schedule(deadline: .now() + 5)
        let source = DispatchSource.makeWriteSource(fileDescriptor: file.fileDescriptor, queue: queue)
        source.setCancelHandler { [file] in _ = file }
        source.setEventHandler { [weak self] in self?.write() }
        writer = source
        source.resume()
        write()
    }

    private func write() {
        let sent = buffer.withUnsafeBytes { send(file.fileDescriptor, $0.baseAddress, $0.count, 0) }
        if sent < 0 && (errno == EAGAIN || errno == EINTR) { return }
        guard sent > 0, sent < buffer.count else { close(); return }
        buffer.removeFirst(sent)
    }
}
