// Trackers that count other people's records naming their owner, new Bluesky
// followers (D-68). Only the web counts them (docs/ios/port/00-conventions.md
// §8, I-171): here their days are read as they are, and nothing takes the
// collection for the owner's own records.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct LinkedConnectionTests {
    typealias V = StoreVectors

    nonisolated static let follows = "app.bsky.graph.follow"
    nonisolated static let mention = ".facets[app.bsky.richtext.facet].features[app.bsky.richtext.facet#mention].did"
    /// As the web stores them (`utils/linkSources.js#LINK_SOURCES`).
    nonisolated static let followers: JSONObject = ["collection": .string(follows), "linkPath": ".subject", "metric": "distinct",
                                                    "field": "did", "connectedAt": "2026-10-15T10:00:00.000Z"]
    nonisolated static let mentions: JSONObject = ["collection": "app.bsky.feed.post", "linkPath": .string(mention), "metric": "count"]
    nonisolated static let others: JSONObject = ["collection": "com.example.thing", "linkPath": ".owner", "metric": "count"]

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    /// New followers, with the three the web counted on 16 October. The
    /// account itself follows two people, one of them that day.
    private func counting() -> RepoRecord {
        let tracker = V.row("number", "followers", ["name": "New followers", "inputMethod": "value", "scale": 0, "unit": "followers",
                                                    "visibility": "public", "connection": .object(Self.followers)])
        store.trackers = [tracker]
        store.entriesByTracker[tracker.uri] = [V.row("entry", deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-16"), [
            "$type": .string(TrackerCollection.entry.nsid), "tracker": .string(tracker.uri), "trackerKind": "number",
            "date": "2026-10-16", "value": 3, "auto": true, "visibility": "public", "createdAt": "2026-10-16T12:00:00.000Z",
        ])]
        for (i, day) in ["16", "17"].enumerated() {
            world.host.put(["subject": "did:plc:someone", "createdAt": .string("2026-10-\(day)T10:00:00.000Z")],
                           did: V.me, collection: Self.follows, rkey: "f\(i)")
        }
        return tracker
    }

    @Test func neverCountedFromTheOwnersOwn() async throws {
        await world.signIn()
        let tracker = counting()
        #expect(!(await store.syncConnectedTracker(tracker)).ok)
        #expect(!(await store.syncConnectedTracker(tracker, history: true)).ok)
        #expect(!(await store.refreshConnection(tracker)).ok)
        #expect(!(await store.backfillConnectedTracker(tracker)).ok)
        #expect(!(await store.importPastFrom(tracker, "2026-10-01")).ok)
        await store.syncAllConnections(store.trackers)
        #expect(await store.previewConnection(ConnectionConfig(raw: Self.followers)) == nil)
        #expect(world.queued.isEmpty, "nothing is written over what the web counted")
        #expect(store.entries(for: tracker.uri).map { $0.value["value"]?.intValue } == [3])
        #expect(store.currentTracker(tracker.uri)?.tracker.connection?.raw["backfilledAt"] == nil)

        // The accounts it follows are another source of the same collection.
        let own = V.row("number", "follows", ["name": "New follows", "inputMethod": "value", "scale": 0, "visibility": "public",
                                              "connection": ["collection": .string(Self.follows), "connectedAt": "2026-10-15T10:00:00.000Z"]])
        store.trackers = [tracker, own]
        await store.syncAllConnections(store.trackers)
        let written = world.queued.filter { $0.collection == TrackerCollection.entry.nsid }
        #expect(written.map { $0.record?["tracker"] } == [.string(own.uri), .string(own.uri)])
        #expect(store.entries(for: tracker.uri).count == 1)
    }

    @Test func connectingTheOtherStartsAgain() async throws {
        await world.signIn()
        let tracker = counting()
        await store.connectTracker(tracker, connection: ConnectionConfig(raw: ["collection": .string(Self.follows), "metric": "count"]))
        let held = try #require(store.currentTracker(tracker.uri)?.tracker.connection)
        #expect(held.linkPath == nil && held.connectedAt != "2026-10-15T10:00:00.000Z", "another source, from today")
    }

    /// An edit to anything else of the tracker puts its record back whole.
    @Test func keptByAnEdit() async throws {
        await world.signIn()
        let tracker = counting()
        store.updateTracker(tracker, ["name": .set("Followers")])
        let sent = try #require(store.currentTracker(tracker.uri)?.tracker.connection?.raw)
        #expect(sent == Self.followers)
    }

    @Test func words() {
        #expect(Connections.isLinked(Self.followers) && Connections.isLinked(Self.others))
        #expect(!Connections.isLinked(["collection": .string(Self.follows)]) && !Connections.isLinked(["linkPath": ".subject"]) && !Connections.isLinked(nil))

        #expect(TrackerPage.sourceName(connection: Self.followers) == "your Bluesky followers")
        #expect(TrackerPage.sourceName(connection: Self.mentions) == "your Bluesky mentions")
        #expect(TrackerPage.sourceName(connection: Self.others) == "records that name you")
        #expect(TrackerPage.sourceName(connection: ["collection": .string(Self.follows)]) == "your Bluesky follows")
        #expect(TrackerPage.sourceName(connection: nil) == "another app")
        #expect(ConnectionForm.sourceOf(connection: Self.others).name == "com.example.thing")

        func unit(_ word: String, _ connection: JSONObject, _ n: Double) -> String {
            Connections.unitFor(value: ["unit": .string(word), "connection": .object(connection)], n)
        }
        #expect(unit("followers", Self.followers, 1) == "follower" && unit("followers", Self.followers, 2) == "followers")
        #expect(unit("mentions", Self.mentions, 1) == "mention")
        #expect(unit("records", Self.others, 1) == "record")
        #expect(unit("people", Self.others.merging(["metric": "distinct"]) { $1 }, 1) == "person")

        let rows = ConnectionForm.summaryRows(ConnectionConfig(raw: Self.followers), cal: world.clock.cal, locale: world.clock.locale)
        #expect(rows.map(\.id) == ["source", "since", "past"] && rows[0].value == "Bluesky followers")
        #expect(ConnectionWords.connectedOnWeb
            == "It logs itself, so there’s nothing to log by hand. It catches up when you open Ethogram in a browser, not here.")
    }

    @Test func storedWhole() {
        #expect(Connections.cleanConnection(ConnectionConfig(raw: Self.followers))?.raw
            == ["collection": .string(Self.follows), "metric": "distinct", "linkPath": ".subject", "field": "did"])
        #expect(Connections.cleanConnection(ConnectionConfig(raw: Self.mentions))?.raw == Self.mentions)
        // A place it can't read is no connection, never the owner's own records.
        #expect(Connections.cleanConnection(ConnectionConfig(raw: ["collection": .string(Self.follows), "linkPath": 1])) == nil)
        #expect(ConnectionForm.definitionChanged(ConnectionConfig(raw: Self.followers), ConnectionConfig(raw: ["collection": .string(Self.follows)])))
    }

    /// No idea offers one, so none is made here.
    @Test func noIdeaMakesOne() {
        #expect(OnboardingPresets.all.values.allSatisfy { !Connections.isLinked($0.raw["connection"]?.objectValue) })
        #expect(OnboardingPresets.preset("online-followers") == nil && OnboardingPresets.preset("online-mentions") == nil)
    }
}
