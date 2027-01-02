import NotchCore
import SwiftUI
@MainActor @Observable final class AgentRequestService {
    private(set) var requests: [AgentRequest] = []
    private(set) var problem: String?
    private(set) var awaitsCodexTrust = false
    func start() {}
    func stop() {}
    func uninstall() {}
    func answer(_ request: AgentRequest, with answer: AgentRequest.Answer) {}
    func leave(_ request: AgentRequest) {}
}
