// When a rise in level is said, and what is kept of it
// (docs/ios/port/11-screens-home-checkin.md §2.11; `src/utils/levelClaim.js`,
// `src/app/effects/LevelWatcher.jsx`). The derived level isn't steady just
// after a launch (the local count settles first, then the AppView's can raise
// it), so it is read only once it has held, and a passing low reading never
// lowers a mark. The levels come in; nothing is worked out here.
//
// Two marks of the highest level already said. The progress record's
// `claimedLevel` is public and follows the account, so it holds only the level
// other people can see; one that private spaces lifted higher would tell them
// how much is in there. This device's (`TrackerStore.levelSaid`, in its
// snapshot) holds your own level whole.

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

    /// The marks as they stand, nil for none.
    public struct Marks: Sendable, Hashable {
        /// The progress record's `claimedLevel`.
        public var record: Int?
        /// This device's `levelSaid`.
        public var device: Int?

        public init(record: Int? = nil, device: Int? = nil) {
            self.record = record
            self.device = device
        }

        /// The highest level said, as far as this device can tell.
        public var claimed: Int? { [record, device].compactMap(\.self).max() }
    }

    /// What to do: say the rise from `saysFrom`, and the marks to write, nil
    /// to leave one as it is.
    public struct Step: Sendable, Hashable {
        public var saysFrom: Int?
        public var record: Int?
        public var device: Int?

        public init(saysFrom: Int? = nil, record: Int? = nil, device: Int? = nil) {
            self.saysFrom = saysFrom
            self.record = record
            self.device = device
        }

        public static let nothing = Step()
    }

    /// `claimStep`: what a level that has held does. `publicLevel`: what other
    /// people see of it. `loaded`: a load this session came back whole
    /// (`loadedAt`), since a mark made from a snapshot or a failed read would
    /// stand on nothing.
    ///
    /// The first level ever read is taken without a word, and so is the first
    /// one on a device where private spaces make up part of it: the record
    /// can't say whether it was said elsewhere.
    public static func step(level: Int, publicLevel: Int, marks: Marks, loaded: Bool) -> Step {
        guard loaded else { return .nothing }
        let seen = min(level, publicLevel), from = marks.claimed
        let isUnknown = from == nil || (marks.device == nil && level > publicLevel)
        return Step(saysFrom: isUnknown ? nil : from.flatMap { level > $0 ? $0 : nil },
                    record: marks.record.map { seen > $0 } ?? true ? seen : nil,
                    device: marks.device.map { level > $0 } ?? true ? level : nil)
    }

    /// The toast: `Level 7 · Sapling`. `title` is
    /// `titleUnlockedBetween(claimed, level) ?? titleForLevel(level)`.
    public static func words(level: Int, title: String) -> String { "Level \(level) · \(title)" }
}
