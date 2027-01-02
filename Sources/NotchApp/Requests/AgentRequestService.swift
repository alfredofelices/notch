import Foundation
import NotchCore
import Observation

@MainActor @Observable final class AgentRequestService {
    private(set) var requests: [AgentRequest] = []
    private(set) var problem: String?
    private(set) var awaitsCodexTrust = false
    private let server: RequestServer
    private var running = false

    init(socket: URL = URL.applicationSupportDirectory.appending(path: "Notch/agents.sock"),
         settings: URL = URL.homeDirectory.appending(path: ".claude/settings.json"),
         codexHooks: URL = URL.homeDirectory.appending(path: ".codex/hooks.json"),
         defaults: UserDefaults = .standard) {
        server = RequestServer(socket: socket, settings: settings, codexHooks: codexHooks, defaults: defaults)
    }

    func start() {
        running = true
        server.start { [weak self] requests, problem, awaitsTrust in
            guard let self, running else { return }
            self.awaitsCodexTrust = awaitsTrust
            self.requests = requests
            self.problem = problem
        }
    }

    func stop() {
        running = false
        awaitsCodexTrust = false
        requests = []
        problem = nil
        server.stop()
    }

    func uninstall() {
        stop()
        server.uninstall { [weak self] problem in
            guard let self, !running else { return }
            self.problem = problem
        }
    }

    func answer(_ request: AgentRequest, with answer: AgentRequest.Answer) {
        guard let data = request.response(to: answer) else { return }
        server.reply(request.id, data)
    }

    func leave(_ request: AgentRequest) { server.reply(request.id, nil) }
}

/// The listener, clients and transcript callbacks all run on the same queue.
private final class RequestServer: @unchecked Sendable {
    typealias Publish = @MainActor @Sendable ([AgentRequest], String?, Bool) -> Void
    private let queue = DispatchQueue(label: "notch.requests", qos: .userInitiated)
    private let socket: URL
    private let claude: HookSettings
    private let codex: HookSettings
    private var awaitsTrust = false
    private let receivedKey = "NotchReceivedCodexHook"
    private var listener: RequestSocket?
    private var clients: [UUID: RequestClient] = [:]
    private var requests: [AgentRequest] = []
    private var publish: Publish?
    private var problem: String?

    init(socket: URL, settings: URL, codexHooks: URL, defaults: UserDefaults) {
        self.socket = socket
        claude = HookSettings(url: settings, hook: AgentHook(socket: socket), defaults: defaults)
        codex = HookSettings(url: codexHooks, hook: AgentHook(socket: socket, kind: .codex), defaults: defaults)
    }

    func start(_ publish: @escaping Publish) {
        queue.async { [self] in
            self.publish = publish
            problem = nil
            do {
                if listener == nil {
                    listener = try RequestSocket(url: socket, queue: queue) { [weak self] fd in
                        guard let self, self.clients.count < 24 else { close(fd); return }
                        let client = RequestClient(fd: fd, queue: self.queue) { [weak self] client, request in
                            self?.changed(client, request)
                        }
                        self.clients[client.id] = client
                    }
                }
                configure(install: true)
            } catch {
                problem = "Cannot open the agent socket."
            }
            update()
        }
    }

    func stop() {
        queue.async { [self] in
            listener = nil
            publish = nil
            for client in clients.values { client.reply(nil) }
            clients.removeAll()
            requests.removeAll()
        }
    }

    func uninstall(_ done: @escaping @MainActor @Sendable (String?) -> Void) {
        queue.async { [self] in
            configure(install: false)
            DispatchQueue.main.async { [problem] in done(problem) }
        }
    }

    private func configure(install: Bool) {
        var errors: [String] = []
        do { try claude.update(install: install) }
        catch { errors.append("Claude’s settings.json") }
        awaitsTrust = false
        do {
            if try codex.update(install: install) {
                awaitsTrust = codex.defaults.data(forKey: receivedKey) != codex.hook.definition
            }
        } catch { errors.append("Codex’s hooks.json") }
        problem = errors.isEmpty ? nil : "Cannot update " + errors.joined(separator: " or ") + "."
    }

    func reply(_ id: UUID, _ data: Data?) {
        queue.async { [self] in clients[id]?.reply(data) }
    }

    private func changed(_ client: RequestClient, _ request: AgentRequest?) {
        guard let request else {
            clients[client.id] = nil
            requests.removeAll { $0.id == client.id }
            update()
            return
        }
        if request.kind == .codex && awaitsTrust {
            codex.defaults.set(codex.hook.definition, forKey: receivedKey)
            awaitsTrust = false
        }
        guard requests.count < 12 else { client.reply(nil); return }
        requests.append(request)
        if request.kind == .claudeCode, let path = request.transcriptPath, path.hasPrefix("/") {
            client.transcript = TranscriptWatch(path: path, request: request, queue: queue) { [weak client] in
                client?.reply(nil)
            }
            client.transcript?.start()
        }
        update()
    }

    private func update() {
        DispatchQueue.main.async { [publish, requests, problem, awaitsTrust] in publish?(requests, problem, awaitsTrust) }
    }
}
