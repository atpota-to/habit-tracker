import Foundation
import Testing
import TrackerKit

/// `FolderMembers` against utils/folders.js: 05 §5.17's vectors, which are
/// check-tracker-models' "trackers and folders", then every row of
/// `js-leaves-trackers.json`.
@Suite struct FolderMembersTests {
    typealias Bench = BoardGroupsTests.Bench

    // MARK: 05 §5.17 (check-tracker-models, F-models)

    @Test func seedingKeepsArchivedTrackersAndChallenges() throws {
        let bench = try Bench()
        let (water, floss, old) = (try bench.tracker("water").uri, try bench.tracker("floss").uri, try bench.tracker("old").uri)
        #expect(FolderMembers.seedMembers(bench.folders[0], bench.trackers) == [water, floss, old, Bench.challenge])
        // A tracker that is gone is dropped.
        #expect(FolderMembers.seedMembers(bench.folders[2], bench.trackers).isEmpty)
        #expect(FolderMembers.seedMembers(nil, bench.trackers).isEmpty)
        #expect(FolderMembers.isChallengeUri(Bench.challenge))
        #expect(!FolderMembers.isChallengeUri(water))
        #expect(!FolderMembers.isChallengeUri(nil))
    }

    @Test func candidatesAreTheLiveTrackersInTheSameRepo() throws {
        let bench = try Bench()
        let candidates = FolderMembers.folderCandidates(bench.trackers, folder: bench.folders[0])
        #expect(candidates == bench.live)
        #expect(!candidates.contains(try bench.tracker("old")))
        // A public folder never lists a space tracker.
        #expect(!FolderMembers.folderCandidates(bench.trackers + [bench.spaceTracker]).contains(bench.spaceTracker))
        // A folder in that space holds its trackers and no others.
        #expect(FolderMembers.folderCandidates(bench.trackers + [bench.spaceTracker], folder: bench.descriptor) == [bench.spaceTracker])
    }

    @Test func aMoveKeepsHiddenSlots() throws {
        let bench = try Bench()
        let candidates = FolderMembers.folderCandidates(bench.trackers, folder: bench.folders[0])
        let (water, floss) = (try bench.tracker("water").uri, try bench.tracker("floss").uri)
        let (old, run) = (try bench.tracker("old").uri, try bench.tracker("run").uri)
        let members = [water, old, floss, Bench.challenge, run]
        let shown = { (uri: String) in candidates.contains { $0.uri == uri } }
        // shownMembers draws what it can.
        #expect(FolderMembers.shownMembers(members, candidates).map(\.tracker.name) == ["Water", "Floss", "Run"])
        #expect(FolderMembers.moveMember(members, from: 0, to: 2, isShown: shown) == [floss, old, run, Bench.challenge, water])
        #expect(FolderMembers.moveMember(members, from: 2, to: 0, isShown: shown) == [run, old, water, Bench.challenge, floss])
        // An out-of-range move, and a move to the same place, change nothing.
        #expect(FolderMembers.moveMember(members, from: 0, to: 9, isShown: shown) == members)
        #expect(FolderMembers.moveMember(members, from: 1, to: 1, isShown: shown) == members)

        #expect(FolderMembers.setMember([water], run, into: true) == [water, run])
        #expect(FolderMembers.setMember([water], water, into: false).isEmpty)
        // Adding a member already there changes nothing.
        #expect(FolderMembers.setMember([water], water, into: true) == [water])
        #expect(FolderMembers.outsideMembers([water], candidates).count == candidates.count - 1)
    }

    @Test func aRecordInASpaceByItsURIAloneIsInThatSpace() {
        // The JS reads `space` and nothing else, so a tracker that has a space URI and no `space` would be
        // offered to a public folder. No store holds one; here it is in the space its URI names (`spaceURI`).
        let space = "at://did:plc:auth/space/to.atpota.tracker.group/3kgrp"
        let stray = TrackerRef(uri: "\(space)/did:plc:test/to.atpota.tracker.number/t", rkey: "t", collection: TrackerCollection.number.nsid,
                               value: ["name": "Secret"])
        #expect(FolderMembers.folderCandidates([stray]).isEmpty)
    }

    // MARK: The fixture, row by row

    @Test func everyListAsTheWebEditsIt() throws {
        let fixture: JSTrackersFixture = try JSLeavesFixture.load("js-leaves-trackers")
        var mismatches = Mismatches()
        for (number, world) in fixture.lists.enumerated() {
            func places(_ tracks: [TrackerRef]) -> [Int] {
                tracks.map { world.trackers.firstIndex(of: $0) ?? -1 }
            }
            for (index, folder) in world.folders.enumerated() {
                mismatches.check(FolderMembers.seedMembers(folder, world.trackers), world.seeds[index], "list \(number): seedMembers(folder \(index))")
                mismatches.check(places(FolderMembers.folderCandidates(world.trackers, folder: folder)), world.candidates[index + 1],
                                 "list \(number): folderCandidates(folder \(index))")
            }
            let candidates = FolderMembers.folderCandidates(world.trackers)
            mismatches.check(places(candidates), world.candidates[0], "list \(number): folderCandidates(no folder)")
            mismatches.check(places(FolderMembers.shownMembers(world.members, candidates)), world.shown, "list \(number): shownMembers")
            mismatches.check(places(FolderMembers.outsideMembers(world.members, candidates)), world.outside, "list \(number): outsideMembers")
            let shown = { (uri: String) in candidates.contains { JSText.utf8Equal($0.uri, uri) } }
            for move in world.moves {
                mismatches.check(FolderMembers.moveMember(world.members, from: move.from, to: move.to, isShown: shown), move.r,
                                 "list \(number): moveMember(\(move.from), \(move.to))")
            }
            for set in world.sets {
                mismatches.check(FolderMembers.setMember(world.members, set.uri, into: set.into), set.r,
                                 "list \(number): setMember(\(set.uri), \(set.into))")
            }
        }
        for row in fixture.challenges {
            mismatches.check(FolderMembers.isChallengeUri(row.uri), row.r, "isChallengeUri(\(row.uri.map { "\"\($0)\"" } ?? "nil"))")
        }
        mismatches.report("seedMembers, folderCandidates, shownMembers, outsideMembers, moveMember, setMember, isChallengeUri")
    }
}
