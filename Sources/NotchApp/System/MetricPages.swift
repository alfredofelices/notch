import NotchCore
import SwiftUI

/// Tokens of today and of the last seven days. Fills `IslandGeometry.expandedSize`.
struct UsagePageView: View {
    /// Oldest first, today last. Empty while the first reading runs.
    let week: [DayUsage]
    let topInset: CGFloat

    var body: some View {
        MetricPage(topInset: topInset) {
            if let today = week.last {
                HStack(spacing: 18) {
                    summary(today)
                    WeekChart(week: week).frame(width: 138)
                }
            } else {
                Text("Adding up tokens…")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.ink.opacity(0.45))
            }
        }
    }

    private func summary(_ today: DayUsage) -> some View {
        let kinds = AgentKind.allCases.filter { kind in week.contains { ($0.tokens[kind]?.written ?? 0) > 0 } }
        return VStack(alignment: .leading, spacing: topInset > 0 ? 1 : 3) {
            Text("Tokens today")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.ink.opacity(0.55))
            Text(ActivityFormat.tokens(today.total.written))
                .font(.system(size: topInset > 0 ? 28 : 34, weight: .light).monospacedDigit())
                .foregroundStyle(.ink)
            Text("\(ActivityFormat.tokens(today.total.read)) read")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.ink.opacity(0.55))
            if kinds.count > 1 {
                HStack(spacing: 10) {
                    ForEach(kinds, id: \.self) { kind in
                        HStack(spacing: 4) {
                            AgentMark(kind: kind).frame(width: 11, height: 11)
                            Text(ActivityFormat.tokens(today.tokens[kind]?.written ?? 0))
                                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.ink.opacity(0.8))
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today, \(today.total.written) tokens written and \(today.total.read) read. " + kinds.map {
            "\($0.name), \(today.tokens[$0]?.written ?? 0) written"
        }.joined(separator: ". "))
    }
}

private struct WeekChart: View {
    let week: [DayUsage]

    var body: some View {
        let most = max(1, week.map(\.total.written).max() ?? 1)
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(week) { day in
                DayBar(day: day, most: most, isToday: day.id == week.last?.id)
            }
        }
    }
}

private struct DayBar: View {
    let day: DayUsage
    let most: Int
    let isToday: Bool

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { area in
                VStack(spacing: 1) {
                    Spacer(minLength: 0)
                    ForEach(AgentKind.allCases.reversed(), id: \.self) { kind in
                        part(kind, in: area.size.height - 1)
                    }
                    if day.total.written == 0 { Rectangle().fill(.ink.opacity(0.2)).frame(height: 2) }
                }
                .clipShape(.rect(cornerRadius: 3, style: .continuous))
                .opacity(isToday ? 1 : 0.55)
            }
            Text(day.day, format: .dateTime.weekday(.narrow))
                .font(.system(size: 10, weight: isToday ? .bold : .medium))
                .foregroundStyle(.ink.opacity(isToday ? 0.9 : 0.45))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.day.formatted(.dateTime.weekday(.wide))), \(day.total.written) tokens written")
    }

    @ViewBuilder private func part(_ kind: AgentKind, in height: CGFloat) -> some View {
        let written = day.tokens[kind]?.written ?? 0
        if written > 0 {
            Rectangle().fill(ActivityColor.agent(kind)).frame(height: max(2, height * CGFloat(written) / CGFloat(most)))
        }
    }
}

/// How busy this Mac is. Fills `IslandGeometry.expandedSize`.
struct MacPageView: View {
    let processor: MacMonitor.Level?
    let memory: MacMonitor.Level?
    let disk: MacMonitor.Level?
    let topInset: CGFloat

    var body: some View {
        MetricPage(topInset: topInset) {
            HStack(spacing: 0) {
                gauge("Processor", processor, .cyan)
                gauge("Memory", memory, .purple)
                gauge("Disk", disk, .orange)
            }
        }
    }

    private func gauge(_ name: String, _ level: MacMonitor.Level?, _ color: Color) -> some View {
        let size: CGFloat = topInset > 0 ? 46 : 58
        let percent = level.map { "\(Int(($0.fraction * 100).rounded()))%" } ?? "–"
        return VStack(spacing: topInset > 0 ? 3 : 6) {
            RingView(fraction: level?.fraction ?? 0, color: (level?.fraction ?? 0) >= 0.9 ? SystemStatusColor.red : color,
                     lineWidth: 4.5, motion: .eased)
                .frame(width: size, height: size)
                .overlay {
                    Text(percent)
                        .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.ink)
                }
            VStack(spacing: 0) {
                Text(name).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.ink)
                Text(level?.detail ?? " ")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink.opacity(0.55))
            }
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(level == nil ? "measuring" : "\(percent), \(level!.detail)")")
    }
}

private struct MetricPage<Content: View>: View {
    let topInset: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.top, topInset > 0 ? topInset + 2 : 14)
            .padding(.bottom, 16)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
