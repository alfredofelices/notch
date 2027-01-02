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
struct RequestPageView: View { let requests: [AgentRequest]; let topInset: CGFloat; let answer: (AgentRequest, AgentRequest.Answer) -> Void; let leave: (AgentRequest) -> Void; var body: some View { EmptyView() } }
struct CompactRequestView: View { let request: AgentRequest; let wingWidth: CGFloat; var body: some View { EmptyView() } }
struct RequestBall: View { let request: AgentRequest; let count: Int; let size: CGFloat; var body: some View { EmptyView() } }
