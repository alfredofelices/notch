import NotchCore
import SwiftUI

struct WeatherSettings: View {
    let weather: WeatherService
    @State private var query = ""
    @State private var matches: [WeatherMatch] = []
    @State private var problem: String?
    @State private var request: Task<Void, Never>?

    var body: some View {
        SettingsCard {
            HStack {
                RowTitle("Current city", weather.city ?? "No city selected")
                Spacer()
                if weather.city != nil {
                    Button("Remove") {
                        cancel()
                        weather.clearCity()
                    }
                }
            }
            if weather.isUnavailable {
                Text("Your city is saved. Weather is unavailable right now. Notch will try again later.")
                    .foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                TextField("City name", text: Binding(get: { query }, set: { value in
                    guard value != query else { return }
                    cancel()
                    query = value
                }))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(search)
                if request != nil {
                    ProgressView().controlSize(.small).accessibilityLabel("Looking up weather")
                }
                Button("Search", action: search)
                    .disabled(!canSearch)
            }
            Text("The city you type is sent to Open-Meteo to look up its weather.")
                .font(.callout)
                .foregroundStyle(.secondary)
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle")
            }
            if !matches.isEmpty {
                Menu("Choose a city…") {
                    ForEach(matches, id: \.label) { match in
                        Button(match.label) {
                            matches = []
                            request = Task { await choose(match.place) }
                        }
                    }
                }
            }
        }
        .onDisappear { cancel() }
    }

    private var canSearch: Bool {
        request == nil && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func cancel() {
        request?.cancel()
        request = nil
        problem = nil
        matches = []
    }

    private func search() {
        guard canSearch else { return }
        cancel()
        request = Task {
            do {
                let results = try await weather.search(query)
                guard !Task.isCancelled else { return }
                if results.count == 1 {
                    await choose(results[0].place)
                    return
                }
                matches = results
            } catch {
                guard !Task.isCancelled else { return }
                request = nil
                if error is CancellationError { return }
                problem = switch error {
                case WeatherParser.PlaceError.notFound: "No city found. Try the city name on its own."
                case is URLError: "Couldn’t reach Open-Meteo. Check your connection and try again."
                default: "Couldn’t read the search results. Try again later."
                }
            }
            request = nil
        }
    }

    private func choose(_ place: WeatherPlace) async {
        guard !Task.isCancelled else { return }
        await weather.choose(place)
        guard !Task.isCancelled else { return }
        request = nil
        query = ""
    }
}
