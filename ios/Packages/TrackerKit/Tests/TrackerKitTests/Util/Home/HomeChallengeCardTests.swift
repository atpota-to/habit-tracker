// The challenge on the iPad's rail (docs/ios/port/11-screens-home-checkin.md
// §3.8). Every row was computed by rendering the real `HomeChallenge.jsx` in
// Node 22, TZ=Europe/London, en-US, on 18 October 2026 at 20:20.

import Foundation
import Testing
@testable import TrackerKit

struct HomeChallengeCardTests {
    static let run = "at://did:plc:me/to.atpota.tracker.number/run"
    static let space = "at://did:plc:aaaaaaaaaaaaaaaaaaaaaaaa/space/to.atpota.tracker.group/3aaaaaaaaaaaa"
    static let status = GoalStatus(type: "reach", met: false, progress: 0.476, current: 47.6, target: 100, unit: "km", direction: "increase")
    static let pace = "Behind the pace, 3.7 km a day reaches 100 km."

    struct Given {
        var inSpace = false
        var value: JSONObject = [:]
        var tracker: JSONObject = [:]
        var status: GoalStatus? = HomeChallengeCardTests.status
        var ranked: [RankedRow] = []
        var loading = false, failed = false, answered = true
        var measure: Groups.BoardMeasure? = .total
        var online = true, configured = true, live = true
        var asked: String?
        var viewer = HomeBench.metric
        var now = HomeBench.at("2026-10-18T20:20")
    }

    private func card(_ change: (inout Given) -> Void = { _ in }) -> HomeChallengeCard {
        var g = Given()
        change(&g)
        let value: JSONObject = [
            "name": "October distance", "substrate": "number", "visibility": "public",
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000], "template": ["unit": "km", "scale": 1],
            "startDate": "2026-10-01T11:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z",
        ]
        let challenge = ChallengeRef(uri: g.inSpace ? "\(Self.space)/did:plc:me/to.atpota.tracker.challenge/c" : "at://did:plc:me/to.atpota.tracker.challenge/c",
                                     rkey: "c", collection: "to.atpota.tracker.challenge", space: g.inSpace ? Self.space : nil,
                                     value: value.merging(g.value) { $1 })
        let tracker = TrackerRef(uri: Self.run, rkey: "run", collection: "to.atpota.tracker.number",
                                 value: (["name": "Run", "color": "brick"] as JSONObject).merging(g.tracker) { $1 })
        let board = ChallengeBoard(kind: g.inSpace ? .group : .public, ranked: g.ranked, loading: g.loading, failed: g.failed,
                                   measure: g.inSpace ? nil : g.measure, status: g.status, answered: g.answered)
        return HomeChallengeCard(challenge, tracker: tracker, board: board, online: g.online, configured: g.configured, live: g.live,
                                 pendingAt: g.asked.map { [Self.run: HomeBench.at($0)] } ?? [:], now: g.now,
                                 cal: HomeBench.cal, locale: HomeBench.en, viewer: g.viewer)
    }

    private static func row(_ id: String, _ name: String, _ current: Double?, _ rank: Int, you: Bool = false) -> RankedRow {
        RankedRow(id: id, did: id, name: name, current: current, you: you, rank: rank)
    }

    private func lines(_ card: HomeChallengeCard) -> [String]? {
        guard case .standings(let rows) = card.figures else { return nil }
        return rows.map { "\($0.rank) \($0.name) \($0.value) \($0.unit ?? "-")\($0.isYou ? " *" : "")" }
    }

    /// The line under its name counts days as Groups does: the same words from
    /// midnight to midnight, over the clocks going back too.
    @Test func itsDays() {
        func allDay(_ date: String, _ start: String, _ end: String) -> Set<String> {
            Set((0 ..< 24).map { hour in
                card {
                    $0.value = ["startDate": .string(start + "T12:00:00.000Z"), "endDate": .string(end + "T12:00:00.000Z")]
                    $0.now = HomeBench.at("\(date)T\(hour < 10 ? "0" : "")\(hour):30")
                }.meta
            })
        }
        #expect(allDay("2026-12-17", "2026-12-01", "2026-12-17") == ["Public challenge · Ends today"])
        #expect(allDay("2026-12-16", "2026-12-01", "2026-12-17") == ["Public challenge · 1 day left"])
        #expect(allDay("2026-10-12", "2026-10-10", "2026-11-20") == ["Public challenge · 39 days left"])
        #expect(card { $0.value = ["startDate": .null, "endDate": .null] }.meta == "Public challenge", "no last day")
    }

    // MARK: The standings

    /// The top three, you in the third's place, named by rank.
    @Test func youTakeTheThirdLine() {
        let card = card {
            $0.ranked = [Self.row("p1", "Mira", 58.3, 1), Self.row("p2", "Alex", 52, 2), Self.row("p3", "Rowan", 50, 3),
                         Self.row("me", "x", 47.6, 4, you: true), Self.row("p5", "", 12, 5)]
            $0.asked = "2026-10-18T20:30"
        }
        #expect(card.name == "October distance" && card.meta == "Public challenge · 13 days left" && card.color == .brick)
        #expect(lines(card) == ["1 Mira 58.3 km", "2 Alex 52.0 km", "4 You 47.6 km *"])
        #expect(card.note == "2.4 km to 3rd. \(Self.pace) Tonight’s check-in asks for Run, and it counts.")
        guard case .standings(let rows) = card.figures else { return }
        #expect(rows.map { jsRound(($0.fraction ?? -1) * 1000) } == [1000, 892, 816])
    }

    /// A figure that couldn't be read is left blank, with no word after it.
    @Test func aFigureThatCouldNotBeRead() {
        let read = card { $0.ranked = [Self.row("me", "x", 5, 1, you: true), Self.row("p", "Mira", nil, 2)] }
        #expect(lines(read) == ["1 You 5.0 km *", "2 Mira  -"] && !read.note.contains("ahead"))
        guard case .standings(let rows) = read.figures else { return }
        #expect(rows.map(\.fraction) == [1, nil])
        let days = card { ($0.measure, $0.ranked) = (.days, [Self.row("me", "x", 5, 1, you: true), Self.row("p", "Mira", nil, 2)]) }
        #expect(lines(days) == ["1 You 5 days *", "2 Mira  -"])
    }

    @Test func aNamelessMember() {
        #expect(lines(card { $0.ranked = [Self.row("p", "", 6, 1), Self.row("me", "x", 5, 2, you: true)] }) == ["1 A member 6.0 km", "2 You 5.0 km *"])
    }

    /// Alone, a public board is your own figure; a group's is still the board.
    @Test func alone() {
        let me = Self.row("me", "x", 47.6, 1, you: true)
        #expect(card { $0.ranked = [me] }.figures == .you("47.6 km"))
        let group = card { ($0.ranked, $0.inSpace) = ([me], true) }
        #expect(lines(group) == ["1 You 47.6 km *"] && group.meta == "Group challenge · 13 days left" && group.isInSpace)
        #expect(group.note == Self.pace)
    }

    /// Days on a streak and on a board of days logged, never the template's unit.
    @Test func daysReadTheirWord() {
        let streak = GoalStatus(type: "streak", met: true, progress: 1, current: 5)
        let board = card {
            $0.value = ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]]
            $0.status = streak
            $0.ranked = [Self.row("p", "Mira", 6, 1), Self.row("me", "x", 5, 2, you: true)]
        }
        #expect(lines(board) == ["1 Mira 6 days", "2 You 5 days *"] && board.note == "1 day to 1st.")
        let logged = card { ($0.measure, $0.ranked) = (.days, [Self.row("p", "Mira", 6, 1), Self.row("me", "x", 1, 2, you: true)]) }
        #expect(lines(logged) == ["1 Mira 6 days", "2 You 1 day *"] && logged.note == "5 days to 1st.")
        var alone = streak
        alone.current = 1
        #expect(card { ($0.value, $0.status) = (["goal": ["type": "streak"]], alone) }.figures == .you("1 day"))
    }

    @Test func aMeasuredBoardReadsInYourUnits() {
        let far = card {
            $0.viewer = HomeBench.imperial
            $0.value = ["template": ["unit": "m", "scale": 3, "dimension": "distance"], "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100_000_000]]
            $0.tracker = ["unit": "m", "scale": 3, "dimension": "distance"]
            $0.status?.current = 47_600
            $0.status?.target = 100_000
            $0.ranked = [Self.row("p", "Mira", 58_300, 1), Self.row("me", "x", 47_600, 2, you: true)]
        }
        #expect(lines(far) == ["1 Mira 36.23 mi", "2 You 29.58 mi *"])
        #expect(far.note == "6.65 mi to 1st. Behind the pace, 2.3 mi a day reaches 62.1 mi.")
    }

    @Test func lowerIsBetter() {
        let card = card {
            $0.value = ["goal": ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 300]]
            $0.ranked = [Self.row("p", "Mira", 30, 1), Self.row("me", "x", 45, 2, you: true)]
            $0.status?.direction = "decrease"
        }
        guard case .standings(let rows) = card.figures else { return #expect(Bool(false)) }
        #expect(rows.map { jsRound(($0.fraction ?? -1) * 1000) } == [1000, 667] && card.note == "15.0 km to 1st.")
    }

    // MARK: Nothing ranked yet

    @Test func whyThereIsNoBoard() {
        let you = HomeChallengeCard.Figures.you("47.6 km")
        func says(_ words: String, _ change: (inout Given) -> Void) -> Bool {
            let card = card(change)
            return card.figures == you && !card.failed && card.note == [words, Self.pace].filter { !$0.isEmpty }.joined(separator: " ")
        }
        #expect(says("Nobody else has logged anything for it yet.") { _ in })
        #expect(says("Standings come online soon.") { $0.live = false })
        #expect(says("Standings come online soon.") { $0.configured = false })
        #expect(says("Standings come online soon.") { $0.measure = nil })
        #expect(says("The standings load when you’re online.") { ($0.online, $0.failed, $0.answered) = (false, true, false) })
        #expect(says("") { ($0.inSpace, $0.value) = (true, ["visibility": "unlisted"]) })
    }

    @Test func whileItIsRead() {
        let card = card { ($0.loading, $0.answered, $0.asked) = (true, false, "2026-10-18T20:30") }
        #expect(card.figures == .loading && card.note.isEmpty && !card.failed)
        // One already showing stays.
        let ranked = [Self.row("p", "Mira", 58.3, 1), Self.row("me", "x", 47.6, 2, you: true)]
        #expect(lines(self.card { ($0.loading, $0.ranked) = (true, ranked) })?.count == 2)
    }

    @Test func aReadThatDidNotComeBack() {
        for inSpace in [false, true] {
            let card = card { ($0.failed, $0.answered, $0.inSpace) = (true, false, inSpace) }
            #expect(card.failed && card.figures == .you("47.6 km") && card.note == Self.pace)
        }
        #expect(!card { ($0.failed, $0.loading) = (true, true) }.failed)
    }

    // MARK: Your own

    /// What it counts went private: no figure, and the words in the place of
    /// tonight's check-in.
    @Test func stopped() {
        let card = card {
            $0.status = GoalStatus(type: "reach", label: "", indeterminate: true, stopped: ChallengeCountProblem(key: "hr", label: "Heart rate"))
            $0.tracker = ["name": "Ride"]
            $0.asked = "2026-10-18T20:30"
        }
        #expect(card.figures == .nothing)
        #expect(card.note == "Nobody else has logged anything for it yet. Heart rate is private now, so Ride doesn’t count here.")
    }

    @Test func noFigureWithNothingToRead() {
        #expect(card { $0.status = nil }.figures == .nothing)
        // A range with no reading yet has none, nor a goal on a column that is gone.
        #expect(card { $0.status = GoalStatus(type: "range", unit: "km", indeterminate: true) }.figures == .nothing)
        #expect(card { $0.status = GoalStatus(type: "reach", target: 100, unit: "km") }.figures == .nothing)
    }

    @Test func theMorningsCheckinAsksForIt() {
        let card = card { ($0.tracker, $0.asked) = (["name": ""], "2026-10-18T07:00") }
        #expect(card.note.hasSuffix(" Today’s check-in asks for it, and it counts."))
    }

    @Test func namelessAndOpenEnded() {
        let card = card { $0.value = ["name": "", "visibility": "unlisted", "endDate": .null] }
        #expect(card.name == "Challenge" && card.meta == "Challenge")
        #expect(card.note == "Nobody else has logged anything for it yet.")
    }
}
