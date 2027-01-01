import NotchCore
import SwiftUI

/// Closed island while a notice shows. Fills `IslandGeometry.noticeSize`; only the wings are visible on a real notch.
struct NoticeView: View {
    let notice: Notice
    let wingWidth: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Kind: Hashable {
        case charging, lowBattery, headphones, volume, brightness, agentDone, agentNeedsInput
    }

    private var kind: Kind {
        switch notice {
        case .charging: .charging
        case .lowBattery: .lowBattery
        case .headphones: .headphones
        case .volume: .volume
        case .brightness: .brightness
        case .agentDone: .agentDone
        case .agentNeedsInput: .agentNeedsInput
        }
    }

    private var outerPadding: CGFloat { min(10, max(6, wingWidth * 0.13)) }
    private var innerPadding: CGFloat { min(4, max(2, wingWidth * 0.05)) }

    var body: some View {
        HStack(spacing: 0) {
            leftWing
                .id(kind)
                .transition(.opacity)
                .padding(.leading, outerPadding)
                .padding(.trailing, innerPadding)
                .frame(width: wingWidth, alignment: .leading)
                .clipped()

            // Empty middle hidden by a physical notch.
            Spacer(minLength: 0)

            rightWing
                .id(kind)
                .transition(.opacity)
                .padding(.leading, innerPadding)
                .padding(.trailing, outerPadding)
                .frame(width: wingWidth, alignment: .trailing)
                .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.clear)
        .animation(reduceMotion ? .easeInOut(duration: 0.18) : .easeInOut(duration: 0.2), value: kind)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var leftWing: some View {
        switch notice {
        case .charging:
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 3) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(SystemStatusColor.green)
                    Text("Charging")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                }
                .fixedSize()

                Image(systemName: "bolt.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SystemStatusColor.green)
            }

        case .lowBattery(let percent):
            BatteryGlyph(percent: percent, isCharging: false, isLowOverride: true, width: 24, height: 11)

        case .headphones(let status):
            Image(systemName: headphoneSymbol(for: status.kind))
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.ink)

        case .volume(let level, let isMuted):
            let symbol = volumeSymbol(level: level, isMuted: isMuted)
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isMuted ? Color.ink.opacity(0.55) : .ink)
                .frame(width: 20, alignment: .leading)

        case .brightness(let level):
            let symbol = clampedLevel(level) < 0.5 ? "sun.min.fill" : "sun.max.fill"
            Image(systemName: symbol)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.ink)
                .frame(width: 20, alignment: .leading)

        case .agentDone(let kind, _):
            HStack(spacing: 4) {
                AgentMark(kind: kind)
                    .frame(width: 13, height: 13)
                Text(kind == .claudeCode ? "Claude" : "Codex")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
            }
            .fixedSize()

        case .agentNeedsInput(let kind):
            AgentMark(kind: kind)
                .frame(width: 15, height: 15)
        }
    }

    @ViewBuilder
    private var rightWing: some View {
        switch notice {
        case .charging(let percent):
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    Text("\(clampedPercent(percent))%")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    BatteryGlyph(percent: percent, isCharging: true, width: 22, height: 10)
                }
                .fixedSize()

                Text("\(clampedPercent(percent))%")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(SystemStatusColor.green)
                    .lineLimit(1)
            }

        case .lowBattery(let percent):
            Text("\(clampedPercent(percent))%")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(SystemStatusColor.red)
                .lineLimit(1)

        case .headphones(let status):
            if let percent = status.percent {
                let p = clampedPercent(percent)
                HStack(spacing: 4) {
                    Text("\(p)%")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                    BatteryRing(percent: p)
                }
                .fixedSize()
            } else {
                Text("Connected")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.ink.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize()
            }

        case .volume(let level, let isMuted):
            LevelBar(level: level, isDimmed: isMuted)

        case .brightness(let level):
            LevelBar(level: level, isDimmed: false)

        case .agentDone(_, let took):
            HStack(spacing: 3) {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(SystemStatusColor.green)
                Text(ActivityFormat.short(took))
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink)
                    .lineLimit(1)
            }
            .fixedSize()

        case .agentNeedsInput:
            Text("Needs you")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(ActivityColor.amber)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var accessibilityLabel: String {
        switch notice {
        case .charging(let percent):
            "Charging, \(clampedPercent(percent)) percent"
        case .lowBattery(let percent):
            "Low battery, \(clampedPercent(percent)) percent"
        case .headphones(let status):
            if let percent = status.percent {
                "\(status.name), \(clampedPercent(percent)) percent"
            } else {
                "\(status.name) connected"
            }
        case .volume(let level, let isMuted):
            isMuted ? "Volume muted" : "Volume, \(Int((clampedLevel(level) * 100).rounded())) percent"
        case .brightness(let level):
            "Brightness, \(Int((clampedLevel(level) * 100).rounded())) percent"
        case .agentDone(let kind, let took):
            "\(kind.name) is done after \(ActivityFormat.spoken(took))"
        case .agentNeedsInput(let kind):
            "\(kind.name) needs you"
        }
    }

    private func headphoneSymbol(for kind: HeadphoneStatus.Kind) -> String {
        switch kind {
        case .airPods: "airpods"
        case .airPodsPro: "airpodspro"
        case .airPodsMax: "airpodsmax"
        case .other: "headphones"
        }
    }

    private func volumeSymbol(level: Double, isMuted: Bool) -> String {
        let value = clampedLevel(level)
        if isMuted || value <= 0.001 {
            return "speaker.slash.fill"
        } else if value < 0.34 {
            return "speaker.wave.1.fill"
        } else if value < 0.67 {
            return "speaker.wave.2.fill"
        } else {
            return "speaker.wave.3.fill"
        }
    }

    private func clampedLevel(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    private func clampedPercent(_ value: Int) -> Int {
        min(max(value, 0), 100)
    }
}

private struct LevelBar: View {
    let level: Double
    let isDimmed: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let barWidth: CGFloat = 56
    private let barHeight: CGFloat = 4

    private var fraction: CGFloat {
        guard level.isFinite else { return 0 }
        return CGFloat(min(max(level, 0), 1))
    }

    var body: some View {
        let fillWidth = fraction > 0 ? max(barHeight, barWidth * fraction) : 0
        let capsule = Capsule(style: .continuous)

        ZStack(alignment: .leading) {
            capsule
                .fill(Color.ink.opacity(isDimmed ? 0.14 : 0.22))
            capsule
                .fill(Color.ink.opacity(isDimmed ? 0.32 : 0.95))
                .frame(width: fillWidth, height: barHeight)
        }
        .frame(width: barWidth, height: barHeight)
        .mask(capsule.frame(width: barWidth, height: barHeight))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: fraction)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isDimmed)
    }
}

private struct BatteryRing: View {
    let percent: Int

    private let size: CGFloat = 13
    private let lineWidth: CGFloat = 2

    private var ringColor: Color {
        percent <= 20 ? SystemStatusColor.amber : SystemStatusColor.green
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.ink.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(max(percent, 0), 100)) / 100)
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .padding(lineWidth / 2)
    }
}
