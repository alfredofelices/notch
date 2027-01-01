import AppKit
import NotchCore
import SwiftUI

/// The first-run "hello" and short setup. Sets `hasSeenWelcome` when finished or closed.
@MainActor final class WelcomeWindow {
    private let preferences: Preferences
    private var window: NSWindow?
    private var previousApp: NSRunningApplication?

    init(preferences: Preferences) { self.preferences = preferences }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // In front even when macOS does not let the app activate itself.
        window.orderFrontRegardless()
        fade(window, to: 1)
    }

    private func makeWindow() -> NSWindow {
        let window = KeyWindow(contentRect: NSRect(origin: .zero, size: WelcomeView.size),
                               styleMask: .borderless, backing: .buffered, defer: false)
        window.title = "Welcome to Notch"
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.animationBehavior = .none
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.alphaValue = 0
        window.contentView = NSHostingView(rootView: WelcomeView(preferences: preferences) { [weak self] in self?.finish() })
        window.center()
        return window
    }

    private func finish() {
        guard let window else { return }
        self.window = nil
        preferences.hasSeenWelcome = true
        window.ignoresMouseEvents = true
        fade(window, to: 0) {
            window.close()
            window.contentView = nil
        }
        returnFocus(from: window)
    }

    /// A menu bar app stays active after its last window closes, which would leave the user typing into nothing.
    private func returnFocus(from window: NSWindow) {
        defer { previousApp = nil }
        guard NSApp.isActive, let previousApp,
              !NSApp.windows.contains(where: { $0 !== window && $0.isVisible && $0.canBecomeMain }) else { return }
        NSApp.yieldActivation(to: previousApp)
        previousApp.activate()
    }

    private func fade(_ window: NSWindow, to alpha: CGFloat, then finished: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            window.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated(finished)
        }
    }
}

/// A borderless window refuses the keyboard by default.
private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
