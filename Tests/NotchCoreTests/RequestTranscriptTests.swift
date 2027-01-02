import Foundation
@testable import NotchCore
import Testing

private func transcript() throws -> RequestTranscript {
    let hook = #"{"hook_event_name":"PermissionRequest","session_id":"s","tool_name":"Bash","tool_input":{"x":2,"command":"test"}}"#
    let request = try #require(AgentRequest(hook: Data(hook.utf8), kind: .claudeCode, receivedAt: Date(timeIntervalSince1970: 1)))
    return RequestTranscript(request)
}

private let use = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"a","name":"Bash","input":{"command":"test","x":2}}]}}"# + "\n"
private let result = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"a"}]}}"# + "\n"
private let prompt = #"{"type":"user","message":{"content":"hello"}}"# + "\n"

@Test func ignoreOldResultsAndFollowPartialLines() throws {
    let parser = try transcript()
    let text = use + result + use.replacingOccurrences(of: #""a""#, with: #""b""#)
    parser.feed(Data(text.dropLast(5).utf8), initial: true)
    parser.feed(Data((text.suffix(5) + result).utf8))
    #expect(!parser.finished)
    let current = result.replacingOccurrences(of: #""a""#, with: #""b""#)
    parser.feed(Data(current.dropLast().utf8))
    #expect(!parser.finished)
    parser.feed(Data([10]))
    #expect(parser.finished)
}

@Test func matchOnlySameToolAndInput() throws {
    let parser = try transcript()
    for other in [use.replacingOccurrences(of: "Bash", with: "Read"), use.replacingOccurrences(of: "test", with: "other"),
                  use.replacingOccurrences(of: #""type":"assistant""#, with: #""isSidechain":true,"type":"assistant""#)] {
        parser.feed(Data((other + result).utf8))
        #expect(!parser.finished)
    }
    parser.feed(Data((use + result).utf8))
    #expect(parser.finished)
}

@Test func newPromptWithdrawsUnmatchedRequest() throws {
    let parser = try transcript()
    parser.feed(Data(prompt.utf8), initial: true)
    for extra in [#""sessionId":"another""#, #""isMeta":true"#, #""isCompactSummary":true"#, #""isSidechain":true"#,
                  #""timestamp":"1970-01-01T00:00:00Z""#] {
        parser.feed(Data(("{\(extra)," + prompt.dropFirst()).utf8))
        #expect(!parser.finished)
    }
    parser.feed(Data(prompt.utf8))
    #expect(parser.finished)
}

@Test func resultRacingInitialRead() throws {
    let parser = try transcript()
    let recent = #"{"timestamp":"1970-01-01T00:00:02.000Z","# + result.dropFirst()
    parser.feed(Data((use + recent).utf8), initial: true)
    #expect(parser.finished)
}
