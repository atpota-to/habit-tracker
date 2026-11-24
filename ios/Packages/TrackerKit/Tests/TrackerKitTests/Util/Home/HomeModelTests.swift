import Foundation
import Testing
@testable import TrackerKit

/// `HomeModel` against utils/homeModel.js: 05 §5.8's vectors (check-home
/// over the preview account, F-preview-london, and its word tables), the
/// C-8 cases where only this device holds a tracker's Apple Health link,
/// then the web's answers row by row (`js-home-states.json` over the
/// preview account, `js-home-synth.json` over drawn check-ins,
/// `js-home-words.json`).
@Suite struct HomeModelTests {
    private typealias X = JSHomeFixture
    private static let cal = X.cal
    private static let home = X.home
    private static let enGB = HomeModel(cal: X.cal, locale: Locale(identifier: "en_GB"))

    private static func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ mi: Int = 0) -> Date {
        cal.make(y, m - 1, d, h, mi)
    }

    private static func state(_ file: String, _ variant: String, _ now: Date) throws -> X.State {
        X.state(try X.preview("preview-london-\(file)", variant), now: now)
    }

    private static func names(_ list: [DescribedCheckin.Chip]) -> [String] { list.map(\.name) }
    private static func names(_ list: [TrackerRef]) -> [String] { list.map { $0.tracker.name } }

    private static func row(_ L: WeekLedger, _ name: String) throws -> LedgerRowModel {
        try #require(L.groups.flatMap(\.rows).first { $0.name == name }, "no ledger row \(name)")
    }

    /// check-home's `kinds(n)`: `kind:text`, or the kind alone.
    private static func kinds(_ r: LedgerRowModel) -> [String] {
        r.cells.map { c in (c.text ?? "").isEmpty ? c.kind.rawValue : "\(c.kind.rawValue):\(c.text ?? "")" }
    }

    // MARK: - 05 §5.8: words

    @Test func greetingByLocalTime() {
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 7, 30)) == "Good morning")
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 11, 59)) == "Good morning")
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 12)) == "Good afternoon")
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 17, 59)) == "Good afternoon")
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 18)) == "Good evening")
        #expect(Self.home.greetingFor(Self.at(2026, 10, 18, 23, 30)) == "Good evening")
        #expect(Self.home.partOfDay(Self.at(2026, 10, 18, 0, 10)) == "morning")
        #expect(Self.home.partOfDay(nil) == "afternoon", "no moment reads as noon")
    }

    @Test func theDateLineFollowsTheLocale() {
        #expect(Self.enGB.dateLine(Self.at(2026, 10, 18, 20, 20)) == "Sunday 18 October")
        #expect(Self.enGB.dateLine(nil) == "")
        #expect(Self.enGB.dateLine(Date(timeIntervalSince1970: .nan)) == "")
    }

    @Test func timeAndStreakWords() {
        let time: [(Double?, String)] = [(0, "Under a minute"), (40, "Under a minute"), (60, "About a minute"), (80, "About a minute"),
                                         (120, "About 2 minutes"), (200, "About 3 minutes"), (nil, "Under a minute")]
        for (s, words) in time { #expect(HomeModel.timeWords(s) == words, "\(String(describing: s))") }
        #expect(HomeModel.streakText(StreakResult(length: 23, unit: .day)) == "23-day streak")
        #expect(HomeModel.streakText(StreakResult(length: 6, unit: .week)) == "6-week streak")
        #expect(HomeModel.streakText(StreakResult(length: 0, unit: .day)) == "")
        #expect(HomeModel.streakText(nil) == "")
    }

    @Test func listWordsAndOrdinals() {
        #expect(HomeModel.listWords(["Water"]) == "Water")
        #expect(HomeModel.listWords(["Water", "Run"]) == "Water and Run")
        #expect(HomeModel.listWords(["Water", "Run", "Mood"]) == "Water, Run and Mood")
        #expect(HomeModel.listWords([]) == "")
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22].map(HomeModel.ordinal) == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd"])
    }

    @Test func randomStretchCutsTheWindowInEqualParts() {
        let day = CheckinWindow(from: "10:00", to: "20:00")
        #expect(HomeModel.randomStretch(day, 3, 1) == .init(from: "10:00", to: "13:20"))
        #expect(HomeModel.randomStretch(day, 3, 3) == .init(from: "16:40", to: "20:00"))
        #expect(HomeModel.randomStretch(nil, 2, 2) == .init(from: "15:00", to: "20:00"))
        #expect(HomeModel.randomStretch(CheckinWindow(from: "22:00", to: "02:00"), 2, 2) == .init(from: "00:00", to: "02:00"))
        // What homeModel.js answers past the numbers a schedule holds: a
        // slot whose minute is no number reads `NaN:NaN` (0 * Infinity).
        let edges: [(Double?, Double?, String, String)] = [
            (.infinity, .infinity, "NaN:NaN", "NaN:NaN"), (.infinity, 3, "10:00", "10:00"), (.nan, .nan, "10:00", "20:00"),
            (3, .infinity, "16:40", "20:00"), (-.infinity, 3, "10:00", "20:00"), (1e308, 1e308, "20:00", "20:00"),
        ]
        for (count, k, from, to) in edges {
            #expect(HomeModel.randomStretch(nil, count, k) == .init(from: from, to: to), "\(String(describing: count)), \(String(describing: k))")
        }
    }

    @Test func visibilityAndSpaceSentences() {
        #expect(HomeModel.visibilitySentence([("Mood", true), ("Run", false)]) == "Mood is off your profile. The rest is public.")
        #expect(HomeModel.visibilitySentence([("Mood", true), ("Sleep", true), ("Run", false)])
            == "Mood and Sleep are off your profile. The rest is public.")
        #expect(HomeModel.visibilitySentence([("Run", false)]) == "All of these are public.")
        #expect(HomeModel.visibilitySentence([("Mood", true)]) == "Mood is off your profile.")
        #expect(HomeModel.visibilitySentence([("Mood", true), ("Sleep", true)]) == "All of these are off your profile.")
        #expect(HomeModel.visibilitySentence([]) == "")
        #expect(HomeModel.spaceSentence(["Resting pulse"]) == "Resting pulse is in a private space.")
        #expect(HomeModel.spaceSentence(["Resting pulse", "Crew km"]) == "Resting pulse and Crew km are in private spaces.")
        #expect(HomeModel.spaceSentence(["a", "b", "c", "d"]) == "4 of these are in private spaces.")
        #expect(HomeModel.spaceSentence([]) == "")
    }

    @Test func friendsCountsAndTheFailedWords() {
        #expect(HomeModel.friendsCountText(3) == "3 people checked in today")
        #expect(HomeModel.friendsCountText(1) == "1 person checked in today")
        #expect(HomeModel.friendsFailed == "Friends\u{2019} check-ins didn\u{2019}t load just now.")
    }

    @Test func remindsHereOnlyWhenThisDeviceCan() {
        func c(_ raw: JSONObject) -> CheckinDef { CheckinDef(raw: ["schedule": .object(raw)]) }
        #expect(!HomeModel.remindsHere(c(["kind": "count", "count": 2, "period": "week"]), CheckinDevice(remind: true)))
        #expect(HomeModel.remindsHere(c(["kind": "times", "count": 1]), CheckinDevice(times: ["07:00"], remind: true)))
        #expect(!HomeModel.remindsHere(c(["kind": "times", "count": 1]), CheckinDevice(times: ["07:00"])))
        #expect(!HomeModel.remindsHere(c(["kind": "times", "count": 1]), CheckinDevice(times: ["07:00"], remind: true), live: false))
        // `'yes'` is no live: a Bool cannot hold it, and only `true` is live.
        #expect(HomeModel.remindsHere(c(["kind": "random", "count": 2]), CheckinDevice(remind: true), live: true))
        #expect(!HomeModel.remindsHere(c(["kind": "times", "count": 1]), CheckinDevice(json: ["remind": "yes", "times": ["07:00"]])))
    }

    @Test func daysFmtCountsInDays() {
        let rows: [(Double?, String)] = [(0, "0 days"), (1, "1 day"), (1.4, "1 day"), (2.5, "3 days"), (5, "5 days"), (3, "3 days"),
                                         (nil, "0 days"), (-1, "-1 days")]
        for (n, words) in rows { #expect(HomeModel.daysFmt(n) == words, "\(String(describing: n))") }
    }

    // MARK: - 05 §5.8: rankLine (C-108)

    @Test func theRankLineNamesRanksNotPeople() {
        func v(_ raw: JSONObject) -> ChallengeValue { ChallengeValue(raw: raw) }
        func rows(_ list: [(Double, Bool)]) -> [RankedRow] {
            list.enumerated().map { RankedRow(id: "r\($0.offset)", current: $0.element.0, you: $0.element.1) }
        }
        func line(_ c: ChallengeValue, _ list: [(Double, Bool)], _ unit: String) -> String {
            HomeModel.rankLine(Groups.rankRows(rows(list), c), c, fmt: Groups.fmtFor(c, kind: "reach", locale: X.locale), unit: unit)
        }
        let km = v(["substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "reach", "aggregation": "sum", "targetValue": 1000]])
        #expect(line(km, [(52, false), (47.6, true), (58.3, false)], "km") == "4.4 km to 2nd.")
        #expect(line(km, [(52, false), (60, true)], "km") == "8.0 km ahead of 2nd.")
        #expect(line(km, [(5, true)], "km") == "")
        #expect(line(km, [(5, false)], "km") == "")
        #expect(line(km, [(10, false), (10, false), (7, true)], "km") == "3.0 km to 1st.")
        #expect(line(km, [(10, true), (10, false)], "km") == "Level with 1st.")
        #expect(line(km, [(10, true), (10, false), (4, false)], "km") == "6.0 km ahead of 3rd.")
        let run = v(["substrate": "number", "template": ["unit": "km", "scale": 1], "goal": ["type": "streak"]])
        #expect(HomeModel.rankLine(Groups.rankRows(rows([(7, false), (5, true)]), run), run, fmt: HomeModel.daysFmt) == "2 days to 1st.")
        #expect(HomeModel.rankLine(Groups.rankRows(rows([(6, false), (5, true)]), run), run, fmt: HomeModel.daysFmt) == "1 day to 1st.")
        let coffee = v(["substrate": "number", "template": ["unit": "coffees"],
                        "goal": ["type": "limit", "targetValue": 2, "cadence": ["frequency": "daily"]]])
        #expect(line(coffee, [(5, true), (3, false)], "coffees") == "2 coffees to 1st.")
        #expect(line(coffee, [(3, true), (5, false)], "coffees") == "2 coffees ahead of 2nd.")
        let weight = v(["substrate": "number", "template": ["unit": "kg", "scale": 1],
                        "goal": ["type": "reach", "direction": "decrease", "targetValue": 700]])
        #expect(line(weight, [(80.2, false), (78.5, true)], "kg") == "1.7 kg ahead of 2nd.")
        #expect(line(weight, [(81, true), (78.5, false)], "kg") == "2.5 kg to 1st.")
        let time = v(["substrate": "time", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 36000]])
        #expect(line(time, [(5400, false), (3000, true)], "h") == "40m to 1st.")
        // check-preview-social: the Autumn kilometres public board (D13), as it comes.
        let autumn = v(JSGroupsFixture.autumnValue)
        #expect(line(autumn, [(22.4, false), (47.6, true), (58.3, false), (9.8, false), (52, false), (31, false)], "km") == "4.4 km to 2nd.")
    }

    // MARK: - 05 §5.8: friends, the rail

    @Test func friendsTodayIsTodayLatestFirstNeverYou() throws {
        let now = Self.at(2026, 10, 18, 20, 20)
        func it(_ did: String, _ name: String, _ at: Date, _ extra: JSONObject = [:]) throws -> FeedItem {
            var row: JSONObject = ["id": .string("\(did)-\(name)-\(JSTime.ms(at))"), "actorDid": .string(did), "actorName": .string(did.uppercased()),
                                   "name": .string(name), "createdAt": .string(ISOTime.string(at)), "substrate": "number", "inputMethod": "toggle"]
            for (k, v) in extra { row[k] = v }
            return try #require(FeedItem(row: row))
        }
        let items = [
            try it("mira", "Run", Self.at(2026, 10, 18, 19, 50), ["inputMethod": "value", "value": 84, "scale": 1, "unit": "km", "trackerUri": "r"]),
            try it("mira", "Water", Self.at(2026, 10, 18, 20, 12), ["inputMethod": "counter", "value": 8, "trackerUri": "w"]),
            try it("mira", "Water", Self.at(2026, 10, 18, 20, 5), ["inputMethod": "counter", "value": 7, "trackerUri": "w"]),
            try it("sam", "Reading", Self.at(2026, 10, 18, 19, 15), ["substrate": "time", "value": 4200, "trackerUri": "b"]),
            try it("jonas", "Run", Self.at(2026, 10, 17, 7, 40), ["inputMethod": "value", "value": 120, "scale": 1, "unit": "km"]),
            try it("me", "Run", Self.at(2026, 10, 18, 19)),
        ]
        let out = Self.home.friendsToday(items, now: now, myDid: "me")
        #expect(out.map(\.did) == ["mira", "sam"])
        #expect(out.first?.what == "Run 8.4 km, Water")
        #expect(out.first?.time == "20:12")
        #expect(out.last?.what == "Reading 1h 10m")
        #expect(Self.home.friendsToday(nil, now: now, myDid: nil) == [])
        #expect(Self.home.friendsToday(items, now: nil, myDid: nil) == [])
    }

    @Test func quietWordsNeverClaimAQuietDayTheAppViewCannotSee() {
        func q(configured: Bool = true, following: Int = 3, loading: Bool = false, people: Int = 0, online: Bool = true, live: Bool = false,
               failed: Bool = false) -> String? {
            HomeModel.friendsQuiet(configured: configured, following: following, loading: loading, people: people, online: online, live: live,
                                   failed: failed)
        }
        #expect(q(configured: false) == "Friends\u{2019} check-ins are coming online.")
        #expect(q(following: 0) == "Follow people to see their check-ins here.")
        #expect(q(online: false) == "Friends\u{2019} check-ins load when you\u{2019}re online.")
        #expect(q(loading: true) == nil)
        #expect(q() == "Friends\u{2019} check-ins are coming online.")
        #expect(q(live: true) == "No one you follow has checked in today.")
        #expect(q(people: 1) == "")
        #expect(q(people: 1, online: false) == "")
        #expect(q(failed: true) == HomeModel.friendsFailed)
        #expect(q(live: true, failed: true) == "Friends\u{2019} check-ins didn\u{2019}t load just now.")
        #expect(q(online: false, failed: true) == "Friends\u{2019} check-ins load when you\u{2019}re online.")
        #expect(q(people: 1, failed: true) == "")
        #expect(q(loading: true, people: 1) == "")
        #expect(q(loading: true, failed: true) == nil)
        #expect(q(configured: false, people: 1) == "Friends\u{2019} check-ins are coming online.")
        #expect(q(following: 0, people: 1) == "Follow people to see their check-ins here.")
    }

    @Test func theRailShowsTheActiveChallengeEndingSoonest() {
        let now = Self.at(2026, 10, 18, 20, 20)
        func c(_ uri: String, _ start: String, _ end: String) -> ChallengeRef {
            RepoRecord(uri: uri, rkey: uri, collection: TrackerCollection.challenge.nsid, value: ["startDate": .string(start), "endDate": .string(end)])
        }
        func p(_ uri: String, _ created: String) -> ParticipantRef {
            RepoRecord(uri: "p-\(uri)", rkey: uri, collection: TrackerCollection.challengeParticipant.nsid,
                       value: ["challenge": .string(uri), "createdAt": .string(created)])
        }
        let byUri = ["a": c("a", "2026-10-01", "2026-10-31"), "b": c("b", "2026-10-01", "2026-10-25"), "d": c("d", "2026-09-01", "2026-09-30")]
        let life: (ChallengeValue) -> ChallengeLifecycle = { v in
            let end = JSDate.parse(v.raw["endDate"]?.stringValue, cal: Self.cal) ?? .distantFuture
            return end < now ? .ended : .active
        }
        #expect(Self.home.pickChallenge([p("a", "1"), p("b", "2"), p("d", "0")], challengeOf: { byUri[$0] }, lifecycleOf: life)?.challenge.uri == "b")
        #expect(Self.home.pickChallenge([p("d", "0")], challengeOf: { byUri[$0] }, lifecycleOf: life) == nil)
        #expect(Self.home.pickChallenge([], challengeOf: { byUri[$0] }, lifecycleOf: life) == nil)
    }

    // MARK: - 05 §5.8: dueSoon

    @Test func dueSoonAgreesWithTheSidebar() throws {
        func at(_ now: Date) throws -> (top: RankedCheckin?, home: HomeCheckins, st: X.State) {
            let st = try Self.state("2026-10-18T1400", "artboard", now)
            let top = Self.home.model.soonestCheckin(try #require(st.config), devices: st.deviceFor, records: st.records, now: now)
            return (top, st.checkins(), st)
        }
        for (h, m, soon) in [(19, 0, false), (19, 29, false), (19, 30, true), (19, 31, true), (20, 20, true), (20, 29, true)] {
            let now = Self.at(2026, 10, 18, h, m)
            let s = try at(now)
            let top = try #require(s.top)
            #expect(top.next?.state == .upcoming, "\(h):\(m)")
            #expect(HomeModel.dueSoon(top.checkin, top.next, now: now, cal: Self.cal) == soon, "\(h):\(m)")
            if soon {
                #expect(s.home.hero?.id == top.checkin.id && s.home.hero?.soon == true, "\(h):\(m)")
                #expect(s.home.hero?.subtitle == "At 20:30 · 6 to go", "\(h):\(m)")
            } else {
                #expect(s.home.hero == nil, "\(h):\(m)")
                #expect(s.home.upcoming?.headline == "Next at 20:30", "\(h):\(m)")
            }
        }
    }

    @Test func dueSoonOnItsOwn() {
        let now = Self.at(2026, 10, 18, 20, 20)
        func next(_ state: OccurrenceState, _ date: String?, _ at: Date?) -> SlotState {
            SlotState(slot: CheckinSlot(checkin: "x", kind: .times, slot: 1, date: date, at: at, periodStart: date ?? ""),
                      closesAt: now, state: state)
        }
        let times = CheckinDef(raw: ["schedule": ["kind": "times", "count": 1]])
        let random = CheckinDef(raw: ["schedule": ["kind": "random", "count": 2]])
        #expect(!HomeModel.dueSoon(random, next(.upcoming, "2026-10-18", Self.at(2026, 10, 18, 20, 30)), now: now, cal: Self.cal))
        #expect(!HomeModel.dueSoon(times, next(.due, "2026-10-18", Self.at(2026, 10, 18, 20, 30)), now: now, cal: Self.cal))
        #expect(!HomeModel.dueSoon(times, next(.upcoming, "2026-10-19", Self.at(2026, 10, 19, 0, 10)), now: Self.at(2026, 10, 18, 23, 40), cal: Self.cal))
        #expect(HomeModel.dueSoon(times, next(.upcoming, "2026-10-18", Self.at(2026, 10, 18, 20)), now: now, cal: Self.cal))
        let hour = now.addingTimeInterval(3600)
        #expect(HomeModel.dueSoon(times, next(.upcoming, "2026-10-18", hour), now: now, cal: Self.cal))
        #expect(!HomeModel.dueSoon(times, next(.upcoming, "2026-10-18", hour.addingTimeInterval(0.001)), now: now, cal: Self.cal))
        #expect(!HomeModel.dueSoon(times, nil, now: now, cal: Self.cal))
        #expect(!HomeModel.dueSoon(times, next(.upcoming, "2026-10-18", nil), now: now, cal: Self.cal))
    }

    // MARK: - 05 §5.8: D1 and DD1 (Sunday 20:20)

    @Test func d1TheEveningIsTheHero() throws {
        let m = X.model(try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20)))
        let h = try #require(m.checkins.hero)
        #expect(h.name == "Evening check-in")
        #expect(h.state == .due)
        #expect(h.remaining == 6)
        #expect(h.line == "About 2 minutes")
        #expect(h.lineDesktop == "About 2 minutes. It asks at 20:30, or start now.")
        #expect(h.streak == "23-day streak")
        #expect(Self.names(h.queue) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(h.queue.map(\.color.rawValue) == ["slate", "moss", "plum", "brick", "kraft", "mustard"])
        #expect(h.startable)
        #expect(m.checkins.others.isEmpty)
        #expect(m.checkins.catchUps.isEmpty)
        #expect(m.checkins.lastNight == nil)
        #expect(m.checkins.pendingWord == "tonight")
        // So far today: the morning, then the rest, without what tonight still asks.
        #expect(m.soFar.map { "\($0.name): \($0.value)" } == ["Meditate: Done · 07:12", "Weight: 71.4 kg · 07:05", "Reading: 1h 06m"])
        #expect(m.soFar.map(\.glyph.rawValue) == ["meditate", "weight", "book"])
        #expect(m.newWeek.isEmpty, "not a Monday")
    }

    @Test func dd1TheLedger() throws {
        let L = X.model(try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))).ledger
        #expect(L.days.map(\.short) == ["Mon 12", "Tue 13", "Wed 14", "Thu 15", "Fri 16", "Sat 17", "Today"])
        #expect(L.groups.map(\.title) == ["Evening check-in", "Morning check-in", "Not in a check-in"])
        #expect(L.groups.map { $0.rows.map(\.name) } == [["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"], ["Meditate", "Weight"], ["Reading"]])
        #expect(L.footnote == "Mood is off your profile. The rest is public. Dashed days are still to come tonight.")
        #expect(L.footnoteKind == .offProfile)
        #expect(try Self.row(L, "Mood").offProfile)
        #expect(try !Self.row(L, "Run").offProfile)
        let sums: [(String, String)] = [("Water", "4 days at 8"), ("Stretch", "5-day streak"), ("Mood", "Average 3.3"), ("Run", "14.1 of 20 km"),
                                        ("Strength", "2 of 3"), ("Garden log", "2 notes"), ("Meditate", "13-day streak"),
                                        ("Weight", "\u{2212}0.4 kg"), ("Reading", "4h 31m")]
        for (name, sum) in sums { #expect(try Self.row(L, name).summary == sum, "\(name)") }
        #expect(Self.kinds(try Self.row(L, "Water")) == ["value:8", "value:7", "value:8", "value:6", "value:8", "value:8", "partial:5"])
        #expect(Self.kinds(try Self.row(L, "Stretch")) == ["nothing", "done", "done", "done", "done", "done", "pending"])
        #expect(Self.kinds(try Self.row(L, "Run")) == ["nothing", "nothing", "nothing", "value:8.0", "nothing", "value:6.1", "pending"])
        #expect(Self.kinds(try Self.row(L, "Garden log")) == ["nothing", "note", "nothing", "note", "nothing", "nothing", "pending"])
        #expect(Self.kinds(try Self.row(L, "Meditate")) == Array(repeating: "done", count: 7))
        #expect(Self.kinds(try Self.row(L, "Weight")).last == "value:71.4")
        #expect(Self.kinds(try Self.row(L, "Reading")) == ["value:40m", "nothing", "value:55m", "value:30m", "nothing", "value:1h 20m", "value:1h 06m"])
        #expect(try Self.row(L, "Stretch").cells.first?.sr == "Not done")
        #expect(try Self.row(L, "Stretch").cells.last?.sr == "Still to come tonight")
        #expect(L.pendingWords == "Still to come tonight")
    }

    @Test func theStreakLinksTheLastFinishedOccurrence() throws {
        let st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))
        let h = try #require(st.checkins().hero)
        #expect(h.streakRkey == Self.home.lastFinishedRkey(st.records, "evening"))
        #expect(h.streakRkey?.contains("2026-10-17") == true)
        #expect(Self.home.lastFinishedRkey([], "evening") == nil)
    }

    // MARK: - 05 §5.8: D1b (Monday 07:30)

    @Test func d1bOneLeftFromLastNight() throws {
        let m = X.model(try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 19, 7, 30)))
        let c = m.checkins
        #expect(c.catchUps.count == 1)
        let cu = try #require(c.catchUps.first)
        #expect(cu.title == "One left from last night")
        #expect(cu.text == "Garden log is open until noon, and will be dated Sunday.")
        #expect(cu.color == .mustard)
        #expect(cu.reason == .later)
        #expect(cu.id == "evening")
        #expect(cu.date == "2026-10-18")
        #expect(cu.rkey != nil)
        let h = try #require(c.hero)
        #expect(h.name == "Morning check-in")
        #expect(h.remaining == 2)
        #expect(h.line == "Under a minute")
        #expect(h.streak == "24-day streak")
        #expect(Self.names(h.queue) == ["Meditate", "Weight"])
        #expect(c.others.isEmpty)
        #expect(c.pendingWord == "today")
        #expect(m.newWeek.map { "\($0.name): \($0.value)" } == ["Run: 0 of 20 km · last week 20.0", "Strength: 0 of 3 · last week 3"])
        #expect(c.lastNight?.title == "Last night")
        #expect(c.lastNight?.subtitle == "Evening check-in · 5 answered · 21:14")
        #expect(m.soFar.isEmpty)
        let L = m.ledger
        #expect(L.days.first?.short == "Today")
        #expect(try Self.row(L, "Run").cells.dropFirst().map(\.kind) == Array(repeating: .future, count: 6))
        #expect(try Self.row(L, "Meditate").cells.first?.kind == .pending)
        #expect(L.groups.first?.title == "Morning check-in")
        let reading = try #require(try Self.row(L, "Reading").cells.first)
        #expect(reading.kind == .future)
        #expect(reading.sr == "Nothing yet")
        #expect(try Self.row(L, "Run").summary == "0 of 20 km")
        #expect(try Self.row(L, "Water").summary == "0 days at 8")
    }

    @Test func d1bAfterNoonTheLeftoverAndLastNightAreGone() throws {
        let c = try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 19, 12, 30)).checkins()
        #expect(c.catchUps.isEmpty)
        #expect(c.lastNight == nil)
    }

    @Test func aLetGoKeyHidesAnUnfinishedCatchUp() throws {
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 19, 9))
        let m = st.checkins()
        let cu = try #require(m.catchUps.first { $0.id == "evening" })
        #expect(cu.reason == .unfinished)
        #expect(cu.title == "6 left from last night")
        #expect(cu.text == "Evening check-in is open until noon, and will be dated Sunday.")
        #expect(!m.others.contains { $0.id == "evening" }, "not also a row")
        st.letGo = [cu.key]
        let after = st.checkins()
        #expect(!after.catchUps.contains { $0.id == "evening" })
        #expect(after.hero?.name == "Morning check-in")
        // Streaks never read the stand-in record (05 §0 fact 14).
        #expect(after.hero?.streak == m.hero?.streak)
    }

    @Test func theCatchUpAsTheHero() throws {
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 19, 9))
        st.keepOnly(["evening"])
        let m = st.checkins()
        let h = try #require(m.hero)
        #expect(h.state == .catchup)
        #expect(h.catchUp)
        #expect(h.remaining == 6)
        #expect(h.line == "Open until noon, and dated Sunday.")
        #expect(h.date == "2026-10-18")
        #expect(m.catchUps.isEmpty, "no second card for the same occurrence")
        #expect(m.pending.count == 6, "tonight's evening is still to come")
        let run = try #require(st.trackers.first { $0.tracker.name == "Run" })
        #expect(Self.home.whenAsked(m.pending, run.uri) == "Tonight")
        #expect(m.pendingWord == "tonight")
    }

    @Test func anUnfinishedCatchUpBesideTheMorningHeroStillDashesTonight() throws {
        var st = try Self.state("2026-10-18T2040", "evening:3", Self.at(2026, 10, 19, 7, 30))
        let m = X.model(st)
        let cu = try #require(m.checkins.catchUps.first { $0.id == "evening" })
        #expect(cu.reason == .unfinished)
        #expect(m.checkins.hero?.name == "Morning check-in")
        for name in ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"] {
            #expect(try Self.row(m.ledger, name).cells.first?.kind == .pending, "\(name)")
        }
        let run = try #require(st.trackers.first { $0.tracker.name == "Run" })
        #expect(Self.home.whenAsked(m.checkins.pending, run.uri) == "Tonight")
        st.letGo = [cu.key]
        #expect(try Self.row(X.model(st).ledger, "Run").cells.first?.kind == .pending, "letting it go changes nothing about tonight")
    }

    // MARK: - 05 §5.8: the states the artboards don't draw

    @Test func nothingDueAt14() throws {
        let m = X.model(try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 14)))
        #expect(m.checkins.hero == nil)
        let u = try #require(m.checkins.upcoming)
        #expect(u.state == .upcoming)
        #expect(u.headline == "Next at 20:30")
        #expect(u.line == "6 trackers, about 2 minutes. This device will remind you, or start it early.")
        #expect(u.startable)
        #expect(u.streak == "23-day streak")
        #expect(Self.names(m.today.todo) == ["Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(Self.names(m.today.done) == ["Meditate", "Weight", "Water", "Reading"])
    }

    @Test func doneForTheDay() throws {
        let m = X.model(try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 18, 21, 40)))
        #expect(m.checkins.hero == nil)
        #expect(m.checkins.upcoming?.headline == "Tomorrow at 07:00")
        #expect(m.checkins.upcoming?.startable == false)
        #expect(m.checkins.upcoming?.line == "2 trackers, under a minute. This device will remind you.")
        #expect(m.checkins.pending.isEmpty)
        #expect(!m.ledger.footnote.contains("Dashed"))
    }

    @Test func theWordsSayRemindOnlyWhenThisDeviceReminds() throws {
        let off = ["evening": CheckinDevice(times: ["20:30"]), "morning": CheckinDevice(times: ["07:00"])]
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 14))
        st.settings = off
        #expect(st.checkins().upcoming?.line == "6 trackers, about 2 minutes. You can start it early.")
        var done = try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 18, 21, 40))
        done.settings = off
        #expect(done.checkins().upcoming?.line == "2 trackers, under a minute.")
        // On, but no time here for it: it can't remind, so nothing says it will.
        var noTime = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 14))
        noTime.settings = ["evening": CheckinDevice(remind: true), "morning": CheckinDevice(times: ["07:00"])]
        let words = X.checkins(noTime.checkins())
        #expect(!String(decoding: try TrackerJSON.encode(.object(words)), as: UTF8.self).contains("remind"))
        // A random check-in, its moment still to come today.
        var rnd = try Self.state("2026-10-18T0900", "random-due", Self.at(2026, 10, 18, 9))
        rnd.settings["mood-sample"] = CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00"), remind: true)
        func mood(_ c: HomeCheckins) -> DescribedCheckin? { ([c.hero, c.upcoming].compactMap { $0 } + c.others).first { $0.id == "mood-sample" } }
        let reminding = try #require(mood(rnd.checkins()))
        #expect(reminding.line == "This device reminds you between 10:00 and 13:20, or answer now.")
        #expect(reminding.headline == "Later today")
        rnd.remindersLive = false
        #expect(mood(rnd.checkins())?.line == "The first moment comes between 10:00 and 13:20, or answer now.")
        // Reminders that can't reach this device read as off.
        var dead = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 14))
        dead.remindersLive = false
        #expect(dead.checkins().upcoming?.line == "6 trackers, about 2 minutes. You can start it early.")
        var deadDone = try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 18, 21, 40))
        deadDone.remindersLive = false
        #expect(deadDone.checkins().upcoming?.line == "2 trackers, under a minute.")
    }

    @Test func aRandomMomentWaitingGetsTheHero() throws {
        let m = X.model(try Self.state("2026-10-18T2020", "random-due", Self.at(2026, 10, 18, 20, 20)))
        let h = try #require(m.checkins.hero)
        #expect(h.name == "Mood check-in")
        #expect(h.state == .waiting)
        #expect(h.remaining == 1)
        let line = try #require(h.line)
        #expect(line.hasPrefix("A moment came at ") && line.hasSuffix(". Under a minute."))
        #expect(m.checkins.others.map { [$0.name, $0.subtitle] } == [["Evening check-in", "At 20:30 · 6 to go"]])
        #expect(m.ledger.groups.first?.title == "Mood check-in")
    }

    @Test func aWeeklyCount() throws {
        let monday = X.model(try Self.state("2026-10-18T2020", "count", Self.at(2026, 10, 19, 9)))
        let w = try #require(monday.checkins.others.first { $0.id == "weigh-in" })
        #expect(w.state == .partial)
        #expect(w.subtitle == "0 of 2 this week")
        #expect(w.startable)
        let sunday = X.model(try Self.state("2026-10-18T2020", "count", Self.at(2026, 10, 18, 20, 20)))
        #expect(!sunday.checkins.others.contains { $0.id == "weigh-in" })
        // Tuesday: one weigh-in done this week, Weight not logged yet that day.
        var tue = try Self.state("2026-10-18T2020", "count", Self.at(2026, 10, 13, 9))
        tue.keepOnly(["weigh-in"])
        tue.entriesByTracker = tue.entriesByTracker.mapValues { $0.filter { ($0.value["date"]?.stringValue ?? "") <= "2026-10-12" } }
        let h = try #require(tue.checkins().hero)
        #expect(h.state == .partial)
        #expect(h.headline == "1 of 2 this week")
        #expect(h.line == "Under a minute. Any time this week.")
    }

    @Test func inProgress() throws {
        let m = X.model(try Self.state("2026-10-18T2020", "evening:2", Self.at(2026, 10, 18, 20, 40)))
        let h = try #require(m.checkins.hero)
        #expect(h.state == .due)
        #expect(h.remaining == 4)
        #expect(h.startLabel == "Continue")
        #expect(Self.names(h.queue) == ["Mood", "Run", "Strength", "Garden log"])
        #expect(m.soFar.map(\.name) == ["Meditate", "Weight", "Water", "Stretch", "Reading"])
    }

    @Test func noCheckinsAtAll() throws {
        let m = X.model(try Self.state("2026-10-18T2020", "no-checkins", Self.at(2026, 10, 18, 20, 20)))
        #expect(!m.checkins.hasCheckins)
        #expect(m.checkins.hero == nil)
        #expect(m.checkins.upcoming == nil)
        #expect(m.ledger.groups.count == 1)
        #expect(m.ledger.groups.first?.title == nil)
        #expect(m.ledger.footnote == "Mood is off your profile. The rest is public.")
        #expect(m.today.todo.count + m.today.done.count == 9)
        #expect(!(m.today.todo + m.today.done).contains { $0.substrate == .project })
    }

    @Test func everyCheckinPaused() throws {
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))
        var raw = try #require(st.config?.raw)
        raw["pausedUntil"] = "2026-10-25T00:00:00.000Z"
        st.config = CheckinsValue(raw: raw)
        let m = st.checkins()
        #expect(m.hero == nil)
        #expect(m.allPaused)
    }

    @Test func rowReadings() throws {
        let st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))
        let ctx = ProjectContext(trackers: st.trackers, entriesByTracker: st.entriesByTracker)
        func t(_ n: String) throws -> TrackerRef { try #require(st.trackers.first { $0.tracker.name == n }) }
        func read(_ n: String, _ now: Date? = nil, offProfile: Bool = true) throws -> String {
            let tracker = try t(n)
            return Self.home.trackerSubtitle(tracker, entries: st.entriesByTracker[tracker.uri], now: now ?? st.now, ctx: ctx, offProfile: offProfile,
                                             healthDevice: nil)
        }
        #expect(try read("Meditate") == "13-day streak")
        #expect(try read("Stretch") == "5-day streak")
        #expect(try read("Reading") == "1h 06m today")
        #expect(try read("Mood") == "Not rated yet · off your profile")
        #expect(try read("Water") == "5 of 8 today")
        #expect(try read("Weight") == "71.4 kg today")
        #expect(try read("Weight", Self.at(2026, 10, 19, 9)) == "Last 71.4 kg yesterday")
        #expect(try read("Weight", Self.at(2026, 10, 21, 9)) == "Last 71.4 kg on Sun 18")
        #expect(try read("Stretch", Self.at(2026, 10, 19, 9)) == "Not done yet")
        #expect(try read("Mood", offProfile: false) == "Not rated yet")
        // A tracker in a space says so; one that fills itself in says why it has no button.
        var spaced = try t("Weight")
        spaced.uri = "at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/w"
        #expect(Self.home.trackerSubtitle(spaced, entries: st.entriesByTracker[try t("Weight").uri], now: st.now, ctx: ctx, healthDevice: nil)
            == "71.4 kg today · private space")
        var auto = try t("Weight")
        auto.value["visibility"] = "public"
        auto.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(Self.home.trackerSubtitle(auto, entries: st.entriesByTracker[auto.uri], now: st.now, ctx: ctx, healthDevice: nil)
            .hasSuffix(" · automatic"))
    }

    @Test func mondayMorningRunReadsZeroOfTwenty() throws {
        let mon = try Self.state("2026-10-18T2114", "evening:done", Self.at(2026, 10, 19, 7, 30))
        let run = try #require(mon.trackers.first { $0.tracker.name == "Run" })
        #expect(Self.home.trackerSubtitle(run, entries: mon.entriesByTracker[run.uri], now: mon.now, ctx: nil, healthDevice: nil) == "0 of 20 km")
        let week = Self.home.newWeekReadings(trackers: mon.trackers, entriesByTracker: mon.entriesByTracker, config: mon.config, now: mon.now,
                                             healthDevice: nil)
        #expect(week.first { $0.name == "Run" }?.value == "0 of 20 km · last week 20.0")
        let sun = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))
        #expect(Self.home.trackerSubtitle(run, entries: sun.entriesByTracker[run.uri], now: sun.now, ctx: nil, healthDevice: nil) == "14.1 of 20 km")
    }

    @Test func aTrackerThatFillsItselfInIsNeverToLog() throws {
        var st = try Self.state("2026-10-18T2020", "no-checkins", Self.at(2026, 10, 18, 20, 20))
        let index = try #require(st.trackers.firstIndex { $0.tracker.name == "Stretch" })
        let stretch = st.trackers[index]
        var auto = stretch
        auto.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        var withAuto = st
        withAuto.trackers[index] = auto
        let today = Self.home.todayTrackers(trackers: withAuto.trackers, entriesByTracker: withAuto.entriesByTracker, config: nil, now: st.now,
                                            healthDevice: nil)
        #expect(!today.todo.contains { $0.uri == stretch.uri })
        #expect(!today.done.contains { $0.uri == stretch.uri }, "nothing today: not on Home")
        let base = Self.home.todayTrackers(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: nil, now: st.now, healthDevice: nil)
        #expect(base.all.count == base.todo.count + base.done.count)
        #expect(Self.names(HomeModel.steadySplit(base, pins: [:]).todo) == Self.names(base.todo))
        // Stretch is pressed (pinned to todo) and then logged: it stays put.
        st.entriesByTracker[stretch.uri, default: []].append(
            RepoRecord(uri: "at://x/e/1", rkey: "1", collection: TrackerCollection.entry.nsid, value: ["date": "2026-10-18", "value": 1]))
        let after = Self.home.todayTrackers(trackers: st.trackers, entriesByTracker: st.entriesByTracker, config: nil, now: st.now, healthDevice: nil)
        #expect(after.done.contains { $0.uri == stretch.uri })
        #expect(Self.names(HomeModel.steadySplit(after, pins: [stretch.uri: .todo]).todo) == Self.names(base.todo))
        #expect(!Self.names(HomeModel.steadySplit(after, pins: [:]).todo).contains("Stretch"))
        #expect(HomeModel.steadySplit(nil, pins: nil).todo.isEmpty && HomeModel.steadySplit(nil, pins: nil).done.isEmpty)
        // A split made of its two lists alone walks `[...todo, ...done]`
        // (`today.all || ...`); one whose `all` is empty walks nothing, as
        // the JS's `[]` is truthy.
        let a = st.trackers[0], b = st.trackers[1], c = st.trackers[2]
        let two = HomeModel.steadySplit(TodaySplit(todo: [a], done: [b]), pins: [:])
        #expect(two.todo.map(\.uri) == [a.uri] && two.done.map(\.uri) == [b.uri])
        let pinned = HomeModel.steadySplit(TodaySplit(todo: [a, c], done: [b]), pins: [a.uri: .done, b.uri: .todo])
        #expect(pinned.todo.map(\.uri) == [c.uri, b.uri] && pinned.done.map(\.uri) == [a.uri])
        let onlyDone = HomeModel.steadySplit(TodaySplit(done: [b]), pins: nil)
        #expect(onlyDone.todo.isEmpty && onlyDone.done.map(\.uri) == [b.uri])
        let none = HomeModel.steadySplit(TodaySplit(todo: [a], done: [b], all: []), pins: [:])
        #expect(none.todo.isEmpty && none.done.isEmpty)
    }

    @Test func theLedgerCaptionSaysWhenSpaceTrackersAreLeftOut() throws {
        let st = try Self.state("2026-10-18T2020", "no-checkins", Self.at(2026, 10, 18, 20, 20))
        #expect(Self.home.weekLedger(trackers: st.trackers, entriesByTracker: st.entriesByTracker, now: st.now).caption
            == "Every tracker, Monday to Sunday")
        var spaced = try #require(st.trackers.first { $0.tracker.name == "Weight" })
        spaced.uri = "at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/w"
        #expect(Self.home.weekLedger(trackers: st.trackers + [spaced], entriesByTracker: st.entriesByTracker, now: st.now).caption
            == "Your trackers outside spaces, Monday to Sunday")
    }

    @Test func theModelIsTotalOnEmptyInput() {
        let now = Self.at(2026, 10, 18, 20, 20)
        #expect(!Self.home.homeCheckins(config: nil, now: now, healthDevice: nil).hasCheckins)
        #expect(Self.home.soFarToday(now: now, healthDevice: nil).isEmpty)
        #expect(Self.home.newWeekReadings(now: Self.at(2026, 10, 19, 8), healthDevice: nil).isEmpty)
        #expect(Self.home.todayTrackers(now: now, healthDevice: nil) == TodaySplit())
        #expect(Self.home.weekLedger(now: now).empty)
        #expect(Self.home.friendsToday(nil, now: now).isEmpty)
        #expect(!Self.home.homeCheckins(config: nil, now: nil, healthDevice: nil).hasCheckins)
        #expect(!Self.home.homeCheckins(config: nil, now: Date(timeIntervalSince1970: .nan), healthDevice: nil).hasCheckins)
    }

    @Test func letGoAndLaterOnThatNight() throws {
        var st = try Self.state("2026-10-18T2040", "evening:2", Self.at(2026, 10, 19, 9))
        let garden = try #require(st.trackers.first { $0.tracker.name == "Garden log" }).uri
        st.later = ["evening|2026-10-18": [garden]]
        let cu = try #require(st.checkins().catchUps.first { $0.id == "evening" })
        #expect(cu.reason == .unfinished)
        st.letGo = [cu.key]
        let m = st.checkins()
        #expect(!m.catchUps.contains { $0.id == "evening" }, "no \"later\" card for it")
        #expect(m.hero?.name == "Morning check-in")
    }

    /// check-home "let go: the check-in route starts tonight": what
    /// `useCheckinFlow`'s `ctxFor` hands `resolveOccurrence`, ranked over
    /// `letGoContext` (05 §5.8, let go (route)).
    @Test func letGoTheCheckinRouteStartsTonight() throws {
        // Sunday's evening stopped at 2 of 6; Monday 09:00.
        let st = try Self.state("2026-10-18T2040", "evening:2", Self.at(2026, 10, 19, 9))
        let evening = try #require(st.config?.checkins?.first { $0.id == "evening" })
        let cu = try #require(st.checkins().catchUps.first { $0.id == "evening" })
        #expect(cu.reason == .unfinished, "last night is a catch-up")
        #expect(cu.key == "evening|2026-10-18|1")
        let flow = CheckinFlow(cal: X.cal, locale: X.locale)
        func route(_ letGo: [String]) -> FlowAction {
            let ranked = HomeLetGo(cal: X.cal).letGoContext(records: st.records, laterFor: st.laterFor, letGo: letGo, now: st.now)
            let ctx = FlowContext(device: st.settings["evening"], records: ranked.records, trackers: st.trackers,
                                  entriesByTracker: st.entriesByTracker, laterFor: ranked.laterFor, pausedUntil: st.config?.pausedUntil,
                                  pauses: st.config?.pauses)
            return flow.resolveOccurrence(evening, now: st.now, ctx: ctx, healthDevice: nil)
        }
        let before = route([])
        guard case .resume(_, let date, _) = before, date == "2026-10-18" else {
            Issue.record("before Let it go the route resumes last night: got \(before)")
            return
        }
        #expect(route([cu.key]) == .start(date: "2026-10-19", n: 1), "after Let it go it starts tonight's, early")
        var after = st
        after.letGo = [cu.key]
        #expect(!after.checkins().catchUps.contains { $0.id == "evening" }, "Home agrees: no catch-up")
        #expect(after.checkins().hero?.name == "Morning check-in")
    }

    @Test func homeAgreesWithTheSidebarAfterLetItGo() throws {
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 19, 9))
        st.keepOnly(["evening"])
        let h = try #require(st.checkins().hero)
        #expect(h.catchUp)
        st.letGo = [HomeModel.letGoKey("evening", h.date, h.n)]
        #expect(st.checkins().hero == nil, "nothing due until tonight")
    }

    // MARK: - 00 C-8: a tracker only this device knows Apple Health fills in

    @Test func aTrackerOnlyTheDeviceLinksIsNeverAskedNorToLog() throws {
        var st = try Self.state("2026-10-18T2020", "artboard", Self.at(2026, 10, 18, 20, 20))
        let water = try #require(st.trackers.first { $0.tracker.name == "Water" })
        // Water's record holds no link: only this device knows Apple Health fills it in.
        #expect(water.value["health"] == nil)
        let device = HealthDeviceState(trackers: [water.uri: HealthDeviceEntry(syncHere: true, metric: "dietaryWater", localLink: [
            "metric": "dietaryWater", "direction": "read", "aggregation": "sum",
        ])])
        let before = st.checkins()
        #expect(before.hero?.queue.contains { $0.id == water.uri } == true)
        st.healthDevice = device
        let after = st.checkins()
        #expect(after.hero?.queue.contains { $0.id == water.uri } == false)
        #expect(after.hero?.remaining == 5)
        #expect(!after.pending.contains(water.uri))
        // Its row says it fills itself in; it is never "to log" before it has today's figure.
        #expect(Self.home.trackerSubtitle(water, entries: st.entriesByTracker[water.uri], now: st.now, ctx: nil, healthDevice: device)
            .hasSuffix(" · automatic"))
        #expect(!Self.home.trackerSubtitle(water, entries: st.entriesByTracker[water.uri], now: st.now, ctx: nil, healthDevice: nil)
            .contains("automatic"))
        let bare = st.entriesByTracker.filter { $0.key != water.uri }
        let today = Self.home.todayTrackers(trackers: st.trackers, entriesByTracker: bare, config: st.config, now: st.now, healthDevice: device)
        #expect(!today.all.contains { $0.uri == water.uri })
        let withoutDevice = Self.home.todayTrackers(trackers: st.trackers, entriesByTracker: bare, config: st.config, now: st.now, healthDevice: nil)
        #expect(withoutDevice.todo.contains { $0.uri == water.uri })
    }

    // MARK: - The web's answers, row by row

    /// Every case of `js-home-states.json`: the preview account at
    /// check-home's moments and many more.
    @Test func thePreviewAccountAsTheJSReadsIt() throws {
        let root = try X.load("js-home-states")
        var previews: [String: X.Preview] = [:]
        var m = Mismatches()
        for (i, json) in (root["cases"]?.arrayValue ?? []).enumerated() {
            let c = try #require(json.objectValue)
            let file = try #require(c["file"]?.stringValue)
            let variant = try #require(c["variant"]?.stringValue)
            let key = "\(file)|\(variant)"
            if previews[key] == nil { previews[key] = try X.preview(file, variant) }
            let p = try #require(previews[key])
            var st = X.state(p, now: try X.date(c["now"]))
            let what = "#\(i) \(variant) at \(c["now"]?.intValue ?? 0)"
            if c["remindersLive"] == .bool(false) { st.remindersLive = false }
            st.letGo = (c["letGo"]?.arrayValue ?? []).compactMap(\.stringValue)
            if let only = c["only"]?.arrayValue { st.keepOnly(only.compactMap(\.stringValue)) }
            if let until = c["pausedUntil"]?.stringValue, var raw = st.config?.raw {
                raw["pausedUntil"] = .string(until)
                st.config = CheckinsValue(raw: raw)
            }
            for (id, value) in c["device"]?.objectValue ?? [:] { st.settings[id] = value.isNull ? nil : CheckinDevice(json: value) }
            if c["later"] != nil { st.later = X.later(c["later"]) }
            if let upTo = c["upTo"]?.stringValue {
                st.entriesByTracker = st.entriesByTracker.mapValues { $0.filter { !jsTextAfter($0.value["date"]?.stringValue ?? "", upTo) } }
            }
            let model = X.model(st, hrefFor: { "/t/\($0.rkey)" })
            let want = try #require(c["checkins"]?.objectValue)
            X.compare(X.checkins(model.checkins), want, ["has", "hero", "upcoming", "others", "catchUps", "lastNight", "pending", "word", "allPaused"],
                      &m, what)
            m.check(JSONValue.array(model.soFar.map(X.row)), c["soFar"] ?? .null, "\(what) soFar")
            m.check(JSONValue.array(model.newWeek.map(X.row)), c["newWeek"] ?? .null, "\(what) newWeek")
            m.check(JSONValue.object(["todo": X.strings(model.today.todo.map(\.uri)), "done": X.strings(model.today.done.map(\.uri)),
                                      "all": X.strings(model.today.all.map(\.uri))]), c["today"] ?? .null, "\(what) today")
            m.check(X.strings(st.trackers.map { Self.home.whenAsked(model.checkins.pending, $0.uri) }), c["asked"] ?? .null, "\(what) asked")
            let ids = (st.config?.raw["checkins"]?.arrayValue ?? []).compactMap { $0.objectValue?["id"]?.stringValue }
            m.check(JSONValue.array(ids.map { .array([.string($0), X.text(Self.home.lastFinishedRkey(st.records, $0))]) }), c["finished"] ?? .null,
                    "\(what) finished")
            m.check(Self.home.greetingFor(st.now), c["greeting"]?.stringValue ?? "", "\(what) greeting")
            if let ledger = c["ledger"]?.objectValue {
                X.compare(X.ledger(model.ledger), ledger, ["caption", "days", "groups", "footnote", "kind", "words", "empty"], &m, "\(what) ledger")
            }
            if let rows = c["rows"]?.arrayValue {
                let ctx = ProjectContext(trackers: st.trackers, entriesByTracker: st.entriesByTracker)
                for (t, row) in zip(st.trackers, rows) {
                    let e = st.entriesByTracker[t.uri]
                    let got: JSONValue = .array([
                        .string(Self.home.rowReading(t, entries: e, now: st.now, ctx: ctx)),
                        .string(Self.home.trackerSubtitle(t, entries: e, now: st.now, ctx: ctx, healthDevice: nil)),
                        .string(Self.home.trackerSubtitle(t, entries: e, now: st.now, ctx: ctx, offProfile: false, healthDevice: nil)),
                    ])
                    m.check(got, row, "\(what) rows \(t.tracker.name)")
                }
            }
        }
        m.report("js-home-states")
    }

    /// Every case of `js-home-synth.json`: drawn check-ins on a pool of
    /// trackers.
    @Test func drawnCheckinsAsTheJSReadsThem() throws {
        let root = try X.load("js-home-synth")
        let pool = try X.pool(root)
        let uris = (root["uris"]?.arrayValue ?? []).compactMap(\.stringValue)
        var sets: [String: [String: [EntryRef]]] = [:]
        for (center, set) in root["entrySets"]?.objectValue ?? [:] {
            sets[center] = try X.entriesByTracker(set.arrayValue ?? [], pool: pool)
        }
        var m = Mismatches()
        let started = CPUTime.now()
        let cases = root["cases"]?.arrayValue ?? []
        for (i, json) in cases.enumerated() {
            let c = try #require(json.objectValue)
            let center = try #require(c["entries"]?.stringValue)
            let st = X.State(
                config: CheckinsValue(raw: c["config"]?.objectValue ?? [:]), settings: X.settings(c["device"]),
                records: try (c["records"]?.arrayValue ?? []).map { try X.occurrence(try #require($0.arrayValue), uris: uris) },
                trackers: pool, entriesByTracker: try #require(sets[center]), later: X.later(c["later"]),
                letGo: (c["letGo"]?.arrayValue ?? []).compactMap(\.stringValue), remindersLive: c["remindersLive"] != .bool(false),
                now: try X.date(c["now"]))
            let what = "#\(i) at \(c["now"]?.intValue ?? 0)"
            let h = st.checkins()
            X.compare(X.checkins(h), try #require(c["checkins"]?.objectValue),
                      ["has", "hero", "upcoming", "others", "catchUps", "lastNight", "pending", "word", "allPaused"], &m, what)
            let soFar = Self.home.soFarToday(trackers: pool, entriesByTracker: st.entriesByTracker, config: st.config, pending: h.pending, now: st.now,
                                             healthDevice: nil)
            m.check(JSONValue.array(soFar.map(X.row)), c["soFar"] ?? .null, "\(what) soFar")
            let today = Self.home.todayTrackers(trackers: pool, entriesByTracker: st.entriesByTracker, config: st.config, now: st.now, healthDevice: nil)
            func indices(_ list: [TrackerRef]) -> JSONValue { .array(list.map { t in .int(pool.firstIndex { $0.uri == t.uri } ?? -1) }) }
            m.check(indices(today.all), c["today"] ?? .null, "\(what) today")
            m.check(indices(today.todo), c["todo"] ?? .null, "\(what) todo")
            if let ledger = c["ledger"]?.objectValue {
                let model = X.model(st, hrefFor: { "/t/\($0.rkey)" })
                X.compare(X.ledger(model.ledger), ledger, ["caption", "days", "groups", "footnote", "kind", "words", "empty"], &m, "\(what) ledger")
                m.check(JSONValue.array(model.newWeek.map(X.row)), c["newWeek"] ?? .null, "\(what) newWeek")
                let ctx = ProjectContext(trackers: pool, entriesByTracker: st.entriesByTracker)
                for (t, row) in zip(pool, c["rows"]?.arrayValue ?? []) {
                    let e = st.entriesByTracker[t.uri]
                    m.check(JSONValue.array([.string(Self.home.rowReading(t, entries: e, now: st.now, ctx: ctx)),
                                             .string(Self.home.trackerSubtitle(t, entries: e, now: st.now, ctx: ctx, healthDevice: nil))]),
                            row, "\(what) rows \(t.rkey)")
                }
            }
        }
        m.report("js-home-synth")
        // A guard on the work, not a benchmark: a case takes some tens of
        // milliseconds of this thread's time in a debug build.
        let spent = CPUTime.now() - started
        #expect(spent < .milliseconds(500 * max(1, cases.count)), "\(cases.count) drawn cases took \(spent)")
    }

    /// `js-home-words.json`: the words, the friends rail and the readings of
    /// one tracker.
    @Test func theWordsAsTheJSWritesThem() throws {
        let root = try X.load("js-home-words")
        let pool = try X.pool(root)
        var m = Mismatches()
        for row in root["stretch"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let window = CheckinWindow(json: r[0])
            let got = HomeModel.randomStretch(window, r[1].doubleValue, r[2].doubleValue)
            m.check(JSONValue.object(["from": .string(got.from), "to": .string(got.to)]), r[3], "randomStretch \(r[0]) \(r[1]) \(r[2])")
        }
        for row in root["timeWords"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            m.check(HomeModel.timeWords(r[0].doubleValue), r[1].stringValue ?? "", "timeWords \(r[0])")
        }
        for row in root["daysFmt"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            m.check(HomeModel.daysFmt(r[0].doubleValue), r[1].stringValue ?? "", "daysFmt \(r[0])")
        }
        for (n, words) in (root["ordinal"]?.arrayValue ?? []).enumerated() {
            m.check(HomeModel.ordinal(n), words.stringValue ?? "", "ordinal \(n)")
        }
        for row in root["streaks"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            // A unit this app has no period for reads as days, as the JS's does.
            let st = StreakResult(length: r[0].intValue ?? 0, unit: r[1] == "week" ? .week : .day)
            m.check(HomeModel.streakText(st), r[2].stringValue ?? "", "streakText \(r[0]) \(r[1])")
        }
        for row in root["lists"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let names = (r[0].arrayValue ?? []).compactMap(\.stringValue)
            m.checkText(HomeModel.listWords(names), r[1].stringValue, "listWords \(names)")
            m.checkText(HomeModel.spaceSentence(names), r[2].stringValue, "spaceSentence \(names)")
        }
        for row in root["visibility"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let rows = (r[0].arrayValue ?? []).compactMap(\.arrayValue).map { (name: $0[0].stringValue ?? "", offProfile: $0[1] == .bool(true)) }
            m.checkText(HomeModel.visibilitySentence(rows), r[1].stringValue, "visibilitySentence \(r[0])")
        }
        for row in root["quiet"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let bits = r[0].intValue ?? 0
            let got = HomeModel.friendsQuiet(configured: bits & 1 != 0, following: bits & 2 != 0 ? 3 : 0, loading: bits & 4 != 0,
                                             people: bits & 8 != 0 ? 1 : 0, online: bits & 16 == 0, live: bits & 32 != 0, failed: bits & 64 != 0)
            m.checkText(got, r[1].stringValue, "friendsQuiet \(bits)")
        }
        for row in root["counts"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            m.check(HomeModel.friendsCountText(r[0].intValue ?? 0), r[1].stringValue ?? "", "friendsCountText \(r[0])")
        }
        m.checkText(HomeModel.friendsFailed, root["friendsFailed"]?.stringValue, "FRIENDS_FAILED")
        let friendsNow = try X.date(root["friendsNow"])
        for (i, row) in (root["friends"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let items = try (r[0].arrayValue ?? []).map { row in
                let object = try #require(row.objectValue)
                return try #require(FeedItem(row: object))
            }
            let got = Self.home.friendsToday(items, now: friendsNow, myDid: r[1].stringValue).map { p -> JSONValue in
                .array([.string(p.did), .string(p.name), .string(p.handle), .string(p.avatar), .string(p.what), .string(p.time), .int(p.count),
                        .int(Int(p.latest))])
            }
            m.check(JSONValue.array(got), r[2], "friendsToday #\(i)")
        }
        for (i, row) in (root["picks"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let challenges = try (r[0].arrayValue ?? []).map { try X.record($0, collection: TrackerCollection.challenge.nsid) }
            // Built as the row has it: an empty rkey stays empty (`RepoRecord`'s reading would take the URI's).
            let parts = try (r[1].arrayValue ?? []).map { row -> ParticipantRef in
                let o = try #require(row.objectValue)
                return RepoRecord(uri: o["uri"]?.stringValue ?? "", rkey: o["rkey"]?.stringValue ?? "",
                                  collection: TrackerCollection.challengeParticipant.nsid, value: o["value"]?.objectValue ?? [:])
            }
            let pick = Self.home.pickChallenge(parts, challengeOf: { u in challenges.first { $0.uri == u } }, lifecycleOf: { v in
                ChallengeLifecycle(rawValue: v.raw["life"]?.stringValue ?? "") ?? .ended
            })
            let got: JSONValue = pick.map { p in
                .array([.int(parts.firstIndex { $0 == p.participation } ?? -1), .string(p.challenge.uri)])
            } ?? .null
            m.check(got, r[2], "pickChallenge #\(i)")
        }
        for (i, row) in (root["dueSoon"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let checkin = CheckinDef(raw: r[0].stringValue.map { ["schedule": .object(["kind": .string($0), "count": 2])] } ?? [:])
            let now = try X.date(r[2])
            var next: SlotState?
            if let n = r[1].arrayValue {
                let state = n[0].stringValue.flatMap(OccurrenceState.init(rawValue:)) ?? .done
                let at = n[2].isNull ? nil : try X.date(n[2])
                next = SlotState(slot: CheckinSlot(checkin: "x", kind: .times, slot: 1, date: n[1].stringValue, at: at, periodStart: ""),
                                 closesAt: now, state: state)
            }
            m.check(HomeModel.dueSoon(checkin, next, now: now, cal: Self.cal), r[3] == .bool(true), "dueSoon #\(i)")
        }
        for row in root["dueSoonExact"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let now = try X.date(r[0])
            let next = SlotState(slot: CheckinSlot(checkin: "x", kind: .times, slot: 1, date: "2026-10-18", at: try X.date(r[1]), periodStart: "2026-10-18"),
                                 closesAt: now, state: .upcoming)
            m.check(HomeModel.dueSoon(CheckinDef(raw: ["schedule": ["kind": "times"]]), next, now: now, cal: Self.cal), r[2] == .bool(true),
                    "dueSoon exact \(r[1])")
        }
        for (i, row) in (root["reminds"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let checkin = CheckinDef(raw: r[0].stringValue.map { ["schedule": .object(["kind": .string($0), "count": 1])] } ?? [:])
            m.check(HomeModel.remindsHere(checkin, CheckinDevice(json: r[1]), live: r[2] == .bool(true)), r[3] == .bool(true), "remindsHere #\(i)")
        }
        for row in root["dates"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            let d = try X.date(r[0])
            m.check(Self.home.greetingFor(d), r[1].stringValue ?? "", "greetingFor \(r[0])")
            m.check(Self.home.partOfDay(d), r[2].stringValue ?? "", "partOfDay \(r[0])")
            m.checkText(Self.enGB.dateLine(d), r[3].stringValue, "dateLine en-GB \(r[0])")
            m.checkText(Self.home.dateLine(d), r[4].stringValue, "dateLine en-US \(r[0])")
            m.check(Self.home.weekdayOf(Self.cal.dayKey(d)), r[5].stringValue ?? "", "weekdayOf \(r[0])")
        }
        for row in root["weekdays"]?.arrayValue ?? [] {
            let r = try #require(row.arrayValue)
            m.check(Self.home.weekdayOf(r[0].stringValue), r[1].stringValue ?? "", "weekdayOf \(r[0])")
        }
        let dates = Dates(cal: Self.cal, locale: X.locale)
        for (i, row) in (root["weekFigure"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let t = try r[0].intValue.map { pool[$0] } ?? X.tracker(r[0])
            let entries = try (r[1].arrayValue ?? []).map { try X.record($0, collection: TrackerCollection.entry.nsid) }
            let now = try X.date(r[3])
            let got = Self.home.weekFigure(t, entries: entries, summary: r[2].stringValue, window: dates.weekWindow(anchor: now, now: now), now: now)
            m.checkText(got, r[4].stringValue, "weekFigure #\(i) \(r[2])")
        }
        for (i, row) in (root["dayWords"]?.arrayValue ?? []).enumerated() {
            let r = try #require(row.arrayValue)
            let t = pool[try #require(r[0].intValue)]
            let entries = try (r[1].arrayValue ?? []).map { try X.record($0, collection: TrackerCollection.entry.nsid) }
            let w = Self.home.dayWords(t, entries: entries, key: try #require(r[2].stringValue))
            m.check(w.map { JSONValue.array([.string($0.text), .bool($0.clock)]) } ?? .null, r[3], "dayWords #\(i) \(t.rkey)")
        }
        m.report("js-home-words")
    }
}
