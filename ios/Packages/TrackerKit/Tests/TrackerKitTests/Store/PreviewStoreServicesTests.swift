// The host kept in memory answers as a real one: a snapshot put on it loads
// back as it was (docs/ios/port/00-conventions.md §3.15). 00 §4.6 names no
// suite for it.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct PreviewStoreServicesTests {
    @Test(arguments: ["artboard", "metrics,private-fields", "areas", "dashboards", "workouts"])
    func theFixture(_ variant: String) async throws {
        let fixture = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json")).objectValue
        let account = try #require(fixture?["variants"]?.objectValue?[variant]?.objectValue)
        let did = try #require(account["did"]?.stringValue)
        let snapshot = StoreSnapshot(json: try #require(account["snapshot"]?.objectValue), did: did)
        let world = StoreWorld()
        world.host.add(snapshot, did: did)
        let personal = PartBackstop.personalSpace(of: did)
        world.spaces.update { $0.status = .ready; $0.supported = true; $0.reason = nil; $0.personal = personal }
        await world.signIn(did)

        func values(_ rows: [RepoRecord]) -> [String: JSONObject] {
            Dictionary(uniqueKeysWithValues: rows.map { ($0.uri, $0.value) })
        }
        let store = world.store, was = snapshot.slices
        #expect(store.status == .ready && store.loadedAt != nil && world.outbox.ops(for: did).isEmpty)
        #expect(values(store.trackers) == values(was.trackers))
        for slice in ListSlice.allCases { #expect(values(store.slices[slice]) == values(was[slice]), "\(slice)") }
        for slice in SingletonSlice.allCases { #expect(store[slice]?.value == was[slice]?.value, "\(slice)") }
        #expect(values(store.entryParts) == values(was.entryParts) && values(store.folderParts) == values(was.folderParts))
        // The rows whole again, each joined with its part.
        let rows = store.entriesByTracker.values.flatMap(\.self), before = was.entriesByTracker.values.flatMap(\.self)
        #expect(values(rows) == values(before) && rows.count { $0.part != nil } == before.count { $0.part != nil })
    }

    @Test func whatItAnswers() async throws {
        let clock = StoreWorld.Clock("2026-10-18T19:20:00.000Z", timeZone: "Europe/London", locale: "en_GB")
        let host = PreviewStoreServices(clock: clock, handles: ["mira.test": "did:plc:mira"])
        let me = StoreVectors.me, play = "app.test.play"
        for n in 1 ... 120 {
            host.put(["at": "2026-10-18T09:00:00.000Z", "track": ["name": .string("Song \(n % 7)")]], did: me, collection: play,
                     rkey: String(format: "p%03d", n))
        }
        let (records, capped) = try await host.listForeignRecords(did: me, collection: play, maxPages: 1)
        #expect(records.count == 100 && capped && records.first?.objectValue?["track"] == ["name": "Song 1"])
        #expect(await host.listRepoCollections(did: me) == [play])
        let fields = await host.fetchSampleFields(did: me, collection: play)
        #expect(fields.count == 120 && fields.fields.map(\.path) == ["at", "track.name"])
        let preview = try await host.previewConnection(did: me, connection: ConnectionConfig(raw: ["collection": .string(play), "metric": "count", "dateField": "at"]),
                                                       scale: 0)
        #expect(preview.records == 120 && !preview.capped && preview.entries.count == 1)
        #expect(try await host.resolveHandleToDid("mira.test") == "did:plc:mira")
        #expect(try await host.resolveHandleToDid("nobody.test") == nil)
        #expect(try await host.getRecord(did: me, collection: play, rkey: "p999") == nil)
        let post = try await host.sendComposedPost(did: me, post: ComposedPost(message: "Hello"))
        #expect(host.record(did: me, collection: "app.bsky.feed.post", rkey: post.rkey)?.value["text"] == "Hello")
    }
}
