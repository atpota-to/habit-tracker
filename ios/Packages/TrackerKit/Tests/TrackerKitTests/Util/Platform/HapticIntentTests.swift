// The haptic gate: `src/utils/haptics.js` (docs/ios/port/05-utils-trackers.md
// §2.35, §3.3).

import Testing
@testable import TrackerKit

@Suite struct HapticIntentTests {
    @Test func theIntents() {
        #expect(HapticIntent.allCases.map(\.rawValue) == ["select", "light", "medium", "heavy", "success", "warning", "celebrate"])
    }

    @Test(arguments: [(nil, false, true), (true, false, true), (false, false, false),
                      (nil, true, false), (true, true, false), (false, true, false)] as [(Bool?, Bool, Bool)])
    func onUnlessTurnedOffOrMotionIsReduced(_ enabled: Bool?, _ reduceMotion: Bool, _ fires: Bool) {
        #expect(HapticsGate.shouldFire(enabled: enabled, reduceMotion: reduceMotion) == fires)
    }
}
