// The free limits in the store (D-43; docs/ios/port/00-conventions.md §7,
// C-304): what it marks, what it refuses and says, what it never does, and the
// server's answer kept on the device (`scripts/check-limits.mjs`' store
// group).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct LimitsStoreTests {
    typealias V = StoreVectors

    static let two = FreeLimits(trackers: 2, boards: 1)
    let world = StoreWorld()
    var store: TrackerStore { world.store }

    private func answer(_ limits: FreeLimits? = two, active: Bool = false, endedAt: String? = nil) -> SupportAnswer {
        .status(SupportInfo(ok: true, supporter: active || endedAt != nil ? SupporterInfo(active: active, endedAt: endedAt) : nil, limits: limits))
    }

    /// Three trackers, a second apart, the oldest first in what it answers.
    private func three() -> [RepoRecord] {
        ["one", "two", "three"].map { name in
            world.clock.advance(seconds: 1)
            return world.create(.number, name)
        }
    }

    /// The last thing it said.
    private var said: String? { world.toasts.toasts.last?.message }
    private func past() -> [String] { store.trackers.filter { $0.overLimit != nil }.map(\.rkey) }

    @Test func theOldestStayInUse() async throws {
        await world.signInThenOffline()
        let made = three()
        #expect(past().isEmpty && store.room == LimitsRoom(), "nothing known limits nothing")
        store.keepSupport(answer(), for: V.me)
        #expect(past() == ["three"] && store.currentTracker(made[2].uri)?.overLimit == 2)
        #expect(store.room == LimitsRoom(limits: Self.two, trackers: 0, boards: 1, past: 1))
        // The mark is never in a record.
        #expect(store.currentTracker(made[2].uri)?.value == made[2].value)

        // Archiving one lets the next in.
        #expect(store.toggleArchive(made[0]) == OkResult(ok: true))
        #expect(past().isEmpty && store.room.trackers == 0)
        // It can't come back while the two are in use, and says so.
        let full = "You can keep 2 active trackers without supporting the app. Archive one to make room."
        #expect(!store.toggleArchive(try #require(store.currentTracker(made[0].uri))).ok)
        #expect(store.currentTracker(made[0].uri)?.tracker.isArchived == true && said == full)
        #expect(store.createTracker(.number, fields: ["name": "Four"]) == nil && store.trackers.count == 3)
        // One made to join someone else's challenge is never refused.
        #expect(store.createTracker(.number, fields: ["name": "Four"], free: true) != nil)
    }

    @Test func pastItNothingIsLogged() async throws {
        await world.signInThenOffline()
        let made = three()
        store.keepSupport(answer(), for: V.me)
        let before = world.queued.count
        store.logNumber(made[2], value: 3)
        #expect(world.queued.count == before && store.entries(for: made[2].uri).isEmpty)
        #expect(said == LimitsWords.readOnly(2))
        store.logNumber(made[0], value: 3)
        #expect(store.entries(for: made[0].uri).count == 1, "one in use still logs")
        // It is yours all the same: it can be renamed, archived and deleted.
        store.updateTracker(made[2], ["name": .set("Third")])
        #expect(store.currentTracker(made[2].uri)?.value["name"] == "Third")
        await store.deleteTracker(made[2])
        #expect(store.trackers.count == 2 && store.room.past == 0)
    }

    @Test func boards() async throws {
        await world.signInThenOffline()
        let first = try #require(store.createDashboard(["title": "Week"]))
        world.clock.advance(seconds: 1)
        let second = try #require(store.createDashboard(["title": "Month"]))
        store.keepSupport(answer(), for: V.me)
        #expect(store.dashboards.filter { $0.overLimit != nil }.map(\.rkey) == [second.rkey] && store.room.hasNoBoard)
        #expect(store.createDashboard(["title": "Year"]) == nil && said == LimitsWords.boardsFull(1))
        store.updateDashboard(second, ["title": .set("July")])
        #expect(store.dashboardByUri(second.uri)?.value["title"] == "Month" && said == LimitsWords.boardReadOnly(1))
        #expect(store.createWidget(dashboardUri: second.uri, fields: ["type": "line"]) == nil)
        store.updateDashboard(first, ["title": .set("Days")])
        #expect(store.dashboardByUri(first.uri)?.value["title"] == "Days")
        // It can be deleted, and the next one then made.
        store.deleteDashboard(second)
        #expect(store.dashboards.count == 1 && store.dashboards.allSatisfy { $0.overLimit == nil })
    }

    @Test func aChallengesTrackerCountsTowardNothingWhileItRuns() async throws {
        await world.signInThenOffline()
        let made = three()
        let theirs = "at://did:plc:mira/\(TrackerCollection.challenge.nsid)/c1"
        store.participations = [store.record(.challengeParticipant, "p", [
            "challenge": .string(theirs), "tracker": .string(made[2].uri), "joinedVia": "clone",
        ])]
        store.keepSupport(answer(), for: V.me)
        #expect(past().isEmpty && store.room.trackers == 0)
        store.keepChallengesOver([theirs])
        #expect(past() == ["three"], "over, it counts again")
    }

    // MARK: The answer kept

    @Test func supportLiftsThem() async throws {
        await world.signInThenOffline()
        _ = three()
        store.keepSupport(answer(), for: V.me)
        store.keepSupport(answer(active: true), for: V.me)
        #expect(past().isEmpty && store.room == LimitsRoom())
        // What this phone was just sold doesn't wait for the server.
        store.keepSupport(answer(), for: V.me)
        #expect(past() == ["three"])
        store.keepSupportHere(true)
        #expect(past().isEmpty && store.room == LimitsRoom())
        store.keepSupportHere(false)
        #expect(past() == ["three"])
        // An answer to a purchase says nothing of the limits, and leaves them.
        store.keepSupport(.supporter(SupporterInfo(active: false)), for: V.me)
        #expect(store.support?.limits == Self.two && past() == ["three"])
        store.keepSupport(.supporter(SupporterInfo(active: true)), for: V.me)
        #expect(store.support?.limits == Self.two && past().isEmpty)
    }

    @Test func thirtyDaysAfterItEnded() async throws {
        await world.signInThenOffline()
        _ = three()
        store.keepSupport(answer(endedAt: "2026-10-01T00:00:00.000Z"), for: V.me)
        #expect(past().isEmpty)
        world.clock.advance(seconds: 14 * 86400)
        store.countLimits()
        #expect(past() == ["three"])
    }

    /// Full access without paying (web D-55) is kept with the reading, so what
    /// ended is said by name; a provider someone pays is not.
    @Test func howItCameIsKept() async throws {
        await world.signInThenOffline()
        for (source, via) in [("anisota", SupportReading.Via.anisota), ("grant", .grant), ("invites", .invites), ("stripe", nil), (nil, nil)] {
            let info = SupporterInfo(active: false, source: source, endedAt: "2026-10-01T00:00:00.000Z")
            store.keepSupport(.status(SupportInfo(ok: true, supporter: info, limits: Self.two)), for: V.me)
            #expect(store.support?.via == via)
        }
        #expect(LimitsWords.ended(.anisota) == "Your Anisota membership has ended.")
    }

    @Test func itOutlivesTheAppAndGoesWithTheAccount() async throws {
        await world.signInThenOffline()
        _ = three()
        store.keepSupport(answer(), for: V.me)
        store.persistNow()
        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        await next.signInThenOffline()
        #expect(next.store.support?.limits == Self.two)
        #expect(next.store.trackers.filter { $0.overLimit != nil }.count == 1)
        next.store.reset()
        #expect(next.store.support == nil && next.store.room == LimitsRoom())
        next.store.forgetAccountOnDevice(V.me)
        #expect(next.device.kv.string(forKey: "tracker-support-\(V.me)") == nil)
    }

    @Test func anotherAccountsAnswerIsKeptForIt() async throws {
        await world.signInThenOffline()
        _ = three()
        store.keepSupport(answer(), for: "did:plc:else")
        #expect(store.support == nil && past().isEmpty)
        #expect(store.heldSupport(of: "did:plc:else")?.limits == Self.two)
    }
}
