import SwiftUI
import NotchCore

/// The settings window. One at most; showing it again brings it to the front.
@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private let system: SystemServices
    private let showWelcome: () -> Void

    init(system: SystemServices, showWelcome: @escaping () -> Void) {
        self.system = system
        self.showWelcome = showWelcome
    }

    func show() {
        if window == nil {
            let frame = NSRect(x: 0, y: 0, width: 728, height: 500)
            let panel = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                 backing: .buffered, defer: false)
            panel.title = "Notch Settings"
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            let host = NSHostingView(rootView: SettingsView(
                preferences: system.preferences, weather: system.weather, keys: system.keys, requests: system.requests, showWelcome: showWelcome
            ))
            host.sizingOptions = []
            host.safeAreaRegions = []
            panel.contentView = host
            panel.center()
            panel.setFrameAutosaveName("Notch Settings")
            window = panel
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
    }
}

private enum Page: String, CaseIterable {
    case general = "General", appearance = "Appearance", behaviour = "Behaviour"
    case activities = "Activities", notices = "Notices", lockScreen = "Lock Screen", weather = "Weather"

    var icon: (symbol: String, color: Color) {
        switch self {
        case .general: ("gearshape.fill", .gray)
        case .appearance: ("circle.lefthalf.filled", .indigo)
        case .behaviour: ("cursorarrow.motionlines", .blue)
        case .activities: ("waveform", .green)
        case .notices: ("bell.fill", .red)
        case .lockScreen: ("lock.fill", .black)
        case .weather: ("cloud.sun.fill", .cyan)
        }
    }
}

private struct SettingsView: View {
    @Bindable var preferences: Preferences
    let weather: WeatherService
    let keys: SystemKeyInterceptor
    let requests: AgentRequestService
    let showWelcome: () -> Void
    @State private var page: Page = .general
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        HStack(spacing: 0) {
            List(Page.allCases, id: \.self, selection: $page) { item in
                HStack(spacing: 9) {
                    Image(systemName: item.icon.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(item.icon.color.gradient, in: RoundedRectangle(cornerRadius: 6))
                        .accessibilityHidden(true)
                    Text(item.rawValue)
                }
                .frame(height: 32)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 2)
            .padding(.top, 33)
            .frame(width: 190)
            .background {
                if opaque { Color(nsColor: .windowBackgroundColor) }
                else { GlassBackground() }
            }
            Divider()
            VStack(alignment: .leading, spacing: 20) {
                Text(page.rawValue)
                    .font(.system(size: 25, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) { content }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal, -28)
            }
            .padding(.horizontal, 28)
            .padding(.top, 36)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .toggleStyle(SettingsSwitch())
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: GeneralSettings(preferences: preferences, showWelcome: showWelcome)
        case .appearance: AppearanceSettings(preferences: preferences)
        case .behaviour: behaviour
        case .activities: activities
        case .notices: notices
        case .lockScreen: lockScreen
        case .weather: WeatherSettings(weather: weather)
        }
    }

    private var behaviour: some View {
        SettingsCard {
            Toggle(isOn: $preferences.opensOnHover) {
                RowTitle("Open on hover", "When off, click the island to open it.")
            }
            Divider()
            Toggle(isOn: $preferences.swipesSongs) {
                RowTitle("Swipe to change song", "Two fingers left or right on the closed island. It then opens on hover a little later.")
            }
            Divider()
            Picker(selection: $preferences.pausedMusic) {
                Text("Hide at once").tag(PausedMusic.hideAtOnce)
                Text("10 seconds").tag(PausedMusic.tenSeconds)
                Text("1 minute").tag(PausedMusic.oneMinute)
                Text("Keep showing").tag(PausedMusic.keep)
            } label: {
                RowTitle("After a pause", "How long paused music stays in the island.")
            }
            .pickerStyle(.menu)
            Divider()
            Picker(selection: $preferences.haptics) {
                Text("Off").tag(HapticStrength.off)
                Text("Light").tag(HapticStrength.light)
                Text("Strong").tag(HapticStrength.strong)
            } label: {
                Text("Trackpad haptics").frame(maxWidth: .infinity, alignment: .leading)
            }
            .pickerStyle(.segmented)
            .onChange(of: preferences.haptics) {
                guard preferences.haptics != .off else { return }
                NSHapticFeedbackManager.defaultPerformer.perform(
                    preferences.haptics == .light ? .alignment : .levelChange, performanceTime: .now
                )
            }
        }
    }

    private var answering: String {
        if preferences.answersAgents, let problem = requests.problem { return problem }
        if preferences.answersAgents, requests.awaitsCodexTrust {
            return "Claude Code is ready. For Codex, run codex in Terminal, type /hooks and trust the hook of Notch."
        }
        return "Opens when an assistant asks, to allow, deny or choose. Adds a hook to the settings of Claude Code and Codex."
    }

    private var activities: some View {
        SettingsCard {
            Toggle("Clock timers", isOn: $preferences.showsTimers)
            Divider()
            Toggle(isOn: $preferences.showsAgents) {
                RowTitle("Coding assistants", "Reads Claude Code’s and Codex’s own files on this Mac. Never changes or sends them.")
            }
            Divider()
            Toggle(isOn: $preferences.answersAgents) {
                RowTitle("Answer in the island", answering)
            }
            .disabled(!preferences.showsAgents)
            Divider()
            Toggle(isOn: $preferences.showsBalls) {
                RowTitle("Balls beside the island", "Show extra activities when more than one is running.")
            }
            Divider()
            Toggle(isOn: $preferences.showsUsage) {
                RowTitle("Token usage", "A page with the tokens of Claude Code and Codex this week, from their files on this Mac.")
            }
            Divider()
            Toggle(isOn: $preferences.showsMac) {
                RowTitle("This Mac", "A page with processor, memory and disk.")
            }
            Divider()
            Toggle(isOn: $preferences.showsTray) {
                RowTitle("Files", "Drag files to the island to keep them at hand. The originals stay where they are.")
            }
            Divider()
            Toggle(isOn: $preferences.showsRecorder) {
                RowTitle("Voice recorder", "Saves to Notch Recordings in your Music folder. Uses the microphone only while recording.")
            }
        }
    }

    private var lockScreen: some View {
        SettingsCard {
            Toggle(isOn: $preferences.showsLockPlayer) {
                RowTitle("Player", "Anyone at this Mac can see and control your music while it is locked.")
            }
            Divider()
            Toggle(isOn: $preferences.showsLyrics) {
                RowTitle("Lyrics", "While the screen is locked, sends the title, artist, album and length of each song to LRCLIB to find its lyrics.")
            }
            .disabled(!preferences.showsLockPlayer)
            Divider()
            Toggle(isOn: $preferences.showsLockWidgets) {
                RowTitle("Widgets", "Weather, battery, timers, and coding assistants under the clock.")
            }
        }
    }

    private var notices: some View {
        SettingsCard(spacing: 10) {
            Toggle("Charging and low battery", isOn: $preferences.noticesPower)
            Divider()
            Toggle("Headphones", isOn: $preferences.noticesHeadphones)
            Divider()
            Toggle("Volume", isOn: $preferences.noticesVolume)
            Divider()
            Toggle("Brightness", isOn: $preferences.noticesBrightness)
            Divider()
            Toggle(isOn: $preferences.replacesSystemHUD) {
                RowTitle("Hide the macOS display", "Needs Accessibility to handle volume and brightness keys.")
            }
            .disabled(!preferences.noticesVolume && !preferences.noticesBrightness)
            .onChange(of: preferences.replacesSystemHUD) {
                if preferences.replacesSystemHUD { keys.requestAccess() }
            }
            if preferences.replacesSystemHUD && !keys.trusted {
                HStack {
                    Text("Allow Notch in Accessibility.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Open System Settings…") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                    }
                }
            }
            Divider()
            Toggle(isOn: $preferences.noticesAgents) {
                RowTitle("Coding assistants", preferences.showsAgents
                    ? "When a task finishes or needs your input."
                    : "Turn on Coding assistants in Activities to get notices.")
            }
            .disabled(!preferences.showsAgents)
        }
    }
}

private struct GeneralSettings: View {
    @Bindable var preferences: Preferences
    let showWelcome: () -> Void
    @State private var login = NSControl.StateValue.off
    @State private var confirmingReset = false

    var body: some View {
        SettingsCard {
            Toggle(isOn: Binding(get: { login == .on }, set: { _ in
                LoginItem().toggle()
                login = LoginItem().menuState
            })) {
                RowTitle("Launch at Login", login == .mixed ? "Needs approval in System Settings." : nil)
            }
            .onAppear { login = LoginItem().menuState }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                login = LoginItem().menuState
            }
            Divider()
            Toggle("Show on all displays", isOn: $preferences.showsOnAllDisplays)
            Divider()
            Toggle("Hide in fullscreen apps", isOn: $preferences.hidesInFullscreen)
        }
        SettingsCard {
            HStack {
                Button("Show welcome again", action: showWelcome)
                Spacer()
                Button("Reset all settings…") { confirmingReset = true }
                    .alert("Reset all settings?", isPresented: $confirmingReset) {
                        Button("Reset", role: .destructive) { preferences.reset() }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Your weather city and Launch at Login setting will be kept. All other settings will return to their defaults.")
                    }
            }
        }
        HStack {
            Text("Notch \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .foregroundStyle(.secondary)
            Spacer()
            Link("Source code on GitHub", destination: URL(string: "https://github.com/alfredofelices/notch")!)
        }
        .font(.system(size: 12))
        .padding(.horizontal, 16)
    }
}

private struct SettingsSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
    }
}

struct SettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    var spacing: CGFloat = 15
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(scheme == .dark ? 0.06 : 0.65), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.quaternary, lineWidth: 1))
    }
}

struct RowTitle: View {
    let title: String
    let detail: String?

    init(_ title: String, _ detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
            if let detail {
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
