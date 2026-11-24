import Foundation
import Testing
import TrackerKit

/// 06 §5.17's ShareLog rows (check-sharing, en-GB with NOW_FRIENDS, over the
/// preview account's `dashboards` variant), then every row of
/// `js-sharing-log.json` (en-GB) and `js-sharing-log-de.json` (de-DE).
@Suite struct ShareLogTests {
    typealias X = JSSharingFixture
    typealias F = JSAnalyticsFixture

    let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    let gb = Locale(identifier: "en_GB")
    let links = AppLinks(origin: nil)
    let session = ShareSession(did: "did:plc:preview7harness7fixturez", handle: "alexrivera.bsky.social")

    /// NOW_FRIENDS: 20:20 on Sunday 18 October 2026 in London.
    var nowFriends: Date { cal.make(2026, 9, 18, 20, 20) }

    private func preview() throws -> JSBoardsFixture.Preview {
        try JSBoardsFixture.preview("preview-london-2026-10-18T2020", variant: "dashboards")
    }

    /// `logShareFigure` in `cal`'s zone (London unless one is handed in).
    private func figure(_ t: TrackerRef?, _ entries: [EntryRef], valueScaled: Int? = nil, now: Date, locale: Locale? = nil,
                        in zone: JSCalendar? = nil) -> ShareFigure {
        ShareLog.logShareFigure(t, entries: entries, valueScaled: valueScaled, now: now, locale: locale ?? gb, cal: zone ?? cal)
    }

    private func goal(_ raw: JSONObject) -> Goal { Goal(raw: raw) }

    /// `new URL(link, base).searchParams.get(name)`.
    private func param(_ link: String, _ name: String) -> String? {
        let query = link.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        return FormURLEncoding.decodeForm(query).first { $0.0 == name }?.1
    }

    /// Every string a post carries into Bluesky or its card.
    private func words(_ post: (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String)) -> String {
        [post.message, post.embed?.title, post.embed?.description].compactMap { $0 }.joined(separator: "\n")
    }

    // MARK: goalPeriodWords (06 §5.17)

    @Test func goalPeriodWordsVectors() {
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "month"])) == "this month")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "rolling", "rollingWindowDays": 14])) == "in the last 14 days")
        // No scope, no window.
        #expect(ShareLog.goalPeriodWords(goal(["period": "week"])) == "")
        // Computed.
        #expect(ShareLog.goalPeriodWords(nil) == "")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "day"])) == "today")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "week"])) == "this week")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "rolling"])) == "in the last 7 days")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "year"])) == "")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "all", "period": "week"])) == "")
    }

    @Test func rollingDaysAreNumberOfThemOrSeven() {
        func words(_ days: JSONValue) -> String {
            ShareLog.goalPeriodWords(goal(["scope": "current", "period": "rolling", "rollingWindowDays": days]))
        }
        // Number(x) || 7, written as JS writes a number.
        #expect(words(0) == "in the last 7 days")
        #expect(words(.null) == "in the last 7 days")
        #expect(words("x") == "in the last 7 days")
        #expect(words("14") == "in the last 14 days")
        #expect(words(1.5) == "in the last 1.5 days")
        #expect(words(-3) == "in the last -3 days")
        #expect(words(.array([5])) == "in the last 5 days")
        #expect(words(1e21) == "in the last 1e+21 days")
        // Only the exact words count: JS compares with ===.
        #expect(ShareLog.goalPeriodWords(goal(["scope": "Current", "period": "week"])) == "")
        #expect(ShareLog.goalPeriodWords(goal(["scope": "current", "period": "Week"])) == "")
    }

    // MARK: A summed goal posts its week (06 §5.17, check-sharing)

    @Test func weeklySummedGoalPostsItsWeekNeverTheAllTimeTotal() throws {
        let p = try preview()
        #expect(p.now == nowFriends)
        let run = try p.tracker("Run")
        let f = figure(run, try p.entries("Run"), now: nowFriends)
        #expect(f == ShareFigure(valueText: "14.1 of 20 km", period: "this week", total: false, streak: 0))
        let post = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: f, share: run.tracker.share,
                                                handle: session.handle, ref: session.handle, links: links)
        #expect(post.message == "Run this week: 14.1 of 20 km")
        // The all-time sum appears nowhere.
        #expect(!words(post).contains("163"))
        #expect(post.embed?.description == "14.1 of 20 km this week · Check in once or twice a day. Track anything.")
        #expect(param(post.link, "value") == "14.1 of 20 km this week")
        var reached = f
        reached.valueText = "20.3 of 20 km"
        #expect(ShareText.accountabilityPost(name: "Run", substrate: "number", event: .goal, figure: reached, links: links).message
            == "Hit my goal on Run this week: 20.3 of 20 km.")
    }

    @Test func noWindowIsARunningTotal() throws {
        let p = try preview()
        var run = try p.tracker("Run")
        var g = try #require(run.value["goal"]?.objectValue)
        g["scope"] = nil
        g["period"] = nil
        run.value["goal"] = .object(g)
        let u = figure(run, try p.entries("Run"), now: nowFriends)
        #expect(u.total && u.period.isEmpty)
        #expect(u.valueText.wholeMatch(of: /[\d.,]+ of 20 km/) != nil, "\(u.valueText)")
        let message = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: u, links: links).message
        #expect(message.wholeMatch(of: /Run so far: [\d.,]+ of 20 km/) != nil, "\(message)")
    }

    // MARK: The other figures (06 §5.17)

    @Test func otherFigures() throws {
        let p = try preview()
        let sf = figure(try p.tracker("Stretch"), try p.entries("Stretch"), now: nowFriends)
        #expect(sf.streak > 0 && sf.valueText.isEmpty, "a streak goal carries the streak (\(sf.streak))")
        #expect(ShareText.accountabilityPost(name: "Stretch", substrate: "number", figure: sf, links: links).message
            == "Logged Stretch · \(sf.streak)-day streak")

        let wf = figure(try p.tracker("Weight"), try p.entries("Weight"), now: nowFriends)
        #expect(wf.valueText == "71.4 kg")
        #expect(ShareText.accountabilityPost(name: "Weight", substrate: "number", figure: wf, links: links).message == "Logged Weight: 71.4 kg")

        // A record: that one value, read at the tracker's scale, no window.
        #expect(figure(try p.tracker("Run"), [], valueScaled: 102, now: nowFriends).valueText == "10.2 km")
        #expect(figure(try p.tracker("Run"), [], valueScaled: 102, now: nowFriends).period.isEmpty)
        // A list: no figure.
        #expect(figure(try p.tracker("Garden log"), [], now: nowFriends) == ShareFigure())
    }

    @Test func noDashNoLeagueInTheAccountabilityPost() throws {
        let p = try preview()
        let post = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: figure(try p.tracker("Run"), try p.entries("Run"), now: nowFriends),
                                                links: links)
        #expect(!words(post).contains("\u{2014}"))
        #expect(words(post).range(of: "league", options: .caseInsensitive) == nil)
    }

    // MARK: Time, and the edges (computed from the JS)

    @Test func timeFiguresAreTodaysSecondsUnpadded() throws {
        let p = try preview()
        let reading = try p.tracker("Reading")
        let entries = try p.entries("Reading")
        #expect(figure(reading, entries, now: nowFriends) == ShareFigure(valueText: "1h 6m"))
        // The session just logged stands in for today's total.
        #expect(figure(reading, entries, valueScaled: 3960, now: nowFriends).valueText == "1h 6m")
        #expect(figure(reading, entries, valueScaled: 0, now: nowFriends).valueText == "0m")
        #expect(figure(reading, entries, valueScaled: 59, now: nowFriends).valueText == "59s")
        // Nothing logged today: no figure.
        #expect(figure(reading, entries, now: cal.make(2026, 9, 25, 12)) == ShareFigure())

        // A streak goal counts sessions a day, and keeps its streak beside a value.
        var timed = reading
        timed.value["goal"] = ["type": "streak", "cadence": ["frequency": "daily"]]
        let day = { (d: Int, secs: Int) in
            RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.entry/s\(d)", rkey: "s\(d)", collection: TrackerCollection.entry.nsid,
                       value: ["date": .string("2026-10-\(d)"), "value": .int(secs)])
        }
        let three = [day(16, 600), day(17, 1200), day(18, 1800)]
        #expect(figure(timed, three, now: nowFriends) == ShareFigure(valueText: "30m", streak: 3))
        #expect(figure(timed, three, valueScaled: 7200, now: nowFriends) == ShareFigure(valueText: "2h", streak: 3))
    }

    /// The goal's window, the streak and a time tracker's today are all read
    /// in the one zone handed in, as the JS reads the process's. At 23:30
    /// UTC on 18 October it is the 19th in London and still the 18th in New
    /// York (answers from shareLog.js run with TZ set to each).
    @Test func everyReadingIsInTheOneZoneHandedIn() {
        let london = cal
        let newYork = JSCalendar(timeZone: TimeZone(identifier: "America/New_York") ?? .gmt)
        let now = JSDate.parse("2026-10-18T23:30:00.000Z", cal: cal) ?? Date(timeIntervalSince1970: 0)
        func entry(_ k: String, _ date: String, _ value: Int) -> EntryRef {
            RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.entry/\(k)", rkey: k, collection: TrackerCollection.entry.nsid,
                       value: ["date": .string(date), "value": .int(value)])
        }
        func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.\(substrate)", value: value)
        }
        let reading = tracker("time", "read", ["name": "Reading"])
        let sessions = [entry("a", "2026-10-17", 600), entry("b", "2026-10-18", 2700), entry("c", "2026-10-19", 900)]
        let steps = tracker("number", "steps", ["name": "Steps", "unit": "km", "scale": 1,
                                                "goal": ["type": "reach", "aggregation": "sum", "targetValue": 100, "period": "day", "scope": "current"]])
        let walked = [entry("d", "2026-10-18", 42), entry("e", "2026-10-19", 7)]
        let stretch = tracker("number", "st", ["name": "Stretch", "goal": ["type": "streak"]])
        let stretched = [entry("f", "2026-10-15", 1), entry("g", "2026-10-16", 1), entry("h", "2026-10-17", 1)]

        #expect(figure(reading, sessions, now: now, in: london) == ShareFigure(valueText: "15m"))
        #expect(figure(steps, walked, now: now, in: london) == ShareFigure(valueText: "0.7 of 10 km", period: "today"))
        #expect(figure(stretch, stretched, now: now, in: london) == ShareFigure(streak: 0))

        #expect(figure(reading, sessions, now: now, in: newYork) == ShareFigure(valueText: "45m"))
        #expect(figure(steps, walked, now: now, in: newYork) == ShareFigure(valueText: "4.9 of 10 km", period: "today"))
        #expect(figure(stretch, stretched, now: now, in: newYork) == ShareFigure(streak: 3))
    }

    /// shareLog.js reads `v.unit || ''` and writes `unit ? ' ' + unit : ''`,
    /// so a unit that is a list (truthy, printing as `""`) still writes its
    /// space. Answers from shareLog.js (London, en-GB, 19:20 UTC on 18
    /// October 2026).
    @Test func aUnitThatIsAListStillWritesItsSpace() {
        let now = JSDate.parse("2026-10-18T19:20:00.000Z", cal: cal) ?? Date(timeIntervalSince1970: 0)
        func water(_ extra: JSONObject) -> TrackerRef {
            var value: JSONObject = ["name": "Water"]
            for (k, v) in extra { value[k] = v }
            return RepoRecord(uri: "at://did:plc:a/to.atpota.tracker.number/w", rkey: "w", collection: TrackerCollection.number.nsid, value: value)
        }
        let eight = [RepoRecord(uri: "at://did:plc:a/to.atpota.tracker.entry/x", rkey: "x", collection: TrackerCollection.entry.nsid,
                                value: ["date": "2026-10-18", "value": 8])]
        let list: JSONValue = .array([])
        #expect(figure(water(["unit": list]), eight, now: now).valueText == "8 ")
        #expect(figure(water(["unit": list]), eight, valueScaled: 8, now: now).valueText == "8 ")
        #expect(figure(water(["unit": .array([.null])]), eight, now: now).valueText == "8 ")
        #expect(figure(water(["unit": list, "goal": ["type": "reach", "aggregation": "mean", "targetValue": 5]]), [], now: now).valueText == "0  avg")
        #expect(figure(water(["unit": .array([""]), "goal": ["type": "reach", "aggregation": "sum", "targetValue": 5, "period": "week", "scope": "current"]]),
                       eight, now: now) == ShareFigure(valueText: "8 of 5 ", period: "this week"))
        #expect(figure(water(["unit": list, "goal": ["type": "limit", "targetValue": 5]]), eight, now: now).valueText == "8 ")
        // A falsy unit writes none.
        #expect(figure(water(["unit": ""]), eight, now: now).valueText == "8")
        #expect(figure(water(["unit": 0]), eight, now: now).valueText == "8")
    }

    @Test func noTrackerHasNoFigure() {
        #expect(figure(nil, [], now: nowFriends) == ShareFigure())
        #expect(figure(nil, [], valueScaled: 102, now: nowFriends) == ShareFigure())
    }

    @Test func numbersAreWrittenInTheLocaleHandedIn() throws {
        let p = try preview()
        let de = Locale(identifier: "de_DE")
        #expect(figure(try p.tracker("Run"), try p.entries("Run"), now: nowFriends, locale: de).valueText == "14,1 of 20 km")
        #expect(figure(try p.tracker("Water"), [], valueScaled: 1234567, now: nowFriends, locale: de).valueText == "1.234.567 glasses")
        #expect(figure(try p.tracker("Water"), [], valueScaled: 1234567, now: nowFriends).valueText == "1,234,567 glasses")
    }

    // MARK: Every row of the JS's own answers

    @Test func everyRowMatchesTheJS() throws {
        for (name, locale) in [("js-sharing-log", gb), ("js-sharing-log-de", Locale(identifier: "de_DE"))] {
            let rows = try compare(name, locale: locale)
            rows.report(name)
            X.note(name, rows)
        }
    }

    private func compare(_ name: String, locale: Locale) throws -> Mismatches {
        let root = try X.load(name)
        let p = try preview()
        let source = try F.object(root["preview"])
        #expect(source["file"]?.stringValue == "preview-london-2026-10-18T2020" && source["variant"]?.stringValue == "dashboards")
        let trackers = root["trackers"]?.objectValue ?? [:]
        let sets = root["entrySets"]?.objectValue ?? [:]
        var rows = Mismatches()

        for value in root["goalPeriodWords"]?.arrayValue ?? [] {
            let row = try F.object(value)
            let label = "goalPeriodWords(\(X.text(row["goal"] ?? .null)))"
            rows.checkText(ShareLog.goalPeriodWords(row["goal"]?.objectValue.map(Goal.init(raw:))), row["result"]?.stringValue, label)
        }

        for value in root["logShareFigure"]?.arrayValue ?? [] {
            let row = try F.object(value)
            let label = "logShareFigure(\(X.text(row["tracker"] ?? .null)), \(X.text(row["entries"] ?? .null)), "
                + "valueScaled \(X.text(row["valueScaled"] ?? .null)), \(row["now"]?.stringValue ?? "?"))"
            let tracker: TrackerRef?
            switch row["tracker"] {
            case .string(let key)?:
                tracker = try JSBoardsFixture.tracker(trackers[key])
            case .object(let ref)?:
                let uri = try #require(ref["preview"]?.stringValue)
                guard let found = p.trackers.first(where: { $0.uri == uri }) else {
                    Issue.record("\(label): no such preview tracker")
                    continue
                }
                tracker = found
            default:
                tracker = nil
            }
            let entries: [EntryRef]
            switch row["entries"] {
            case .string(let key)?:
                let values = try #require(sets[key]?.arrayValue, "\(label): no entry set \(key)")
                entries = values.enumerated().map { k, v in
                    RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.entry/\(key)e\(k)", rkey: "\(key)e\(k)",
                               collection: TrackerCollection.entry.nsid, value: v.objectValue ?? [:])
                }
            case .object(let ref)?:
                entries = p.entriesByTracker[try #require(ref["preview"]?.stringValue)] ?? []
            default:
                entries = []
            }
            let valueScaled = try row["valueScaled"].map { try #require($0.intValue, "\(label): valueScaled is no whole number") }
            let now = try #require(JSDate.parse(row["now"]?.stringValue, cal: cal), "\(label): no moment")
            let want = try F.object(row["result"])
            let got = figure(tracker, entries, valueScaled: valueScaled, now: now, locale: locale)
            rows.checkText(got.valueText, want["valueText"]?.stringValue, label + " valueText")
            rows.checkText(got.period, want["period"]?.stringValue, label + " period")
            rows.check(got.total, want["total"]?.boolValue ?? !got.total, label + " total")
            rows.check(got.streak, want["streak"]?.intValue ?? -1, label + " streak")
        }
        return rows
    }
}
