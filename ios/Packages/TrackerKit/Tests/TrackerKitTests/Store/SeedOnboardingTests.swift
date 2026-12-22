// First run's trackers and areas (docs/ios/port/02-store.md §2.20;
// `src/state/trackerStore.js#seedOnboarding`): what was picked, once each
// however many picks share it, made as any other tracker is, so it works with
// no network.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SeedOnboardingTests {
    typealias V = StoreVectors
    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static func item(_ id: String?, _ name: String, _ substrate: Substrate = .number, _ more: JSONObject = [:]) -> SeedItem {
        SeedItem(id: id, substrate: substrate, fields: more.merging(["name": .string(name)]) { $1 })
    }

    static func names(_ rows: [RepoRecord]) -> [String?] { rows.map { $0.value["name"]?.stringValue } }

    /// Two personas share Water: it is one tracker, in both their areas.
    @Test func onceEach() async throws {
        await world.signIn()
        world.network.isOnline = false
        let made = store.seedOnboarding(items: [
            Self.item("water", "Water"), Self.item("run", "Run", .dataset), Self.item("water", "Water again"),
            Self.item(nil, "My own"), Self.item(nil, "My own"), Self.item("", "Mine too", .list),
        ], groups: [
            FolderDef(name: "Body", ids: ["run", "gone", "water", "run"]), FolderDef(name: "Empty", ids: ["gone"]), FolderDef(name: "None", ids: []),
            FolderDef(name: "Home", ids: ["water"]),
        ])
        #expect(Self.names(made) == ["Water", "Run", "My own", "My own", "Mine too"])
        #expect(made.map(\.substrate) == [.number, .dataset, .number, .number, .list])
        #expect(store.trackers == made.reversed() && Set(made.map(\.uri)).count == 5)

        let water = JSONValue.string(made[0].uri), run = JSONValue.string(made[1].uri)
        #expect(Self.names(store.folders) == ["Home", "Body"])
        #expect(store.folders.map { $0.value["members"] } == [[water], [run, water]])
        #expect(Set(world.queued.map(\.rkey)) == Set((made + store.folders).map(\.rkey)) && world.queued.count == 7)
        #expect(world.messages.isEmpty)
    }

    /// One that counts another app's records begins at once, not at the next
    /// load.
    @Test func aConnectedOne() async throws {
        let play = "fm.test.play"
        for (rkey, at) in [("1", "2026-10-18T08:00:00.000Z"), ("2", "2026-10-18T09:00:00.000Z"), ("3", "2026-10-17T09:00:00.000Z")] {
            world.host.put(["at": .string(at)], did: V.me, collection: play, rkey: rkey)
        }
        await world.signIn()
        let made = store.seedOnboarding(items: [
            Self.item("songs", "Songs", .number, ["inputMethod": "value", "connection": [
                "collection": .string(play), "metric": "count", "dateField": "at", "connectedAt": "2026-10-18T10:00:00.000Z",
            ]]),
        ], groups: [])
        let songs = try #require(made.first)
        #expect(store.entries(for: songs.uri).isEmpty, "it doesn't wait for the count")
        await world.settle()
        #expect(store.entries(for: songs.uri).map { [$0.value["date"], $0.value["value"], $0.value["auto"]] } == [["2026-10-18", 2, true]])
    }

    /// Signed out before the count began: it is nobody's.
    @Test func signedOutMeanwhile() async {
        await world.signIn()
        store.seedOnboarding(items: [
            Self.item("songs", "Songs", .number, ["inputMethod": "value", "connection": ["collection": "fm.test.play", "metric": "count"]]),
        ], groups: [])
        world.services.forgetCalls()
        store.reset()
        await world.settle()
        #expect(world.services.calls.isEmpty && store.entriesByTracker.isEmpty)
    }
}
