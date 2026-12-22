// LevelClaim (docs/ios/port/11-screens-home-checkin.md §2.11;
// `src/app/effects/LevelWatcher.jsx`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LevelClaimTests {
    @Test func whenItWaitsForTheLevelToHold() {
        #expect(LevelClaim.isWaiting(level: 7, claimed: 6, celebrationsHeld: false))
        #expect(!LevelClaim.isWaiting(level: nil, claimed: 6, celebrationsHeld: false), "the levels aren't ready")
        #expect(!LevelClaim.isWaiting(level: 7, claimed: 6, celebrationsHeld: true), "a rise waits for the cards to end")
        #expect(LevelClaim.isWaiting(level: 7, claimed: nil, celebrationsHeld: true), "adopting is silent")
        #expect(LevelClaim.settle == .milliseconds(1500))
    }

    @Test func adoptThenRaise() {
        #expect(LevelClaim.step(level: 7, claimed: nil, loaded: true) == .adopt(7))
        #expect(LevelClaim.step(level: 7, claimed: 6, loaded: true) == .raise(7))
        #expect(LevelClaim.step(level: 7, claimed: 7, loaded: true) == .nothing)
        #expect(LevelClaim.step(level: 5, claimed: 7, loaded: true) == .nothing, "never lowered")
        // From a snapshot or a failed read: neither.
        #expect(LevelClaim.step(level: 7, claimed: nil, loaded: false) == .nothing)
        #expect(LevelClaim.step(level: 7, claimed: 6, loaded: false) == .nothing)
        #expect(LevelClaim.Step.adopt(7).claims == 7 && LevelClaim.Step.raise(8).claims == 8 && LevelClaim.Step.nothing.claims == nil)
    }

    @Test func theToast() {
        #expect(LevelClaim.words(level: 7, title: "Sapling") == "Level 7 · Sapling")
        #expect(LevelClaim.toastTTL == .seconds(8))
        #expect(LevelClaim.toastAction == "See it")
    }
}
