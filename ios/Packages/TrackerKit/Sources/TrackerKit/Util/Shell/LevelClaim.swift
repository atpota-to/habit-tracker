// When a rise in level is said
// (docs/ios/port/11-screens-home-checkin.md §2.11;
// `src/app/effects/LevelWatcher.jsx`). The derived level isn't steady just
// after a launch (the local count settles first, then the AppView's can raise
// it), so it is read only once it has held, and a passing low reading never
// lowers what was claimed. The levels come in; nothing is worked out here.

import Foundation

public enum LevelClaim {
    /// How long a level holds before it is read.
    public static let settle: Duration = .milliseconds(1500)
    /// How long the toast stays.
    public static let toastTTL: Duration = .seconds(8)
    /// The toast's action, which opens achievements.
    public static let toastAction = "See it"

    /// Whether to start waiting for `level` to hold. `level` is nil until the
    /// levels are ready. While celebrations are held (the check-in's cards) a
    /// rise waits; the first-time adoption is silent, so it needn't.
    public static func isWaiting(level: Int?, claimed: Int?, celebrationsHeld: Bool) -> Bool {
        level != nil && !(celebrationsHeld && claimed != nil)
    }

    public enum Step: Sendable, Hashable {
        case nothing
        /// The first time: claim it without a word.
        case adopt(Int)
        /// Say it, then claim it.
        case raise(Int)

        /// The level to claim (`markLevelClaimed`), if any.
        public var claims: Int? {
            switch self {
            case .nothing: nil
            case .adopt(let level), .raise(let level): level
            }
        }
    }

    /// What a level that has held does. `loaded`: a load this session came
    /// back whole (`loadedAt`), since adopting from a snapshot or a failed
    /// read could write a record built on nothing.
    public static func step(level: Int, claimed: Int?, loaded: Bool) -> Step {
        guard loaded else { return .nothing }
        guard let claimed else { return .adopt(level) }
        return level > claimed ? .raise(level) : .nothing
    }

    /// The toast: `Level 7 · Sapling`. `title` is
    /// `titleUnlockedBetween(claimed, level) ?? titleForLevel(level)`.
    public static func words(level: Int, title: String) -> String { "Level \(level) · \(title)" }
}
