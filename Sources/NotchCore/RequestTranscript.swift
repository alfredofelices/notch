import Foundation

/// A hook has no tool_use_id. Ignore completed copies of the same call in the initial tail.
public final class RequestTranscript {
    private let lines = TranscriptLines()
    private let request: AgentRequest
    private var pending: [String] = []
    public private(set) var finished = false

    public init(_ request: AgentRequest) { self.request = request }

    public func feed(_ chunk: Data, initial: Bool = false) {
        lines.feed(chunk) { row in
            guard !finished, row["isSidechain"] as? Bool != true,
                  (row["sessionId"] as? String ?? request.sessionID) == request.sessionID,
                  let message = row["message"] as? Record else { return }
            let blocks = message["content"] as? [Record] ?? []
            let newer = timestamp(row).map { $0 > request.receivedAt } ?? !initial
            if row["type"] as? String == "user", row["isMeta"] as? Bool != true,
               row["isCompactSummary"] as? Bool != true,
               !blocks.contains(where: { $0["type"] as? String == "tool_result" }),
               let text = message["content"] as? String ?? blocks.first?["text"] as? String,
               !text.hasPrefix("[Request interrupted") {
                pending.removeAll()
                finished = newer
                return
            }
            for block in blocks {
                switch block["type"] as? String {
                case "tool_use" where initial || pending.isEmpty:
                    if block["name"] as? String == request.tool, let id = block["id"] as? String,
                       let input = block["input"] as? Record, AgentRequest.encode(input) == request.input {
                        pending.append(id)
                    }
                case "tool_result":
                    guard let id = block["tool_use_id"] as? String else { continue }
                    if pending.last == id && (!initial || newer) { finished = true }
                    pending.removeAll { $0 == id }
                default: break
                }
            }
        }
    }
}
