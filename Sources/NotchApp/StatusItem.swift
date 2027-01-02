import AppKit
import NotchCore

@MainActor final class StatusItem: NSObject, NSMenuDelegate {
    private static let maxTrackLine = 40

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let source: any NowPlayingSource
    private let loginItem = LoginItem()
    private let weather: WeatherService
    private let showSettings: () -> Void
    private var weatherMenuItem: NSMenuItem?
    private var isChoosingCity = false
    private let trackLine = NSMenuItem(title: "Nothing playing", action: nil, keyEquivalent: "")
    private var transportItems: [NSMenuItem] = []
    private var loginMenuItem: NSMenuItem?
    private var recordMenuItem: NSMenuItem?
    private let recorder: VoiceRecorder

    init(source: any NowPlayingSource, weather: WeatherService, recorder: VoiceRecorder, showSettings: @escaping () -> Void) {
        self.source = source
        self.weather = weather
        self.recorder = recorder
        self.showSettings = showSettings
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.tophalf.filled", accessibilityDescription: "Notch")

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        trackLine.isEnabled = false
        menu.addItem(trackLine)
        menu.addItem(.separator())
        transportItems = [
            addItem("Play/Pause", #selector(togglePlayPause), to: menu),
            addItem("Next", #selector(next), to: menu),
            addItem("Previous", #selector(previous), to: menu),
        ]
        menu.addItem(.separator())
        recordMenuItem = addItem("Start Recording", #selector(toggleRecording), to: menu)
        weatherMenuItem = addItem("Set Weather City…", #selector(chooseCity), to: menu)
        loginMenuItem = addItem("Launch at Login", #selector(toggleLaunchAtLogin), to: menu)
        addItem("Settings…", #selector(openSettings), to: menu).keyEquivalent = ","
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Notch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
    }

    /// Refreshes the menu just before it opens, so nothing has to poll.
    func menuNeedsUpdate(_ menu: NSMenu) {
        trackLine.title = trackTitle
        for menuItem in transportItems { menuItem.isEnabled = source.track != nil }
        recordMenuItem?.title = recorder.isRecording ? "Stop Recording" : "Start Recording"
        weatherMenuItem?.title = weather.city.map { "Weather: \($0)…" } ?? "Set Weather City…"
        weatherMenuItem?.isEnabled = !isChoosingCity
        loginMenuItem?.state = loginItem.menuState
        loginMenuItem?.title = loginItem.needsApproval ? "Launch at Login (needs approval)" : "Launch at Login"
    }

    private var trackTitle: String {
        if source.health == .unavailable { return "Music access unavailable" }
        guard let track = source.track else { return "Nothing playing" }
        let line = [track.title, track.artist ?? ""]
            .filter { !$0.isEmpty }
            .joined(separator: " - ")
            .split(whereSeparator: \.isNewline)
            .joined(separator: " ")
        guard line.count > Self.maxTrackLine else { return line }
        return line.prefix(Self.maxTrackLine - 1).trimmingCharacters(in: .whitespaces) + "…"
    }

    @discardableResult private func addItem(_ title: String, _ action: Selector, to menu: NSMenu) -> NSMenuItem {
        let menuItem = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        menuItem.target = self
        return menuItem
    }

    @objc private func openSettings() { showSettings() }
    @objc private func togglePlayPause() { source.togglePlayPause() }
    @objc private func next() { source.next() }
    @objc private func previous() { source.previous() }
    @objc private func toggleRecording() { recorder.toggle() }
    @objc private func toggleLaunchAtLogin() { loginItem.toggle() }

    @objc private func chooseCity() {
        guard !isChoosingCity else { return }
        promptForCity(text: weather.city ?? "", problem: nil)
    }

    private func promptForCity(text: String, problem: String?) {
        isChoosingCity = true
        let alert = NSAlert()
        alert.messageText = "Weather City"
        let privacy = "The city you type is sent to Open-Meteo to look up its weather."
        alert.informativeText = problem.map { "\($0)\n\n\(privacy)" } ?? privacy

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.stringValue = text
        field.placeholderString = "City, for example London"
        alert.accessoryView = field
        alert.addButton(withTitle: "Set")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        if weather.city != nil { alert.addButton(withTitle: "Remove") }
        alert.window.initialFirstResponder = field

        // An accessory app is not active, so without this the field would not get the typing.
        NSApp.activate()
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            lookUp(field.stringValue)
            return
        case .alertThirdButtonReturn:
            weather.clearCity()
        default:
            break
        }
        isChoosingCity = false
    }

    private func lookUp(_ name: String) {
        Task {
            do {
                let matches = try await weather.search(name)
                if matches.count == 1 {
                    await use(matches[0], typed: name)
                } else {
                    present { $0.pick(from: matches, typed: name) }
                }
            } catch is CancellationError {
                isChoosingCity = false
            } catch {
                present { $0.promptForCity(text: name, problem: Self.explain(error)) }
            }
        }
    }

    private func pick(from matches: [WeatherMatch], typed: String) {
        let alert = NSAlert()
        alert.messageText = "Which city?"
        alert.informativeText = "More than one place matches “\(typed)”."
        let choices = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 26))
        for match in matches { choices.menu?.addItem(withTitle: match.label, action: nil, keyEquivalent: "") }
        alert.accessoryView = choices
        alert.addButton(withTitle: "Choose")
        alert.addButton(withTitle: "Cancel").keyEquivalent = "\u{1b}"
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn, matches.indices.contains(choices.indexOfSelectedItem) else {
            isChoosingCity = false
            return
        }
        let match = matches[choices.indexOfSelectedItem]
        Task { await use(match, typed: typed) }
    }

    private func use(_ match: WeatherMatch, typed: String) async {
        await weather.choose(match.place)
        guard weather.isUnavailable else {
            isChoosingCity = false
            return
        }
        let problem = "The city was saved, but its weather could not be fetched. Notch will try again later."
        present { $0.promptForCity(text: typed, problem: problem) }
    }

    /// A modal alert run from inside a task would stall every other main actor task until it closed.
    private func present(_ show: @escaping @MainActor (StatusItem) -> Void) {
        RunLoop.main.perform { [weak self] in
            MainActor.assumeIsolated {
                if let self { show(self) }
            }
        }
    }

    private static func explain(_ error: any Error) -> String {
        switch error {
        case WeatherParser.PlaceError.notFound: "No city was found with that name. Try the city name on its own."
        case is URLError: "Could not reach Open-Meteo. Check your connection and try again."
        default: "Open-Meteo sent an answer Notch could not read. Try again later."
        }
    }
}
