import Foundation
@testable import NotchCore
import Testing

private func request(_ tool: String, _ input: [String: Any], event: String = "PermissionRequest") throws -> AgentRequest? {
    let hook: [String: Any] = ["hook_event_name": event, "session_id": "s", "cwd": "/a/notch", "transcript_path": "/t.jsonl",
                               "tool_name": tool, "tool_input": input]
    return AgentRequest(hook: try JSONSerialization.data(withJSONObject: hook), kind: .claudeCode)
}

private func decision(_ data: Data?) throws -> [String: Any] {
    let data = try #require(data)
    let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let output = try #require(root["hookSpecificOutput"] as? [String: Any])
    #expect(output["hookEventName"] as? String == "PermissionRequest")
    return try #require(output["decision"] as? [String: Any])
}

private func question(_ text: String, _ labels: [String], multi: Bool = false) -> [String: Any] {
    ["question": text, "multiSelect": multi, "options": labels.map { ["label": $0, "description": ""] }]
}

@Test func permissionsShowExactlyWhatWouldHappen() throws {
    let bash = try #require(try request("Bash", ["command": "rm -rf build\necho done", "description": "Clean"]))
    #expect(bash.content == .permission(.init(action: "Run a command", text: "rm -rf build\necho done")))
    #expect(bash.project == "notch")
    #expect(try decision(bash.response(to: .allow)) as NSDictionary == ["behavior": "allow"])
    #expect(try decision(bash.response(to: .deny))["behavior"] as? String == "deny")
    #expect(bash.response(to: .choices(["x"])) == nil)
    let other = try #require(try request("mcp__mail__send", ["to": "a@b.c"]))
    #expect(other.content == .permission(.init(action: "Use a tool", text: #"mcp__mail__send {"to":"a@b.c"}"#)))
}

@Test func hiddenCharactersAreSpelledOut() throws {
    let sly = try #require(try request("Bash", ["command": "ls \u{202E}txt\u{200B}\u{1B}[8m\té"]))
    #expect(sly.content == .permission(.init(action: "Run a command", text: "ls \\u{202e}txt\\u{200b}\\u{1b}[8m\té")))
}

@Test func questionsAreAnsweredByLabel() throws {
    let ask = try #require(try request("AskUserQuestion", ["questions": [question("Colour?", ["Red", "Blue"]), question("Size?", ["S", "L"])]]))
    #expect(ask.response(to: .allow) == nil)
    #expect(ask.response(to: .choices(["Blue"])) == nil)
    #expect(ask.response(to: .choices(["Blue", "XL"])) == nil)
    let input = try #require(try decision(ask.response(to: .choices(["Blue", "S"])))["updatedInput"] as? [String: Any])
    #expect(input["answers"] as? [String: String] == ["Colour?": "Blue", "Size?": "S"])
    #expect((input["questions"] as? [Any])?.count == 2)
}

@Test func whatTheIslandCannotAnswerIsLeftAlone() throws {
    #expect(try request("AskUserQuestion", ["questions": [question("Which?", ["A", "B"], multi: true)]]) == nil)
    #expect(try request("AskUserQuestion", ["questions": [question("Same?", ["A", "A"])]]) == nil)
    #expect(try request("ExitPlanMode", ["plan": "x"]) == nil)
    #expect(try request("Bash", ["command": 3]) == nil)
    #expect(try request("Bash", ["command": "ls"], event: "PreToolUse") == nil)
    #expect(AgentRequest(hook: Data("nonsense".utf8), kind: .claudeCode) == nil)
}

@Test func patchesNameTheirFiles() throws {
    let patch = "*** Begin Patch\n*** Update File: a.swift\n@@\n-x\n+y\n*** Delete File: b c.txt\n*** End Patch"
    #expect(try request("apply_patch", ["command": patch])?.content == .permission(.init(action: "Edit files", text: "Update a.swift\nDelete b c.txt\n(changes not shown)")))
    #expect(try request("apply_patch", ["command": "nonsense"]) == nil)
}

@Test func nothingIsAllowedUnseen() throws {
    let free = try #require(try request("Bash", ["command": "ls", "description": "List", "dangerouslyDisableSandbox": true]))
    #expect(free.content == .permission(.init(action: "Run a command", text: "ls\n{\"dangerouslyDisableSandbox\":true}")))
    let plain = try #require(try request("Bash", ["command": "ls", "dangerouslyDisableSandbox": false, "timeout": 5]))
    #expect(plain.content == .permission(.init(action: "Run a command", text: "ls")))
    let edit = try #require(try request("Edit", ["file_path": "/a/b.swift", "old_string": "x", "new_string": "y"]))
    #expect(edit.content == .permission(.init(action: "Edit a file", text: "/a/b.swift\n(changes not shown)")))
}
