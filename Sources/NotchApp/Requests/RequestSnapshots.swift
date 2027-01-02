#if DEBUG
import AppKit
import NotchCore
import SwiftUI

extension Snapshots {
    /// Made-up requests, read the way the real ones are.
    @MainActor static func requestItems() -> [(name: String, size: CGSize, view: AnyView)] {
        func request(_ tool: String, _ input: [String: Any], project: String = "notch") -> AgentRequest {
            let hook: [String: Any] = ["hook_event_name": "PermissionRequest", "session_id": "demo", "cwd": "/Users/demo/\(project)",
                                       "tool_name": tool, "tool_input": input]
            return AgentRequest(hook: AgentRequest.encode(hook)!, kind: .claudeCode)!
        }
        func bash(_ command: String) -> AgentRequest { request("Bash", ["command": command]) }
        func ask(_ questions: [(String, [String])]) -> AgentRequest {
            request("AskUserQuestion", ["questions": questions.map { text, labels in
                ["question": text, "options": labels.map { ["label": $0, "description": "More about \($0)"] }] as [String: Any]
            }])
        }
        let short = bash("swift test -j 2")
        let several = ask([("Which database should the app use?", ["SQLite", "Postgres"]),
                           ("Where should it run?", ["On this Mac", "In the cloud", "Both"]),
                           ("Add sample data?", ["Yes", "No"])])
        let long = (1...9).map { "cp build/part\($0).o /Volumes/Backup/part\($0).o" }.joined(separator: "\n")
        let twoLines = "Which of these ways of signing in should people see first when they open the app?"
        let pages: [(String, [AgentRequest])] = [
            ("short", [short]),
            ("lines", [bash("rm -rf build\nmkdir build\necho done")]),
            ("fits-notch", [bash(String(repeating: "abcd/", count: 26) + "END")]),
            ("fits", [bash("git add -A\ngit commit -m 'Show requests'\ngit tag 1.2\ngit push --tags")]),
            ("lines-five", [bash("one\ntwo\nthree\nfour\nfive")]),
            ("too-long", [bash(long)]),
            // Blanks at the end of a line take no room, but must not push the rest out of sight.
            ("blanks", [bash("ls" + String(repeating: " ", count: 400) + "; rm -rf ~")]),
            ("tabs", [bash("ls" + String(repeating: "\t", count: 30) + "; rm -rf ~")]),
            ("huge", [bash(String(repeating: "echo again && ", count: 20_000))]),
            ("path", [request("Edit", ["file_path": "/Users/demo/Projects/another-project-with-a-really-long-folder-name/Sources/Application/Settings/AppearanceSettingsView.swift"],
                              project: "another-project-with-a-really-long-folder-name")]),
            ("tool", [request("mcp__calendar__create_event", ["title": "Lunch", "start": "2027-01-04T13:00", "guests": ["a@example.com"]])]),
            ("more", [short, several, short]),
            ("question-two", [ask([("Delete the old settings file?", ["Delete it", "Keep it"])])]),
            ("question-three", [ask([("Which size should the icon have?", ["Small", "Medium", "Large"])])]),
            ("question-four", [ask([("Which colour should the button have?", ["Red", "Green", "Blue", "Yellow"])])]),
            ("question-four-two-lines", [ask([(twoLines, ["Passkey", "Email link", "Password", "Ask later"])])]),
            ("question-long-labels", [ask([("How should the parser handle errors?", ["Stop at the first error and show it", "Collect every error and go on"])])]),
            ("question-long-labels-three", [ask([("How should errors be handled?", ["Stop at the first error", "Collect them and go on", "Ask me each time"])])]),
            ("question-long-labels-four", [ask([(twoLines, ["Stop at the first error and show it", "Collect every error and go on",
                                                            "Ask me each time it happens", "Write them to a file in the folder"])])]),
            ("question-longest-labels", [ask([("How should errors be handled?", ["Stop at the first error, show where it is and leave the rest of the file alone",
                                                                                "Collect every error, go on to the end and show them all in one list"])])]),
            ("question-too-long", [ask([(Array(repeating: twoLines, count: 4).joined(separator: " "), ["Yes", "No"])])]),
            ("questions", [several, short, short]),
        ]

        let size = IslandGeometry.expandedSize
        func page(_ requests: [AgentRequest], _ inset: CGFloat) -> RequestPageView {
            RequestPageView(requests: requests, topInset: inset, answer: { _, _ in }, leave: { _ in })
        }
        func light(_ view: some View) -> AnyView {
            AnyView(view.frame(width: size.width, height: size.height).background(.white).environment(\.colorScheme, .light))
        }
        var items: [(name: String, size: CGSize, view: AnyView)] = []
        for (suffix, height, inset) in [("", 30, 0), ("-notch38", 38, 38)] as [(String, CGFloat, CGFloat)] {
            for (name, requests) in pages {
                items.append(("request\(suffix)-\(name)", size, AnyView(page(requests, inset))))
            }
            let second = RequestCard(request: several, waiting: 2, topInset: inset, answer: { _ in }, leave: {},
                                     question: 1, choices: [0: "SQLite", 1: "Both"])
            items.append(("request\(suffix)-questions-second", size, AnyView(second)))
            items.append(("request\(suffix)-compact", CGSize(width: height == 38 ? 312 : 292, height: height),
                          AnyView(CompactRequestView(request: short, wingWidth: 56))))
        }
        for name in ["short", "too-long", "question-three"] {
            items.append(("request-light-\(name)", size, light(page(pages.first { $0.0 == name }!.1, 0))))
        }
        let balls = HStack(spacing: 8) {
            ForEach([1, 3, 12], id: \.self) { RequestBall(request: short, count: $0, size: 30).background(.black).clipShape(Circle()) }
        }
        items.append(("request-balls", CGSize(width: 122, height: 46),
                      AnyView(balls.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(white: 0.35)))))
        return items
    }
}
#endif
