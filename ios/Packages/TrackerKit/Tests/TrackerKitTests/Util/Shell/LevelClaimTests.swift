import Foundation
import Testing
import TrackerKit

/// 11 §2.11's LevelWatcher, the rule of `effects/LevelWatcher.jsx`: adopt
/// the level silently the first time, say a rise, never lower.
///
/// The web has no check script for the component (it needs React to run),
/// so these cases are read from its source.
@Suite struct LevelClaimTests {
    @Test func constants() {
        #expect(LevelClaim.settle == .milliseconds(1500))
        #expect(LevelClaim.toastTTL == .seconds(8))
        #expect(LevelClaim.actionLabel == "See it")
    }

    @Test func watches() {
        // Leveling is ready with a level, and nothing holds celebrations.
        #expect(LevelClaim.watches(ready: true, level: 7, held: false, claimed: 6))
        #expect(LevelClaim.watches(ready: true, level: 7, held: false, claimed: nil))
        // Not ready, or no level yet: nothing to watch.
        #expect(!LevelClaim.watches(ready: false, level: 7, held: false, claimed: 6))
        #expect(!LevelClaim.watches(ready: true, level: nil, held: false, claimed: 6))
        // While celebrations are held (the check-in's cards) a rise waits.
        #expect(!LevelClaim.watches(ready: true, level: 7, held: true, claimed: 6))
        // The first-time adoption is silent, so it need not.
        #expect(LevelClaim.watches(ready: true, level: 7, held: true, claimed: nil))
        // A claimed level of zero is a claim.
        #expect(!LevelClaim.watches(ready: true, level: 1, held: true, claimed: 0))
    }

    @Test func decide() {
        // No claimed level: adopt it, without a word.
        #expect(LevelClaim.decide(level: 7, claimed: nil, loaded: true) == .adopt(level: 7))
        #expect(LevelClaim.decide(level: 1, claimed: nil, loaded: true) == .adopt(level: 1))
        // Only after a load this session came back complete: never from a snapshot or a failed read.
        #expect(LevelClaim.decide(level: 7, claimed: nil, loaded: false) == .nothing)
        #expect(LevelClaim.decide(level: 7, claimed: 3, loaded: false) == .nothing)
        // The level rose: say so.
        #expect(LevelClaim.decide(level: 7, claimed: 6, loaded: true) == .raise(level: 7, from: 6))
        #expect(LevelClaim.decide(level: 9, claimed: 3, loaded: true) == .raise(level: 9, from: 3))
        #expect(LevelClaim.decide(level: 1, claimed: 0, loaded: true) == .raise(level: 1, from: 0))
        // The same level, and a lower one from a passing reading: nothing. Never lowers.
        #expect(LevelClaim.decide(level: 7, claimed: 7, loaded: true) == .nothing)
        #expect(LevelClaim.decide(level: 4, claimed: 7, loaded: true) == .nothing)
    }

    @Test func toastText() {
        #expect(LevelClaim.toastText(level: 7, rank: "Sapling") == "Level 7 \u{B7} Sapling")
        #expect(LevelClaim.toastText(level: 12, rank: "Committed") == "Level 12 · Committed")
    }
}
