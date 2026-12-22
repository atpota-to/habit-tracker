// A check-in's summary (docs/ios/port/11-screens-home-checkin.md §5;
// `src/screens/checkin/CheckinDone.jsx`): the bench's evening, done at 21:14.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinSummaryTests {
    typealias T = CheckinFlowTests
    typealias W = WorkoutFixtures

    let TODAY = CheckinBench.TODAY, NINE = CheckinBench.at(CheckinBench.TODAY, "21:14")
    let us = CheckinFlowTests.flow(), links = AppLinks(origin: "https://app.example")
    let done: CheckinFlowAccount

    init() throws { done = try CheckinFlowAccount("evening:done") }

    private func reading(_ a: CheckinFlowAccount, _ record: OccurrenceRecord, later: [String] = [], now: Date? = nil, desktop: Bool = false) throws -> CheckinSummary.Reading {
        try CheckinSummary.Reading(checkin: a.checkin("evening"), occurrence: record, records: a.records, trackers: a.trackers,
                                   entriesByTracker: a.entriesByTracker, later: later,
                                   streak: CheckinOptions(pausedUntil: a.pausedUntil, pauses: a.pauses, device: a.device["evening"]),
                                   now: now ?? NINE, partsState: PartsState(read: true, reachable: true), desktop: desktop)
    }

    // MARK: The evening

    @Test func theEvening() throws {
        let garden = try done.tracker("Garden log")
        let s = try #require(try CheckinSummary(us, reading(done, done.occurrence("evening-\(TODAY)-1"), later: [garden.uri])))
        #expect(s.name == "Evening check-in" && s.dateLine == "Sunday, October 18" && s.title == "That’s today.")
        #expect(s.line == "Five answered, one for later. Tap any to change it.")
        #expect(s.rows.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(s.rows.map(\.value) == ["8 of 8", "Done", "Good", "5.9 km", "Same as Thursday", "Later, open till noon"])
        #expect(s.rows.map(\.extra) == ["goal reached", nil, nil, "20.0 of 20 this week", nil, nil])
        #expect(s.rows.map(\.kind) == [.answered, .answered, .answered, .answered, .answered, .later])
        #expect(s.rows.map(\.offProfile) == [false, false, true, false, false, false])
        #expect(s.streak?.rule == "Days you checked in. One rest day a week is fine.")
        #expect(s.privacy?.text == "Mood is off your profile. The rest is public.")
        #expect(!s.hasOpen && s.answered.count == 5)
    }

    @Test func stillToAsk() throws {
        let three = try CheckinFlowAccount("evening:3")
        let s = try #require(try CheckinSummary(us, reading(three, three.occurrence("evening-\(TODAY)-1"), desktop: true)))
        #expect(s.hasOpen && s.line == "Three answered, three still to ask. Choose any to change it.")
        #expect(s.rows.last?.value == "Not asked yet" && s.rows.last?.kind == .open)
    }

    @Test func lastNight() throws {
        let s = try #require(try CheckinSummary(us, reading(done, done.occurrence("evening-\(TODAY)-1"), now: CheckinBench.MON_AM)))
        #expect(s.title == "That’s Sunday.")
        #expect(try CheckinSummary(us, reading(done, OccurrenceRecord(value: [:]))) == nil)
    }

    /// `CheckinDone.jsx`'s `lastAnswer`.
    @Test func undoIsForItsOwnOccurrence() throws {
        let rkey = "evening-\(TODAY)-1", s = try #require(try CheckinSummary(us, reading(done, done.occurrence(rkey))))
        let run = try done.tracker("Run"), swim = "at://did:plc:alex/to.atpota.tracker.number/gone"
        func last(_ uri: String, _ text: String = "Run: 5.9 km") -> CarriedUndo {
            CarriedUndo(plan: UndoPlan(uri: uri), text: text, name: "Run", reopen: true)
        }
        #expect(s.rkey == rkey && s.isGiven(rkey) && !s.isGiven(nil))
        #expect(s.undo(last(run.uri), given: rkey)?.name == "Run")
        #expect(s.undo(last(run.uri), given: "evening-2026-10-17-1") == nil && s.undo(last(run.uri), given: nil) == nil)
        #expect(s.undo(last(swim), given: rkey) == nil && s.undo(last(run.uri, ""), given: rkey) == nil && s.undo(nil, given: rkey) == nil)
    }

    // MARK: The post

    @Test func onlyWhatIsPublic() throws {
        let s = try #require(try CheckinSummary(us, reading(done, done.occurrence("evening-\(TODAY)-1"))))
        let streak = try #require(s.streak?.value), session = ShareSession(did: done.trackers[0].uri, handle: "alex.test")
        let post = try #require(s.share(showsStreak: true, session: session, links: links))
        #expect(post.message == "Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km\nStrength: Squat, Bench\nCheck-in streak: \(streak).")
        #expect(post.omitted == ["Mood"])
        #expect(try #require(s.share(showsStreak: false, session: session, links: links)).message.contains("streak") == false)
        let night = try #require(try CheckinSummary(us, reading(done, done.occurrence("evening-\(TODAY)-1"), now: CheckinBench.MON_AM)))
        #expect(night.share(showsStreak: false, session: session, links: links)?.message.hasPrefix("Evening check-in, Sunday, October 18.") == true)
    }

    @Test func nothingAnsweredIsNoPost() throws {
        let record = OccurrenceRecord(rkey: "evening-\(TODAY)-9", value: ["checkin": "evening", "date": .string(TODAY), "startedAt": "2026-10-18T19:20:00Z",
                                                                          "skipped": .array(try done.checkin("evening").trackers!.map(JSONValue.string))])
        var day = try reading(done, record)
        day.entriesByTracker = day.entriesByTracker.mapValues { $0.filter { $0.value["date"] != .string(TODAY) } }
        let s = try #require(CheckinSummary(us, day))
        #expect(s.rows.allSatisfy { $0.kind == .skipped } && s.line == "Six said no to. Tap any to change it." && s.privacy == nil)
        #expect(s.share(showsStreak: true, session: nil, links: links) == nil)
    }

    // MARK: A route

    private static let LINE = "_riyH~lVqEkCeEkCgDkCcCkCyAkCm@kCEkCZkCl@kCr@kCj@kCTkCIkCs@kC_BkCiCkCmDkCgEkCsEkCqEkC_EkCcDkC_CkCqAkCe@kCAkC^kCn@kCr@kC"

    /// One run with a route, on the evening's day.
    private func ran(_ routes: String?, _ rows: [EntryRef]) throws -> CheckinSummary {
        let t = W.workout("run", extra: routes.map { ["routes": ["visibility": .string($0)]] } ?? [:])
        let record = OccurrenceRecord(rkey: "e-\(TODAY)-1", value: ["checkin": "e", "date": .string(TODAY), "startedAt": "2026-10-18T19:20:00Z",
                                                                    "answered": [.string(t.uri)], "entries": .array(rows.map { .string($0.uri) })])
        return try #require(CheckinSummary(us, .init(checkin: CheckinDef(raw: ["id": "e", "name": "Evening", "trackers": [.string(t.uri)]]), occurrence: record,
                                                     records: [record], trackers: [t], entriesByTracker: [t.uri: rows], now: NINE)))
    }

    private func run(_ at: String, route: String? = nil, part: String? = nil) -> EntryRef {
        var e = W.row(TODAY, 10200, 3130, at: at)
        if let route { e.value["route"] = ["polyline": .string(route), "trimmed": 500] }
        if let part { e.part = JoinedPart(uri: "at://p", rkey: e.rkey, space: nil, value: ["fields": [], "route": ["polyline": .string(part)]], entryFields: e.value["fields"]?.arrayValue) }
        return e
    }

    @Test func theNewestRouteIsDrawn() throws {
        let s = try ran("public", [run("07:00", route: Self.LINE), run("18:00", route: Self.LINE + "AA"), run("19:00")])
        #expect(s.rows[0].route == .init(polyline: Self.LINE + "AA", label: "Route of the run today") && s.rows[0].value == "3 runs")
        // The post's card has room for one, and which one isn't said.
        #expect(s.share(showsStreak: false, session: nil, links: links)?.ogImageUrl.contains("route=") == false)
        #expect(try ran("public", [run("07:00", route: Self.LINE)]).share(showsStreak: false, session: nil, links: links)?.ogImageUrl.contains("route=") == true)
    }

    /// A route kept in the private space is its owner's to see, and never the post's.
    @Test func aPrivateRouteStaysHere() throws {
        let s = try ran("private", [run("07:00", part: Self.LINE)]), post = s.share(showsStreak: false, session: nil, links: links)
        #expect(s.rows[0].route?.polyline == Self.LINE)
        #expect(post?.ogImageUrl.contains("route=") == false && post?.message.contains("Ran 10.2 km in 52:10") == true)
    }

    // MARK: A challenge

    @Test func theRace() {
        let c = ChallengeRef(uri: "at://did:plc:me/to.atpota.tracker.challenge/c", rkey: "c", collection: "to.atpota.tracker.challenge", value: [
            "name": "Autumn kilometres", "substrate": "number", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000],
            "template": ["substrate": "number", "unit": "km", "scale": 1], "startDate": "2026-10-01", "endDate": "2026-10-31",
        ])
        let me = RankedRow(id: "me", you: true, rank: 2), them = RankedRow(id: "a", rank: 1)
        func race(_ status: GoalStatus?, _ ranked: [RankedRow]) -> CheckinSummary.Race {
            CheckinSummary.race(c, status: status, trackerName: "Run", ranked: ranked, flow: us)
        }
        let status = GoalStatus(type: "reach", progress: 0.5, current: 53.5, target: 100)
        #expect(race(status, [them, me]).title == "Now 2nd in Autumn kilometres")
        #expect(race(status, [me]).title == "Autumn kilometres" && race(status, []).title == "Autumn kilometres")
        #expect(race(status, []).subtitle?.hasSuffix(" in October") == true && race(nil, []).subtitle == nil)
        let stopped = GoalStatus(type: "reach", indeterminate: true, stopped: ChallengeCountProblem(key: "hr", label: "Heart rate"))
        #expect(race(stopped, []).subtitle == "Heart rate is private now, so Run doesn’t count here.")
    }

    // MARK: Before there is one

    @Test func states() {
        func state(_ status: LoadStatus = .ready, found: Bool = true, occurred: Bool = true, known: Bool = true, settled: Bool = true, online: Bool = true) -> CheckinSummaryState {
            CheckinSummaryState(status: status, found: found, occurred: occurred, known: known, settled: settled, online: online, name: "Evening check-in")
        }
        func words(_ s: CheckinSummaryState) -> CheckinSummaryWords? { if case .words(let w) = s { w } else { nil } }
        #expect(state() == .ready && state(.loading) == .loading)
        #expect(state(found: false, known: false, settled: false) == .loading)
        #expect(words(state(.error))?.title == "Your trackers didn’t load" && words(state(.error))?.saysLoadFailed == true)
        #expect(words(state(found: false, known: false))?.text == "This device couldn’t read them just now.")
        #expect(words(state(found: false, known: false, settled: false, online: false))?.buttons.map(\.label) == ["Home"])
        #expect(words(state(found: false))?.buttons == [.init(label: "See your check-ins", press: .checkins, isPrimary: true)])
        let nothing = words(state(occurred: false))
        #expect(nothing?.title == "Nothing checked in yet today" && nothing?.text == "When you answer it, every answer shows here.")
        #expect(nothing?.buttons == [.init(label: "Start evening check-in", press: .start, isPrimary: true)] && nothing?.saysLoadFailed == false)
    }
}
