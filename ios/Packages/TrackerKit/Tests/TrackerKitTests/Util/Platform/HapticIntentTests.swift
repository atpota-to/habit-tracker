import Testing
import TrackerKit

/// `HapticIntent` and `HapticsGate` (00 §3.13, 05 §2.35): the names of
/// utils/haptics.js's PATTERNS, and its rule for when one may fire.
@Suite struct HapticIntentTests {
    @Test func theIntentsAreTheWebsInOrder() {
        // PATTERNS' keys.
        #expect(HapticIntent.allCases.map(\.rawValue) == ["select", "light", "medium", "heavy", "success", "warning", "celebrate"])
    }

    @Test func aHapticFiresUnlessTurnedOffOrMotionIsReduced() {
        // `setHapticsEnabled(v)`: enabled = v !== false, so a missing preference is on.
        #expect(HapticsGate.shouldFire(enabled: nil, reduceMotion: false))
        #expect(HapticsGate.shouldFire(enabled: true, reduceMotion: false))
        #expect(!HapticsGate.shouldFire(enabled: false, reduceMotion: false))
        // Reduce Motion stops it whatever the preference.
        #expect(!HapticsGate.shouldFire(enabled: nil, reduceMotion: true))
        #expect(!HapticsGate.shouldFire(enabled: true, reduceMotion: true))
        #expect(!HapticsGate.shouldFire(enabled: false, reduceMotion: true))
    }
}
