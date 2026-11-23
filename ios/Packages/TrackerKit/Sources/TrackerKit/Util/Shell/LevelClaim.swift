// app/effects/LevelWatcher.jsx, its rule (11 §2.11): saying so in a toast
// when the level genuinely rises, never in a modal.
//
// The derived level is unsteady right after launch (the local derivation
// settles first, then the AppView's XP can raise it), so the watcher waits
// for the level to hold, and never lowers `claimedLevel` from a passing
// reading. The first time (no `claimedLevel`) it adopts the level without a
// word, and only after a load this session came back complete: adopting
// from a snapshot or a failed read could write a progress record built on
// nothing. While a screen holds celebrations (the check-in's cards) a rise
// waits, and is said when the hold ends.
//
// The app's `LevelWatcher` runs the timer and the effects; this is what it
// asks.

public enum LevelClaim {
    /// How long the level must hold before it is acted on.
    public static let settle: Duration = .milliseconds(1500)
    /// How long the toast of a rise stays.
    public static let toastTTL: Duration = .milliseconds(8000)
    /// The toast's action, which opens Achievements.
    public static let actionLabel = "See it"

    /// What to do once the level has held.
    public enum Decision: Sendable, Equatable {
        /// Nothing: no complete load yet this session, or no rise.
        case nothing
        /// The first time: take the level as claimed, silently.
        case adopt(level: Int)
        /// The level rose: say so, then take it as claimed.
        case raise(level: Int, from: Int)
    }

    /// Whether the watcher waits on this reading at all: leveling is ready
    /// with a level, and celebrations are not held. A first-time adoption
    /// is silent, so it does not wait for a hold to end.
    public static func watches(ready: Bool, level: Int?, held: Bool, claimed: Int?) -> Bool {
        guard ready, level != nil else { return false }
        return !(held && claimed != nil)
    }

    /// What the watcher does when the level has held for `settle`.
    /// `loaded` is whether a load this session came back complete
    /// (`loadedAt`); `claimed` is the level as it is claimed at that
    /// moment. A level at or below the claimed one changes nothing.
    public static func decide(level: Int, claimed: Int?, loaded: Bool) -> Decision {
        guard loaded else { return .nothing }
        guard let claimed else { return .adopt(level: level) }
        return level > claimed ? .raise(level: level, from: claimed) : .nothing
    }

    /// The toast of a rise: `Level 7 · Sapling`. `rank` is the title the
    /// rise unlocked, else the level's own (04's
    /// `titleUnlockedBetween(claimed, level) ?? titleForLevel(level)`).
    public static func toastText(level: Int, rank: String) -> String {
        "Level \(level) · \(rank)"
    }
}
