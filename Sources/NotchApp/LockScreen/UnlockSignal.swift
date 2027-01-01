import Foundation
import notify

/// Tells when macOS accepts a password or a fingerprint: about 0.4 s before it says that the screen is unlocked.
/// Only a hint, since a fingerprint can also be accepted without opening the screen.
@MainActor final class UnlockSignal {
    private typealias LockState = @convention(c) (CFDictionary?) -> Int32

    private static let lockState: LockState? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/MobileKeyBag.framework/MobileKeyBag", RTLD_NOW),
              let symbol = dlsym(library, "MKBGetDeviceLockState") else { return nil }
        return unsafeBitCast(symbol, to: LockState.self)
    }()

    private var token: Int32?
    private var wasOpen = true

    func start(_ onAccepted: @escaping @MainActor () -> Void) {
        guard token == nil, let lockState = Self.lockState else { return }
        wasOpen = lockState(nil) == 0
        var token: Int32 = 0
        let status = notify_register_dispatch("com.apple.mobile.keybagd.lock_status", &token, .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.token != nil else { return }
                let isOpen = lockState(nil) == 0
                defer { self.wasOpen = isOpen }
                if isOpen, !self.wasOpen { onAccepted() }
            }
        }
        if status == NOTIFY_STATUS_OK { self.token = token }
    }

    func stop() {
        if let token { notify_cancel(token) }
        token = nil
    }
}
