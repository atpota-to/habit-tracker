// utils/haptics.js, the names only (00 §3.13, 05 §2.35). The engine is the
// app's (`Platform/Haptics.swift`, UIKit feedback generators); TrackerKit
// keeps the intents, so the store can name one on Linux, and the rule for
// when one may fire.

/// What a haptic is for. Call sites name an intent, never a pattern.
public enum HapticIntent: String, Sendable, CaseIterable {
    /// A tab switch, a chip picked.
    case select
    /// A tap landed: a log saved, a like.
    case light
    /// A state flipped: a yes or no marked done, a drag picked up.
    case medium
    /// A drop, a commit.
    case heavy
    /// A goal met, a step completed.
    case success
    /// A destructive choice revealed.
    case warning
    /// A level up, a streak burst.
    case celebrate
}

public enum HapticsGate {
    /// Whether a haptic may fire: the synced preference is not off
    /// (`preferences.haptics !== false`, so a missing one is on) and Reduce
    /// Motion is not on.
    public static func shouldFire(enabled: Bool?, reduceMotion: Bool) -> Bool {
        enabled != false && !reduceMotion
    }
}
