import Foundation
import Testing
import TrackerKit

/// 06 §5.13, the boards (check-groups, check-home, check-spaces, en-GB,
/// NOW_FRIENDS): ranks never names, your standing without a board, what the
/// AppView's board measures, a group's combined total and naming groups.
extension GroupsTests {
    private typealias G = JSGroupsFixture

    private static var cal: JSCalendar { G.london }
    private static var now: Date { G.nowFriends }
    private static var locale: Locale { G.enGB }
    private static var autumn: ChallengeValue { G.autumn.challenge }
    private static var reading: ChallengeValue { G.reading.challenge }
    private static var november: ChallengeValue { G.november.challenge }

    private static func rows(_ figures: [(String, Double?)], you: String? = nil) -> [RankedRow] {
        figures.map { RankedRow(id: $0.0, current: $0.1, you: $0.0 == you) }
    }

    /// 05's `HomeModel.daysFmt`: `k = Math.round(Number(n) || 0)`, "1 day",
    /// "3 days", no grouping.
    private static func daysFmt(_ n: Double?) -> String {
        let k = jsRound(n.map { $0.isNaN ? 0 : $0 } ?? 0)
        return "\(jsNumberString(k)) \(k == 1 ? "day" : "days")"
    }

    /// The status of the tracker a fixture challenge is bound to
    /// (check-groups' `statusFor`).
    private static func status(of challenge: ChallengeRef, _ p: JSBoardsFixture.Preview) throws -> (GoalStatus?, [EntryRef]) {
        let part = try #require((p.snapshot.participations ?? []).first { $0.participant.challenge == challenge.uri })
        let tracker = try #require(p.trackers.first { $0.uri == part.participant.tracker })
        let entries = p.entriesByTracker[tracker.uri] ?? []
        let status = Challenge.progress(challenge.challenge, tracker: tracker, entries: entries, now: now, engine: GoalEngine(cal: cal))
        return (status, entries)
    }

    // MARK: - Ranks, not names

    /// D13's board: Jonas 58.3, Mira 52.0, you 47.6, Ana 31.0, Sam 22.4,
    /// Tomas 9.8.
    @Test func rankingD13sBoard() {
        let d13 = Self.rows([("jb", 58.3), ("mo", 52.0), ("you", 47.6), ("ar", 31.0), ("sl", 22.4), ("tk", 9.8)], you: "you")
        let shuffled = [d13[4], d13[2], d13[0], d13[5], d13[1], d13[3]]
        let ranked = Groups.rankRows(shuffled, Self.autumn)
        #expect(ranked.map(\.id) == ["jb", "mo", "you", "ar", "sl", "tk"])
        #expect(ranked.map(\.rank) == [1, 2, 3, 4, 5, 6])
        #expect(Groups.gapWords(ranked, Self.autumn, locale: Self.locale) == "4.4 km to 2nd")
        #expect(Groups.standingFor(v: Self.autumn, board: ranked, now: Self.now, cal: Self.cal, locale: Self.locale)
            == Groups.Standing(strong: "3rd", rest: "of 6", kind: "rank"))
    }

    @Test func tiesShareARankAndTheGapNamesTheRankAbove() {
        let v = Self.autumn
        let l = Self.locale
        let ranked = Groups.rankRows(Self.rows([("a", 10), ("b", 8), ("c", 8), ("d", nil)], you: "c"), v)
        #expect(ranked.map(\.rank) == [1, 2, 2, 4])
        #expect(ranked.last?.id == "d", "nothing to read goes last")
        #expect(Groups.gapWords(ranked, v, locale: l) == "2.0 km to 1st")
        #expect(Groups.gapWords(Groups.rankRows(Self.rows([("y", 12), ("z", 5.7)], you: "y"), v), v, locale: l) == "6.3 km ahead of 2nd")
        let level = Groups.rankRows(Self.rows([("y", 5), ("z", 5)], you: "y"), v)
        #expect(level.map(\.rank) == [1, 1])
        #expect(Groups.gapWords(level, v, locale: l) == "Level with 1st", "a 1st everyone shares names 1st")
        let allFirst = Groups.rankRows(Self.rows([("x", 5), ("y", 5), ("z", 5)], you: "y"), v)
        #expect(allFirst.map(\.rank) == [1, 1, 1])
        #expect(Groups.gapWords(allFirst, v, locale: l) == "Level with 1st")
        let sharedFirst = Groups.rankRows(Self.rows([("x", 5), ("y", 5), ("z", 2)], you: "y"), v)
        #expect(Groups.gapWords(sharedFirst, v, locale: l) == "3.0 km ahead of 3rd")
        #expect(Groups.gapWords([RankedRow(id: "y", current: 5, you: true, rank: 1)], v, locale: l) == "", "alone")
        // Computed.
        #expect(Groups.gapWords(Groups.rankRows(Self.rows([("a", 3), ("b", 3), ("c", 1)], you: "a"), v), v, locale: l) == "2.0 km ahead of 3rd")
        let time = ChallengeValue(raw: ["substrate": "time", "goal": ["type": "reach", "aggregation": "sum"]])
        #expect(Groups.gapWords(Groups.rankRows(Self.rows([("a", 3600), ("b", 7200)], you: "a"), time), time, locale: l) == "1h to 1st")
        let range = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "range"]])
        let byProgress = Groups.rankRows([RankedRow(id: "a", progress: 0.5), RankedRow(id: "b", current: 1, progress: 0.9), RankedRow(id: "c", current: 5)], range)
        #expect(byProgress.map(\.id) == ["b", "a", "c"] && byProgress.map(\.rank) == [1, 2, 3])
        let kgRange = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "kg", "scale": 1], "goal": ["type": "range"]])
        let sharedProgress = Groups.rankRows([RankedRow(id: "a", current: 3, progress: 0.9, you: true), RankedRow(id: "b", current: 5, progress: 0.9)], kgRange)
        #expect(sharedProgress.map(\.rank) == [1, 1])
        #expect(Groups.gapWords(sharedProgress, kgRange, locale: l) == "Level with 1st", "a different current on a shared 1st shows no gap")
    }

    @Test func aDaysBoardPassesItsOwnFormatter() {
        let l = Self.locale
        let days = Groups.rankRows(Self.rows([("a", 9), ("y", 6)], you: "y"), Self.reading)
        #expect(Groups.gapWords(days, Self.reading, fmt: Self.daysFmt, unit: "") == "3 days to 1st")
        let one = Groups.rankRows(Self.rows([("a", 7), ("y", 6)], you: "y"), Self.reading)
        #expect(Groups.gapWords(one, Self.reading, fmt: Self.daysFmt, unit: "") == "1 day to 1st")
        #expect(Groups.gapWords(days, Self.reading, locale: l) == "3s to 1st", "why a days board passes its own")
        // 05's rankLine is gapWords and a full stop.
        #expect(Groups.gapWords(days, Self.reading, fmt: Self.daysFmt, unit: "") + "." == "3 days to 1st.")
        let level = Groups.rankRows(Self.rows([("y", 5), ("z", 5)], you: "y"), Self.autumn)
        #expect(Groups.gapWords(level, Self.autumn, fmt: Groups.fmtFor(Self.autumn, locale: l), unit: "km") + "." == "Level with 1st.")
    }

    /// check-home's rank lines: the rail's words are the challenge page's.
    @Test func checkHomesRankLines() {
        let l = Self.locale
        func line(_ v: ChallengeValue, _ rows: [RankedRow], _ unit: String) -> String {
            let words = Groups.gapWords(Groups.rankRows(rows, v), v, fmt: Groups.fmtFor(v, kind: "reach", locale: l), unit: unit)
            return words.isEmpty ? "" : words + "."
        }
        let km = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000]])
        let r = { (current: Double, you: Bool) in RankedRow(id: "", current: current, you: you) }
        #expect(line(km, [r(52, false), r(47.6, true), r(58.3, false)], "km") == "4.4 km to 2nd.")
        #expect(line(km, [r(52, false), r(60, true)], "km") == "8.0 km ahead of 2nd.")
        #expect(line(km, [r(5, true)], "km") == "")
        #expect(line(km, [r(5, false)], "km") == "")
        #expect(line(km, [r(10, false), r(10, false), r(7, true)], "km") == "3.0 km to 1st.")
        #expect(line(km, [r(10, true), r(10, false)], "km") == "Level with 1st.")
        #expect(line(km, [r(10, true), r(10, false), r(4, false)], "km") == "6.0 km ahead of 3rd.")
        let run = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "streak"]])
        #expect(Groups.gapWords(Groups.rankRows([r(7, false), r(5, true)], run), run, fmt: Self.daysFmt, unit: "") == "2 days to 1st")
        #expect(Groups.gapWords(Groups.rankRows([r(6, false), r(5, true)], run), run, fmt: Self.daysFmt, unit: "") == "1 day to 1st")
        let coffee = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "coffees"], "goal": ["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]]])
        #expect(line(coffee, [r(5, true), r(3, false)], "coffees") == "2 coffees to 1st.")
        #expect(line(coffee, [r(3, true), r(5, false)], "coffees") == "2 coffees ahead of 2nd.")
        let weight = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "kg", "scale": 1], "goal": ["type": "reach", "direction": "decrease", "targetValue": 700]])
        #expect(line(weight, [r(80.2, false), r(78.5, true)], "kg") == "1.7 kg ahead of 2nd.")
        #expect(line(weight, [r(81, true), r(78.5, false)], "kg") == "2.5 kg to 1st.")
        let time = ChallengeValue(raw: ["substrate": "time", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 36000]])
        #expect(line(time, [r(5400, false), r(3000, true)], "h") == "40m to 1st.")
    }

    @Test func aLimitRanksTheLeastFirst() {
        let v = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "coffees"], "goal": ["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]]])
        #expect(Groups.rankRows(Self.rows([("a", 3), ("b", 1)]), v).map(\.id) == ["b", "a"])
        #expect(Groups.whatWords(v, locale: Self.locale) == "Under 2 coffees a day")
    }

    // MARK: - Your standing without a board

    @Test func yourStandingFromYourOwnTracker() throws {
        let p = try G.preview()
        let l = Self.locale
        let (autumnStatus, _) = try Self.status(of: G.autumn, p)
        #expect(Groups.standingFor(v: Self.autumn, status: autumnStatus, now: Self.now, cal: Self.cal, locale: l)
            == Groups.Standing(strong: "47.6", rest: "km", kind: "total"))
        let (readingStatus, readingEntries) = try Self.status(of: G.reading, p)
        let days = Groups.daysLogged(readingEntries, Self.reading, now: Self.now, cal: Self.cal)
        #expect(days.of == 18)
        #expect(days.done > 0 && days.done <= 18, "days logged in October: \(days.done)")
        #expect(Groups.standingFor(v: Self.reading, status: readingStatus, entries: readingEntries, now: Self.now, cal: Self.cal, locale: l)
            == Groups.Standing(strong: String(days.done), rest: "of 18 days", kind: "days"))
        let reach = { (current: Double, target: Double) in GoalStatus(type: "reach", current: current, target: target) }
        #expect(Groups.standingFor(v: Self.november, status: reach(47.6, 100), now: Self.now, cal: Self.cal, locale: l)
            == Groups.Standing(strong: "47.6", rest: "of 100 km", kind: "target"))
        #expect(Groups.standingFor(v: Self.november, status: reach(37.9, 400), now: Self.now, cal: Self.cal, locale: l)?.rest == "of 400 km")
        #expect(Groups.standingFor(v: Self.november, status: reach(2, 12.5), now: Self.now, cal: Self.cal, locale: l)?.rest == "of 12.5 km")
        #expect(Groups.standingFor(v: Self.autumn, status: nil, now: Self.now, cal: Self.cal, locale: l) == nil)
    }

    private static func entries(_ days: [(String, Double?)]) -> [EntryRef] {
        days.enumerated().map { i, d in
            var value: JSONObject = ["date": .string(d.0)]
            if let n = d.1 { value["value"] = Int(exactly: n).map(JSONValue.int) ?? .double(n) }
            return RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.entry/e\(i)", rkey: "e\(i)", collection: TrackerCollection.entry.nsid, value: value)
        }
    }

    @Test func aRecordedMissIsNotADayLogged() {
        let v = ChallengeValue(raw: ["startDate": .string(Groups.dayIso("2026-10-12") ?? ""), "endDate": .string(Groups.dayIso("2026-10-31") ?? ""),
                                     "goal": ["type": "streak"]])
        let logged = Groups.daysLogged(Self.entries([("2026-10-12", 0), ("2026-10-13", 1), ("2026-10-13", 1), ("2026-10-14", nil), ("2026-10-11", 1)]),
                                       v, now: Self.now, cal: Self.cal)
        #expect(logged.done == 2 && logged.of == 7)
    }

    @Test func figuresAtTheTemplatesDecimalsAndTimeAsADuration() {
        let l = Self.locale
        #expect(Groups.boardValue(Self.autumn, status: GoalStatus(type: "reach", current: 52), locale: l) == "52.0")
        let time = ChallengeValue(raw: ["substrate": "time", "template": [:]])
        #expect(Groups.boardValue(time, status: GoalStatus(type: "reach", current: 3960), locale: l) == "1h 06m")
        #expect(Groups.boardValue(Self.reading, status: GoalStatus(type: "streak", current: 4), locale: l) == "4")
        #expect(Groups.boardValue(Self.autumn, status: nil, locale: l) == "")
    }

    @Test func eyebrowAndBoardNote() {
        #expect(Groups.eyebrowFor(visibility: "public", count: 6) == "Public challenge · 6 people")
        #expect(Groups.eyebrowFor(visibility: "public") == "Public challenge")
        #expect(Groups.eyebrowFor(space: true, visibility: nil, count: 3) == "Private group · 3 people")
        #expect(Groups.eyebrowFor(visibility: "unlisted", count: 1) == "Challenge by link · 1 person")
        #expect(Groups.eyebrowFor(visibility: nil) == "Public challenge")
        #expect(Groups.boardNote(Self.autumn) == "Totals in km, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(Self.reading) == "Streaks in days, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(Self.reading, days: true) == "Days logged, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(ChallengeValue(raw: ["substrate": "project"])) == "Steps done, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(ChallengeValue(raw: ["substrate": "time", "goal": ["type": "reach"]]))
            == "Totals in hours and minutes, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(ChallengeValue(raw: ["substrate": "list"])) == "Entries, from each person’s tracker for this challenge.")
        #expect(Groups.boardNote(ChallengeValue(raw: ["substrate": "number"])) == "Totals, from each person’s tracker for this challenge.")
    }

    // MARK: - What the AppView's board measures

    @Test func thePublicBoardOnlyWhereItMeasuresTheSameThing() {
        func m(_ substrate: String, _ goal: JSONValue?) -> Groups.BoardMeasure? {
            var raw: JSONObject = ["substrate": .string(substrate)]
            if let goal { raw["goal"] = goal }
            return Groups.boardMeasure(ChallengeValue(raw: raw))
        }
        #expect(Groups.boardMeasure(Self.autumn) == .total)
        #expect(Groups.boardMeasure(Self.november) == .total)
        #expect(m("number", ["type": "streak", "cadence": ["frequency": "daily"]]) == .days)
        #expect(m("list", ["type": "reach", "basis": "count"]) == .total)
        #expect(m("list", ["type": "streak"]) == .days)
        #expect(m("number", ["type": "reach", "basis": "value", "aggregation": "mean"]) == nil)
        #expect(m("number", ["type": "reach", "aggregation": "latest"]) == nil)
        #expect(m("number", ["type": "limit", "targetValue": 2]) == nil)
        #expect(m("number", ["type": "range"]) == nil)
        #expect(Groups.boardMeasure(Self.reading) == nil, "time is not on the AppView board")
        #expect(m("dataset", ["type": "reach", "basis": "count"]) == nil)
        #expect(m("number", nil) == nil, "no goal")
    }

    @Test func yourFigureOnTheBoardIsMeasuredAsEveryonesIs() throws {
        let p = try G.preview()
        let (autumnStatus, _) = try Self.status(of: G.autumn, p)
        #expect(Groups.boardSelfValue(Self.autumn, status: autumnStatus, now: Self.now, cal: Self.cal) == 47.6)
        let raw: JSONObject = ["substrate": "number", "startDate": .string(Groups.dayIso("2026-10-12") ?? ""),
                               "endDate": .string(Groups.dayIso("2026-10-31") ?? ""), "goal": ["type": "streak"]]
        let entries = Self.entries([("2026-10-12", 0), ("2026-10-13", 1), ("2026-10-15", 1), ("2026-10-16", 1), ("2026-10-11", 1)])
        #expect(Groups.boardSelfValue(ChallengeValue(raw: raw), status: GoalStatus(type: "streak", current: 2), entries: entries, now: Self.now, cal: Self.cal) == 4)
        var mean = raw
        mean["goal"] = ["type": "reach", "aggregation": "mean"]
        #expect(Groups.boardSelfValue(ChallengeValue(raw: mean), status: GoalStatus(current: 4.2), now: Self.now, cal: Self.cal) == nil)
        #expect(Groups.boardSelfValue(Self.autumn, status: GoalStatus(indeterminate: true), now: Self.now, cal: Self.cal) == nil)
    }

    // MARK: - A group's combined total (D-9)

    @Test func aGroupsCombinedTotal() {
        let l = Self.locale
        let crew = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000]])
        let rows = [121, 140.5, 6.4].map { RankedRow(id: "", statusCurrent: $0) }
        #expect(Groups.togetherWords(rows, crew, locale: l) == "268 km together")
        #expect(Groups.groupLine(members: 4, together: Groups.togetherWords(rows, crew, locale: l)) == "4 members · 268 km together")
        #expect(Groups.groupLine(members: nil, together: "", running: "Crew 400 km") == "Crew 400 km")
        #expect(Groups.togetherWords(rows, Self.reading, locale: l) == "", "a streak does not add up")
        // Computed.
        let time = ChallengeValue(raw: ["substrate": "time", "goal": ["type": "reach", "aggregation": "sum"]])
        #expect(Groups.togetherWords([RankedRow(id: "", current: 3600), RankedRow(id: "", statusCurrent: 1800)], time, locale: l) == "1h 30m together")
        let list = ChallengeValue(raw: ["substrate": "list", "goal": ["type": "reach", "basis": "count"]])
        #expect(Groups.togetherWords([RankedRow(id: "", current: 10), RankedRow(id: "", current: 2)], list, locale: l) == "12 entries together")
        let plain = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "reach", "aggregation": "sum"]])
        #expect(Groups.togetherWords([RankedRow(id: "", current: 10.6), RankedRow(id: "", current: 2.3)], plain, locale: l) == "13 together")
        #expect(Groups.togetherWords([], crew, locale: l) == "")
        #expect(Groups.groupLine() == "")
        #expect(Groups.groupLine(members: 1) == "1 member")
        #expect(Groups.groupLine(members: 2, running: "r") == "2 members · r")
    }

    // MARK: - Naming a group to choose it

    /// A TID the way the app makes one: microseconds << 10 | clock id 7.
    private static func tid(_ ms: Double) -> String {
        TID.encode(micros: UInt64(ms) * 1000, clockId: 7)
    }

    @Test func aGroupNamedInTheChooserNeverTwoAlike() {
        let words = G.gb
        let t = Double(JSCoreFixture.ms(G.london.make(2026, 9, 3, 10, 30)))   // Date.UTC(2026, 9, 3, 9, 30): BST
        #expect(t == 1_791_019_800_000)
        #expect(Groups.tidTime(Self.tid(t)) == t)
        #expect(Groups.tidTime("self") == nil)
        #expect(Groups.tidTime("") == nil)
        let grp = { (skey: String, name: String?) in (uri: "at://did:plc:me/space/to.atpota.tracker.group/\(skey)", name: name, skey: Optional(skey)) }
        #expect(Groups.groupChoices([grp(Self.tid(t), "Morning run crew")], words: words)
            == [Groups.GroupChoice(value: grp(Self.tid(t), nil).uri, label: "Morning run crew")])
        #expect(Groups.groupChoices([grp(Self.tid(t), "")], words: words).first?.label == "A private group", "no name yet")
        let two = Groups.groupChoices([grp(Self.tid(t), ""), grp(Self.tid(t + 9 * 86_400_000), "")], words: words)
        #expect(two.map { G.loose($0.label) } == ["A private group made 3 October", "A private group made 12 October"])
        let same = Groups.groupChoices([grp(Self.tid(t), "Crew"), grp(Self.tid(t + 60000), "Crew"), grp("notatid", "Crew")], words: words)
        #expect(same.map { G.loose($0.label) } == ["Crew made 3 October (1)", "Crew made 3 October (2)", "Crew"])
        // Computed.
        #expect(Groups.tidTime("3l3qo2vutsw2b") == 1_725_911_162_251)
        #expect(Groups.tidTime("3L3QO2VUTSW2B") == nil)
    }
}
