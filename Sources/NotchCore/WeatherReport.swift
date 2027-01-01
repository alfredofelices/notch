import Foundation

public struct WeatherReport: Equatable, Sendable {
    public enum Condition: Sendable, CaseIterable { case clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, thunderstorm }

    public var city: String
    /// Degrees Celsius. Views format them for the user's region.
    public var temperature: Double
    public var high: Double
    public var low: Double
    public var condition: Condition
    public var isDay: Bool
    public var fetchedAt: Date

    public init(city: String, temperature: Double, high: Double, low: Double, condition: Condition, isDay: Bool, fetchedAt: Date) {
        self.city = city
        self.temperature = temperature
        self.high = high
        self.low = low
        self.condition = condition
        self.isDay = isDay
        self.fetchedAt = fetchedAt
    }
}
