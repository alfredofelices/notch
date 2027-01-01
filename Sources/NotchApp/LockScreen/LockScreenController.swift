import AppKit
import NotchCore
import Observation
import SwiftUI

/// Shows the player and widgets while the screen is locked. Its windows exist only then.
@MainActor final class LockScreenController: NSObject {
    private let source: any NowPlayingSource
    private let system: SystemServices
    private let lyrics: LyricsService
    private var space: LockSpace?
    private var panels: [NSPanel] = []
    private let unlockSignal = UnlockSignal()
    private var comeBack: Task<Void, Never>?
    private var isLocked = false

    /// Shares of the screen height, clear of the clock above and the password field below.
    private static let playerBottom: CGFloat = 0.24
    private static let widgetsTop: CGFloat = 0.29

    init(source: any NowPlayingSource, system: SystemServices) {
        self.source = source
        self.system = system
        lyrics = LyricsService(source: source)
        super.init()
        // Delivered at once: the default may wait, as this app is never the active one.
        for (name, action) in [("screenIsLocked", #selector(screenLocked)), ("screenLockUIIsShown", #selector(screenLocked)),
                               ("screenLockUIIsHidden", #selector(screenUnlocked)), ("screenIsUnlocked", #selector(screenUnlocked))] {
            DistributedNotificationCenter.default().addObserver(
                self, selector: action, name: Notification.Name("com.apple.\(name)"), object: nil,
                suspensionBehavior: .deliverImmediately)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(displaysChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // A notification can get lost while the Mac sleeps or shows another user.
        for name in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(readLock), name: name, object: nil)
        }
        readLock()
    }

    func close() {
        DistributedNotificationCenter.default().removeObserver(self)
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        setLocked(false)
    }

    @objc private func screenLocked() { setLocked(true) }
    @objc private func screenUnlocked() { setLocked(false) }

    @objc private func displaysChanged() {
        readLock()
        if isLocked { rebuild() }
    }

    @objc private func readLock() {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return }
        let isOnConsole = session[kCGSessionOnConsoleKey as String] as? Bool ?? true
        setLocked(isOnConsole && session["CGSSessionScreenIsLocked"] as? Bool ?? false)
    }

    private func setLocked(_ locked: Bool) {
        guard locked != isLocked else { return }
        isLocked = locked
        comeBack?.cancel()
        if locked {
            unlockSignal.start { [weak self] in self?.leave() }
        } else {
            unlockSignal.stop()
        }
        rebuild()
    }

    /// Fades out with the lock screen, and returns if it stays locked after all.
    private func leave() {
        fade(to: 0)
        comeBack?.cancel()
        comeBack = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { self?.fade(to: 1) }
        }
    }

    private func fade(to alpha: CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = alpha == 0 ? 0.12 : 0.25
            panels.forEach { $0.animator().alphaValue = alpha }
        }
    }

    private func rebuild() {
        panels.forEach { $0.contentView = nil; $0.close() }
        panels = []
        let preferences = system.preferences
        lyrics.isActive = isLocked && preferences.showsLockPlayer && preferences.showsLyrics
        guard isLocked, preferences.showsLockPlayer || preferences.showsLockWidgets,
              let screen = NSScreen.screens.first else { return }
        space = space ?? LockSpace()
        guard let space else { return }

        let model = LockModel()
        let frame = screen.frame
        if preferences.showsLockWidgets {
            let size = LockWidgetsView.maxSize
            let origin = CGPoint(x: frame.midX - size.width / 2, y: frame.maxY - frame.height * Self.widgetsTop - size.height)
            let panel = LockPanel(frame: CGRect(origin: origin, size: size), view: LockWidgetsView(model: model, system: system))
            panel.ignoresMouseEvents = true
            panels.append(panel)
        }
        if preferences.showsLockPlayer {
            let size = LockPlayerView.maxSize
            let origin = CGPoint(x: frame.midX - size.width / 2, y: frame.minY + frame.height * Self.playerBottom)
            panels.append(LockPanel(frame: CGRect(origin: origin, size: size),
                                    view: LockPlayerView(model: model, source: source, lyrics: lyrics, preferences: preferences)))
        }
        for panel in panels {
            panel.orderFrontRegardless()
            space.add(panel)
        }
    }
}

/// Never key, so typing always goes to the password field.
private final class LockPanel: NSPanel {
    init(frame: CGRect, view: some View) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .none
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        let host = LockHostingView(rootView: view.environment(\.colorScheme, .dark))
        host.sizingOptions = []
        contentView = host
        setFrame(frame, display: false)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class LockHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
