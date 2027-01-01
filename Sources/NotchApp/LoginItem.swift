import AppKit
import ServiceManagement

/// Launch at login for the app itself. The status is read from the system every time, never cached.
@MainActor struct LoginItem {
    private var service: SMAppService { .mainApp }

    var needsApproval: Bool { service.status == .requiresApproval }

    var menuState: NSControl.StateValue {
        switch service.status {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
    }

    /// Call only from a user action: it may open System Settings or show an alert.
    func toggle() {
        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if needsApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            // Registering can throw only because the user still has to approve it.
            if needsApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                show(error)
            }
        }
    }

    private func show(_ error: any Error) {
        let alert = NSAlert()
        alert.messageText = "Could not change Launch at Login"
        alert.informativeText = error.localizedDescription
        NSApp.activate()
        alert.runModal()
    }
}
