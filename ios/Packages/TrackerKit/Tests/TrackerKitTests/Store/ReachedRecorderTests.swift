// What a tracker reached, written down in the store (docs/ios/port/02-store.md
// §2.24; `trackerStore.js#recordReached`, `GoalWatcher.jsx`; D-45).

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct ReachedRecorderTests {
    private let world = StoreWorld()
    private var store: TrackerStore { world.store }

    /// A number with a total to reach.
    private func goal(_ rkey: String, _ target: Int) -> RepoRecord {
        let row = world.create(.number, rkey)
        let i = store.trackers.firstIndex { $0.uri == row.uri }!
        store.trackers[i].value["inputMethod"] = "value"
        store.trackers[i].value["goal"] = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": .int(target)]
        return store.trackers[i]
    }

    private func said(_ uri: String) -> [String] {
        (store.tracker(byUri: uri).map(Reached.of) ?? []).map { "\($0["kind"]?.stringValue ?? "") \($0["at"]?.stringValue ?? "")" }
    }

    @Test func aGoalReachedIsQueuedWithItsTracker() async throws {
        await world.signInThenOffline()
        let books = goal("books", 3), other = world.create(.number, "other")
        store.trackers[store.trackers.firstIndex { $0.uri == books.uri }!].value["updatedAt"] = "2026-10-01T10:00:00.000Z"
        let recorder = ReachedRecorder(store)
        recorder.follow()
        world.log(books, 2, on: "2026-10-17")
        await world.settle()
        #expect(said(books.uri) == [])
        world.log(books, 1)
        await world.settle()
        #expect(said(books.uri) == ["goal 2026-10-18T19:20:00.000Z"] && said(other.uri) == [])
        let kept = try #require(store.tracker(byUri: books.uri))
        #expect(kept.value["updatedAt"] == "2026-10-01T10:00:00.000Z", "reaching a goal is no edit")
        #expect(world.queued.first { $0.collection == TrackerCollection.number.nsid && $0.rkey == "books" }?.record == kept.value)
        // Undone the same day.
        store.clearDay(kept, date: "2026-10-18")
        await world.settle()
        #expect(said(books.uri) == [] && store.tracker(byUri: books.uri)?.value["reached"] == nil)
    }

    /// Where things stand at the first look was reached some other time, and
    /// another account's are its own.
    @Test func theFirstLookSaysNothing() async throws {
        await world.signInThenOffline()
        let books = goal("books", 3)
        world.log(books, 5)
        let recorder = ReachedRecorder(store)
        recorder.follow()
        await world.settle()
        #expect(said(books.uri) == [])
        store.reset()
        await world.settle()
        world.network.isOnline = true
        await world.signIn("did:plc:other")
        #expect(store.trackers.allSatisfy { $0.value["reached"] == nil })
    }

    /// The list is public, and what Apple Health shows here stays on this
    /// device, whatever it comes to (00 C-305).
    @Test func neverFromAppleHealthsOwnFigures() async throws {
        let w = HealthWorld()
        await w.world.signInThenOffline()
        let steps = w.link("steps", "steps", value: ["goal": ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 100]])
        let recorder = ReachedRecorder(w.store)
        recorder.follow()
        w.health.set("steps", [HealthWorld.today: 250])
        await w.store.reconcileRecentDays()
        await w.world.settle { !w.store.readEntries(for: steps.uri).isEmpty }
        await w.world.settle()
        #expect(w.store.readEntries(for: steps.uri).map { $0.entry.value } == [250] && w.store.entries(for: steps.uri).isEmpty)
        #expect(w.store.tracker(byUri: steps.uri)?.value["reached"] == nil)
    }

    /// A copy is a new start.
    @Test func aCopyHasReachedNothing() async throws {
        await world.signInThenOffline()
        var books = goal("books", 3)
        books.value["reached"] = [["kind": "goal", "value": 3, "at": "2026-10-18T19:20:00.000Z"]]
        #expect(store.copyTracker(.number, record: books.value, source: nil)?.value["reached"] == nil)
    }

    /// What this check-in earned, with how far the next level is.
    @Test func aCheckinsLine() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let store = social.store, water = social.world.create(.number, "water"), run = social.world.create(.number, "run")
        let checkin: JSONObject = ["id": "evening", "name": "Evening", "trackers": [.string(water.uri), .string(run.uri)],
                                   "schedule": ["kind": "times", "count": 1]]
        store.checkins = store.record(.checkins, "self", ["checkins": [.object(checkin)]])
        let entry = social.world.log(water, 1)
        store.checkinRecords = [store.record(.checkin, "evening-2026-10-18-1", [
            "checkin": "evening", "date": "2026-10-18", "n": 1, "answered": [.string(water.uri)], "entries": [.string(entry.uri)],
            "skipped": [.string(run.uri)], "startedAt": "2026-10-18T19:00:00.000Z", "finishedAt": "2026-10-18T19:20:00.000Z",
        ])]
        let model = LevelingModel(social.cx), read = store.checkinSummary(for: "evening", rkey: nil, now: social.world.clock.now(), desktop: false, health: [:])
        let summary = try #require(read.summary)
        #expect(summary.answers == Leveling.CheckinAnswers(uris: [water.uri], rkeys: [entry.rkey], since: "2026-10-18T19:00:00.000Z",
                                                           until: "2026-10-18T19:20:00.000Z"))
        // Two trackers × 20, and the day's first.
        #expect(model.summary.xp == 60 && model.earned(by: summary, locale: Locale(identifier: "en_GB")) == EarnedWords(value: "20 XP", rule: "40 to level 2"))
    }
}
