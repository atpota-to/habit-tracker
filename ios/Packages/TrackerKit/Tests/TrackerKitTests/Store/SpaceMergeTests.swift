// The spaces' records joined to the public repo's (docs/ios/port/02-store.md
// §2.10). Asserted by hand here; the same code answered as
// `trackerStore.js#mergeSpaceData` does over random loads.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpaceMergeTests {
    typealias V = StoreVectors
    typealias Facts = SpaceMerge.Facts
    static let p = V.personal, g = V.group
    static func nsid(_ c: String) -> String { "\(V.ns).\(c)" }

    private var base: RecordSlices {
        var s = RecordSlices()
        s.trackers = [V.row("number", "run", ["createdAt": "2026-10-01"])]
        s.folders = [V.row("folder", "home")]
        s.preferences = V.row("preferences", "self")
        return s
    }

    /// What the store holds: one tracker, entry, folder and part in the
    /// personal space, a tracker in the group's.
    private var held: RecordSlices {
        var s = RecordSlices()
        s.trackers = [V.row("number", "run", ["old": true]), V.row("number", "pulse", space: Self.p, ["createdAt": "2026-10-02"]),
                      V.row("list", "crew", space: Self.g, ["createdAt": "2026-10-03"])]
        s.entriesByTracker = [V.uri(in: Self.p, "number", "pulse"): [V.row("entry", "e1", space: Self.p)],
                              V.uri("number", "run"): [V.row("entry", "old")]]
        s.folders = [V.row("folder", "private", space: Self.p)]
        s.entryParts = [V.row("entryPart", "r1", space: Self.p)]
        s.folderParts = [V.row("folderPart", "home", space: Self.p)]
        return s
    }

    private func names(_ rows: [RepoRecord]) -> [String] { rows.map(\.rkey) }

    private func merge(_ facts: Facts, _ bundles: [SpaceBundle], _ streaks: inout SpaceMerge.Streaks) -> SpaceMerge.Merged {
        #expect(SpaceMerge.plan(base: base, held: held, facts: facts) == .read(facts.spaces))
        return SpaceMerge.merge(base: base, held: held, facts: facts, bundles: bundles, did: V.me, streaks: &streaks)
    }

    // MARK: With nothing to read

    private func done(_ facts: Facts) -> SpaceMerge.Merged? {
        guard case .done(let merged) = SpaceMerge.plan(base: base, held: held, facts: facts) else { return nil }
        return merged
    }

    /// The probe is still out: every private tracker stays on the screen.
    @Test func notKnownYet() throws {
        let merged = try #require(done(Facts(support: .unknown, spaces: [Self.p])))
        #expect(names(merged.slices.trackers) == ["crew", "pulse", "run"])
        #expect(merged.slices.trackers.last?.value["old"] == nil, "the public ones are the load's")
        #expect(Set(merged.slices.entriesByTracker.keys) == [V.uri(in: Self.p, "number", "pulse")])
        #expect(names(merged.slices.folders) == ["home", "private"])
        #expect(names(merged.slices.entryParts) == ["r1"] && names(merged.slices.folderParts) == ["home"])
        #expect(!merged.partial && !merged.partsRead && !merged.folderPartsRead)
    }

    /// Spaces don't work here: only an area's parts stay, so it can say what
    /// isn't available.
    @Test func off() throws {
        let merged = try #require(done(Facts(support: .off)))
        #expect(names(merged.slices.trackers) == ["run"] && names(merged.slices.folders) == ["home"])
        #expect(merged.slices.entryParts.isEmpty && names(merged.slices.folderParts) == ["home"])
        #expect(!merged.folderPartsRead)
    }

    @Test func noSpaces() throws {
        let none = try #require(done(Facts(support: .on)))
        #expect(none.slices == base && none.folderPartsRead, "no personal space: no part can be")
        let failed = try #require(done(Facts(support: .on, listingFailed: true)))
        #expect(names(failed.slices.folderParts) == ["home"] && !failed.folderPartsRead, "the listing proves nothing")
    }

    // MARK: What was read

    @Test func aWholeRead() {
        var streaks = SpaceMerge.Streaks()
        let bundle = SpaceBundle(space: Self.p, trackers: [V.row("time", "nap", space: Self.p, ["createdAt": "2026-10-09"])],
                                 entriesByTracker: [V.uri(in: Self.p, "time", "nap"): [V.row("entry", "n1", space: Self.p)]],
                                 parts: [V.row("entryPart", "r2", space: Self.p)])
        let merged = merge(Facts(support: .on, spaces: [Self.p]), [bundle], &streaks)
        #expect(names(merged.slices.trackers) == ["nap", "run"], "pulse is gone, and crew's space with it")
        #expect(Set(merged.slices.entriesByTracker.keys) == [V.uri(in: Self.p, "time", "nap")])
        #expect(names(merged.slices.entryParts) == ["r2"] && merged.slices.folderParts.isEmpty)
        #expect(merged.partsRead && merged.folderPartsRead && !merged.partial)
        #expect(merged.trackersRead == [Self.p: Set(Substrate.allCases.map(\.collection.nsid))] && merged.entriesRead == [Self.p])
        #expect(merged.slices.preferences == base.preferences)
    }

    /// A read that failed is never an empty space, until it has failed three
    /// loads in a row; a whole one starts the count again.
    @Test func aFailedRead() {
        var streaks = SpaceMerge.Streaks()
        let facts = Facts(support: .on, spaces: [Self.p])
        let failing = SpaceBundle(space: Self.p, failed: [Self.nsid("number"), Self.nsid("entry"), Self.nsid("folder")])
        for _ in 0 ..< 2 {
            let merged = merge(facts, [failing], &streaks)
            #expect(names(merged.slices.trackers) == ["pulse", "run"] && names(merged.slices.folders) == ["home", "private"])
            #expect(merged.slices.entriesByTracker.count == 1 && merged.partial)
            #expect(merged.trackersRead[Self.p]?.contains(Self.nsid("number")) == false)
            #expect(merged.trackersRead[Self.p]?.contains(Self.nsid("time")) == true)
        }
        let third = merge(facts, [failing], &streaks)
        #expect(names(third.slices.trackers) == ["run"] && third.slices.entriesByTracker.isEmpty && !third.partial)
        #expect(third.trackersRead[Self.p]?.contains(Self.nsid("number")) == false, "still no proof it is gone")
        _ = merge(facts, [SpaceBundle(space: Self.p)], &streaks)
        #expect(names(merge(facts, [failing], &streaks).slices.trackers) == ["pulse", "run"])
    }

    /// Entries that didn't read stay, and don't make the load partial.
    @Test func onlyEntriesFailed() {
        var streaks = SpaceMerge.Streaks()
        let bundle = SpaceBundle(space: Self.p, trackers: [V.row("number", "pulse", space: Self.p)], failed: [Self.nsid("entry")])
        let merged = merge(Facts(support: .on, spaces: [Self.p]), [bundle], &streaks)
        #expect(merged.slices.entriesByTracker.count == 1 && !merged.partial)
        #expect(names(merged.slices.trackers) == ["run", "pulse"], "one of each")
    }

    /// The entries of a tracker that is there are never none, however many
    /// loads fail to read them: a tap would write over the day it holds. Those
    /// of one that is gone go with it.
    @Test func entriesThatNeverRead() {
        var streaks = SpaceMerge.Streaks()
        let facts = Facts(support: .on, spaces: [Self.p]), pulse = V.uri(in: Self.p, "number", "pulse")
        let bundle = SpaceBundle(space: Self.p, trackers: [V.row("number", "pulse", space: Self.p)], failed: [Self.nsid("entry")])
        for load in 1 ... 5 {
            let merged = merge(facts, [bundle], &streaks)
            #expect(merged.slices.entriesByTracker[pulse]?.map(\.rkey) == ["e1"] && !merged.partial, "load \(load)")
        }
        #expect(merge(facts, [SpaceBundle(space: Self.p, failed: [Self.nsid("entry")])], &streaks).slices.entriesByTracker.isEmpty)
    }

    /// The parts stand apart: held for as long as their read fails, and never
    /// counted toward the space's three.
    @Test func aFailedPartRead() {
        var streaks = SpaceMerge.Streaks()
        let facts = Facts(support: .on, spaces: [Self.p])
        let failing = SpaceBundle(space: Self.p, failed: [Self.nsid("entryPart"), Self.nsid("folderPart")])
        for _ in 0 ..< 5 {
            let merged = merge(facts, [failing], &streaks)
            #expect(names(merged.slices.entryParts) == ["r1"] && names(merged.slices.folderParts) == ["home"])
            #expect(!merged.partsRead && !merged.folderPartsRead && !merged.partial)
        }
        let tracker = SpaceBundle(space: Self.p, failed: [Self.nsid("number"), Self.nsid("entryPart")])
        #expect(merge(facts, [tracker], &streaks).partial, "its first failure")
    }

    @Test func oneSpaceOfTwo() {
        var streaks = SpaceMerge.Streaks()
        let merged = merge(Facts(support: .on, spaces: [Self.p, Self.g]),
                           [SpaceBundle(space: Self.p), SpaceBundle(space: Self.g, failed: [Self.nsid("list")])], &streaks)
        #expect(names(merged.slices.trackers) == ["crew", "run"], "only the group's are held")
        #expect(merged.partial && merged.partsRead)
    }

    /// Someone else's personal space, or none: no part of ours can be.
    @Test func withoutAPersonalSpace() {
        var streaks = SpaceMerge.Streaks()
        let merged = merge(Facts(support: .on, spaces: [Self.g]), [SpaceBundle(space: Self.g)], &streaks)
        #expect(!merged.partsRead && merged.folderPartsRead && merged.slices.folderParts.isEmpty)
        let unlisted = merge(Facts(support: .on, spaces: [Self.g], listingFailed: true), [SpaceBundle(space: Self.g)], &streaks)
        #expect(!unlisted.folderPartsRead && names(unlisted.slices.folderParts) == ["home"])
        #expect(FieldPrivacy.isPersonalSpaceURI(Self.p, did: V.me))
        #expect(!FieldPrivacy.isPersonalSpaceURI(Self.p, did: "did:plc:other") && !FieldPrivacy.isPersonalSpaceURI(Self.g, did: V.me))
    }
}
