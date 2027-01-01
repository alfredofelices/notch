import Foundation
import Testing
@testable import NotchCore

private let now = Date(timeIntervalSinceReferenceDate: 0)

private func forecast(
    current: String = #"{"temperature_2m":12.5,"weather_code":3,"is_day":1}"#,
    daily: String = #"{"temperature_2m_max":[15.0],"temperature_2m_min":[8.0]}"#
) -> WeatherReport? {
    let json = #"{"current":\#(current),"daily":\#(daily)}"#
    return WeatherParser.report(from: Data(json.utf8), city: "London", fetchedAt: now)
}

@Test func readsAForecast() {
    #expect(forecast() == WeatherReport(
        city: "London", temperature: 12.5, high: 15, low: 8, condition: .cloudy, isDay: true, fetchedAt: now
    ))
    #expect(forecast(current: #"{"temperature_2m":-3,"weather_code":0,"is_day":0}"#)?.isDay == false)
}

@Test(arguments: [
    #"{"weather_code":3,"is_day":1}"#,
    #"{"temperature_2m":null,"weather_code":3,"is_day":1}"#,
    #"{"temperature_2m":"warm","weather_code":3,"is_day":1}"#,
    #"{"temperature_2m":1e30,"weather_code":3,"is_day":1}"#,
    #"{"temperature_2m":1e999,"weather_code":3,"is_day":1}"#,
    #"{"temperature_2m":12,"is_day":1}"#,
    #"{"temperature_2m":12,"weather_code":3}"#,
])
func rejectsABadCurrentBlock(_ current: String) {
    #expect(forecast(current: current) == nil)
}

@Test(arguments: [
    #"{"temperature_2m_max":[],"temperature_2m_min":[8]}"#,
    #"{"temperature_2m_max":[15],"temperature_2m_min":[null]}"#,
    #"{"temperature_2m_max":[15]}"#,
])
func rejectsABadDailyBlock(_ daily: String) {
    #expect(forecast(daily: daily) == nil)
}

@Test func mapsWeatherCodes() {
    let expected: [(Int, WeatherReport.Condition)] = [
        (0, .clear), (1, .clear), (2, .partlyCloudy), (3, .cloudy), (45, .fog), (48, .fog),
        (51, .drizzle), (57, .drizzle), (61, .rain), (67, .rain), (80, .rain), (82, .rain),
        (71, .snow), (77, .snow), (85, .snow), (86, .snow), (95, .thunderstorm), (99, .thunderstorm),
        (4, .cloudy), (-1, .cloudy), (1000, .cloudy),
    ]
    for (code, condition) in expected {
        #expect(WeatherParser.condition(forCode: code) == condition, "code \(code)")
    }
}

private func matches(_ json: String) throws -> [WeatherMatch] { try WeatherParser.matches(from: Data(json.utf8)) }

@Test func readsAPlaceRoundedToATenthOfADegree() throws {
    let london = try #require(try matches(#"{"results":[{"name":"London","latitude":51.50853,"longitude":-0.12574}]}"#).first).place
    #expect(london == WeatherPlace(city: "London", latitude: 51.5, longitude: -0.1))
    #expect(london.latitude == 51.5)
    #expect(london.longitude == -0.1)
}

@Test(arguments: [#"{"generationtime_ms":0.5}"#, #"{"results":[]}"#])
func anUnknownCityIsNotFound(_ json: String) {
    #expect(throws: WeatherParser.PlaceError.notFound) { try matches(json) }
}

@Test(arguments: [
    "nonsense",
    #"{"error":true,"reason":"bad"}"#,
    #"{"results":[{"name":"X","latitude":51}]}"#,
    #"{"results":[{"name":"","latitude":51,"longitude":0}]}"#,
    #"{"results":[{"name":"X","latitude":91,"longitude":0}]}"#,
    #"{"results":[{"name":"X","latitude":0,"longitude":1e999}]}"#,
])
func nonsenseIsMalformed(_ json: String) {
    #expect(throws: WeatherParser.PlaceError.malformed) { try matches(json) }
}

@Test func citiesSharingANameAreToldApart() throws {
    let found = try matches(#"{"results":[{"name":"Springfield","latitude":37.2,"longitude":-93.3,"admin1":"Missouri","country":"United States"},{"name":"Springfield","latitude":39.8,"longitude":-89.6,"admin1":"Illinois","country":"United States"},{"name":"Springfield","latitude":39.9,"longitude":-89.7,"admin1":"Illinois","country":"United States"}]}"#)
    #expect(found.map(\.label) == ["Springfield, Missouri, United States", "Springfield, Illinois, United States"])
    #expect(found.last?.place.latitude == 39.8)
}
