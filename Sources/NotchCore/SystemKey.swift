/// The subset of NX_SUBTYPE_AUX_CONTROL_BUTTONS that can show a notice.
public struct SystemKey: Sendable {
    public enum Key: Int, Sendable {
        case volumeUp = 0, volumeDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7

        public var isBrightness: Bool { self == .brightnessUp || self == .brightnessDown }

        public func level(from level: Float, fine: Bool) -> Float {
            guard self != .mute else { return level }
            let steps: Float = fine ? 64 : 16
            // Headphones round the level they are given. Without some slack, a key would lead to the same step forever.
            let scaled = level * steps
            let position = abs(scaled - scaled.rounded()) < 0.2 ? scaled.rounded() : scaled
            let next = self == .volumeUp || self == .brightnessUp
                ? position.rounded(.down) + 1 : position.rounded(.up) - 1
            return min(1, max(0, next / steps))
        }

        public func volume(from current: Float, muted: Bool, fine: Bool) -> (level: Float, muted: Bool) {
            if self == .mute { return (current, !muted) }
            let next = level(from: current, fine: fine)
            return (next, next == 0 || (muted && self == .volumeDown))
        }
    }

    public let key: Key
    public let isDown: Bool
    public let isRepeat: Bool

    public init?(data1: Int) {
        let state = (data1 >> 8) & 0xff
        guard state == 0x0a || state == 0x0b, let key = Key(rawValue: data1 >> 16) else { return nil }
        self.key = key
        isDown = state == 0x0a
        isRepeat = data1 & 1 != 0
    }
}
