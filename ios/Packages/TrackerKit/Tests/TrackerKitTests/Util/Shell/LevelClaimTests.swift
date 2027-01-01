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

    private typealias Step = LevelClaim.Step

    /// `claimStep`, as `scripts/check-leveling.mjs` has it.
    private func step(_ level: Int, _ publicLevel: Int? = nil, record: Int? = nil, device: Int? = nil, loaded: Bool = true) -> LevelClaim.Step {
        LevelClaim.step(level: level, publicLevel: publicLevel ?? level, marks: .init(record: record, device: device), loaded: loaded)
    }

    @Test func onceAndNeverFromASnapshot() {
        #expect(step(4, record: 3, device: 3, loaded: false) == .nothing)
        #expect(step(4) == Step(record: 4, device: 4), "the first ever: taken without a word")
        #expect(step(5, record: 4, device: 4) == Step(saysFrom: 4, record: 5, device: 5))
        #expect(step(5, record: 5, device: 5) == .nothing, "said already")
        #expect(step(3, record: 5, device: 5) == .nothing, "never lowered")
        #expect(step(5, record: 5, device: 4) == Step(device: 5), "said on another device")
        #expect(step(5, record: 4) == Step(saysFrom: 4, record: 5, device: 5), "a device with no mark goes by the record")
    }

    /// The public record never holds a level private spaces lifted.
    @Test func whatPrivateSpacesLifted() {
        #expect(step(13, 1, record: 1, device: 12) == Step(saysFrom: 12, device: 13), "said, and kept here")
        #expect(step(13, 1) == Step(record: 1, device: 13), "the first ever")
        #expect(step(13, 1, record: 1) == Step(device: 13), "a new device can't tell whether it was said")
        #expect(step(13, 2, record: 1, device: 13) == Step(record: 2), "the public one follows by itself")
        for level in 1...15 {
            for publicLevel in 1...level {
                for (record, device) in [(nil, nil), (1, nil), (4, 1), (nil, 9), (4, 9)] as [(Int?, Int?)] {
                    #expect((step(level, publicLevel, record: record, device: device).record ?? 0) <= publicLevel)
                }
            }
        }
    }

    @Test func theHighestOfTheTwo() {
        #expect(LevelClaim.Marks().claimed == nil && LevelClaim.Marks(record: 3).claimed == 3)
        #expect(LevelClaim.Marks(record: 3, device: 7).claimed == 7 && LevelClaim.Marks(record: 8, device: 7).claimed == 8)
    }

    @Test func theToast() {
        #expect(LevelClaim.words(level: 7, title: "Sapling") == "Level 7 · Sapling")
        #expect(LevelClaim.toastTTL == .seconds(8))
        #expect(LevelClaim.toastAction == "See it")
    }
}
