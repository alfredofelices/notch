import NotchCore
import Testing

@Test func decodesOnlySupportedAuxKeys() {
    for key in [SystemKey.Key.volumeUp, .volumeDown, .brightnessUp, .brightnessDown, .mute] {
        let code = key.rawValue << 16
        let down = SystemKey(data1: code | 0x0a00)
        #expect(down?.key == key)
        #expect(down?.isDown == true)
        #expect(down?.isRepeat == false)
        #expect(SystemKey(data1: code | 0x0a01)?.isRepeat == true)
        #expect(SystemKey(data1: code | 0x0b00)?.isDown == false)
    }
    for code in [4, 16, 17, 18, 19, 20, 21, 22] {
        #expect(SystemKey(data1: code << 16 | 0x0a00) == nil)
    }
    #expect(SystemKey(data1: 0x070900) == nil)
}

@Test func stepsToTheNextGridPointInEitherDirection() {
    for fine in [true, false] {
        let step: Float = fine ? 1 / 64 : 1 / 16
        for up in [SystemKey.Key.volumeUp, .brightnessUp] {
            #expect(up.level(from: 0.5, fine: fine) == 0.5 + step)
            #expect(up.level(from: Float(0.5).nextDown, fine: fine) == 0.5 + step)
            #expect(up.level(from: 0.5 - step / 2, fine: fine) == 0.5)
            #expect(up.level(from: 1, fine: fine) == 1)
        }
        for down in [SystemKey.Key.volumeDown, .brightnessDown] {
            #expect(down.level(from: 0.5, fine: fine) == 0.5 - step)
            #expect(down.level(from: Float(0.5).nextUp, fine: fine) == 0.5 - step)
            #expect(down.level(from: 0.5 + step / 2, fine: fine) == 0.5)
            #expect(down.level(from: 0, fine: fine) == 0)
        }
    }
}

@Test func mutePreservesTheLevelAndVolumeUpRestoresSound() {
    let mute = SystemKey.Key.mute
    #expect(mute.volume(from: 0.5, muted: false, fine: false) == (0.5, true))
    #expect(mute.volume(from: 0.5, muted: true, fine: false) == (0.5, false))
    #expect(SystemKey.Key.volumeDown.volume(from: 0.01, muted: false, fine: false) == (0, true))
    #expect(SystemKey.Key.volumeUp.volume(from: 0, muted: true, fine: true) == (1 / 64, false))
    #expect(SystemKey.Key.volumeUp.volume(from: 1, muted: true, fine: false) == (1, false))
}

@Test func roundedLevelsNeverTrapAKey() {
    // A device with its own 100 steps, as read back after each press.
    var level: Float = 0
    for _ in 0..<16 { level = (SystemKey.Key.volumeUp.level(from: level, fine: false) * 100).rounded() / 100 }
    #expect(level == 1)
    for _ in 0..<16 { level = (SystemKey.Key.volumeDown.level(from: level, fine: false) * 100).rounded() / 100 }
    #expect(level == 0)
    // A quarter step away from the grid still goes to the next full step.
    #expect(SystemKey.Key.volumeUp.level(from: 9.25 / 16, fine: false) == 10.0 / 16)
    #expect(SystemKey.Key.volumeDown.level(from: 9.25 / 16, fine: false) == 9.0 / 16)
}
