import AppKit
import NotchCore

/// Trackpad taps. They are only felt while a finger rests on the trackpad.
@MainActor enum Haptics {
    static func tap(_ strength: HapticStrength) {
        switch strength {
        case .off: break
        case .light: NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        case .strong: NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }
}

/// Taps the trackpad while a timer rings.
@MainActor final class RingingHaptics {
    private let system: SystemServices
    private var ringing: Task<Void, Never>?
    private var isClosed = false

    init(system: SystemServices) {
        self.system = system
        observe()
    }

    func close() {
        isClosed = true
        ringing?.cancel()
    }

    private func observe() {
        guard !isClosed else { return }
        let isRinging = withObservationTracking {
            system.preferences.haptics != .off && system.timers.timers.contains { if case .finished = $0.phase { true } else { false } }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
        guard isRinging else {
            ringing?.cancel()
            ringing = nil
            return
        }
        guard ringing == nil else { return }
        ringing = Task { [weak self] in
            while !Task.isCancelled, let self {
                Haptics.tap(system.preferences.haptics)
                try? await Task.sleep(for: .seconds(1.2))
            }
        }
    }
}
