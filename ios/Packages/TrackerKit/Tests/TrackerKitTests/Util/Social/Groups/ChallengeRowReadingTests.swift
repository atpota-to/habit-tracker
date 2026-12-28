// What a challenge says in a row: `src/screens/groups/Groups.jsx#ChallengeRow`
// (docs/ios/port/13-screens-social-you.md §6.4, §6.9). The words themselves
// are `GroupsTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeRowReadingTests {
    typealias B = GroupsBench

    static let board: [RankedRow] = Groups.rankRows([
        RankedRow(id: "a", did: "did:plc:a", name: "Alex", current: 1200),
        RankedRow(id: B.ME, did: B.ME, name: "You", current: 943, you: true),
    ], B.autumn.challenge)

    private func row(_ c: ChallengeRef = B.autumn, tracker: TrackerRef? = nil, joined: Bool = true, ranked: [RankedRow] = [],
                     loading: Bool = false, trackers: [TrackerRef] = []) -> ChallengeRowReading {
        ChallengeRowReading(c, tracker: tracker, joined: joined, board: ChallengeBoard(kind: .public, ranked: ranked, loading: loading),
                            trackers: trackers, now: B.NOW, words: B.words, cal: B.cal, viewer: B.metric)
    }

    @Test func whereYouStand() {
        let second = row(ranked: Self.board)
        #expect(second.title == "Autumn kilometres" && second.line.words == "Most km in October · 13 days left")
        #expect(second.value == .standing(.init(strong: "2nd", rest: "of 2", kind: "rank")) && second.spokenValue == "2nd of 2")
        // Yours alone is no board, and nothing you track is no figure.
        #expect(row(ranked: [Self.board[1]]).value == .nothing && row().spokenValue.isEmpty)
    }

    /// Your own figure never shows first, to turn into a rank a moment later.
    @Test func aBoardStillRead() {
        #expect(row(ranked: Self.board, loading: true).value == .loading && row(loading: true).spokenValue.isEmpty)
        let open = row(joined: false, ranked: Self.board, loading: true)
        #expect(open.value == .notJoined && open.spokenValue == "Not joined")
    }

    @Test func itsMark() throws {
        let run = try FriendsBench.preview.tracker("Run"), reading = try FriendsBench.preview.tracker("Reading")
        // A race wears the trophy, in the counted tracker's colour.
        #expect(row(tracker: run).emoji == TrackerGlyph.trophyEmoji && row(tracker: run).color == TrackerLabels.colorIdOf(run))
        // A streak wears the tracker's emoji, and its own setup's before there is one.
        #expect(row(B.reading, tracker: reading).emoji == TrackerGlyph.emoji(for: reading))
        #expect(row(B.reading, joined: false).emoji == TrackerGlyph.emoji(for: TrackerGlyph.challengeAsTracker(B.reading.challenge)))
        #expect(!row(B.reading, joined: false).emoji.isEmpty)
        // With none of yours to lend one, its own address picks its colour.
        #expect(row(B.reading, joined: false).color.rawValue == Groups.challengeColor(B.reading) && row(B.reading, joined: false).color != .grey)
        #expect(row(joined: false, trackers: [run]).color == row(tracker: run).color)
    }

    @Test func aChallengeWithNoName() {
        #expect(row(B.with(B.autumn, ["name": ""])).title == "Challenge")
    }
}
