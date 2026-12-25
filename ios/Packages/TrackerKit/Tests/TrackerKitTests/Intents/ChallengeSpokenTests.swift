// Where you stand in a challenge, as Siri says it
// (docs/ios/port/13-screens-social-you.md §18).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeSpokenTests {
    private func spoken(_ rank: Int? = nil, of: Int? = nil, _ figure: String = "", gap: String? = nil, starts: String? = nil) -> String {
        ChallengeStandingSnapshot(challenge: ChallengeSnapshot(id: "a", name: "Autumn kilometres", ruleLine: "100 km by Sunday"), rank: rank, of: of,
                                  figure: figure, gapLine: gap, startsLine: starts).spoken
    }

    @Test func onABoard() {
        #expect(spoken(3, of: 6, "47.6 km", gap: "4.4 km to 2nd") == "3rd of 6 in Autumn kilometres. 47.6 km, 4.4 km to 2nd.")
        #expect(spoken(1, of: 6, "52 km") == "1st of 6 in Autumn kilometres. 52 km.")
        #expect(spoken(11, of: 12) == "11th of 12 in Autumn kilometres.")
    }

    @Test func onYourOwn() {
        #expect(spoken(nil, of: nil, "47.6 of 100 km") == "47.6 of 100 km in Autumn kilometres.")
        #expect(spoken(3, of: nil, "47.6 of 100 km") == "47.6 of 100 km in Autumn kilometres.", "a rank of nobody knows how many")
        #expect(spoken() == "There’s nothing to read in Autumn kilometres yet.")
    }

    @Test func beforeItStarts() {
        #expect(spoken(nil, of: nil, "0 of 100 km", starts: "Starts Sunday 1 November") == "Autumn kilometres starts Sunday 1 November.")
    }

    // MARK: From the challenge's own board

    private static let space = "at://did:plc:aaaaaaaaaaaaaaaaaaaaaaaa/space/to.atpota.tracker.group/3aaaaaaaaaaaa"

    private func standing(_ ranked: [(name: String, current: Double, you: Bool)] = [], status: GoalStatus? = HomeChallengeCardTests.status,
                          measure: Groups.BoardMeasure? = .total, inSpace: Bool = false, viewer: UnitsViewer = HomeBench.metric,
                          answered: Bool = false, last: ChallengeStandingSnapshot? = nil,
                          _ value: JSONObject = [:]) -> ChallengeStandingSnapshot {
        let record: JSONObject = [
            "name": "October distance", "substrate": "number", "visibility": "public",
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100_000_000],
            "template": ["unit": "m", "scale": 3, "dimension": "distance", "inputMethod": "value"],
            "startDate": "2026-10-01T12:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z",
        ]
        let challenge = ChallengeRef(uri: inSpace ? "\(Self.space)/did:plc:me/to.atpota.tracker.challenge/c" : "at://did:plc:me/to.atpota.tracker.challenge/c",
                                     rkey: "c", collection: "to.atpota.tracker.challenge", space: inSpace ? Self.space : nil,
                                     value: record.merging(value) { $1 })
        let rows = ranked.enumerated().map {
            RankedRow(id: $1.name, did: $1.name, name: $1.name, current: $1.current, you: $1.you, rank: $0 + 1)
        }
        return ChallengeStandingSnapshot(challenge, board: ChallengeBoard(kind: inSpace ? .group : .public, ranked: rows, measure: measure, status: status,
                                                                          answered: answered),
                                         last: last, now: HomeBench.at("2026-10-18T20:20"), words: DateWords(locale: HomeBench.en, cal: HomeBench.cal),
                                         viewer: viewer)
    }

    private static let far = GoalStatus(type: "reach", met: false, progress: 0.476, current: 47600, target: 100_000, unit: "m", direction: "increase")

    /// Never who else is on it.
    @Test func yourPlace() {
        let board = [("Mira", 58300.0, false), ("Alex", 52000, false), ("me", 47600, true), ("Rowan", 12, false)]
        let mine = standing(board, status: Self.far)
        #expect(mine.rank == 3 && mine.of == 4 && mine.challenge.ruleLine == "Reach 100 km between 1 and October 31")
        #expect(mine.spoken == "3rd of 4 in October distance. 47.60 km, 4.40 km to 2nd.")
        #expect(standing(board, status: Self.far, viewer: HomeBench.imperial).spoken == "3rd of 4 in October distance. 29.58 mi, 2.73 mi to 2nd.")
        #expect(!mine.spoken.contains("Alex") && mine.endsAt == HomeBench.at("2026-10-31T12:00"))
        let days = standing([("me", 9, true), ("Alex", 8, false)], measure: .days)
        #expect(days.figure == "9 days" && days.gapLine == "1 day ahead of 2nd" && days.rank == 1)
    }

    /// Alone on an open board there is no place to say; a group of one is a
    /// board of its own.
    @Test func alone() {
        let one = [("me", 47600.0, true)]
        #expect(standing(one, status: Self.far).spoken == "47.60 of 100 km in October distance.")
        #expect(standing(one, status: Self.far, inSpace: true).spoken == "1st of 1 in October distance. 47.60 km.")
        #expect(standing([("Alex", 9, false), ("Mira", 8, false)], status: Self.far).rank == nil, "you aren't on it")
        #expect(standing(status: nil).spoken == "There’s nothing to read in October distance yet.")
    }

    /// Closed and opened again, the app knows your place before it has heard
    /// from the standings: while your own progress is what it was.
    @Test func untilTheStandingsAreHeard() {
        let mine = standing([("Alex", 52000, false), ("me", 47600, true)], status: Self.far)
        #expect(mine.own == "47.60 of 100 km" && mine.rank == 2)
        #expect(standing(status: Self.far, last: mine) == mine)
        #expect(standing(status: Self.far, inSpace: true, last: mine).rank == nil, "another one's")
        #expect(standing(status: Self.far, answered: true, last: mine).rank == nil, "you aren't on it now")
        var further = Self.far
        further.current = 52600
        let moved = standing(status: further, last: mine)
        #expect(moved.rank == nil && moved.gapLine == nil && moved.figure == "52.60 of 100 km")
        #expect(standing(status: Self.far, viewer: HomeBench.imperial, last: mine).rank == nil, "its words are in the other units")
        #expect(standing([("me", 47600, true), ("Alex", 12, false)], status: Self.far, last: mine).rank == 1)
        #expect(standing(status: Self.far, last: nil).rank == nil)
    }

    @Test func notYet() {
        let next = standing([("me", 0, true), ("Alex", 0, false)], ["startDate": "2026-11-01T12:00:00.000Z", "endDate": "2026-11-30T12:00:00.000Z"])
        #expect(next.rank == nil && next.figure.isEmpty && next.startsLine == "Starts Sunday, November 1")
        #expect(next.spoken == "October distance starts Sunday, November 1.")
    }

    // MARK: As the widget has it

    private func glance(_ day: String, _ value: JSONObject = [:]) -> ChallengeGlance {
        let board = [("Mira", 58300.0, false), ("Alex", 52000, false), ("me", 47600, true)]
        return ChallengeGlance(standing(board, status: Self.far, value), now: HomeBench.at(day), cal: HomeBench.cal)
    }

    /// The days go on without the app.
    @Test func onTheDay() {
        let running = glance("2026-10-18T20:20")
        #expect(running.name == "October distance" && running.place == "3rd of 3" && running.figure == "47.60 km" && running.line == "4.40 km to 2nd")
        #expect(glance("2026-10-31T23:59").line == "4.40 km to 2nd", "it runs all of its last day")
        #expect(glance("2026-11-01T00:00").line == "Ended" && glance("2026-11-01T00:00").place == "3rd of 3")
        let later: JSONObject = ["startDate": "2026-10-20T12:00:00.000Z"]
        #expect(glance("2026-10-18T20:20", later).line.hasPrefix("Starts ") && !glance("2026-10-20T00:00", later).line.hasPrefix("Starts "))
        // Alone on it, its rule is all there is to add.
        let alone = ChallengeGlance(standing([("me", 47600, true)], status: Self.far), now: HomeBench.at("2026-10-18T20:20"), cal: HomeBench.cal)
        #expect(alone.place == nil && alone.figure == "47.60 of 100 km" && alone.line == "Reach 100 km between 1 and October 31")
    }

    @Test func whenItsWordsChange() {
        let s = standing(status: Self.far, ["startDate": "2026-10-20T12:00:00.000Z"])
        #expect(s.startsOn == "2026-10-20" && s.endsOn == "2026-10-31")
        #expect(s.changes(after: HomeBench.at("2026-10-18T20:20"), cal: HomeBench.cal) == [HomeBench.at("2026-10-20T00:00"), HomeBench.at("2026-11-01T00:00")])
        #expect(s.changes(after: HomeBench.at("2026-10-20T00:00"), cal: HomeBench.cal) == [HomeBench.at("2026-11-01T00:00")])
        #expect(s.changes(after: HomeBench.at("2026-11-02T00:00"), cal: HomeBench.cal).isEmpty)
    }

    /// Its own colour, or its template's, else yours that counts for it.
    @Test func itsColour() {
        #expect(standing(status: nil, ["template": ["color": "moss", "unit": "km"]]).labelID == .moss)
        let own = StoreVectors.row("number", "Run", ["name": "Run", "color": "brick"])
        let challenge = ChallengeRef(uri: "at://did:plc:me/to.atpota.tracker.challenge/c", rkey: "c", collection: "to.atpota.tracker.challenge",
                                     value: ["name": "October distance"])
        let read = ChallengeStandingSnapshot(challenge, board: ChallengeBoard(kind: .public, ranked: [], measure: nil, status: nil), tracker: own,
                                             now: HomeBench.at("2026-10-18T20:20"), words: DateWords(locale: HomeBench.en, cal: HomeBench.cal),
                                             viewer: HomeBench.metric)
        #expect(read.labelID == .brick)
    }
}
