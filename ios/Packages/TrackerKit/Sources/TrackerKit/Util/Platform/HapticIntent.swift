// The haptic intents and the gate every one passes
// (docs/ios/port/05-utils-trackers.md §2.35, §3.3; 00-conventions.md §3.11;
// `src/utils/haptics.js`). Only the names and the rule are here: the app's
// `Haptics.fire` and `HapticIntent.feedback` draw them (00 §4.4).
//
// The JS keeps `enabled` as module state; here the caller passes the stored
// preference each time.

import Foundation

/// What a tap means, never a waveform: the app maps each to a feedback.
public enum HapticIntent: String, Sendable, CaseIterable {
    case select, light, medium, heavy, success, warning, celebrate
}

public enum HapticsGate {
    /// Whether an intent may fire: `preferences.haptics` isn't `false` (nil,
    /// never set, is on) and Reduce Motion is off.
    public static func shouldFire(enabled: Bool?, reduceMotion: Bool) -> Bool {
        enabled != false && !reduceMotion
    }
}
