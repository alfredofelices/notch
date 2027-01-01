import Foundation
import NotchCore
import SwiftUI

/// Expanded page with weather and battery. Fills `IslandGeometry.expandedSize`.
struct StatusPageView: View {
    let battery: BatteryStatus?
    let weather: WeatherReport?
    let hasCity: Bool
    let isWeatherUnavailable: Bool
    let topInset: CGFloat

    @Environment(\.locale) private var locale

    private var hasNotch: Bool { topInset > 0 }
    private var topPadding: CGFloat { hasNotch ? topInset + 4 : 16 }
    // Keeps the bottom 14 pt clear for the page dots drawn by the island container.
    private var bottomPadding: CGFloat { hasNotch ? 16 : 18 }

    var body: some View {
        HStack(spacing: 0) {
            weatherSection
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: battery == nil ? .center : .leading)

            if let battery {
                Rectangle()
                    .fill(Color.ink.opacity(0.12))
                    .frame(width: 1)
                    .padding(.vertical, hasNotch ? 8 : 16)
                    .padding(.horizontal, 14)

                batterySection(battery)
                    .frame(width: 92, alignment: .center)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
        .padding(.top, topPadding)
        .padding(.bottom, bottomPadding)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
    }

    @ViewBuilder
    private var weatherSection: some View {
        if !hasCity {
            hintView(
                symbol: "mappin.and.ellipse",
                symbolOpacity: 0.42,
                text: "Set a city from the menu bar icon",
                textOpacity: 0.55
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("No city set. Set a city from the menu bar icon.")
        } else if let report = weather {
            weatherContent(report)
        } else if isWeatherUnavailable {
            hintView(
                symbol: "exclamationmark.triangle",
                symbolOpacity: 0.42,
                text: "Weather unavailable",
                textOpacity: 0.55
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Weather unavailable")
        } else {
            hintView(
                symbol: "cloud",
                symbolOpacity: 0.3,
                text: "Loading weather…",
                textOpacity: 0.45
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading weather")
        }
    }

    private func weatherContent(_ report: WeatherReport) -> some View {
        let temp = formattedTemperature(report.temperature)
        let high = formattedTemperature(report.high)
        let low = formattedTemperature(report.low)
        let alignment: HorizontalAlignment = battery == nil ? .center : .leading

        return VStack(alignment: alignment, spacing: hasNotch ? 3 : 5) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: weatherSymbol(for: report.condition, isDay: report.isDay))
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: hasNotch ? 26 : 30, weight: .regular))
                    .frame(width: hasNotch ? 32 : 36, height: hasNotch ? 30 : 34)

                Text(temp)
                    .font(.system(size: hasNotch ? 30 : 34, weight: .light).monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(1)
            }

            VStack(alignment: alignment, spacing: 2) {
                if battery == nil {
                    Text(report.city)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    TrackTitleView(
                        text: report.city,
                        font: .system(size: 13, weight: .semibold),
                        color: .ink,
                        fadeWidth: 22
                    )
                }

                HStack(spacing: 8) {
                    Text("H:\(high)")
                    Text("L:\(low)")
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.ink.opacity(0.55))
                .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: battery == nil ? .center : .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(report.city), \(weatherName(for: report.condition)), \(temp), high \(high), low \(low)")
    }

    private func hintView(symbol: String, symbolOpacity: Double, text: String, textOpacity: Double) -> some View {
        let centered = battery == nil
        return VStack(alignment: centered ? .center : .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Color.ink.opacity(symbolOpacity))
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.ink.opacity(textOpacity))
                .multilineTextAlignment(centered ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: centered ? 220 : .infinity, alignment: centered ? .center : .leading)
    }

    private func batterySection(_ battery: BatteryStatus) -> some View {
        let statusText: String = if battery.isCharging {
            "Charging"
        } else if battery.isPluggedIn {
            "Plugged in"
        } else {
            "On battery"
        }

        return VStack(spacing: hasNotch ? 5 : 7) {
            BatteryGlyph(
                percent: battery.percent,
                isCharging: battery.isCharging,
                showsBolt: true,
                width: 34,
                height: 15
            )

            VStack(spacing: 1) {
                Text("\(battery.percent)%")
                    .font(.system(size: 22, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(1)

                Text(statusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.ink.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery \(battery.percent) percent, \(statusText)")
    }

    private func weatherSymbol(for condition: WeatherReport.Condition, isDay: Bool) -> String {
        switch condition {
        case .clear: isDay ? "sun.max.fill" : "moon.stars.fill"
        case .partlyCloudy: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case .cloudy: "cloud.fill"
        case .fog: "cloud.fog.fill"
        case .drizzle: "cloud.drizzle.fill"
        case .rain: "cloud.rain.fill"
        case .snow: "cloud.snow.fill"
        case .thunderstorm: "cloud.bolt.rain.fill"
        }
    }

    private func weatherName(for condition: WeatherReport.Condition) -> String {
        switch condition {
        case .clear: "clear"
        case .partlyCloudy: "partly cloudy"
        case .cloudy: "cloudy"
        case .fog: "fog"
        case .drizzle: "drizzle"
        case .rain: "rain"
        case .snow: "snow"
        case .thunderstorm: "thunderstorm"
        }
    }

    private func formattedTemperature(_ celsius: Double) -> String {
        guard celsius.isFinite else { return "–" }
        let unit = UnitTemperature(forLocale: locale, usage: .weather)
        let rounded = Measurement(value: celsius, unit: UnitTemperature.celsius)
            .converted(to: unit)
            .value
            .rounded()
        guard let integer = Int(exactly: rounded) else { return "–" }
        return "\(integer)°"
    }
}
