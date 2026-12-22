// The likes and replies gate (docs/ios/port/06-utils-social.md §5.4, §2.10;
// scripts/check-social-models.mjs, check-moderation.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct EngagementTests {
    private static let modes: [String?] = ["everyone", "followers", "following", "mutuals", "nobody", "bogus", nil]
    private static let entry = "at://did:plc:alex/to.atpota.tracker.entry/r2"

    private func gates(owner: String?, viewer: String?, rel: Relationship? = nil) -> [Bool] {
        Self.modes.map { Engagement.canEngage(ownerDid: owner, viewerDid: viewer, mode: $0, rel: rel) }
    }

    // MARK: The gate

    /// §2.10's 49 cells: the edges T/T, T/F, F/T, F/F, T/nil, nil/T, nil/nil.
    @Test func truthTable() {
        let edges: [(Bool?, Bool?)] = [(true, true), (true, false), (false, true), (false, false), (true, nil), (nil, true), (nil, nil)]
        let want: [(String?, [Bool])] = [
            ("everyone", [true, true, true, true, true, true, true]),
            ("followers", [true, true, false, false, true, false, false]),
            ("following", [true, false, true, false, false, true, false]),
            ("mutuals", [true, false, false, false, false, false, false]),
            ("nobody", [false, false, false, false, false, false, false]),
            ("bogus", [true, true, true, true, true, true, true]),
            (nil, [true, true, true, true, true, true, true]),
        ]
        for (mode, row) in want {
            let got = edges.map {
                Engagement.canEngage(ownerDid: "did:o", viewerDid: "did:v", mode: mode,
                                     rel: Relationship(viewerFollowsOwner: $0.0, ownerFollowsViewer: $0.1))
            }
            #expect(got == row, "\(mode ?? "nil")")
        }
    }

    @Test func noEdgesNoAccountAndTheOwner() {
        let open = [true, false, false, false, false, true, true]
        let both = Relationship(viewerFollowsOwner: true, ownerFollowsViewer: true)
        let none = [Bool](repeating: false, count: 7)
        #expect(gates(owner: "did:o", viewer: "did:v") == open)
        #expect(gates(owner: "did:o", viewer: nil) == none)
        #expect(gates(owner: "did:o", viewer: nil, rel: both) == none)
        #expect(gates(owner: "did:o", viewer: "", rel: both) == none)
        #expect(gates(owner: nil, viewer: nil, rel: both) == none)
        #expect(gates(owner: "did:o", viewer: "did:o") == [Bool](repeating: true, count: 7))
        #expect(gates(owner: nil, viewer: "did:v") == open)
    }

    @Test func edgesNeeded() {
        #expect(Self.modes.map(Engagement.needsViewerEdge) == [false, true, false, true, false, false, false])
        #expect(Self.modes.map(Engagement.needsOwnerEdge) == [false, false, true, true, false, false, false])
    }

    // MARK: Words

    @Test func wordsForUnreadFollows() {
        #expect(Engagement.followsUnknown[.failed] == "Likes and replies wait for who you follow, which couldn’t be loaded.")
        #expect(Engagement.followsUnknown[.offline] == "Likes and replies wait for who you follow, which loads when you’re back online.")
        #expect(Engagement.followsUnknown[.wait] == nil && Engagement.followsUnknown[.known] == nil)
        #expect(Engagement.followWaits[.failed] == "Who you follow couldn’t be loaded.")
        #expect(Engagement.followWaits[.offline] == "Who you follow loads when you’re back online.")
        #expect(Engagement.followWaits[.wait] == nil && Engagement.followWaits[.known] == nil)
    }

    @Test func reasonsAndLabels() {
        #expect(Self.modes.map(Engagement.blockedReason) == [
            "", "Only followers can respond here.", "Only people the owner follows can respond here.",
            "Only mutuals can respond here.", "Responses are turned off here.", "", "",
        ])
        #expect(Self.modes.map { Engagement.label($0) }
            == ["Everyone", "Followers", "People you follow", "Mutuals", "No one", "Everyone", "Everyone"])
        #expect(Engagement.allCases == Engagement.options.map(\.value))
    }

    @Test func effectiveAndSaved() {
        #expect(Engagement.effective(raw: nil) == .everyone)
        #expect(Engagement.effective(raw: "mutuals") == .mutuals)
        #expect(Engagement.effective(raw: "nope") == .everyone)
        #expect(Engagement.toSave("followers") == .followers)
        for raw in ["", nil, "whatever"] { #expect(Engagement.toSave(raw) == .everyone) }
        #expect(Engagement.normalized("nope") == nil)
    }

    @Test func pickerMarksTheDefault() {
        #expect(Engagement.pickerOptions(default: "followers").map(\.label)
            == ["Everyone", "Followers · your default", "People you follow", "Mutuals", "No one"])
        #expect(Engagement.pickerOptions(default: nil).first?.label == "Everyone · your default")
        #expect(Engagement.pickerOptions(default: "bogus").count { $0.label.contains("your default") } == 1)
    }

    @Test func optionWordsAreHonest() throws {
        for option in Engagement.options { #expect(!(option.label + option.help).lowercased().contains("comment")) }
        #expect(try #require(Engagement.options.first).help.contains("reply"))
        let nobody = try #require(Engagement.options.last)
        #expect(nobody.help.contains("new") && !nobody.help.contains("entirely"))
    }

    // MARK: Counting your own like

    private func like(_ subject: String) -> LikeRef {
        LikeRef(uri: "at://did:plc:me/to.atpota.tracker.like/1", rkey: "1", collection: "to.atpota.tracker.like",
                value: ["subject": .string(subject)])
    }

    private func counted(_ count: Int?, _ byMe: Bool?, uri: String? = entry, mine: Bool = false, known: Bool = true,
                         unliked: Set<String>? = nil) -> LikeCount {
        Engagement.likeCountWithLocal(likeCount: count, likedByMe: byMe, uri: uri, likes: mine ? [like(Self.entry)] : [],
                                      known: known, unliked: unliked)
    }

    @Test func foldsInYourOwnLike() {
        #expect(counted(2, false, mine: true) == LikeCount(liked: true, count: 3))
        #expect(counted(3, true, mine: true) == LikeCount(liked: true, count: 3))
        #expect(counted(3, true) == LikeCount(liked: false, count: 2))
        #expect(counted(0, true) == LikeCount(liked: false, count: 0))
        #expect(counted(1, nil, mine: true) == LikeCount(liked: true, count: 2))
        #expect(counted(nil, nil, uri: nil) == LikeCount(liked: false, count: 0))
        #expect(counted(2, false, uri: "at://other", mine: true) == LikeCount(liked: false, count: 2))
    }

    @Test func beforeYourLikesAreRead() {
        #expect(counted(3, true, known: false) == LikeCount(liked: true, count: 3))
        #expect(counted(3, true, known: false, unliked: [Self.entry]) == LikeCount(liked: false, count: 2))
        #expect(counted(3, true, mine: true, known: false, unliked: [Self.entry]) == LikeCount(liked: true, count: 3))
        #expect(counted(3, false, known: false) == LikeCount(liked: false, count: 3))
        #expect(counted(3, true, uri: nil, known: false) == LikeCount(liked: false, count: 2))
        #expect(counted(3, true, unliked: [Self.entry]) == LikeCount(liked: false, count: 2))
    }
}
