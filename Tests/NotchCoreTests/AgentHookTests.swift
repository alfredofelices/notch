import Foundation
@testable import NotchCore
import Testing

private let home = URL(filePath: "/Users/test")
private let hook = AgentHook(socket: home.appending(path: "Library/Application Support/Notch/agents.sock"), home: home)

private func groups(_ data: Data) throws -> [Record] {
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? Record)
    let events = try #require(root["hooks"] as? Record)
    return try #require(events["PermissionRequest"] as? [Record])
}

@Test(arguments: [
    "{}", #"{"hooks":{}}"#, #"{"hooks":{"PermissionRequest":[]}}"#,
    #"{"z":true,"a":{"b":"{}"},"hooks":{"Stop":[{"hooks":[]}]}}"#,
    #"{"hooks":{"PermissionRequest":[{"matcher":"Read","hooks":[{"type":"command","command":"other"}]}]}}"#
])
func installAndRemoveHook(_ source: String) throws {
    let original = Data(source.utf8)
    let result = try hook.updating(original, install: true)
    #expect(try hook.updating(result, install: true) == result)
    #expect(try hook.updating(result, install: false, original: original) == original)
    #expect(try hook.updating(original, install: false) == original)
    let group = try #require(try groups(result).last)
    #expect(group["matcher"] as? String == "*")
    let entry = try #require((group["hooks"] as? [Record])?.first)
    #expect(entry["type"] as? String == "command")
    #expect(entry["timeout"] as? Int == 600)
    #expect(entry["command"] as? String == #"/usr/bin/curl -s -m 590 -H Expect: --unix-socket "$HOME/Library/Application Support/Notch/agents.sock" --data-binary @- http://notch/claude || true"#)
}

@Test(arguments: [
    "", "[]", "{", "null", #"{"hooks":null}"#, #"{"hooks":[]}"#, #"{"hooks":{"PermissionRequest":{}}}"#,
    #"{"hooks":{"PermissionRequest":[false]}}"#, #"{"hooks":{"PermissionRequest":[{}]}}"#,
    #"{"hooks":{"PermissionRequest":[{"matcher":1,"hooks":[]}]}}"#,
    #"{"hooks":{"PermissionRequest":[{"hooks":[{"type":"command","command":null}]}]}}"#
])
func invalidSettingsAreRejected(_ source: String) {
    for install in [true, false] {
        #expect(throws: (any Error).self) { try hook.updating(Data(source.utf8), install: install) }
    }
}

@Test func hookInsertionKeepsKeyOrder() throws {
    for source in [#"{ "z" : 42, "a" : true }"#, #"{"hooks": { "z" : [], "a" : [] }}"#] {
        let updated = try hook.updating(Data(source.utf8), install: true)
        #expect(String(decoding: updated, as: UTF8.self).contains(source.drop(while: { $0 != "z" })))
    }
}

@Test func repairOnlyOurCommandInMixedGroups() throws {
    let old = "curl --unix-socket '/Users/test/Library/Application Support/Notch/agents.sock' localhost"
    let other = old.replacingOccurrences(of: ".sock", with: ".sock2")
    let group: Record = ["matcher": "Bash", "hooks": [old, other, old].map { ["type": "command", "command": $0] }]
    let data = try JSONSerialization.data(withJSONObject: ["hooks": ["PermissionRequest": [group]]])
    let repaired = try hook.updating(data, install: true)
    #expect(try groups(repaired).count == 2)
    let removed = try hook.updating(repaired, install: false)
    let kept = try groups(removed)
    #expect(kept.count == 1)
    #expect(kept.first?["matcher"] as? String == "Bash")
    #expect(kept.first?["hooks"] as? [[String: String]] == [["type": "command", "command": other]])
}

@Test func uninstallPreservesLaterEdits() throws {
    let original = Data(#"{"hooks":{},"model":"first"}"#.utf8)
    let added = try hook.updating(original, install: true)
    let edited = String(decoding: added, as: UTF8.self).replacingOccurrences(of: "first", with: "second")
    let removed = try hook.updating(Data(edited.utf8), install: false, original: original)
    let value = try #require(try JSONSerialization.jsonObject(with: removed) as? Record)
    #expect(value["model"] as? String == "second")
    #expect((value["hooks"] as? Record)?.isEmpty == true)
}

@Test func codexHookDefinitionIsStable() throws {
    let codex = AgentHook(socket: home.appending(path: "Library/Application Support/Notch/agents.sock"), kind: .codex, home: home)
    let installed = try codex.updating(Data("{}".utf8), install: true)
    let group = try #require(try groups(installed).first)
    #expect(AgentRequest.encode(group) == codex.definition)
    #expect(codex.definition != hook.definition)
    #expect(group["matcher"] as? String == "*")
    let entry = try #require((group["hooks"] as? [Record])?.first)
    #expect(entry["timeout"] as? Int == 35)
    #expect(entry["command"] as? String == #"/usr/bin/curl -s -m 30 -H Expect: --unix-socket "$HOME/Library/Application Support/Notch/agents.sock" --data-binary @- http://notch/codex || true"#)
    #expect(try codex.updating(installed, install: true) == installed)
}
