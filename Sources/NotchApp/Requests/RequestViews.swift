import NotchCore
import SwiftUI

/// Answers a coding assistant. Fills `IslandGeometry.expandedSize`; page dots cover the bottom 12 points.
struct RequestPageView: View {
    /// Oldest first. Empty while the page fades out.
    let requests: [AgentRequest]
    let topInset: CGFloat
    let answer: (AgentRequest, AgentRequest.Answer) -> Void
    /// Closes the request here, to answer it in the assistant's own window.
    let leave: (AgentRequest) -> Void

    /// What the page keeps showing while it fades out.
    @State private var last: AgentRequest?

    var body: some View {
        ZStack {
            if let request = requests.first ?? last {
                RequestCard(request: request, waiting: requests.count - 1, topInset: topInset,
                            answer: { answer(request, $0) }, leave: { leave(request) })
                    .id(request.id)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(!requests.isEmpty)
        .accessibilityHidden(requests.isEmpty)
        .onChange(of: requests.first, initial: true) { if let first = requests.first { last = first } }
    }
}

/// One request. Its identity is the request's, so a new one starts from scratch.
struct RequestCard: View {
    let request: AgentRequest
    /// How many more wait behind this one.
    let waiting: Int
    let topInset: CGFloat
    let answer: (AgentRequest.Answer) -> Void
    let leave: () -> Void

    @State var question = 0
    /// By the index of the question.
    @State var choices: [Int: String] = [:]
    @State private var shownAt: ContinuousClock.Instant?
    @State private var isAnswered = false

    private var isTight: Bool { topInset > 0 }
    private var leaveTitle: String { "Answer in \(request.kind.name)" }

    var body: some View {
        VStack(spacing: isTight ? 4 : 6) {
            header
            Group {
                switch request.content {
                case .permission(let permission): self.permission(permission.text)
                case .questions(let questions): self.question(questions[question], of: questions)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .opacity(isAnswered ? 0.5 : 1)
        .padding(.top, isTight ? topInset + 1 : 10)
        .padding(.bottom, isTight ? 13 : 14)
        .padding(.horizontal, 14)
        // Another question brings other buttons under the pointer, just like another request.
        .onChange(of: question, initial: true) { shownAt = .now }
    }

    /// Ignores clicks that were meant for what was here a moment ago.
    private func act(_ action: () -> Void) {
        guard !isAnswered, let shownAt, shownAt.duration(to: .now) >= .milliseconds(500) else { return }
        action()
    }

    private func finish(_ action: () -> Void) {
        act {
            isAnswered = true
            action()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                AgentBadge(session: request.session, size: 16)
                Text(request.session.project)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.ink)
                    .truncationMode(.middle)
                if case .permission(let permission) = request.content {
                    note(permission.action, opacity: 0.6).layoutPriority(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenHeader)
            if case .questions(let questions) = request.content, questions.count > 1 {
                HStack(spacing: 0) {
                    if question > 0 {
                        iconButton("chevron.left", "Previous question") { act { question -= 1 } }
                    }
                    note("\(question + 1) of \(questions.count)", opacity: 0.6)
                }
                .layoutPriority(1)
            }
            Spacer(minLength: 0)
            if waiting > 0 {
                note("+\(waiting) more", opacity: 0.45).layoutPriority(1).accessibilityLabel("\(waiting) more waiting")
            }
            if case .questions = request.content {
                iconButton("arrow.up.forward.app", leaveTitle) { finish(leave) }.padding(.trailing, -5)
            }
        }
        .lineLimit(1)
        .frame(height: 16)
    }

    private var spokenHeader: String {
        guard case .permission(let permission) = request.content else { return request.session.spokenStatus }
        return "\(request.session.spokenStatus). \(permission.action)"
    }

    private func note(_ text: String, opacity: Double) -> some View {
        Text(text).font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.ink.opacity(opacity))
    }

    private func iconButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.ink.opacity(0.6))
                .frame(width: 24, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    // MARK: Permission

    /// Only offers to allow what is on screen to the last character, so the layout itself decides.
    private func permission(_ text: String) -> some View {
        ViewThatFits(in: .vertical) {
            // No text this long fits, and measuring a huge one would block the app.
            if text.utf8.count < 4000 {
                ForEach([13, 11.5, 10.5, 10], id: \.self) { size in
                    VStack(spacing: 0) {
                        code(text, size: size).fixedSize(horizontal: false, vertical: true)
                            .frame(maxHeight: .infinity)
                            .modifier(CodeBox(isTight: isTight))
                        permissionButtons
                    }
                }
            }
            VStack(spacing: 0) {
                code(String(text.prefix(1000)), size: 10.5)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .accessibilityLabel(text)
                    .modifier(CodeBox(isTight: isTight))
                HStack(spacing: 6) {
                    tooLong
                    Button("Deny") { finish { answer(.deny) } }.frame(width: 72)
                    answerThere
                }
                .buttonStyle(RequestButtonStyle())
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func code(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, design: .monospaced))
            .foregroundStyle(.ink.opacity(0.9))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var permissionButtons: some View {
        HStack(spacing: 6) {
            Button { finish(leave) } label: { Image(systemName: "arrow.up.forward.app") }
                .frame(width: 34)
                .help(leaveTitle)
                .accessibilityLabel(leaveTitle)
            Button("Deny") { finish { answer(.deny) } }
            Button("Allow") { finish { answer(.allow) } }.buttonStyle(RequestButtonStyle(isProminent: true))
        }
        .buttonStyle(RequestButtonStyle())
        .fixedSize(horizontal: false, vertical: true)
    }

    private var tooLong: some View {
        Text("Too long to show here")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(ActivityColor.amberText)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var answerThere: some View {
        Button("Answer there") { finish(leave) }
            .buttonStyle(RequestButtonStyle(isProminent: true))
            .frame(width: 104)
            .help(leaveTitle)
            .accessibilityHint(leaveTitle)
    }

    // MARK: Questions

    private func question(_ item: AgentRequest.Question, of all: [AgentRequest.Question]) -> some View {
        let isLong = item.text.utf8.count + item.options.reduce(0) { $0 + $1.label.utf8.count } >= 4000
        let columns = item.options.count == 4 ? 2 : item.options.count
        return ViewThatFits(in: .vertical) {
            if !isLong {
                choice(item, of: all, size: 13, columns: columns)
                choice(item, of: all, size: 12, columns: columns)
                // Four in a row only below a real notch, where two rows leave no room for a question of two lines.
                if item.options.count < 4 {
                    choice(item, of: all, size: 12, columns: 1)
                } else if isTight {
                    choice(item, of: all, size: 12, columns: 4)
                }
            }
            VStack(spacing: 6) {
                questionText(String(item.text.prefix(1000)), size: 13)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .help(item.text)
                    .accessibilityLabel(item.text)
                HStack(spacing: 6) {
                    tooLong
                    answerThere
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func choice(_ item: AgentRequest.Question, of all: [AgentRequest.Question], size: CGFloat, columns: Int) -> some View {
        VStack(spacing: 0) {
            questionText(item.text, size: size)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: .infinity)
                .help(item.text)
            Grid(horizontalSpacing: 5, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: item.options.count, by: columns)), id: \.self) { start in
                    GridRow {
                        ForEach(item.options[start..<min(start + columns, item.options.count)], id: \.label) { option in
                            optionButton(option, of: all, size: size - 1)
                        }
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 4)
        }
    }

    private func questionText(_ text: String, size: CGFloat) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func optionButton(_ option: AgentRequest.Question.Option, of all: [AgentRequest.Question], size: CGFloat) -> some View {
        let isChosen = choices[question] == option.label
        return Button { choose(option.label, of: all.count) } label: {
            Text(verbatim: option.label).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(RequestButtonStyle(isSelected: isChosen, size: size))
        .help(option.detail.isEmpty ? option.label : option.detail)
        .accessibilityHint(option.detail)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choose(_ label: String, of count: Int) {
        act {
            choices[question] = label
            if question + 1 < count {
                question += 1
            } else {
                isAnswered = true
                answer(.choices((0..<count).compactMap { choices[$0] }))
            }
        }
    }
}

private struct CodeBox: ViewModifier {
    let isTight: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 8)
            .padding(.vertical, isTight ? 3 : 4)
            .background(.ink.opacity(0.07), in: .rect(cornerRadius: 8, style: .continuous))
            .padding(.bottom, isTight ? 4 : 6)
    }
}

private struct RequestButtonStyle: ButtonStyle {
    var isProminent = false
    var isSelected = false
    var size: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let fill = isProminent ? 0.92 : isSelected ? 0.26 : 0.12
        configuration.label
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(isProminent ? Color(nsColor: .inkShadow) : .ink.opacity(0.9))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: 24, maxHeight: .infinity)
            .background(.ink.opacity(configuration.isPressed ? fill + (isProminent ? -0.2 : 0.1) : fill), in: shape)
            .contentShape(shape)
    }
}

private extension AgentRequest {
    /// The assistant as it is shown elsewhere, without anything of what it asks.
    var session: AgentSession {
        AgentSession(id: sessionID, kind: kind, project: project.isEmpty ? kind.name : project, phase: .needsInput,
                     startedAt: receivedAt, tokens: 0)
    }
}

/// Closed island while an assistant waits for an answer. Never tells what it asks.
struct CompactRequestView: View {
    let request: AgentRequest
    let wingWidth: CGFloat

    var body: some View { CompactAgentView(session: request.session, wingWidth: wingWidth) }
}

/// Content of a ball beside the island. The caller draws the black circle, `size` points wide, and clips to it.
struct RequestBall: View {
    let request: AgentRequest
    /// How many requests wait in all.
    let count: Int
    let size: CGFloat

    var body: some View {
        AgentBadge(session: request.session, size: size * 0.8, count: count)
            .frame(width: size, height: size)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(count > 1 ? "\(request.session.spokenStatus). \(count) requests" : request.session.spokenStatus)
    }
}
