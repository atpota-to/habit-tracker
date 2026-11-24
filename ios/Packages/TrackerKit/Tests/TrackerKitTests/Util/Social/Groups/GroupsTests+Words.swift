import Foundation
import Testing
import TrackerKit

/// 06 §5.13, its first half (check-groups, en-GB, NOW_FRIENDS): the small
/// words, the window, the rule in words and the colour.
extension GroupsTests {
    private typealias G = JSGroupsFixture

    private static var cal: JSCalendar { G.london }
    private static var now: Date { G.nowFriends }
    private static var words: DateWords { G.gb }
    private static var autumn: ChallengeValue { G.autumn.challenge }
    private static var reading: ChallengeValue { G.reading.challenge }
    private static var november: ChallengeValue { G.november.challenge }

    /// Words that hold a date, compared exactly but for what ICU versions
    /// write differently in a date (`JSChallengesFixture.dateWords`).
    private static func same(_ got: String, _ want: String) -> Bool {
        G.dateWords(got) == G.dateWords(want)
    }

    /// The compare these words go through forgives only what ICU versions
    /// write differently in a date, so the code's own punctuation is held:
    /// each of these drops or moves a comma or a full stop the code writes,
    /// and each is told apart from the JS words (review of 2l, round 1).
    @Test func theDateWordsCompareKeepsTheCodesOwnPunctuation() {
        let mutants: [(String, String)] = [
            ("Crew made 3 October (1)", "Crew, made 3 October (1)"),
            ("Most km in October Ends Saturday 31 October", "Most km in October. Ends Saturday 31 October."),
            ("Reach 400 km from 20 September, Ends Tuesday 20 October,", "Reach 400 km from 20 September. Ends Tuesday 20 October."),
            ("What you log in Run from 1 October counts so you log once It’s in this group and is set up the same way so it qualifies",
             "What you log in Run from 1 October counts, so you log once. It’s in this group and is set up the same way, so it qualifies."),
            ("Most km in October. Ends Saturday October 31.", "Most km in October. Ends Saturday, October 31."),
        ]
        for (mutant, js) in mutants {
            #expect(!Self.same(mutant, js), "\(mutant)")
        }
        // What it forgives: the kind of space, Sept, and en-GB's comma after a weekday before its day.
        #expect(Self.same("Ends Saturday, 31 October.", "Ends Saturday 31 October."))
        #expect(Self.same("1\u{A0}Sept – 30\u{202F}Sept", "1 Sep – 30 Sep"))
        #expect(!Self.same("September", "Sepember"))
    }

    // MARK: - The artboard values

    /// 06 §5.0 restates the preview account's two challenges; they are what
    /// its snapshot holds.
    @Test func theRestatedChallengesAreTheFixtures() throws {
        let p = try G.preview()
        let byName = { (name: String) in (p.snapshot.challenges ?? []).first { $0.challenge.name == name } }
        let autumn = try #require(byName("Autumn kilometres"))
        let reading = try #require(byName("Read every day"))
        #expect(autumn.uri == G.autumn.uri && reading.uri == G.reading.uri)
        for key in ["name", "description", "substrate", "goal", "template", "startDate", "endDate", "visibility"] {
            #expect(autumn.value[key] == G.autumnValue[key], "autumn \(key)")
            #expect(reading.value[key] == G.readingValue[key], "reading \(key)")
        }
        #expect(Groups.dayIso("2026-11-01") == G.novemberValue["startDate"]?.stringValue)
        #expect(Groups.dayIso("2026-11-30") == G.novemberValue["endDate"]?.stringValue)
    }

    // MARK: - Small words

    @Test func ordinals() {
        let got = [1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111].map { Groups.ordinal(Double($0)) }
        #expect(got == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th"])
        #expect(Groups.ordinal(0) == "0th")
        #expect(Groups.ordinal(-1) == "-1th")
        #expect(Groups.ordinal(1.7) == "1st")
        #expect(Groups.ordinal(1001) == "1001st")
        #expect(Groups.ordinal(jsNumber(.string("x"))) == "")
        #expect(Groups.ordinal(nil) == "")
    }

    @Test func peopleMembersAndJoinedCounts() {
        #expect(Groups.peopleWords(6) == "6 people")
        #expect(Groups.peopleWords(1) == "1 person")
        #expect(Groups.memberWords(4) == "4 members")
        #expect(Groups.joinedCount(214) == "214")
        #expect(Groups.joinedCount(1200) == "1.2k")
        #expect(Groups.joinedCount(15400) == "15k")
        let inputs: [Double] = [0, 999, 1000, 1049, 1050, 1250, 9949, 9950, 9999, 10000, 15500, 999999, -5, jsNumber(.string("x"))]
        #expect(inputs.map { Groups.joinedCount($0) } == ["0", "999", "1k", "1k", "1.1k", "1.3k", "9.9k", "10k", "10k", "10k", "16k", "1000k", "0", "0"])
    }

    // MARK: - When it runs

    @Test func theWindowInLocalDays() {
        let cal = Self.cal
        #expect(Groups.phaseOf(Self.autumn, now: Self.now, cal: cal) == .active)
        #expect(Groups.windowDays(Self.autumn, now: Self.now, cal: cal) == Groups.WindowDays(total: 31, elapsed: 18, left: 13, startsIn: nil))
        #expect(Groups.whenWords(Self.autumn, now: Self.now, cal: cal) == "13 days left")
        #expect(Groups.phaseOf(Self.november, now: Self.now, cal: cal) == .upcoming)
        #expect(Groups.whenWords(Self.november, now: Self.now, cal: cal) == "Starts in 14 days")
        let lastEvening = G.at(2026, 10, 31, 21)
        #expect(Groups.whenWords(Self.autumn, now: lastEvening, cal: cal) == "Ends today")
        #expect(Groups.phaseOf(Self.autumn, now: lastEvening, cal: cal) == .active, "the last day runs to midnight")
        #expect(Groups.phaseOf(Self.autumn, now: G.at(2026, 11, 1, 0, 10), cal: cal) == .ended)
        #expect(Groups.whenWords(Self.autumn, now: G.at(2026, 11, 2, 9), cal: cal) == "Ended")
        #expect(Groups.whenWords(Self.november, now: G.at(2026, 10, 31, 10), cal: cal) == "Starts tomorrow")
    }

    @Test func windowsWithOneBoundOrNone() {
        let cal = Self.cal
        func v(start: String? = nil, end: String? = nil) -> ChallengeValue {
            var raw: JSONObject = [:]
            if let start { raw["startDate"] = .string(Groups.dayIso(start) ?? "") }
            if let end { raw["endDate"] = .string(Groups.dayIso(end) ?? "") }
            return ChallengeValue(raw: raw)
        }
        #expect(Groups.windowDays(v(end: "2026-10-20"), now: Self.now, cal: cal) == Groups.WindowDays(left: 2))
        #expect(Groups.windowDays(v(start: "2026-10-25"), now: Self.now, cal: cal) == Groups.WindowDays(startsIn: 7))
        #expect(Groups.windowDays(v(start: "2026-10-25", end: "2026-10-20"), now: Self.now, cal: cal) == Groups.WindowDays(left: 2, startsIn: 7))
        #expect(Groups.windowDays(v(), now: Self.now, cal: cal) == Groups.WindowDays())
        #expect(Groups.whenWords(v(start: "2026-10-25"), now: Self.now, cal: cal) == "Starts in 7 days")
        #expect(Groups.whenWords(v(end: "2026-10-18"), now: Self.now, cal: cal) == "Ends today")
        #expect(Groups.whenWords(v(), now: Self.now, cal: cal) == "")
        #expect(Groups.whenWords(v(end: "2026-10-19"), now: Self.now, cal: cal) == "1 day left")
    }

    @Test func aStoredDayReadsTheSameInEveryZone() {
        let iso = Groups.dayIso("2026-11-01")
        #expect(iso == "2026-11-01T12:00:00.000Z", "noon UTC on that date")
        #expect(Groups.dayOf(iso) == "2026-11-01")
        #expect(Groups.dayIso("nope") == nil)
        #expect(Groups.dayIso("2026-02-30") == nil, "not a real day")
        #expect(Groups.dayIso("2026-02-29") == nil)
        #expect(Groups.dayIso("2028-02-29") == "2028-02-29T12:00:00.000Z")
        #expect(Groups.dayIso(" 2026-10-01") == nil)
        #expect(Groups.dayOf("2026-09-30T23:00:00.000Z") == "2026-09-30")
        #expect(Groups.dayOf("2026-10-01T00:00:00+13:00") == "2026-10-01", "an offset keeps the author’s day")
        #expect(Groups.dayOf("") == "")
        #expect(Groups.dayOf(nil) == "")
    }

    @Test func wholeMonths() {
        #expect(Groups.wholeMonth(Self.autumn, cal: Self.cal))
        #expect(Groups.wholeMonth(Self.november, cal: Self.cal))
        let part = ChallengeValue(raw: ["startDate": .string(Groups.dayIso("2026-10-03") ?? ""), "endDate": .string(Groups.dayIso("2026-10-31") ?? "")])
        #expect(!Groups.wholeMonth(part, cal: Self.cal), "a part month is not")
    }

    // MARK: - The rule in words

    @Test func ruleLines() {
        let w = Self.words
        #expect(Self.same(Groups.ruleLine(Self.autumn, words: w), "Most km in October"))
        let row = Groups.rowLine(Self.autumn, now: Self.now, words: w)
        #expect(Self.same(row.rule, "Most km in October") && row.when == "13 days left")
        #expect(Self.same(row.words, "Most km in October · 13 days left"))
        for empty in [nil, ChallengeValue(raw: [:])] {
            #expect(Groups.rowLine(empty, now: Self.now, words: w) == Groups.RowLine(rule: "Track together", when: "", words: "Track together"))
        }
        #expect(Self.same(Groups.ruleSentence(Self.autumn, now: Self.now, words: w), "Most km in October. Ends Saturday 31 October."))
        #expect(Self.same(Groups.ruleLine(Self.november, words: w), "Reach 100 km between 1 and 30 November"))
        #expect(Self.same(Groups.ruleSentence(Self.november, now: Self.now, words: w), "Reach 100 km in November. Starts Sunday 1 November."),
                "each date once")
        #expect(Self.same(Groups.ruleLine(Self.reading, words: w), "Every day in October"))
        #expect(Self.same(Groups.ruleSentence(Self.autumn, now: G.at(2026, 11, 3, 10), words: w), "Most km in October. Ended Saturday 31 October."))
    }

    @Test func theLineUnderTheNameSaysEachDateOnce() {
        let w = Self.words
        let crew = ChallengeValue(raw: [
            "substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "reach", "aggregation": "sum", "targetValue": 4000],
            "startDate": .string(Groups.dayIso("2026-09-20") ?? ""), "endDate": .string(Groups.dayIso("2026-10-20") ?? ""),
        ])
        #expect(Self.same(Groups.ruleLine(crew, words: w), "Reach 400 km between 20 September and 20 October"))
        #expect(Self.same(Groups.ruleSentence(crew, now: Self.now, words: w), "Reach 400 km from 20 September. Ends Tuesday 20 October."))
        #expect(Self.same(Groups.ruleSentence(crew, now: G.at(2026, 9, 10, 10), words: w),
                          "Reach 400 km until 20 October. Starts Sunday 20 September."))
        #expect(Self.same(Groups.ruleSentence(crew, now: G.at(2026, 10, 25, 10), words: w),
                          "Reach 400 km from 20 September. Ended Tuesday 20 October."))
        #expect(Self.same(Groups.ruleSentence(Self.reading, now: Self.now, words: w), "Every day in October. Ends Saturday 31 October."))
        let bare = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "km"], "goal": ["type": "reach", "aggregation": "sum"]])
        #expect(Groups.ruleSentence(bare, now: Self.now, words: w) == "Most km.")
    }

    @Test func computedRules() {
        let w = Self.words
        let iso = { (key: String) in JSONValue.string(Groups.dayIso(key) ?? "") }
        let km = ChallengeValue(raw: ["substrate": "number", "template": ["unit": "km"], "goal": ["type": "reach", "aggregation": "sum"],
                                      "endDate": iso("2026-10-31")])
        #expect(Self.same(Groups.ruleLine(km, words: w), "Most km until 31 October"))
        let from = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "streak"], "startDate": iso("2026-10-03")])
        #expect(Self.same(Groups.ruleLine(from, words: w), "Every day from 3 October"))
        let span = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "streak"], "startDate": iso("2026-10-03"), "endDate": iso("2026-11-17")])
        #expect(Self.same(Groups.ruleLine(span, words: w), "Every day between 3 October and 17 November"))
        #expect(Groups.ruleLine(nil, words: w) == "Track together")
    }

    @Test func whatWinsByGoal() {
        let l = G.enGB
        func w(_ goal: JSONValue?, substrate: String = "number", template: JSONObject = ["unit": "km", "scale": 1]) -> String {
            var raw: JSONObject = ["substrate": .string(substrate), "template": .object(template)]
            if let goal { raw["goal"] = goal }
            return Groups.whatWords(ChallengeValue(raw: raw), locale: l)
        }
        #expect(w(["type": "reach", "aggregation": "sum", "direction": "increase"]) == "Most km")
        #expect(w(["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 1000]) == "Reach 100 km")
        #expect(w(["type": "reach", "aggregation": "mean", "direction": "increase"]) == "Highest average")
        #expect(w(["type": "reach", "aggregation": "sum", "direction": "decrease"]) == "Least km")
        #expect(w(["type": "streak", "cadence": ["frequency": "daily"]]) == "Every day")
        #expect(w(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]) == "3 times a week")
        #expect(w(.null) == "Track together")
        #expect(w(nil) == "Track together")
        #expect(w(["type": "reach", "aggregation": "sum"], substrate: "time", template: [:]) == "Most time")
        #expect(w(["type": "reach", "aggregation": "sum", "targetValue": 36000], substrate: "time", template: [:]) == "Reach 10h")
        #expect(w(["type": "reach", "basis": "count"], substrate: "list", template: [:]) == "Most entries")
        #expect(w(["type": "reach", "basis": "count", "targetValue": 30], substrate: "list", template: [:]) == "Reach 30 entries")
        #expect(w(["type": "reach", "basis": "value", "aggregation": "sum"], template: ["inputMethod": "toggle"]) == "Most days")
        #expect(w(nil, substrate: "project", template: [:]) == "Most steps done")
        // Computed.
        #expect(w(["type": "limit"]) == "Most days without")
        #expect(w(["type": "limit", "targetValue": 3, "cadence": ["frequency": "weekly"]], template: [:]) == "Under 3 a week")
        #expect(w(["type": "range"]) == "Stay in range")
        #expect(w(["type": "reach", "direction": "decrease"], template: [:]) == "Lowest total")
        #expect(w(["type": "reach"], substrate: "dataset", template: [:]) == "Most rows")
        #expect(w(["type": "reach"], template: [:]) == "Most in total")
        #expect(w(["type": "reach", "targetValue": 1], substrate: "dataset", template: [:]) == "Reach 1 row")
        #expect(w(["type": "reach", "direction": "decrease", "targetValue": 750], template: ["unit": "kg", "scale": 1]) == "Get down to 75 kg")
        #expect(w(["type": "other"]) == "Track together")
        #expect(w(["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]], template: ["unit": "coffees"]) == "Under 2 coffees a day")
        #expect(Groups.whatWords(nil, locale: l) == "Track together")
    }

    // MARK: - Colour and icon

    @Test func colourItsOwnElseYourTrackerElseAStablePick() throws {
        let p = try G.preview()
        let run = try p.tracker("Run")
        let readingTracker = try p.tracker("Reading")
        #expect(Groups.challengeColor(G.autumn, tracker: run) == .brick)
        #expect(Groups.challengeColor(G.reading, tracker: readingTracker) == .mustard)
        let x = { (value: JSONObject) in RepoRecord(uri: "x", rkey: "x", collection: TrackerCollection.challenge.nsid, value: value) }
        #expect(Groups.challengeColor(x(["color": "slate"]), tracker: run) == .slate)
        #expect(Groups.challengeColor(x(["template": ["color": "moss"]])) == .moss)
        let abc = RepoRecord(uri: "at://a/b/c", rkey: "c", collection: TrackerCollection.challenge.nsid, value: [:])
        let a = Groups.challengeColor(abc)
        #expect(Groups.challengeColor(abc) == a, "stable")
        #expect(TrackerLabels.labels.map(\.id).contains(a), "a label id")
        // Computed hash labels.
        #expect(Groups.hashLabel("at://a/b/c") == .moss)
        #expect(Groups.hashLabel("at://did:plc:mira/to.atpota.tracker.challenge/c1") == .slate)
        #expect(Groups.hashLabel("x") == .brick)
        #expect(Groups.challengeColor(RepoRecord(uri: "", rkey: "n", collection: TrackerCollection.challenge.nsid, value: ["name": "Named"])) == .kraft)
        #expect(Groups.hashLabel("Autumn kilometres") == .moss)
        #expect(Groups.hashLabel("🏃") == .brick)
        // Glyphs.
        #expect(Groups.challengeGlyph(Self.autumn, trackerGlyph: .run) == .trophy)
        #expect(Groups.challengeGlyph(Self.reading, trackerGlyph: .book) == .book)
        #expect(Groups.challengeGlyph(ChallengeValue(raw: ["goal": ["type": "streak"]]), trackerGlyph: nil) == .trophy)
    }
}
