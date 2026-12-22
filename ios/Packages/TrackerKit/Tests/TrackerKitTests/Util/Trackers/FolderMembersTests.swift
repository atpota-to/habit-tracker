// Editing an area's members: `src/utils/folders.js`
// (docs/ios/port/05-utils-trackers.md §5.17; check-tracker-models.mjs'
// 'trackers and folders', over F-models).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FolderMembersTests {
    static let f = ModelsFixture.shared
    static let challenge = "at://did:plc:test/to.atpota.tracker.challenge/c1"
    static var folder: FolderRef { BoardGroupsTests.folders[0] }
    static var candidates: [TrackerRef] { FolderMembers.folderCandidates(f.trackers, folder) }
    static func uri(_ rkey: String) -> String { f.tracker(rkey).uri }
    static func shown(_ uri: String) -> Bool { candidates.contains { $0.uri == uri } }

    @Test func whatAnEditStartsFrom() {
        #expect(FolderMembers.seedMembers(Self.folder, Self.f.trackers)
            == [Self.uri("water"), Self.uri("floss"), Self.uri("old"), Self.challenge])
        #expect(FolderMembers.seedMembers(BoardGroupsTests.folders[2], Self.f.trackers) == [])
        #expect(FolderMembers.seedMembers(nil, Self.f.trackers) == [])
    }

    @Test func challenges() {
        #expect(FolderMembers.isChallengeUri(Self.challenge))
        #expect(!FolderMembers.isChallengeUri(Self.uri("water")))
        #expect(!FolderMembers.isChallengeUri(nil))
        // One in a space is a challenge too.
        #expect(FolderMembers.isChallengeUri(
            "at://did:plc:a/space/to.atpota.tracker.space.group/3k/did:plc:b/to.atpota.tracker.challenge/c1"))
    }

    @Test func whatCanBeAdded() {
        #expect(Self.candidates == Self.f.live)
        #expect(!Self.candidates.contains(Self.f.tracker("old")))
        let space = BoardGroupsTests.descriptor.space!
        let secret = RepoRecord(uri: "\(space)/did:plc:test/to.atpota.tracker.number/sp", rkey: "sp",
                                collection: "to.atpota.tracker.number", space: space, value: ["name": "Secret", "inputMethod": "value"])
        #expect(!FolderMembers.folderCandidates(Self.f.trackers + [secret]).contains(secret))
        #expect(FolderMembers.folderCandidates(Self.f.trackers + [secret], BoardGroupsTests.descriptor) == [secret])
    }

    @Test func movingPastWhatIsNotDrawn() {
        let members = [Self.uri("water"), Self.uri("old"), Self.uri("floss"), Self.challenge, Self.uri("run")]
        #expect(FolderMembers.shownMembers(members, Self.candidates).map(\.tracker.name) == ["Water", "Floss", "Run"])
        func move(_ from: Int, _ to: Int) -> [String] {
            FolderMembers.moveMember(members, from: from, to: to, isShown: Self.shown)
        }
        #expect(move(0, 2) == [Self.uri("floss"), Self.uri("old"), Self.uri("run"), Self.challenge, Self.uri("water")])
        #expect(move(2, 0) == [Self.uri("run"), Self.uri("old"), Self.uri("water"), Self.challenge, Self.uri("floss")])
        #expect(move(0, 9) == members && move(1, 1) == members && move(-1, 1) == members && move(3, 0) == members)
    }

    @Test func addingAndRemoving() {
        let water = Self.uri("water"), run = Self.uri("run")
        #expect(FolderMembers.setMember([water], run, into: true) == [water, run])
        #expect(FolderMembers.setMember([water], water, into: false) == [])
        #expect(FolderMembers.setMember([water], water, into: true) == [water])
        #expect(FolderMembers.setMember([water], run, into: false) == [water])
        #expect(FolderMembers.outsideMembers([water], Self.candidates).count == Self.candidates.count - 1)
    }
}
