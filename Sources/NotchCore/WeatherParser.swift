import Foundation

/// A geocoded city, with coordinates already coarsened so the precise ones are never kept or sent.
public struct WeatherPlace: Equatable, Sendable {
    public let city: String
    public let latitude: Double
    public let longitude: Double

    public init(city: String, latitude: Double, longitude: Double) {
        self.city = city
        self.latitude = Self.coarse(latitude)
        self.longitude = Self.coarse(longitude)
    }

    private static func coarse(_ degrees: Double) -> Double { (degrees * 10).rounded() / 10 }
}

/// One search result. The region only tells apart cities that share a name; it is never stored.
public struct WeatherMatch: Equatable, Sendable {
    public let place: WeatherPlace
    public let label: String
}

/// Reads Open-Meteo responses.
public enum WeatherParser {
    public enum PlaceError: Error, Equatable { case notFound, malformed }

    private struct Geocoding: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let admin1: String?
            let country: String?
        }
        /// Absent when nothing matches.
        let results: [Result]?
        let error: Bool?
    }

    private struct Forecast: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let weather_code: Int
            let is_day: Int
        }
        struct Daily: Decodable {
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
        }
        let current: Current
        let daily: Daily
    }

    /// Best match first, without repeated labels.
    public static func matches(from json: Data) throws(PlaceError) -> [WeatherMatch] {
        guard let response = try? JSONDecoder().decode(Geocoding.self, from: json), response.error != true
        else { throw .malformed }
        guard let results = response.results, !results.isEmpty else { throw .notFound }
        var labels: Set<String> = []
        let matches = results.compactMap { result -> WeatherMatch? in
            // The range checks also reject non-finite values.
            guard !result.name.isEmpty, (-90...90).contains(result.latitude), (-180...180).contains(result.longitude)
            else { return nil }
            let label = [result.name, result.admin1, result.country].compactMap { $0 }.joined(separator: ", ")
            guard labels.insert(label).inserted else { return nil }
            let place = WeatherPlace(city: result.name, latitude: result.latitude, longitude: result.longitude)
            return WeatherMatch(place: place, label: label)
        }
        guard !matches.isEmpty else { throw .malformed }
        return matches
    }

    public static func report(from json: Data, city: String, fetchedAt: Date) -> WeatherReport? {
        guard let forecast = try? JSONDecoder().decode(Forecast.self, from: json),
              let high = forecast.daily.temperature_2m_max.first,
              let low = forecast.daily.temperature_2m_min.first,
              [forecast.current.temperature_2m, high, low].allSatisfy((-100...100).contains)
        else { return nil }
        return WeatherReport(
            city: city,
            temperature: forecast.current.temperature_2m,
            high: high,
            low: low,
            condition: condition(forCode: forecast.current.weather_code),
            isDay: forecast.current.is_day != 0,
            fetchedAt: fetchedAt
        )
    }

    /// WMO weather interpretation codes.
    public static func condition(forCode code: Int) -> WeatherReport.Condition {
        switch code {
        case 0, 1: .clear
        case 2: .partlyCloudy
        case 45, 48: .fog
        case 51...57: .drizzle
        case 61...67, 80...82: .rain
        case 71...77, 85, 86: .snow
        case 95...99: .thunderstorm
        default: .cloudy
        }
    }
}
