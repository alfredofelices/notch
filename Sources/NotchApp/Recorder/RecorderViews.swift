import NotchCore
import SwiftUI
import UniformTypeIdentifiers

/// Starts and stops recordings, and lists the latest. Fills `IslandGeometry.expandedSize`.
struct RecorderPageView: View {
    struct Content {
        var startedAt: Date?
        var levels: [Double] = []
        var recordings: [Recording] = []
        var playing: URL?
        var problem: String?
        var isDenied = false
    }

    let content: Content
    let topInset: CGFloat
    var toggle: () -> Void = {}
    var play: (Recording) -> Void = { _ in }
    var delete: (Recording) -> Void = { _ in }
    var showFolder: () -> Void = {}
    var openPrivacySettings: () -> Void = {}

    var body: some View {
        HStack(spacing: 16) {
            RecordButton(isRecording: content.startedAt != nil, size: topInset > 0 ? 48 : 56, action: toggle)
            details.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .padding(.top, topInset > 0 ? topInset + 2 : 12)
        .padding(.bottom, 15)
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private var details: some View {
        if let startedAt = content.startedAt {
            VStack(alignment: .leading, spacing: 4) {
                VisibleTimeline(schedule: .periodic(from: startedAt, by: 1)) { now in
                    Text(PlaybackClock.label(max(0, now.timeIntervalSince(startedAt))))
                        .font(.system(size: 30, weight: .light).monospacedDigit())
                        .foregroundStyle(.ink)
                }
                LevelBars(levels: content.levels).frame(height: 26)
            }
            .padding(.trailing, 8)
        } else if content.isDenied {
            VStack(alignment: .leading, spacing: 7) {
                message("Notch may not use the microphone")
                Button("Open Settings", action: openPrivacySettings).buttonStyle(PillButtonStyle())
            }
        } else if content.recordings.isEmpty {
            message(content.problem ?? "Click to record a voice note")
        } else {
            VStack(spacing: 0) {
                if let problem = content.problem { message(problem).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(content.recordings.prefix(rows)) { recording in
                    RecordingRow(recording: recording, isPlaying: recording.url == content.playing,
                                 play: { play(recording) }, delete: { delete(recording) }, showFolder: showFolder)
                }
            }
        }
    }

    private var rows: Int { content.problem == nil ? 3 : 2 }

    private func message(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .medium)).foregroundStyle(.ink.opacity(0.6))
    }
}

private struct RecordButton: View {
    let isRecording: Bool
    let size: CGFloat
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.ink.opacity(0.35), lineWidth: 3)
                RoundedRectangle(cornerRadius: isRecording ? 5 : size / 2, style: .continuous)
                    .fill(SystemStatusColor.red)
                    .frame(width: size * (isRecording ? 0.4 : 0.74), height: size * (isRecording ? 0.4 : 0.74))
            }
            .frame(width: size, height: size)
            .contentShape(.circle)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: isRecording)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRecording ? "Stop recording" : "Record")
    }
}

private struct RecordingRow: View {
    let recording: Recording
    let isPlaying: Bool
    let play: () -> Void
    let delete: () -> Void
    let showFolder: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            button(isPlaying ? "stop.fill" : "play.fill", isPlaying ? "Stop" : "Play", action: play)
            HStack(spacing: 6) {
                Text(recording.date, format: Calendar.current.isDateInToday(recording.date)
                    ? .dateTime.hour().minute() : .dateTime.day().month().hour().minute())
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.ink)
                Text(ActivityFormat.short(recording.length))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.ink.opacity(0.55))
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .contentShape(.rect)
            .overlay { DragHandle(files: [(recording.url, NSWorkspace.shared.icon(for: .mpeg4Audio))], onDoubleClick: play) }
            .help("Drag to use it in another app")
            .accessibilityElement(children: .combine)
            button("folder", "Show in Finder", action: showFolder)
            button("trash", "Move to Trash", action: delete)
        }
        .frame(maxHeight: .infinity)
    }

    private func button(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.ink.opacity(0.75))
                .frame(width: 24, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel("\(label), recording of \(recording.date.formatted(date: .abbreviated, time: .shortened))")
    }
}

private struct LevelBars: View {
    let levels: [Double]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { index in
                GeometryReader { area in
                    Capsule().fill(SystemStatusColor.red.opacity(0.35 + 0.65 * levels[index]))
                        .frame(height: max(3, area.size.height * levels[index]))
                        .frame(maxHeight: .infinity)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Breathes slowly while the microphone is on.
struct RecordingDot: NSViewRepresentable {
    func makeNSView(context: Context) -> RecordingDotView { RecordingDotView() }
    func updateNSView(_ view: RecordingDotView, context: Context) {
        view.isPulsing = !context.environment.accessibilityReduceMotion
    }
}

private final class RecordingDotView: PulsingNSView {
    private let dot = CAShapeLayer()

    override init() {
        super.init()
        dot.fillColor = NSColor(SystemStatusColor.red).cgColor
        content.addSublayer(dot)
    }

    override func draw(in rect: CGRect) {
        dot.frame = rect
        dot.path = CGPath(ellipseIn: rect, transform: nil)
    }
}

/// Closed island while recording. Fills `IslandGeometry.wideCompactSize`.
struct CompactRecordingView: View {
    let startedAt: Date
    let wingWidth: CGFloat

    var body: some View {
        VisibleTimeline(schedule: .periodic(from: startedAt, by: 1)) { now in
            let elapsed = max(0, now.timeIntervalSince(startedAt))
            ActivityWings(wingWidth: wingWidth) {
                RecordingDot().frame(width: 11, height: 11).padding(.leading, 3)
            } right: {
                WingText(text: PlaybackClock.label(elapsed), color: .ink)
            }
            .accessibilityLabel("Recording, \(ActivityFormat.spoken(elapsed))")
        }
    }
}
