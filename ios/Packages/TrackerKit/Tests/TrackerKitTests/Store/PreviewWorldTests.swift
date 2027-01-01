// Every state the web's harness can show is the same state here
// (docs/ios/README.md A4.3; `scripts/preview/fixture.mjs`,
// `socialFixture.mjs`, `appview.mjs`, `socialNet.mjs`). The hashes are of
// what the web's own code builds at a variant and a moment, in two zones,
// written by `ios/Tools/preview-fixtures.mjs#previewChecks`: row by row, the
// saved snapshot, the device's check-in times and the AppView's tables.
// 00 §4.6 names no suite for it.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
struct PreviewWorldTests {
    /// One line of `preview-worlds-<zone>.json`.
    struct Check: Sendable, CustomTestStringConvertible {
        var zone: String
        var says: JSONObject

        var testDescription: String { "\(says["fixture"]?.stringValue ?? "") \(says["now"]?.stringValue ?? "") \(says["spaces"]?.stringValue ?? "") \(zone)" }
        var arguments: PreviewArguments {
            var out = PreviewArguments(says["fixture"]?.stringValue ?? "", now: says["now"]?.stringValue, social: true, unread: true)
            out.spaces = says["spaces"]?.stringValue.flatMap(PreviewArguments.Spaces.init(rawValue:)) ?? .unset
            return out
        }
    }

    static let checks: [Check] = ["london", "new-york"].flatMap { name -> [Check] in
        guard let file = try? TrackerJSON.decode(Fixtures.data("preview-worlds-\(name).json")).objectValue else { return [] }
        return (file["worlds"]?.arrayValue ?? []).compactMap(\.objectValue).map { Check(zone: file["zone"]?.stringValue ?? "", says: $0) }
    }

    /// 85 in London and 11 in New York, as `preview-fixtures.mjs` wrote them.
    @Test func thereAreChecks() {
        #expect(Self.checks.count == 96)
    }

    /// `-clock`: the same account, read the morning after.
    @Test func theAppsOwnClock() throws {
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let evening = try PreviewRig.world(PreviewArguments("evening:done"), timeZone: zone)
        let morning = try PreviewRig.world(PreviewArguments("evening:done", clock: "2026-10-19T07:30"), timeZone: zone)
        #expect(ISOTime.string(morning.clock.now()) == "2026-10-19T06:30:00.000Z")
        #expect(morning.snapshot?.slices.checkinRecords == evening.snapshot?.slices.checkinRecords)
    }

    @Test(arguments: checks)
    func itIsTheWebs(_ check: Check) throws {
        let world = try PreviewRig.world(check.arguments, timeZone: #require(TimeZone(identifier: check.zone)))
        let snapshot = try #require(world.snapshot), slices = snapshot.slices, did = try #require(world.did)

        // The snapshot, slice by slice.
        let held = PreviewRig.digests(slices, running: snapshot.runningTimer)
        let expected = check.says["snapshot"]?.objectValue ?? [:]
        for (slice, digest) in held where digest.arrayValue?.first != .int(0) { #expect(digest == expected[slice], "\(slice)") }
        for slice in expected.keys { #expect(held[slice] == expected[slice], "\(slice)") }

        // This device, and when the notifications were read.
        func kept(_ key: String) throws -> JSONValue { try world.kv.string(forKey: key).map { try TrackerJSON.decode(Data($0.utf8)) } ?? [:] }
        let device: JSONValue = ["settings": try kept(CheckinDeviceStore.settingsKey(did: did)), "later": try kept(CheckinDeviceStore.laterKey(did: did))]
        #expect(PreviewRig.sha(PreviewRig.canonical(device)) == check.says["device"]?.stringValue)

        let seen = try #require(says(check, "notifSeen").flatMap { JSDate.parseMs($0, cal: world.clock.cal) })
        #expect(world.kv.string(forKey: NotificationStore.seenKey(did: did)) == jsNumberString(seen))

        // What `-social` adds to the account's own repo.
        var own = [TrackerCollection.like.nsid, "app.bsky.graph.follow", "app.bsky.graph.block"].flatMap { world.services.records(did: did, collection: $0) }
        if check.arguments.variant == "connected" {
            // Which has follows of its own to count.
            let alone = try PreviewRig.world(PreviewArguments("connected", now: check.arguments.now))
            own.removeAll { alone.services.record(did: did, collection: $0.collection, rkey: $0.rkey) != nil }
        }
        #expect(PreviewRig.digest(own.map { "\($0.collection)/\($0.rkey) \(PreviewRig.canonical(.object($0.value)))" }) == check.says["own"])

        // Everyone else, through the AppView, where the variant changes them.
        guard let tables = check.says["tables"]?.objectValue else { return }
        let transport = try #require(world.transport as? PreviewTransport)
        let appView = try #require(transport.appView).get()
        // A variant's rows may be met in another order, which `indexed_at`'s
        // milliseconds count.
        let left: Set = check.arguments.variant == "artboard" ? ["cid"] : ["cid", "indexed_at", "id"]
        for (name, rows) in appView.tables where !rows.isEmpty || tables[name] != nil {
            #expect(PreviewRig.digest(rows.map { row in PreviewRig.canonical(.object(row.filter { !left.contains($0.key) })) }) == tables[name], "\(name)")
        }
        #expect(Set(tables.keys).isSubset(of: appView.tables.keys))
    }

    private func says(_ check: Check, _ key: String) -> String? { check.says[key]?.stringValue }
}
