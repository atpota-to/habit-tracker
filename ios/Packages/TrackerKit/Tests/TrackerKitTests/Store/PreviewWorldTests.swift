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
            var out = PreviewArguments(says["fixture"]?.stringValue ?? "", now: says["now"]?.stringValue, social: true)
            out.spaces = says["spaces"]?.stringValue.flatMap(PreviewArguments.Spaces.init(rawValue:)) ?? .unset
            return out
        }
    }

    static let checks: [Check] = ["london", "new-york"].flatMap { name -> [Check] in
        guard let file = try? TrackerJSON.decode(Fixtures.data("preview-worlds-\(name).json")).objectValue else { return [] }
        return (file["worlds"]?.arrayValue ?? []).compactMap(\.objectValue).map { Check(zone: file["zone"]?.stringValue ?? "", says: $0) }
    }

    @Test func thereAreChecks() {
        #expect(Self.checks.count >= 90)
    }

    @Test(arguments: checks)
    func itIsTheWebs(_ check: Check) throws {
        let world = try PreviewRig.world(check.arguments, timeZone: #require(TimeZone(identifier: check.zone)))
        let snapshot = try #require(world.snapshot), slices = snapshot.slices, did = try #require(world.did)

        // The snapshot, slice by slice. The likes are `-social`'s, in `own`.
        var held: JSONObject = [:]
        held["trackers"] = PreviewRig.digest(slices.trackers.map(PreviewRig.line))
        held["entriesByTracker"] = PreviewRig.digest(slices.entriesByTracker.values.flatMap { $0.map(PreviewRig.line) })
        for slice in ListSlice.allCases where slice != .likes { held[slice.rawValue] = PreviewRig.digest(slices[slice].map(PreviewRig.line)) }
        for slice in SingletonSlice.allCases { held[slice.rawValue] = PreviewRig.digest([slices[slice]].compactMap(\.self).map(PreviewRig.line)) }
        if let clock = snapshot.runningTimer {
            let said: JSONValue = ["trackerUri": .string(clock.trackerUri), "startedAt": .string(clock.startedAt),
                                   "category": clock.category.map(JSONValue.string) ?? .null, "note": clock.note.map(JSONValue.string) ?? .null]
            held["runningTimer"] = [1, .string(PreviewRig.sha(PreviewRig.masked(PreviewRig.canonical(said))))]
        }
        let expected = check.says["snapshot"]?.objectValue ?? [:]
        for (slice, digest) in held where digest.arrayValue?.first != .int(0) { #expect(digest == expected[slice], "\(slice)") }
        for slice in expected.keys { #expect(held[slice] == expected[slice], "\(slice)") }

        // This device, and when the notifications were read.
        func kept(_ key: String) throws -> JSONValue { try world.kv.string(forKey: key).map { try TrackerJSON.decode(Data($0.utf8)) } ?? [:] }
        let device: JSONValue = ["settings": try kept(CheckinDeviceStore.settingsKey(did: did)), "later": try kept(CheckinDeviceStore.laterKey(did: did))]
        #expect(PreviewRig.sha(PreviewRig.canonical(device)) == check.says["device"]?.stringValue)

        // Everyone else, through the AppView.
        let transport = try #require(world.transport as? PreviewTransport)
        let appView = try #require(transport.appView).get()
        let tables = check.says["tables"]?.objectValue ?? [:]
        // A variant's rows may be met in another order, which `indexed_at`'s
        // milliseconds count.
        let left: Set = check.arguments.variant == "artboard" ? ["cid"] : ["cid", "indexed_at", "id"]
        for (name, rows) in appView.tables where !rows.isEmpty || tables[name] != nil {
            #expect(PreviewRig.digest(rows.map { row in PreviewRig.canonical(.object(row.filter { !left.contains($0.key) })) }) == tables[name], "\(name)")
        }
        #expect(Set(tables.keys).isSubset(of: appView.tables.keys))
    }
}
