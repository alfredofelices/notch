import Foundation
import NotchCore
import Observation

/// Weather for a city the user typed, from Open-Meteo.
@MainActor @Observable final class WeatherService {
    typealias Loader = @Sendable (URL) async throws -> Data

    private static let staleAfter: TimeInterval = 30 * 60
    private static let retryAfter: TimeInterval = 60
    private static let cityKey = "weather.city"
    private static let latitudeKey = "weather.latitude"
    private static let longitudeKey = "weather.longitude"

    /// `nil` until the user picks one; no request is made before that.
    private(set) var city: String?
    private(set) var report: WeatherReport?
    private(set) var isUnavailable = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let load: Loader
    @ObservationIgnored private var place: WeatherPlace?
    @ObservationIgnored private var fetch: Task<Void, Never>?
    @ObservationIgnored private var failedAt: Date?
    /// Bumped when the place changes, so a slow forecast for the old one is dropped.
    @ObservationIgnored private var placeVersion = 0
    @ObservationIgnored private var lookup = 0

    init(defaults: UserDefaults = .standard, load: @escaping Loader = { try await WeatherService.download($0) }) {
        self.defaults = defaults
        self.load = load
        if let city = defaults.string(forKey: Self.cityKey),
           let latitude = defaults.object(forKey: Self.latitudeKey) as? Double,
           let longitude = defaults.object(forKey: Self.longitudeKey) as? Double {
            place = WeatherPlace(city: city, latitude: latitude, longitude: longitude)
            self.city = city
        }
    }

    /// Called when the status page appears. Fetches only when the report is missing or older than 30 minutes.
    func refreshIfStale() {
        let now = Date()
        if let report, now.timeIntervalSince(report.fetchedAt) <= Self.staleAfter { return }
        if let failedAt, now.timeIntervalSince(failedAt) < Self.retryAfter { return }
        startFetch()
    }

    /// Cities with this name, best match first. Throws when there is none, and `CancellationError` when
    /// a newer search or choice made this one pointless.
    func search(_ name: String) async throws -> [WeatherMatch] {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw WeatherParser.PlaceError.notFound }
        lookup += 1
        let current = lookup
        do {
            let data = try await load(Self.geocodingURL(name))
            guard current == lookup else { throw CancellationError() }
            return try WeatherParser.matches(from: data)
        } catch {
            throw current == lookup ? error : CancellationError()
        }
    }

    /// Remembers the place and fetches its weather.
    func choose(_ found: WeatherPlace) async {
        lookup += 1
        if found != place {
            forgetPlace()
            place = found
            city = found.city
            defaults.set(found.city, forKey: Self.cityKey)
            defaults.set(found.latitude, forKey: Self.latitudeKey)
            defaults.set(found.longitude, forKey: Self.longitudeKey)
        }
        startFetch()
        await fetch?.value
    }

    func clearCity() {
        lookup += 1
        forgetPlace()
        for key in [Self.cityKey, Self.latitudeKey, Self.longitudeKey] {
            defaults.removeObject(forKey: key)
        }
    }

    private func forgetPlace() {
        placeVersion += 1
        fetch?.cancel()
        fetch = nil
        failedAt = nil
        place = nil
        city = nil
        report = nil
        isUnavailable = false
    }

    private func startFetch() {
        guard fetch == nil, let place else { return }
        let version = placeVersion
        let url = Self.forecastURL(place)
        fetch = Task { [weak self, load] in
            let data = try? await load(url)
            guard let self, version == self.placeVersion else { return }
            let fresh = data.flatMap { WeatherParser.report(from: $0, city: place.city, fetchedAt: Date()) }
            if let fresh {
                self.report = fresh
                self.failedAt = nil
            } else {
                self.failedAt = Date()
            }
            self.isUnavailable = self.report == nil
            self.fetch = nil
        }
    }

    // MARK: Network

    private static func geocodingURL(_ name: String) -> URL {
        url("geocoding-api.open-meteo.com", "/v1/search", [("name", name), ("count", "8")])
    }

    private static func forecastURL(_ place: WeatherPlace) -> URL {
        url("api.open-meteo.com", "/v1/forecast", [
            ("latitude", String(place.latitude)),
            ("longitude", String(place.longitude)),
            ("current", "temperature_2m,weather_code,is_day"),
            ("daily", "temperature_2m_max,temperature_2m_min"),
            ("timezone", "auto"),
            ("forecast_days", "1"),
        ])
    }

    private static func url(_ host: String, _ path: String, _ query: [(String, String)]) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        // URLComponents leaves "+" alone, but servers read it as a space.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url!
    }

    private nonisolated static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 10
        // Fixed values: the defaults would carry the system version and the user's languages.
        configuration.httpAdditionalHeaders = ["User-Agent": "Notch", "Accept-Language": "en"]
        return URLSession(configuration: configuration)
    }()

    private nonisolated static func download(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}
