// The reading half of groups.js, and joining (docs/ios/port/06-utils-social.md
// §5.13; scripts/check-groups.mjs, scripts/check-social-models.mjs). Rows
// marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GroupsTests {
    typealias G = Groups
    typealias B = GroupsBench
    let autumn = B.autumn.challenge, reading = B.reading.challenge, november = B.november.challenge

    static func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date { B.cal.make(y, m - 1, d, h, mi) }

    func when(_ v: ChallengeValue?, _ now: Date = B.NOW) -> String { G.whenWords(v, now: now, cal: B.cal) }
    func rule(_ v: ChallengeValue?, _ viewer: UnitsViewer = B.metric) -> String {
        G.ruleLine(v, words: B.words, cal: B.cal, viewer: viewer)
    }
    func sentence(_ v: ChallengeValue?, _ now: Date = B.NOW) -> String {
        B.plain(G.ruleSentence(v, now: now, words: B.words, cal: B.cal, viewer: B.metric))
    }
    func what(_ v: ChallengeValue?, _ viewer: UnitsViewer = B.metric) -> String { G.whatWords(v, locale: B.gb, viewer: viewer) }
    func standing(_ v: ChallengeValue?, _ status: GoalStatus?, board: [RankedRow]? = nil, entries: [EntryRef]? = nil,
                  _ viewer: UnitsViewer = B.metric) -> G.Standing? {
        G.standingFor(v: v, status: status, board: board, entries: entries, now: B.NOW, cal: B.cal, locale: B.gb, viewer: viewer)
    }
    func gap(_ rows: [RankedRow], _ v: ChallengeValue?, _ viewer: UnitsViewer = B.metric) -> String {
        G.gapWords(rows, v, locale: B.gb, viewer: viewer)
    }

    // MARK: Small words

    @Test func smallWords() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111].map { G.ordinal($0) }
            == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th"])
        #expect(G.ordinal(0) == "0th" && G.ordinal(-1) == "-1th" && G.ordinal(1.7) == "1st" && G.ordinal(1001) == "1001st")
        #expect(G.ordinal(nil) == "" && G.ordinal(.nan) == "" && G.ordinal(.infinity) == "")
        #expect(G.peopleWords(6) == "6 people" && G.peopleWords(1) == "1 person" && G.memberWords(4) == "4 members")
        #expect(G.joinedCount(214, locale: Units.enUS) == "214" && G.joinedCount(1200, locale: Units.enUS) == "1.2k" && G.joinedCount(15400, locale: Units.enUS) == "15k")
        #expect([0, 999, 1000, 1049, 1050, 1250, 9949, 9950, 9999, 10000, 15500, 999_999, -5].map { G.joinedCount($0, locale: Units.enUS) }
            == ["0", "999", "1k", "1k", "1.1k", "1.3k", "9.9k", "10k", "10k", "10k", "16k", "1000k", "0"])
        #expect(G.joinedCount(nil, locale: Units.enUS) == "0")
    }

    // MARK: When it runs

    @Test func window() {
        #expect(G.phaseOf(autumn, now: B.NOW, cal: B.cal) == .active)
        #expect(G.windowDays(autumn, now: B.NOW, cal: B.cal) == .init(total: 31, elapsed: 18, left: 13))
        #expect(when(autumn) == "13 days left")
        #expect(G.phaseOf(november, now: B.NOW, cal: B.cal) == .upcoming && when(november) == "Starts in 14 days")
        let lastNight = Self.at(2026, 10, 31, 21)
        #expect(when(autumn, lastNight) == "Ends today" && G.phaseOf(autumn, now: lastNight, cal: B.cal) == .active)
        #expect(G.phaseOf(autumn, now: Self.at(2026, 11, 1, 0, 10), cal: B.cal) == .ended)
        #expect(when(autumn, Self.at(2026, 11, 2, 9)) == "Ended")
        #expect(when(november, Self.at(2026, 10, 31, 10)) == "Starts tomorrow")

        func days(_ text: String) -> G.WindowDays { G.windowDays(B.value(text), now: B.NOW, cal: B.cal) }
        #expect(days(#"{"endDate":"2026-10-20"}"#) == .init(left: 2))
        #expect(days(#"{"startDate":"2026-10-25"}"#) == .init(startsIn: 7))
        #expect(days(#"{"startDate":"2026-10-25","endDate":"2026-10-20"}"#) == .init(left: 2, startsIn: 7))
        #expect(days("{}") == .init() && G.windowDays(nil, now: B.NOW, cal: B.cal) == .init())
        #expect(when(B.value(#"{"startDate":"2026-10-25"}"#)) == "Starts in 7 days")
        #expect(when(B.value(#"{"endDate":"2026-10-18"}"#)) == "Ends today" && when(B.value("{}")) == "")
        #expect(when(B.value(#"{"endDate":"2026-10-19"}"#)) == "1 day left")
        // A day that names no date counts no days (C-237) and is never said.
        let broken = B.value(#"{"startDate":"2026-10-01","endDate":"2026-13-45"}"#)
        #expect(G.windowDays(broken, now: B.NOW, cal: B.cal) == .init() && when(broken) == "")
        #expect(rule(broken) == "Track together from 1 October" && sentence(broken) == "Track together from 1 October.")
        let late = B.value(#"{"startDate":"2026-13-45","endDate":"2026-10-31"}"#)
        #expect(when(late) == "Starts soon" && rule(late) == "Track together until 31 October")
        #expect(sentence(late) == "Track together. Ends Saturday 31 October.")
        #expect(ChallengeLifecycle(G.Phase.upcoming) == .upcoming && ChallengeLifecycle(G.Phase.active) == .active)
        #expect(ChallengeLifecycle(G.Phase.ended) == .ended)
    }

    @Test func storedDays() throws {
        #expect(G.dayIso("2026-11-01") == "2026-11-01T12:00:00.000Z" && G.dayOf(G.dayIso("2026-11-01")) == "2026-11-01")
        #expect(G.dayIso("nope") == nil && G.dayIso("2026-02-30") == nil && G.dayIso("2026-02-29") == nil && G.dayIso(nil) == nil)
        #expect(G.dayIso("2028-02-29") == "2028-02-29T12:00:00.000Z" && G.dayIso(" 2026-10-01") == nil && G.dayIso("2026-13-01") == nil)
        #expect(G.dayOf("2026-09-30T23:00:00.000Z") == "2026-09-30" && G.dayOf("2026-10-01T00:00:00+13:00") == "2026-10-01")
        #expect(G.dayOf("") == "" && G.dayOf(nil) == "" && G.dayOf("2026-1-01") == "" && G.dayOf("2026-13-45x") == "2026-13-45")
        for iso in ["2026-10-31T12:00:00.000Z", "2026-10-31", try #require(G.dayIso("2026-10-31"))] {
            #expect(G.dayOf(iso) == "2026-10-31")
        }
        // Challenge.progress windows with the same date part, so the last day counts.
        let v = B.value("""
            {"startDate":"2026-10-01T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z","goal":{"type":"reach","aggregation":"sum"}}
            """)
        let t = FriendsBench.record("number", "t", did: "x", ["inputMethod": "value", "scale": 0])
        let rows = [("2026-09-30", 5), ("2026-10-01", 1), ("2026-10-31", 2)].map { day, n in
            FriendsBench.record("entry", day, ["date": .string(day), "value": .int(n)])
        }
        #expect(Challenge.progress(v, tracker: t, entries: rows, now: B.NOW, engine: B.engine)?.current == 3)
        #expect(G.wholeMonth(autumn, cal: B.cal) && G.wholeMonth(november, cal: B.cal))
        #expect(!G.wholeMonth(B.value(#"{"startDate":"2026-10-03T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z"}"#), cal: B.cal))
    }

    // MARK: The rule in words

    @Test func rules() {
        #expect(rule(autumn) == "Most km in October")
        let row = G.rowLine(autumn, now: B.NOW, words: B.words, cal: B.cal, viewer: B.metric)
        #expect(row == .init(rule: "Most km in October", when: "13 days left", words: "Most km in October · 13 days left"))
        for v in [nil, B.value("{}")] {
            #expect(G.rowLine(v, now: B.NOW, words: B.words, cal: B.cal, viewer: B.metric)
                == .init(rule: "Track together", when: "", words: "Track together"))
        }
        #expect(sentence(autumn) == "Most km in October. Ends Saturday 31 October.")
        #expect(rule(november) == "Reach 100 km between 1 and 30 November")
        #expect(sentence(november) == "Reach 100 km in November. Starts Sunday 1 November.")
        #expect(rule(reading) == "Every day in October")
        #expect(sentence(autumn, Self.at(2026, 11, 3, 10)) == "Most km in October. Ended Saturday 31 October.")

        let crew = B.value("""
            {"substrate":"number","template":{"unit":"km","scale":1},"goal":{"type":"reach","aggregation":"sum","targetValue":4000},
             "startDate":"2026-09-20T12:00:00.000Z","endDate":"2026-10-20T12:00:00.000Z"}
            """)
        #expect(rule(crew) == "Reach 400 km between 20 September and 20 October")
        #expect(sentence(crew) == "Reach 400 km from 20 September. Ends Tuesday 20 October.")
        #expect(sentence(crew, Self.at(2026, 9, 10, 10)) == "Reach 400 km until 20 October. Starts Sunday 20 September.")
        #expect(sentence(crew, Self.at(2026, 10, 25, 10)) == "Reach 400 km from 20 September. Ended Tuesday 20 October.")
        #expect(sentence(reading) == "Every day in October. Ends Saturday 31 October.")
        #expect(sentence(B.value(#"{"substrate":"number","template":{"unit":"km"},"goal":{"type":"reach","aggregation":"sum"}}"#)) == "Most km.")
        #expect(rule(B.value("""
            {"substrate":"number","template":{"unit":"km"},"goal":{"type":"reach","aggregation":"sum"},"endDate":"2026-10-31"}
            """)) == "Most km until 31 October")
        #expect(rule(B.value(#"{"goal":{"type":"streak"},"startDate":"2026-10-03"}"#)) == "Every day from 3 October")
        #expect(rule(B.value(#"{"goal":{"type":"streak"},"startDate":"2026-10-03","endDate":"2026-11-17"}"#))
            == "Every day between 3 October and 17 November")
        #expect(rule(nil) == "Track together")
    }

    // MARK: A window inside one month, in the reader's locale (Node, in each locale)

    static func words(_ id: String) -> DateWords { DateWords(locale: Locale(identifier: id), cal: B.cal) }
    static func range(_ start: String, _ end: String, _ words: DateWords = B.words) -> [String] {
        let said = G.dayRange(start, end, words: words, cal: B.cal)
        return [said.from, said.to]
    }
    static func reach(_ start: String?, _ end: String?) -> ChallengeValue {
        let days = [start.map { #""startDate":"\#($0)T12:00:00.000Z""# }, end.map { #""endDate":"\#($0)T12:00:00.000Z""# }]
        let goal = #""substrate":"number","template":{"unit":"km","scale":3},"goal":{"type":"reach","aggregation":"sum","targetValue":100000}"#
        return B.value("{" + ([goal] + days.compactMap { $0 }).joined(separator: ",") + "}")
    }
    static func streak(_ start: String, _ end: String) -> ChallengeValue {
        B.value(#"{"goal":{"type":"streak"},"startDate":"\#(start)","endDate":"\#(end)"}"#)
    }

    @Test func oneMonthWindowsDayFirst() {
        #expect(Self.range("2026-11-01", "2026-11-30") == ["1", "30 November"])
        #expect(Self.range("2026-11-01", "2026-11-20") == ["1", "20 November"])
        #expect(Self.range("2026-10-28", "2026-11-20") == ["28 October", "20 November"])
        #expect(Self.range("2026-11-01", "2027-11-20") == ["1 November", "20 November"])   // not the same month
        #expect(Self.range("2026-11-01", "") == ["1 November", ""])
        #expect(Self.range("", "2026-11-30") == ["", "30 November"])
        #expect(Self.range("", "") == ["", ""])
        #expect(rule(Self.reach("2026-11-01", "2026-11-20")) == "Reach 100 km between 1 and 20 November")
        #expect(rule(Self.streak("2026-10-03", "2026-10-17")) == "Every day between 3 and 17 October")
        let spanish = Self.words("es_ES")
        #expect(Self.range("2026-11-01", "2026-11-20", spanish) == ["1", "20 de noviembre"])
        #expect(Self.range("2026-10-28", "2026-11-20", spanish) == ["28 de octubre", "20 de noviembre"])
    }

    @Test func oneMonthWindowsMonthFirst() {
        let american = Self.words("en_US")
        func line(_ v: ChallengeValue) -> String { G.ruleLine(v, words: american, cal: B.cal, viewer: B.metric) }
        #expect(Self.range("2026-11-01", "2026-11-30", american) == ["November 1", "30"])
        #expect(Self.range("2026-11-01", "2026-11-20", american) == ["November 1", "20"])
        #expect(Self.range("2026-10-28", "2026-11-20", american) == ["October 28", "November 20"])
        #expect(Self.range("2026-11-01", "2027-11-20", american) == ["November 1", "November 20"])
        #expect(line(Self.reach("2026-11-01", "2026-11-30")) == "Reach 100 km between November 1 and 30")
        #expect(line(Self.reach("2026-11-01", "2026-11-20")) == "Reach 100 km between November 1 and 20")   // never "between 1 and November 20"
        #expect(line(Self.reach("2026-10-28", "2026-11-20")) == "Reach 100 km between October 28 and November 20")
        #expect(line(Self.streak("2026-10-03", "2026-10-17")) == "Every day between October 3 and 17")
        #expect(line(Self.streak("2026-10-03", "2026-11-17")) == "Every day between October 3 and November 17")
        #expect(line(Self.reach(nil, "2026-11-30")) == "Reach 100 km until November 30")
        #expect(G.ruleLine(november, words: american, cal: B.cal, viewer: B.metric) == "Reach 100 km between November 1 and 30")

        // The short day keeps what the locale writes after it.
        let japanese = Self.words("ja_JP")
        #expect(Self.range("2026-11-01", "2026-11-20", japanese) == ["11月1日", "20日"])
        #expect(Self.range("2026-10-28", "2026-11-20", japanese) == ["10月28日", "11月20日"])
        #expect(G.ruleLine(Self.reach("2026-11-01", "2026-11-20"), words: japanese, cal: B.cal, viewer: B.metric)
            == "Reach 100 km between 11月1日 and 20日")
    }

    /// fa-IR reads the Persian calendar: 1 to 20 November is 10 to 29 Aban, and
    /// 1 to 30 November runs into Azar. The short day is the full date's own.
    @Test func oneMonthWindowsInAnotherCalendar() {
        let persian = Self.words("fa_IR")
        func full(_ key: String) -> String { G.dayMonth(key, words: persian, cal: B.cal) }
        let inside = Self.range("2026-11-01", "2026-11-20", persian)
        #expect(inside[1] == full("2026-11-20"))
        #expect(inside[0] != "1" && inside[0] != full("2026-11-01") && full("2026-11-01").hasPrefix(inside[0] + " "))
        #expect(G.monthOf("2026-11-01", words: persian, cal: B.cal) != G.monthOf("2026-11-30", words: persian, cal: B.cal))
        #expect(Self.range("2026-11-01", "2026-11-30", persian) == [full("2026-11-01"), full("2026-11-30")])
    }

    @Test func whatWins() {
        func km(_ goal: String) -> String { what(B.value(#"{"substrate":"number","template":{"unit":"km","scale":1},"goal":\#(goal)}"#)) }
        #expect(km(#"{"type":"reach","aggregation":"sum","direction":"increase"}"#) == "Most km")
        #expect(km(#"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":1000}"#) == "Reach 100 km")
        #expect(km(#"{"type":"reach","aggregation":"mean","direction":"increase"}"#) == "Highest average")
        #expect(km(#"{"type":"reach","aggregation":"sum","direction":"decrease"}"#) == "Least km")
        #expect(km(#"{"type":"streak","cadence":{"frequency":"daily"}}"#) == "Every day")
        #expect(km(#"{"type":"streak","cadence":{"frequency":"weekly","timesPerPeriod":3}}"#) == "3 times a week")
        #expect(km("null") == "Track together")
        let rows = [
            (#"{"substrate":"time","template":{},"goal":{"type":"reach","aggregation":"sum"}}"#, "Most time"),
            (#"{"substrate":"time","template":{},"goal":{"type":"reach","aggregation":"sum","targetValue":36000}}"#, "Reach 10h"),
            (#"{"substrate":"list","template":{},"goal":{"type":"reach","basis":"count"}}"#, "Most entries"),
            (#"{"substrate":"list","template":{},"goal":{"type":"reach","basis":"count","targetValue":30}}"#, "Reach 30 entries"),
            (#"{"substrate":"number","template":{"inputMethod":"toggle"},"goal":{"type":"reach","basis":"value","aggregation":"sum"}}"#, "Most days"),
            (#"{"substrate":"project","template":{}}"#, "Most steps done"),
            (#"{"substrate":"number","goal":{"type":"limit"}}"#, "Most days without"),
            (#"{"substrate":"number","goal":{"type":"limit","targetValue":3,"cadence":{"frequency":"weekly"}}}"#, "Under 3 a week"),
            (#"{"substrate":"number","goal":{"type":"range"}}"#, "Stay in range"),
            (#"{"substrate":"number","goal":{"type":"reach","direction":"decrease"}}"#, "Lowest total"),
            (#"{"substrate":"dataset","goal":{"type":"reach"}}"#, "Most rows"),
            (#"{"substrate":"number","goal":{"type":"reach"}}"#, "Most in total"),
            (#"{"substrate":"dataset","goal":{"type":"reach","targetValue":1}}"#, "Reach 1 row"),
            (#"{"substrate":"number","template":{"unit":"kg","scale":1},"goal":{"type":"reach","direction":"decrease","targetValue":750}}"#,
             "Get down to 75 kg"),
            (#"{"substrate":"number","goal":{"type":"other"}}"#, "Track together"),
            (#"{"substrate":"number","template":{"unit":"coffees"},"goal":{"type":"limit","targetValue":2,"cadence":{"frequency":"daily"}}}"#,
             "Under 2 coffees a day"),
        ]
        for (text, want) in rows { #expect(what(B.value(text)) == want, "\(text)") }
        #expect(G.hasTarget(november) && !G.hasTarget(autumn) && !G.hasTarget(nil))
    }

    // MARK: Colour and icon

    @Test func colour() throws {
        func bare(_ uri: String, _ value: JSONObject = [:]) -> ChallengeRef { B.challenge(value, uri: uri) }
        let run = try FriendsBench.preview.tracker("Run"), book = try FriendsBench.preview.tracker("Reading")
        #expect(G.challengeColor(B.autumn, tracker: run) == "brick" && G.challengeColor(B.reading, tracker: book) == "mustard")
        #expect(G.challengeColor(bare("x", ["color": "slate"]), tracker: run) == "slate")
        #expect(G.challengeColor(bare("x", ["template": ["color": "moss"]])) == "moss")
        #expect(G.challengeColor(bare("x"), tracker: SocialBench.stretch) == "grey")
        #expect(G.challengeColor(bare("at://a/b/c")) == "moss" && G.challengeColor(bare("x")) == "brick")
        #expect(G.challengeColor(bare("at://did:plc:mira/app.ethogram.challenge/c1")) == "moss")
        #expect(G.challengeColor(bare("", ["name": "Named"])) == "kraft")
        #expect(G.hashLabel("Autumn kilometres") == .moss && G.hashLabel("🏃") == .brick && G.hashLabel(nil) == .brick)
        // check-groups: its emoji, the trophy (🏆) for a race, the counted tracker's for a streak (D-37).
        let trophy = "\u{1F3C6}", runner = "\u{1F3C3}", books = "\u{1F4DA}"
        #expect(G.challengeEmoji(autumn, trackerEmoji: runner) == trophy && G.challengeEmoji(reading, trackerEmoji: books) == books)
        #expect(G.challengeEmoji(reading) == trophy && G.challengeEmoji(nil, trackerEmoji: runner) == trophy)
        // A hex is a colour of the challenge's own (check-groups, D-37).
        #expect(G.challengeColor(bare("x", ["color": "#c2267a"]), tracker: run) == "#C2267A")

        let trackers = FriendsBench.preview.trackers
        #expect(G.colorTrackerFor(B.autumn, tracker: book, trackers: trackers)?.uri == book.uri)
        #expect(G.colorTrackerFor(B.november, tracker: nil, trackers: trackers)?.uri == run.uri)
        #expect(G.colorTrackerFor(bare("x"), tracker: nil, trackers: trackers) == nil)
        #expect(G.colorTrackerFor(nil, tracker: nil, trackers: trackers) == nil)
    }

    // MARK: Ranks

    static func row(_ id: String, _ current: Double?, you: Bool = false, progress: Double? = nil, status: Double? = nil) -> RankedRow {
        RankedRow(id: id, current: current, progress: progress, you: you, statusCurrent: status)
    }

    @Test func board() {
        let shuffled = [Self.row("sl", 22.4), Self.row("you", 47.6, you: true), Self.row("jb", 58.3), Self.row("tk", 9.8),
                        Self.row("mo", 52), Self.row("ar", 31)]
        let ranked = G.rankRows(shuffled, autumn)
        #expect(ranked.map(\.id) == ["jb", "mo", "you", "ar", "sl", "tk"] && ranked.map(\.rank) == [1, 2, 3, 4, 5, 6])
        #expect(gap(ranked, autumn) == "4.4 km to 2nd")
        #expect(standing(autumn, nil, board: ranked) == .init(strong: "3rd", rest: "of 6", kind: "rank"))

        // A board of hundreds, of which only the top was read (`rankPage`).
        let top = (0 ..< 200).map { Self.row("p\($0)", Double(400 - $0)) }
        func page(_ mine: Double, place: Int? = nil) -> [RankedRow] {
            G.rankPage(top + [Self.row("you", mine, you: true)], autumn, of: 512, place: place)
        }
        let far = page(12, place: 347)
        #expect(far.last?.you == true && far.last?.rank == 347 && far.first?.rank == 1)
        #expect(standing(autumn, nil, board: far) == .init(strong: "347th", rest: "of 512", kind: "rank") && gap(far, autumn) == "189.0 km to 200th")
        #expect(page(12).filter(\.you).isEmpty, "a place that couldn’t be read is never said as last of the ones read")
        #expect(page(350.5).first(where: \.you)?.rank == 51 && page(201).first(where: \.you)?.rank == 200 && page(12, place: 180).last?.rank == 201)
        #expect(G.rankPage(shuffled, autumn, of: 6) == ranked)

        let ties = G.rankRows([Self.row("a", 10), Self.row("b", 8), Self.row("c", 8, you: true), Self.row("d", nil)], autumn)
        #expect(ties.map(\.rank) == [1, 2, 2, 4] && ties.last?.id == "d" && gap(ties, autumn) == "2.0 km to 1st")
        func words(_ rows: RankedRow..., v: ChallengeValue? = nil) -> String {
            let v = v ?? autumn
            return gap(G.rankRows(rows, v), v)
        }
        #expect(words(Self.row("y", 12, you: true), Self.row("z", 5.7)) == "6.3 km ahead of 2nd")
        #expect(G.rankRows([Self.row("y", 5, you: true), Self.row("z", 5)], autumn).map(\.rank) == [1, 1])
        #expect(words(Self.row("y", 5, you: true), Self.row("z", 5)) == "Level with 1st")
        #expect(words(Self.row("x", 5), Self.row("y", 5, you: true), Self.row("z", 5)) == "Level with 1st")
        #expect(words(Self.row("x", 5), Self.row("y", 5, you: true), Self.row("z", 2)) == "3.0 km ahead of 3rd")
        #expect(words(Self.row("a", 3, you: true), Self.row("b", 3), Self.row("c", 1)) == "2.0 km ahead of 3rd")
        #expect(words(Self.row("y", 5, you: true)) == "" && words(Self.row("y", 5)) == "" && gap([], autumn) == "")
        let time = B.value(#"{"substrate":"time","goal":{"type":"reach","aggregation":"sum"}}"#)
        #expect(words(Self.row("a", 3600, you: true), Self.row("b", 7200), v: time) == "1h to 1st")

        let range = B.value(#"{"substrate":"number","template":{"unit":"kg","scale":1},"goal":{"type":"range"}}"#)
        let progress = G.rankRows([Self.row("a", nil, progress: 0.5), Self.row("b", 1, progress: 0.9), Self.row("c", 5)], range)
        #expect(progress.map(\.id) == ["b", "a", "c"] && progress.map(\.rank) == [1, 2, 3])
        let shared = G.rankRows([Self.row("a", 3, you: true, progress: 0.9), Self.row("b", 5, progress: 0.9)], range)
        #expect(shared.map(\.rank) == [1, 1] && gap(shared, range) == "Level with 1st")
        // The gap is to a figure that could be read.
        #expect(words(Self.row("y", 5, you: true), Self.row("z", nil)) == "" && words(Self.row("a", nil, you: true), Self.row("b", 3)) == "")
        #expect(words(Self.row("a", 9), Self.row("y", 5, you: true), Self.row("z", nil)) == "4.0 km to 1st")
        // Two with nothing to read each keep a rank of their own.
        #expect(G.rankRows([Self.row("a", nil), Self.row("b", .nan), Self.row("c", 1)], autumn).map(\.rank) == [1, 2, 3])
    }

    @Test func daysBoards() {
        let days: (Double?) -> String = { n in
            let k = jsRound(n ?? 0)
            return "\(jsNumberString(k)) \(k == 1 ? "day" : "days")"
        }
        func words(_ other: Double) -> String {
            G.gapWords(G.rankRows([Self.row("a", other), Self.row("y", 6, you: true)], reading), reading, fmt: days, unit: "",
                       locale: B.gb, viewer: B.metric)
        }
        #expect(words(9) == "3 days to 1st" && words(7) == "1 day to 1st")
        #expect(gap(G.rankRows([Self.row("a", 9), Self.row("y", 6, you: true)], reading), reading) == "3s to 1st")
        let limit = B.value("""
            {"substrate":"number","template":{"unit":"coffees"},"goal":{"type":"limit","targetValue":2,"cadence":{"frequency":"daily"}}}
            """)
        #expect(G.rankRows([Self.row("a", 3), Self.row("b", 1)], limit).map(\.id) == ["b", "a"])
        let orders: [(String, G.RankOrder)] = [
            ("{}", .desc), (#"{"substrate":"project","goal":{"type":"limit","targetValue":1}}"#, .desc),
            (#"{"goal":{"type":"limit"}}"#, .desc), (#"{"goal":{"type":"limit","targetValue":2}}"#, .asc),
            (#"{"goal":{"type":"reach","direction":"decrease"}}"#, .asc), (#"{"goal":{"type":"range"}}"#, .progress),
            (#"{"goal":{"type":"streak"}}"#, .desc),
        ]
        for (text, want) in orders { #expect(G.rankOrder(B.value(text)) == want, "\(text)") }
    }

    // MARK: Your standing

    /// Your tracker in one of the preview's challenges, scored as it is.
    static func scored(_ v: ChallengeValue, _ name: String) throws -> (status: GoalStatus?, entries: [EntryRef]) {
        let preview = FriendsBench.preview
        let entries = try preview.entries(name)
        return (Challenge.progress(v, tracker: try preview.tracker(name), entries: entries, now: B.NOW, engine: B.engine), entries)
    }

    @Test func yourStanding() throws {
        let run = try Self.scored(autumn, "Run"), book = try Self.scored(reading, "Reading")
        #expect(standing(autumn, run.status) == .init(strong: "47.6", rest: "km", kind: "total"))
        let days = G.daysLogged(book.entries, reading, now: B.NOW, cal: B.cal)
        #expect(days.of == 18 && (1 ... 18).contains(days.done))
        #expect(standing(reading, book.status, entries: book.entries) == .init(strong: String(days.done), rest: "of 18 days", kind: "days"))
        func reach(_ current: Double, _ target: Double) -> GoalStatus { GoalStatus(type: "reach", current: current, target: target) }
        #expect(standing(november, reach(47.6, 100)) == .init(strong: "47.6", rest: "of 100 km", kind: "target"))
        #expect(standing(november, reach(37.9, 400))?.rest == "of 400 km" && standing(november, reach(2, 12.5))?.rest == "of 12.5 km")
        #expect(standing(autumn, nil) == nil && standing(autumn, GoalStatus(current: 5, indeterminate: true)) == nil)
        // One person on a board has no rank to read.
        #expect(standing(autumn, run.status, board: [Self.row("me", 47.6, you: true)])?.kind == "total")
        let project = B.value(#"{"substrate":"project"}"#)
        #expect(standing(project, GoalStatus(type: "project", current: 5, target: 9)) == .init(strong: "5", rest: "of 9 steps", kind: "steps"))
        #expect(standing(project, GoalStatus(type: "project", current: 0, target: 1))?.rest == "of 1 step")
        // Node.
        let time = B.value(#"{"substrate":"time","goal":{"type":"reach","aggregation":"sum","targetValue":36000}}"#)
        #expect(standing(time, reach(5400, 36000)) == .init(strong: "1h 30m", rest: "of 10h", kind: "target"))
        let list = B.value(#"{"substrate":"list","goal":{"type":"reach","basis":"count"}}"#)
        #expect(standing(list, GoalStatus(type: "reach", current: 12)) == .init(strong: "12", rest: "entries", kind: "total"))
    }

    static func entries(_ rows: [(String, Double?)]) -> [EntryRef] {
        rows.enumerated().map { i, row in
            var value: JSONObject = ["date": .string(row.0)]
            value["value"] = row.1.map(JSONValue.double)
            return FriendsBench.record("entry", "e\(i)", value)
        }
    }

    @Test func daysLogged() {
        let v = B.value(#"{"startDate":"2026-10-12T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z","goal":{"type":"streak"}}"#)
        let rows = Self.entries([("2026-10-12", 0), ("2026-10-13", 1), ("2026-10-13", 1), ("2026-10-14", nil), ("2026-10-11", 1)])
        #expect(G.daysLogged(rows, v, now: B.NOW, cal: B.cal) == (2, 7))
        #expect(G.daysLogged(rows, v, now: B.NOW, misses: true, cal: B.cal) == (3, 7))
        // No window: every day up to today, out of themselves.
        #expect(G.daysLogged(rows + Self.entries([("2026-10-19", 1)]), nil, now: B.NOW, cal: B.cal) == (3, 3))
    }

    @Test func boardFigures() throws {
        func value(_ v: ChallengeValue?, _ status: GoalStatus?) -> String { G.boardValue(v, status: status, locale: B.gb, viewer: B.metric) }
        #expect(value(autumn, GoalStatus(type: "reach", current: 52)) == "52.0")
        #expect(value(B.value(#"{"substrate":"time","template":{}}"#), GoalStatus(type: "reach", current: 3960)) == "1h 06m")
        #expect(value(reading, GoalStatus(type: "streak", current: 4)) == "4" && value(autumn, nil) == "")

        #expect(G.eyebrowFor(visibility: "public", count: 6) == "Public challenge · 6 people")
        #expect(G.eyebrowFor(visibility: "public") == "Public challenge" && G.eyebrowFor(visibility: nil, count: 0) == "Public challenge")
        #expect(G.eyebrowFor(kind: .circle, visibility: nil, count: 3) == "Circle · 3 people")
        #expect(G.eyebrowFor(kind: .group, visibility: nil, count: 3) == "Group · 3 people")
        // An Atmosphere Group is no private group (C-301).
        #expect(G.eyebrowFor(space: true, atGroup: true, visibility: nil, count: 3) == "Group · 3 people")
        #expect(G.eyebrowFor(space: true, atGroup: true, visibility: "unlisted") == "Group")
        #expect(G.eyebrowFor(visibility: "unlisted", count: 1) == "Challenge by link · 1 person")

        let tail = ", from each person’s tracker for this challenge."
        func note(_ v: ChallengeValue?, days: Bool = false) -> String { G.boardNote(v, days: days, viewer: B.metric) }
        #expect(note(autumn) == "Totals in km" + tail && note(reading) == "Streaks in days" + tail)
        #expect(note(reading, days: true) == "Days logged" + tail && note(B.value(#"{"substrate":"project"}"#)) == "Steps done" + tail)
        #expect(note(B.value(#"{"substrate":"time","goal":{"type":"reach"}}"#)) == "Totals in hours and minutes" + tail)
        #expect(note(B.value(#"{"substrate":"list","goal":{"type":"reach"}}"#)) == "Entries" + tail)
        #expect(note(B.value(#"{"substrate":"number","goal":{"type":"reach"}}"#)) == "Totals" + tail)
    }

    @Test func publicBoard() throws {
        let measures: [(String, G.BoardMeasure?)] = [
            (#"{"substrate":"number","goal":{"type":"streak","cadence":{"frequency":"daily"}}}"#, .days),
            (#"{"substrate":"list","goal":{"type":"reach","basis":"count"}}"#, .total),
            (#"{"substrate":"list","goal":{"type":"streak"}}"#, .days),
            (#"{"substrate":"number","goal":{"type":"reach","basis":"value","aggregation":"mean"}}"#, nil),
            (#"{"substrate":"number","goal":{"type":"reach","aggregation":"latest"}}"#, nil),
            (#"{"substrate":"number","goal":{"type":"limit","targetValue":2}}"#, nil),
            (#"{"substrate":"number","goal":{"type":"range"}}"#, nil),
            (#"{"substrate":"dataset","goal":{"type":"reach","basis":"count"}}"#, nil), (#"{"substrate":"number"}"#, nil),
        ]
        for (text, want) in measures { #expect(G.boardMeasure(B.value(text)) == want, "\(text)") }
        #expect(G.boardMeasure(autumn) == .total && G.boardMeasure(november) == .total && G.boardMeasure(reading) == nil)

        func own(_ v: ChallengeValue?, _ status: GoalStatus?, _ entries: [EntryRef]? = nil) -> Double? {
            G.boardSelfValue(v, status: status, entries: entries, now: B.NOW, cal: B.cal)
        }
        #expect(own(autumn, try Self.scored(autumn, "Run").status) == 47.6)
        var v = B.value("""
            {"substrate":"number","startDate":"2026-10-12T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z","goal":{"type":"streak"}}
            """)
        let rows = Self.entries([("2026-10-12", 0), ("2026-10-13", 1), ("2026-10-15", 1), ("2026-10-16", 1), ("2026-10-11", 1)])
        #expect(own(v, GoalStatus(type: "streak", current: 2), rows) == 4 && own(v, GoalStatus(type: "streak", current: 2)) == nil)
        v.raw["goal"] = ["type": "reach", "aggregation": "mean"]
        #expect(own(v, GoalStatus(current: 4.2)) == nil)
        #expect(own(autumn, GoalStatus(current: 4.2, indeterminate: true)) == nil && own(autumn, nil) == nil)
    }

    // MARK: Stopped (P8.3, D-26)

    @Test func stoppedHasNoFigure() throws {
        func columns(_ hr: String?) -> JSONValue {
            var column: JSONObject = ["key": "hr", "label": "Heart rate", "type": "number", "scale": 0]
            column["visibility"] = hr.map(JSONValue.string)
            return [["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 1], .object(column)]
        }
        var v = B.value("""
            {"substrate":"dataset","startDate":"2026-10-01T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z",
             "goal":{"type":"reach","basis":"field","key":"hr","aggregation":"sum"}}
            """)
        v.raw["template"] = ["inputMethod": "form", "fields": columns(nil)]
        func ride(_ hr: String, space: String? = nil) -> TrackerRef {
            FriendsBench.record("dataset", "ride", space: space, ["name": "Ride", "visibility": "public", "inputMethod": "form",
                                                                  "fields": columns(hr)])
        }
        let rows = [("a", "2026-10-05", 300, 150), ("b", "2026-10-06", 200, 140)].map { rkey, day, km, hr in
            FriendsBench.record("entry", rkey, ["date": .string(day), "fields": [["key": "distance", "value": .int(km)],
                                                                                ["key": "hr", "value": .int(hr)]]])
        }
        func score(_ v: ChallengeValue, _ t: TrackerRef) -> GoalStatus? {
            Challenge.progress(v, tracker: t, entries: rows, now: B.NOW, engine: B.engine)
        }
        let stopped = try #require(score(v, ride("private")))
        #expect(stopped.stopped?.key == "hr" && stopped.indeterminate && stopped.current == nil)
        let streak = B.value(#"{"substrate":"number","startDate":"2026-10-12","endDate":"2026-10-31","goal":{"type":"streak"}}"#)
        for value in [v, autumn, streak] {
            #expect(G.boardSelfValue(value, status: stopped, entries: rows, now: B.NOW, cal: B.cal) == nil)
            #expect(standing(value, stopped, entries: rows) == nil)
        }
        #expect(standing(autumn, stopped, board: [Self.row("a", 9), Self.row("me", 3, you: true)]) == nil)
        #expect(Challenge.stoppedWords(stopped, trackerName: "Ride") == "Heart rate is private now, so Ride doesn’t count here.")

        let off = try #require(score(v, ride("unlisted")))
        #expect(off.stopped == nil && off.current == 290 && standing(v, off, entries: rows)?.strong == "290")
        var inGroup = v
        inGroup.raw["visibility"] = "unlisted"
        let group = try #require(score(inGroup, ride("private", space: "at:space/\(B.ME)/\(B.NS).group/3kgroup")))
        #expect(group.stopped == nil && group.current == 290 && !group.indeterminate)
        #expect(standing(inGroup, group, entries: rows)?.strong == "290")
    }

    // MARK: Together, and naming a group

    @Test func together() {
        func words(_ rows: [RankedRow], _ v: ChallengeValue?) -> String { G.togetherWords(rows, v, locale: B.gb, viewer: B.metric) }
        let crew = B.value(#"{"substrate":"number","template":{"unit":"km","scale":1},"goal":{"type":"reach","aggregation":"sum","targetValue":4000}}"#)
        let rows = [Self.row("a", 121), Self.row("b", 140.5), Self.row("c", 6.4)]
        #expect(words(rows, crew) == "268 km together" && words(rows, reading) == "" && words([], crew) == "" && words(rows, nil) == "")
        #expect(G.groupLine(members: 4, together: words(rows, crew)) == "4 members · 268 km together")
        #expect(G.groupLine(running: "Crew 400 km") == "Crew 400 km" && G.groupLine() == "" && G.groupLine(members: 1) == "1 member")
        #expect(G.groupLine(members: 2, running: "r") == "2 members · r" && G.groupLine(members: 0) == "")
        let time = B.value(#"{"substrate":"time","goal":{"type":"reach","aggregation":"sum"}}"#)
        #expect(words([Self.row("a", 3600), Self.row("b", nil, status: 1800)], time) == "1h 30m together")
        let list = B.value(#"{"substrate":"list","goal":{"type":"reach","basis":"count"}}"#)
        #expect(words([Self.row("a", 10), Self.row("b", 2)], list) == "12 entries together")
        let plain = B.value(#"{"substrate":"number","goal":{"type":"reach","aggregation":"sum"}}"#)
        #expect(words([Self.row("a", 10.6), Self.row("b", 2.3)], plain) == "13 together")
    }

    /// A TID made at a time, as the bench makes one.
    static func tid(_ ms: Int) -> String {
        let alphabet = Array("234567abcdefghijklmnopqrstuvwxyz")
        var n = UInt64(ms) * 1000 << 10 | 7
        var out = ""
        for _ in 0 ..< 13 {
            out = String(alphabet[Int(n & 31)]) + out
            n >>= 5
        }
        return out
    }

    @Test func groupNames() {
        let t = JSEpoch.ms(Self.at(2026, 10, 3, 10, 30)), day = 86_400_000
        #expect(G.tidTime(Self.tid(t)) == Double(t) && G.tidTime("self") == nil && G.tidTime("") == nil && G.tidTime(nil) == nil)
        #expect(G.tidTime("3l3qo2vutsw2b") == 1_725_911_162_251 && G.tidTime("3L3QO2VUTSW2B") == nil)
        func labels(_ groups: [(uri: String, name: String?, skey: String?)]) -> [String] {
            G.groupChoices(groups, words: B.words).map(\.label)
        }
        #expect(labels([("a", "Morning run crew", Self.tid(t))]) == ["Morning run crew"] && labels([("a", nil, nil)]) == ["A circle"])
        #expect(labels([("a", nil, Self.tid(t)), ("b", " ", Self.tid(t + 9 * day))])
            == ["A circle, made 3 October", "A circle, made 12 October"])
        #expect(labels([("a", "Crew", Self.tid(t)), ("b", "Crew", Self.tid(t + 60000)), ("c", "Crew", "notatid")])
            == ["Crew, made 3 October (1)", "Crew, made 3 October (2)", "Crew"])
        // The key comes from the URI only when there is none.
        #expect(labels([("at:space/did:plc:x/g/\(Self.tid(t))", "Crew", nil), ("at:space/did:plc:x/g/\(Self.tid(t))", "Crew", "")])
            == ["Crew, made 3 October", "Crew"])
        #expect(G.groupChoices([("a", "Crew", nil)], words: B.words) == [.init(value: "a", label: "Crew")])
    }

    // MARK: Joining

    @Test func inviteOnly() {
        let c = B.with(B.november, ["allowlist": ["did:plc:maker", "did:plc:mira"]], uri: "at://did:plc:maker/\(B.NS).challenge/3x")
        #expect(G.notInvited(c, viewerDid: "did:plc:sam") && !G.notInvited(c, viewerDid: "did:plc:mira") && G.notInvited(c, viewerDid: nil))
        #expect(!G.notInvited(B.november, viewerDid: "did:plc:sam"))
        #expect(!G.notInvited(B.with(c, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/3c"), viewerDid: "did:plc:sam"))
        #expect(!G.notInvited(B.with(c, ["allowlist": []]), viewerDid: nil))
    }

    @Test func mainAction() {
        func words(_ label: String?, _ kind: String? = nil, _ name: String?) -> String {
            G.actionWords(ActionMain(kind: kind, label: label), name: name)
        }
        #expect(words("Start", "start", "Reading") == "Start Reading" && words("Stop", "stop", "Reading") == "Stop Reading")
        #expect(words("Add a note", "sheet", "Garden log") == "Add a note to Garden log")
        #expect(words("Pick one", "sheet", "Mood words") == "Pick one for Mood words" && words("Log Run", "sheet", "Run") == "Log Run")
        #expect(words("Unarchive", "unarchive", "Run") == "Unarchive Run")
        #expect(words("Mark Tiles done", "milestone", "Kitchen reno") == "Mark Tiles done" && G.actionWords(nil, name: "x") == "")
        #expect(words("Add a book", "library", "Books") == "Add a book" && words("Log a film", "library", "Films") == "Log a film")
        #expect(words("Write an entry", nil, "Journal") == "Write in Journal" && words("Log", nil, "Run x") == "Log: Run x")
        #expect(words("Do thing", nil, "Run") == "Do thing: Run" && words("Do thing", nil, "") == "Do thing" && words("", nil, "Run") == "")
    }

    func join(_ c: ChallengeRef, _ trackers: [TrackerRef], checkins: [CheckinDef] = []) -> JoinModel {
        G.joinModel(c, trackers: trackers, checkins: checkins, words: B.words, cal: B.cal)
    }

    func joining(_ c: ChallengeRef?, _ viewer: UnitsViewer = B.metric) -> String {
        G.joinSentence(c, words: B.words, cal: B.cal, viewer: viewer)
    }

    @Test func joinSheet() throws {
        let preview = FriendsBench.preview, checkins = preview.checkins.checkins ?? []
        let run = try preview.tracker("Run")
        let m = join(B.november, preview.trackers, checkins: checkins)
        #expect(m.options.map(\.title) == ["Your Run tracker"] && m.options.map(\.value) == [run.uri] && m.defaultValue == run.uri)
        #expect(m.options[0].description
            == "What you log in Run from 1 November counts, so you log once. It’s public and uses km, so it qualifies.")
        #expect(m.copyTitle == "A new tracker for this")
        #expect(m.copyDescription == "Starts empty, set up exactly like everyone else’s. Your check-in would ask for it as well as Run.")
        #expect(m.checkin == JoinCheckin(id: "evening", name: "Evening"))
        #expect(G.checkinWords(m.checkin) == "Add it to the Evening check-in" && G.checkinWords(nil) == "Add it to a check-in")
        #expect(joining(B.november)
            == "Joining is public: your name and November km show on the board. Leave any time; what you log stays yours.")

        let miles = join(B.with(B.november, ["template": ["inputMethod": "value", "unit": "mi", "scale": 1]]), preview.trackers,
                         checkins: checkins)
        #expect(miles.options.isEmpty && miles.defaultValue == "copy" && miles.checkin?.id == "morning")
        #expect(miles.copyDescription == "Starts empty, set up exactly like everyone else’s.")

        let inGroup = B.with(B.november, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/3c")
        let g = join(inGroup, preview.trackers, checkins: checkins)
        #expect(g.options.isEmpty && g.checkin == nil)
        #expect(joining(inGroup)
            == "Joining shows your name and November km to the other members. Leave any time; what you log stays yours.")
        #expect(join(B.november, []).checkin == nil)
        // The web names a nameless one "your", so it reads "the your check-in"
        // (13 §19.1 item 23).
        let nameless = join(B.november, [], checkins: [CheckinDef(raw: ["name": "x"]), CheckinDef(raw: ["id": "a"])]).checkin
        #expect(nameless == JoinCheckin(id: "a", name: nil) && G.checkinWords(nameless) == "Add it to a check-in")
    }

    @Test func whatIsOpen() {
        func open(_ v: ChallengeValue?, _ now: Date = B.NOW) -> Bool { G.joinable(v, now: now, cal: B.cal) }
        #expect(open(november) && !open(autumn, Self.at(2026, 11, 5, 12)) && !open(nil))
        #expect(!open(B.value(#"{"substrate":"game"}"#)) && !open(B.value("{}")))
        #expect(open(B.value(#"{"substrate":"number","endDate":"2026-10-18"}"#)))
        #expect(!open(B.value(#"{"substrate":"number","endDate":"2026-10-17"}"#)))
    }

    @Test func scopesAndReasons() {
        func scope(_ text: String) -> String {
            joining(B.challenge(B.json(text), uri: "at://x/y/z"))
                .replacingOccurrences(of: "Joining is public: your name and ", with: "")
                .replacingOccurrences(of: " show on the board. Leave any time; what you log stays yours.", with: "")
        }
        let nov = #""startDate":"2026-11-01","endDate":"2026-11-30""#
        #expect(scope(#"{"substrate":"time",\#(nov)}"#) == "November time" && scope(#"{"substrate":"time","startDate":"2026-11-03"}"#) == "your time")
        #expect(scope(#"{"substrate":"number","goal":{"type":"streak"},\#(nov)}"#) == "your days")
        #expect(scope(#"{"substrate":"number",\#(nov)}"#) == "your progress")
        #expect(scope(#"{"substrate":"number","template":{"unit":"km"},"startDate":"2026-11-03","endDate":"2026-11-30"}"#) == "your km")

        func why(_ c: ChallengeRef?, _ t: TrackerRef?) -> String { G.qualifyWords(c, tracker: t, words: B.words, cal: B.cal) }
        #expect(why(B.challenge([:], uri: "at://x/y/z"), nil)
            == "What you log in this tracker counts, so you log once. It’s public and is set up the same way, so it qualifies.")
        #expect(why(B.challenge(["startDate": "2026-10-01"], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/3c"), SocialBench.run)
            == "What you log in Run from 1 October counts, so you log once. It’s in this circle and is set up the same way, so it qualifies.")
    }

    // MARK: Measured (D-24, D-25)

    static let temp = B.value("""
        {"substrate":"number","goal":{"type":"reach","aggregation":"mean"},
         "template":{"inputMethod":"value","unit":"°C","scale":2,"dimension":"temperature"}}
        """)

    @Test func measuredFigures() {
        let nov = B.measuredNov.challenge, oct = B.measuredAutumn.challenge
        #expect(what(nov, B.imperial) == "Reach 62.14 mi" && rule(oct, B.imperial) == "Most mi in October" && rule(oct) == "Most km in October")
        #expect(what(B.with(B.measuredAutumn, ["goal": ["type": "reach", "aggregation": "sum", "direction": "decrease"]]).challenge, B.imperial)
            == "Least mi")
        #expect(G.boardNote(oct, viewer: B.imperial) == "Totals in mi, from each person’s tracker for this challenge.")
        #expect(G.challengeUnit(oct, viewer: B.imperial) == "mi" && G.challengeUnit(autumn, viewer: B.imperial) == "km")
        let reach = G.fmtFor(oct, kind: "reach", locale: B.gb, viewer: B.imperial)
        #expect(reach(14100) == "8.76" && reach(nil) == "" && reach(0) == "0.00")
        #expect(G.fmtFor(oct, kind: "streak", locale: B.gb, viewer: B.imperial)(5) == "5")
        #expect(joining(B.measuredNov, B.imperial)
            == "Joining is public: your name and November mi show on the board. Leave any time; what you log stays yours.")
        func km(_ goal: JSONObject) -> ChallengeValue? { B.with(B.measuredAutumn, ["goal": .object(goal)]).challenge }
        #expect(what(km(["type": "limit", "targetValue": 5_000_000, "cadence": ["frequency": "weekly"]]), B.imperial) == "Under 3.11 mi a week")
        #expect(what(km(["type": "range"]), B.imperial) == "Stay in range")

        let measured: [(String, Bool)] = [
            (#"{"substrate":"time"}"#, false), (#"{"substrate":"number","template":{"inputMethod":"counter","dimension":"distance"}}"#, false),
        ]
        for (text, want) in measured { #expect(G.challengeMeasured(B.value(text)) == want) }
        #expect(G.challengeMeasured(oct) && G.challengeMeasured(km(["type": "streak"])) && !G.challengeMeasured(km(["type": "limit"])))
        #expect(G.challengeMeasured(ChallengeValue(raw: ["substrate": "number", "template": .object(B.baseKm)])) && !G.challengeMeasured(nil))
        #expect(G.challengeUnit(B.value(#"{"substrate":"time","template":{"unit":"x"}}"#), viewer: B.metric) == "")
        #expect(G.challengeUnit(B.value(#"{"substrate":"number","template":{"unit":"  pages "}}"#), viewer: B.metric) == "pages")
    }

    @Test func measuredStanding() {
        let nov = B.measuredNov.challenge, oct = B.measuredAutumn.challenge
        let status = GoalStatus(type: "reach", current: 14100, target: 100_000, unit: "m")
        let open = GoalStatus(type: "reach", current: 14100, unit: "m")
        #expect(standing(nov, status) == .init(strong: "14.10", rest: "of 100 km", kind: "target"))
        #expect(standing(oct, open) == .init(strong: "14.10", rest: "km", kind: "total"))
        #expect(standing(nov, status, B.imperial) == .init(strong: "8.76", rest: "of 62.14 mi", kind: "target"))
        #expect(G.boardValue(oct, status: open, locale: B.gb, viewer: B.metric) == "14.10")
        let rows = [Self.row("a", 14100), Self.row("b", 200_000)]
        #expect(G.togetherWords(rows, oct, locale: B.gb, viewer: B.metric) == "214 km together")
        #expect(G.togetherWords(rows, oct, locale: B.gb, viewer: B.imperial) == "133 mi together")
        func away(_ other: Double, _ mine: Double, _ v: ChallengeValue?, _ viewer: UnitsViewer) -> String {
            gap(G.rankRows([Self.row("a", other), Self.row("me", mine, you: true)], v), v, viewer)
        }
        #expect(away(18500, 14100, oct, B.metric) == "4.40 km to 1st" && away(18500, 14100, oct, B.imperial) == "2.73 mi to 1st")
        #expect(away(14100, 14100, oct, B.metric) == "Level with 1st")
        // The difference of what each reads as, never a base gap converted.
        #expect(away(20, 18, Self.temp, B.imperial) == "3.6 °F to 1st" && away(20, 18, Self.temp, B.metric) == "2.0 °C to 1st")
        // Days clean: a limit of 0 counts days, not an amount.
        let clean = B.with(B.measuredAutumn, ["goal": ["type": "limit", "targetValue": 0]]).challenge
        let days = GoalStatus(type: "limit", current: 12, target: 0, unit: "days")
        #expect(standing(clean, days) == .init(strong: "12", rest: "days", kind: "total"))
        #expect(G.boardValue(clean, status: days, locale: B.gb, viewer: B.metric) == "12")
    }

    @Test func measuredJoining() throws {
        let run = try FriendsBench.preview.tracker("Run"), mine = try B.measuredRun()
        #expect(G.qualifyWords(B.measuredNov, tracker: mine, words: B.words, cal: B.cal)
            == "What you log in Run from 1 November counts, so you log once. It’s public and measures distance, so it qualifies.")
        #expect(join(B.measuredNov, [mine, run]).options.map(\.value) == [mine.uri])
        #expect(join(B.november, [mine, run]).options.map(\.value) == [run.uri])
        let mass = B.with(B.november, ["template": ["inputMethod": "value", "unit": "g", "scale": 1, "dimension": "mass"]])
        #expect(G.qualifyWords(mass, tracker: SocialBench.T("number", "l", #"{"name":"Lift"}"#), words: B.words, cal: B.cal)
            == "What you log in Lift from 1 November counts, so you log once. It’s public and measures weight, so it qualifies.")
        let american = DateWords(locale: Locale(identifier: "en_US"), cal: B.cal)
        #expect(G.qualifyWords(mass, tracker: SocialBench.T("number", "l", #"{"name":"Lift"}"#), words: american, cal: B.cal)
            == "What you log in Lift from November 1 counts, so you log once. It’s public and measures weight, so it qualifies.")
    }

    // MARK: A bound column, and workouts (D-28)

    static let oct = #""startDate":"2026-10-01T12:00:00.000Z","endDate":"2026-10-31T12:00:00.000Z""#

    static func form(_ goal: String, _ template: JSONObject) -> ChallengeValue {
        var v = B.json(#"{"substrate":"dataset",\#(oct),"goal":\#(goal)}"#)
        v["template"] = .object(template)
        return ChallengeValue(raw: v)
    }

    @Test func boundColumns() {
        let template = B.json("""
            {"inputMethod":"form","fields":[{"key":"hr","label":"Heart rate","type":"number","unit":"bpm","scale":0},
             {"key":"kcal","label":"Calories","type":"number","unit":"kcal","scale":1}],"rollups":[{"key":"load","label":"Load","expr":"hr * 2"}]}
            """)
        func v(_ goal: String) -> ChallengeValue { Self.form(goal, template) }
        let hr = v(#"{"type":"reach","basis":"field","key":"hr","aggregation":"mean","direction":"decrease","targetValue":140}"#)
        #expect(what(hr) == "Get down to 140 bpm" && G.challengeUnit(hr, viewer: B.metric) == "bpm")
        #expect(rule(hr) == "Get down to 140 bpm between 1 and 31 October")
        #expect(what(v(#"{"type":"reach","basis":"field","key":"hr","aggregation":"mean","direction":"decrease"}"#)) == "Lowest average")
        #expect(what(v(#"{"type":"reach","basis":"field","key":"kcal","aggregation":"sum","targetValue":50005}"#)) == "Reach 5,000.5 kcal")
        #expect(what(v(#"{"type":"reach","basis":"rollup","key":"load","aggregation":"sum","targetValue":900}"#)) == "Reach 900")
        #expect(what(v(#"{"type":"reach","basis":"count","targetValue":12}"#)) == "Reach 12 rows")
        #expect(what(v(#"{"type":"reach","basis":"field","key":"gone","aggregation":"sum"}"#)) == "Most in total")
    }

    static func sportTemplate(_ sport: String?) -> JSONObject {
        var out: JSONObject = ["inputMethod": "form", "entryMode": "workout", "fields": SocialBench.columns(sport ?? "run")]
        out["sport"] = sport.map(JSONValue.string)
        return out
    }

    @Test func workouts() {
        func distance(_ sport: String) -> ChallengeValue {
            Self.form(#"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","targetValue":5000000}"#, Self.sportTemplate(sport))
        }
        #expect(what(distance("swim")) == "Reach 5,000 m" && rule(distance("swim")) == "Reach 5,000 m between 1 and 31 October")
        #expect(what(distance("run")) == "Reach 5 km" && what(distance("run"), B.imperial) == "Reach 3.11 mi")
        #expect(what(distance("swim"), B.imperial) == "Reach 5,468 yd" && G.challengeUnit(distance("swim"), viewer: B.imperial) == "yd")

        func count(_ sport: String?, _ target: Int? = nil) -> ChallengeValue {
            Self.form(target.map { #"{"type":"reach","basis":"count","targetValue":\#($0)}"# } ?? #"{"type":"reach","basis":"count"}"#,
                      Self.sportTemplate(sport))
        }
        #expect(what(count("run")) == "Most runs" && what(count("run", 12)) == "Reach 12 runs" && what(count("swim", 12)) == "Reach 12 swims")
        #expect(what(count(nil)) == "Most workouts")
        #expect(standing(count("run", 12), GoalStatus(type: "reach", current: 3, target: 12))
            == .init(strong: "3", rest: "of 12 runs", kind: "target"))
        let three = [Self.row("a", 3), Self.row("b", 4)]
        #expect(G.togetherWords(three, count("run"), locale: B.gb, viewer: B.metric) == "7 runs together")
        #expect(G.togetherWords(three, Self.form(#"{"type":"reach","basis":"count"}"#, ["inputMethod": "form"]), locale: B.gb, viewer: B.metric)
            == "7 entries together")

        func moving(_ goal: String) -> ChallengeValue {
            Self.form(#"{"basis":"field","key":"moving",\#(goal)}"#, Self.sportTemplate("run"))
        }
        let five = moving(#""type":"reach","aggregation":"sum","targetValue":18000"#)
        #expect(what(five) == "Reach 5h" && rule(five) == "Reach 5h between 1 and 31 October" && G.challengeUnit(five, viewer: B.metric) == "")
        #expect(what(moving(#""type":"limit","targetValue":3600,"cadence":{"frequency":"daily"}"#)) == "Under 1h a day")
        #expect(what(moving(#""type":"reach","aggregation":"sum""#)) == "Most time")
        #expect(G.fmtFor(five, kind: "reach", locale: B.gb, viewer: B.metric)(3130) == "52m")
        #expect(standing(five, GoalStatus(type: "reach", current: 14355, target: 18000)) == .init(strong: "3h 59m", rest: "of 5h", kind: "target"))
        #expect(G.togetherWords([Self.row("a", 3600), Self.row("b", 5400)], five, locale: B.gb, viewer: B.metric) == "2h 30m together")
        #expect(G.boardNote(five, viewer: B.metric) == "Totals in hours and minutes, from each person’s tracker for this challenge.")
        let plain = Self.form(#"{"type":"reach","basis":"field","key":"moving","aggregation":"sum","targetValue":18000}"#,
                              B.json(#"{"inputMethod":"form","fields":[{"key":"moving","label":"Moving","type":"duration","unit":"s"}]}"#))
        #expect(what(plain) == "Reach 18,000 s" && G.challengeUnit(plain, viewer: B.metric) == "s")
        let km = Self.form(#"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","targetValue":100000000}"#, Self.sportTemplate("run"))
        #expect(what(km) == "Reach 100 km")

        let mira = B.challenge(km.raw, uri: "at://did:plc:mira/\(B.NS).challenge/3run")
        let free = FriendsBench.record("dataset", "free", ["name": "Log", "inputMethod": "form", "visibility": "public", "fields": [
            ["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 1],
        ]])
        let m = join(mira, [B.mineRunning, B.workout("wride", "ride"), free])
        #expect(m.options.map(\.tracker.rkey) == ["wrun"] && m.options.map(\.title) == ["Your Running tracker"])
        #expect(m.defaultValue == B.mineRunning.uri && m.copyTitle == "A new tracker for this")
    }

    // MARK: The figure pace prints (P9.2, D-30)

    @Test func paceFigures() {
        func fig(_ v: ChallengeValue, _ viewer: UnitsViewer = B.metric) -> GoalFigureFormatter {
            G.challengeFigure(v, locale: SocialBench.us, viewer: viewer)
        }
        let runs = fig(Self.form(#"{"type":"reach","basis":"count","targetValue":20}"#, Self.sportTemplate("run")))
        #expect([12, 1, 0, 2.6, -2].map { runs($0) } == ["12 runs", "1 run", "0 runs", "3 runs", "2 runs"])
        #expect(runs.amount(3) == 3 && runs.amount(-3) == 3 && runs(15 / 14, places: 1) == "1.1 runs" && runs(1.04, places: 1) == "1 run")
        let rows = fig(Self.form(#"{"type":"reach","basis":"count"}"#, ["inputMethod": "form"]))
        #expect(rows(3) == "3 rows" && rows(1) == "1 row")
        let notes = fig(B.value(#"{"substrate":"list","goal":{"type":"reach"}}"#)), game = fig(B.value(#"{"substrate":"game"}"#))
        #expect(notes(1) == "1 entry" && notes(3) == "3 entries" && game(1) == "1 match" && game(3) == "3 matches")
        let time = fig(B.value(#"{"substrate":"time"}"#))
        #expect(time(12000) == "3h 20m" && time(3600) == "1h" && time.amount(7200) == 2)
        let moving = fig(Self.form(#"{"type":"reach","basis":"field","key":"moving"}"#, Self.sportTemplate("run")))
        #expect(moving(12000) == "3h 20m" && moving.amount(5400) == 1.5)
        let km = ChallengeValue(raw: ["substrate": "number", "goal": ["type": "reach"], "template": .object(B.baseKm)])
        #expect(fig(km)(42500) == "42.5 km" && fig(km)(150_000) == "150 km" && fig(km)(1234.5, places: 2) == "1.23 km")
        #expect(fig(km).amount(42500) == 42.5 && fig(km, B.imperial)(42500) == "26.4 mi" && fig(km, B.imperial)(160_934.4) == "100 mi")
        #expect(abs(fig(km, B.imperial).amount(42500) - 26.408) < 0.001)
        let pages = fig(B.value(#"{"substrate":"number","template":{"unit":"pages","scale":0}}"#))
        #expect(pages(12.34) == "12.3 pages" && pages(250) == "250 pages")
        let reps = fig(Self.form(#"{"type":"reach","basis":"field","key":"reps"}"#,
                                 B.json(#"{"inputMethod":"form","fields":[{"key":"reps","type":"number","unit":"reps"}]}"#)))
        #expect(reps(150) == "150 reps")
        let free = fig(B.value(#"{"substrate":"number","template":{"unit":"km","scale":1}}"#))
        #expect([free(150), free(150, places: 1), free(150, bare: true), free(150, trim: true)] == Array(repeating: "150 km", count: 4))
        #expect(free.amount(150) == 150)
    }

    // MARK: Notes on a challenge

    @Test func notes() {
        func note(_ rkey: String, _ who: String, _ text: String, _ day: String) -> ChallengeNoteInput {
            ChallengeNoteInput(uri: "at://did:plc:\(who)/\(B.NS).comment/\(rkey)", did: "did:plc:\(who)", text: text, createdAt: day)
        }
        let me = "did:plc:me"
        let read = [note("1", "mira", "Out in the rain", "2026-10-17T08:00:00.000Z"), note("2", "me", "Week one done", "2026-10-12T08:00:00.000Z"),
                    note("3", "jonas", "   ", "2026-10-18T08:00:00.000Z")]
        let kept = [note("2", "me", "Week one done", "2026-10-12T08:00:00.000Z"), note("4", "me", " Just now ", "2026-10-18T20:20:00.000Z")]
        let notes = GroupsNotes.mergeNotes(read: read, kept: kept, myDid: me)
        #expect(notes.map(\.text) == ["Week one done", "Out in the rain", "Just now"] && notes.map(\.mine) == [true, false, true])
        let space = ChallengeNoteInput(uri: "\(B.GROUP)/\(me)/\(B.NS).comment/3n", did: me, text: "Hi", createdAt: "2026-10-18")
        #expect(GroupsNotes.mergeNotes(read: [space], kept: [space], myDid: me).map(\.id) == ["\(me)|3n"])
        // No URI yet: named by what it says, twice the same is one.
        let bare = ChallengeNoteInput(did: me, text: "x", createdAt: "a")
        #expect(GroupsNotes.mergeNotes(read: [], kept: [bare, bare], myDid: nil) == [ChallengeNote(id: "\(me)|a|x", did: me, text: "x", createdAt: "a", mine: false)])
        #expect(GroupsNotes.noteAuthor(notes[0], displayName: "x", handle: nil) == "You")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: "Mira Okafor", handle: "m") == "Mira Okafor")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: nil, handle: "mira.bsky.social") == "@mira.bsky.social")
        #expect(GroupsNotes.noteAuthor(notes[1], displayName: "", handle: "@mira.bsky.social") == "@mira.bsky.social")
        #expect(GroupsNotes.noteAuthor(nil, displayName: nil, handle: nil) == "Someone")
        #expect(GroupsNotes.noteAuthor(nil, displayName: nil, handle: nil, space: true) == "A member")
        #expect(GroupsNotes.notesPrivacy(visibility: "public") == "Notes are public, like the challenge.")
        #expect(GroupsNotes.notesPrivacy(visibility: "unlisted") == "Notes show to anyone who opens the challenge.")
        #expect(GroupsNotes.notesPrivacy(visibility: "public", space: true) == "" && GroupsNotes.noteMax == 1500)
    }
}
