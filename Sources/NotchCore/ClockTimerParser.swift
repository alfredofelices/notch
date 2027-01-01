import Foundation

/// Reads the `MTTimers` value of the `com.apple.mobiletimerd` preferences, where macOS keeps the Clock app's timers.
public enum ClockTimerParser {
    /// A ringing timer that nobody dismissed stops being news after this long.
    public static let finishedLimit: TimeInterval = 3600

    public static func timers(from value: Any?, now: Date) -> [ClockTimer] {
        let entries = (value as? [String: Any])?["MTTimers"] as? [[String: Any]] ?? []
        return entries.compactMap { ($0["$MTTimer"] as? [String: Any]).flatMap { timer($0, now: now) } }
    }

    /// When the result of `timers(from:now:)` changes next without the store changing.
    public static func nextChange(of timers: [ClockTimer]) -> Date? {
        timers.compactMap { timer -> Date? in
            switch timer.phase {
            case .running(let end): end
            case .paused: nil
            case .finished(let date): date + finishedLimit
            }
        }.min()
    }

    private static func timer(_ fields: [String: Any], now: Date) -> ClockTimer? {
        guard let id = fields["MTTimerID"] as? String,
              let duration = seconds(fields["MTTimerDuration"]), duration > 0,
              let phase = phase(fields, now: now) else { return nil }
        // The timer set through the menu of older systems has an internal name.
        let title = (fields["MTTimerTitle"] as? String).flatMap { $0.isEmpty || $0 == "CURRENT_TIMER" ? nil : $0 }
        return ClockTimer(id: id, title: title, duration: duration, phase: phase)
    }

    private static func phase(_ fields: [String: Any], now: Date) -> ClockTimer.Phase? {
        // The fire time is wrapped in a dictionary named after its class.
        let fireTime = (fields["MTTimerFireTime"] as? [String: Any])?.values.lazy.compactMap { $0 as? [String: Any] }.first
        switch fields["MTTimerState"] as? Int {
        case 1:
            guard let fired = date(fields["MTTimerFiredDate"]) else { return nil }
            if let dismissed = date(fields["MTTimerDismissedDate"]), dismissed >= fired { return nil }
            return finished(at: fired, now: now)
        case 2:
            return seconds(fireTime?["MTTimerTimeInterval"]).map { .paused(remaining: $0) }
        case 3:
            guard let end = date(fireTime?["MTTimerTimeDate"]), end.timeIntervalSince(now) <= maximum else { return nil }
            return end > now ? .running(endsAt: end) : finished(at: end, now: now)
        default:
            return nil
        }
    }

    private static func finished(at date: Date, now: Date) -> ClockTimer.Phase? {
        let age = now.timeIntervalSince(date)
        return age >= 0 && age < finishedLimit ? .finished(at: date) : nil
    }

    /// Clock allows a day; anything far beyond that is not a timer.
    private static let maximum: TimeInterval = 7 * 86400

    private static func seconds(_ value: Any?) -> TimeInterval? {
        (value as? Double).flatMap { $0 >= 0 && $0 <= maximum ? $0 : nil }
    }

    private static func date(_ value: Any?) -> Date? {
        let date = value as? Date ?? (value as? Double).map(Date.init(timeIntervalSinceReferenceDate:))
        return date.flatMap { $0.timeIntervalSinceReferenceDate.isFinite ? $0 : nil }
    }
}
