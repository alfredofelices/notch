import Foundation

/// Tells brightness changed with the keyboard apart from ambient light, dimming before sleep and waking.
///
/// macOS reports how long ago the last "system defined" event happened. The brightness, volume and media keys
/// send those, but so does every mouse click, at the same moment as the click itself.
public enum SystemKeyPress {
    /// The level keeps moving for a moment after the key.
    public static let window: TimeInterval = 1
    private static let sameEvent: TimeInterval = 0.05

    /// Ages are in seconds, all taken at the same moment.
    public static func isRecent(systemEventAge: TimeInterval, clickAges: [TimeInterval]) -> Bool {
        systemEventAge <= window && !clickAges.contains { abs($0 - systemEventAge) <= sameEvent }
    }
}
