import AppKit
import NotchCore
import Observation

@MainActor @Observable final class AgentMonitor {
    private(set) var sessions: [AgentSession] = []
    @ObservationIgnored private let notices: NoticeCenter
    @ObservationIgnored private var reader: AgentReader?
    @ObservationIgnored private var hosts: [String: pid_t] = [:]

    init(notices: NoticeCenter) { self.notices = notices }

    func start() {
        guard reader == nil else { return }
        let reader = AgentReader { [weak self] source, sessions, hosts, notices in
            guard let self, self.reader === source else { return }
            self.hosts = hosts
            if self.sessions != sessions { self.sessions = sessions }
            for notice in notices { self.notices.post(notice) }
        }
        self.reader = reader
        reader.start()
    }

    func stop() {
        reader?.stop()
        reader = nil
        sessions = []
        hosts = [:]
    }

    func openHost(of session: AgentSession) {
        guard var pid = hosts[session.id] else { return }
        if session.kind == .codex {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first?.activate()
            return
        }
        while pid > 1, let info = processInfo(pid) {
            pid = info.kp_eproc.e_ppid
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
                app.activate()
                return
            }
        }
    }
}

func processInfo(_ pid: pid_t) -> kinfo_proc? {
    var mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    var info = kinfo_proc()
    var size = MemoryLayout.size(ofValue: info)
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
    return info
}
