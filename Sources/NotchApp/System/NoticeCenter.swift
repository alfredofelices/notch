import NotchCore
import Observation

/// Holds the notice on show. The newest one wins.
@MainActor @Observable final class NoticeCenter {
    private(set) var current: Notice?
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var expiry: Task<Void, Never>?

    init(preferences: Preferences) { self.preferences = preferences }

    func post(_ notice: Notice) {
        guard preferences.allows(notice) else { return }
        current = notice
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(notice.duration))
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }

    /// For when the user switches off the kind on show.
    func clearIfUnwanted() {
        if let current, !preferences.allows(current) { clear() }
    }

    func clear() {
        expiry?.cancel()
        current = nil
    }
}
