import Foundation
import Testing
@testable import TrackerKit

/// `Readings` (04 §2.11, §3.6): the two number voices of 04 §2.11.1,
/// `fmtReal` (and its locale-only static, which `ChartFormat` reads) and
/// `fmtShort`, with the web's answers in en-US and de-DE
/// (`js-projects-numbers*.json`); then the readers, with 04 §5.11's vectors
/// (check-tracker-models' "readings" group over its account, and the rows
/// the spec generated) and the web's answers for the bench, drawn accounts
/// in two zones, feed rows and typed figures (`js-readings-*.json`).
@Suite struct ReadingsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSProjectsFixture
    private typealias R = JSReadingsFixture
    private static let readings = Readings(cal: X.london, locale: Locale(identifier: "en_US"))

    // MARK: - 04 §5.11: the number voices

    @Test func fmtRealOfNothing() {
        #expect(Self.readings.fmtReal(nil) == "" && Readings.fmtReal(nil, locale: Self.readings.locale) == "")
        // `fmtReal('x')`: Number('x') is NaN.
        #expect(Self.readings.fmtReal(.nan) == "")
        #expect(Self.readings.fmtReal(.infinity, scale: 1) == "" && Self.readings.fmtShort(-.infinity) == "")
        #expect(Self.readings.fmtShort(nil, scale: 2) == "")
    }

    @Test(arguments: [
        (14.1, 1, "14.1", "14.1"), (20, 1, "20.0", "20"), (5.9, 1, "5.9", "5.9"), (1250, 0, "1,250", "1,250"),
        (0.1 + 0.2, 1, "0.3", "0.3"), (71.4, 2, "71.40", "71.4"), (2.345, 2, "2.35", "2.35"), (1.005, 2, "1.00", "1"),
        (19.999, 1, "20.0", "20"), (1234.5, 1, "1234.5", "1234.5"), (7, 3, "7.000", "7"), (7, 4, "7.000", "7"),
    ] as [(Double, Int, String, String)])
    func theTwoVoices(n: Double, scale: Int, real: String, short: String) {
        #expect(Self.readings.fmtReal(n, scale: scale) == real)
        #expect(Readings.fmtReal(n, scale: scale, locale: Self.readings.locale) == real)
        #expect(Self.readings.fmtShort(n, scale: scale) == short)
    }

    /// The defaults are scale 0: `formatNum`, which groups.
    @Test func theDefaultScaleIsZero() {
        #expect(Self.readings.fmtReal(1234.5) == "1,234.5" && Self.readings.fmtShort(1234.5) == "1,234.5")
        #expect(Self.readings.fmtReal(-0.04, scale: 1) == "-0.0" && Self.readings.fmtShort(-0.04, scale: 1) == "-0")
        // (-0).toFixed(1) is "0.0": no sign (a week's mean rounds to -0).
        #expect(Self.readings.fmtReal(-0.0, scale: 1) == "0.0" && Self.readings.fmtShort(-0.0, scale: 1) == "0")
    }

    // MARK: - The number voices: the web's answers

    @Test func theWebsAnswersInEnUS() throws {
        let fixture = try X.load("js-projects-numbers")
        var m = Mismatches()
        for row in try F.lists(fixture["cases"]) {
            let n = try F.num(row[0])
            let scale = try F.int(row[1])
            m.checkText(Self.readings.fmtReal(n, scale: scale), try F.string(row[2]), "fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Readings.fmtReal(n, scale: scale, locale: Self.readings.locale), try F.string(row[2]),
                        "static fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Self.readings.fmtShort(n, scale: scale), try F.string(row[3]), "fmtShort(\(F.text(n)), \(scale))")
        }
        m.report("readings.js number voices, en-US")
        X.note("readings.js number voices, en-US", m)
    }

    /// In de-DE, where the full stop groups, 00 I-28's fix shows: the JS
    /// strips the zeros of `1.250` (a thousand two hundred and fifty) to
    /// `1.25`; the port strips a `toFixed` figure only, so its `fmtShort` is
    /// then its `fmtReal`. Every other answer is the JS's.
    @Test func theWebsAnswersInDeDE() throws {
        let fixture = try X.load("js-projects-numbers-de")
        let readings = Readings(cal: X.london, locale: Locale(identifier: "de_DE"))
        var m = Mismatches()
        var fixed = 0
        for row in try F.lists(fixture["cases"]) {
            let n = try F.num(row[0])
            let scale = try F.int(row[1])
            let real = try F.string(row[2])
            var short = try F.string(row[3])
            m.checkText(readings.fmtReal(n, scale: scale), real, "fmtReal(\(F.text(n)), \(scale))")
            m.checkText(Readings.fmtReal(n, scale: scale, locale: readings.locale), real, "static fmtReal(\(F.text(n)), \(scale))")
            if scale <= 0, short != real {
                fixed += 1
                short = real
            }
            m.checkText(readings.fmtShort(n, scale: scale), short, "fmtShort(\(F.text(n)), \(scale))")
        }
        m.report("readings.js number voices, de-DE")
        X.note("readings.js number voices, de-DE", m)
        #expect(fixed > 0, "the fixture no longer holds a figure that I-28's fix changes")
    }

    // MARK: - The bench (check-tracker-models' account, 04 §5.11)

    /// check-tracker-models' account, its NOW (Saturday 19 September 2026,
    /// 14:32 London) and its `day(n)`.
    private struct Bench {
        let trackers: [TrackerRef]
        let entries: [String: [EntryRef]]
        let now: Date
        var ctx: ProjectContext { ProjectContext(trackers: trackers, entriesByTracker: entries) }

        init() throws {
            (trackers, entries, now) = try X.models()
        }

        func callAsFunction(_ rkey: String) throws -> TrackerRef {
            try #require(trackers.first { $0.rkey == rkey }, "no tracker \(rkey)")
        }

        func e(_ rkey: String) throws -> [EntryRef] {
            entries[try self(rkey).uri] ?? []
        }

        func day(_ n: Int) -> String {
            X.london.dayKey(X.london.addingDays(n, to: now))
        }

        /// A tracker of the test account, as the bench's `tracker()` makes one.
        static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
            JSKeptPageFixture.tracker(substrate, rkey, value)
        }

        /// An entry of `t` on `date` holding `value`.
        static func entry(_ t: TrackerRef, _ rkey: String, _ date: String, _ value: JSONValue) -> EntryRef {
            JSKeptPageFixture.entry(t, rkey: rkey, ["date": .string(date), "value": value])
        }
    }

    @Test func theReadingUnderEachTrackersName() throws {
        let b = try Bench()
        let pins: [(String, String)] = [
            ("reading", "2h 06m this week"), ("garden", "2 notes this week"), ("strength", "2 sessions this week"),
            ("darts", "3 played · 1 won"), ("kitchen", "3 of 4 steps"), ("water", "3 of 8 today"), ("floss", "1 of 1 done today"),
            ("mood", "good · 4"), ("posts", "4 today · auto"), ("weight", "71.2 kg this week"), ("sleep", "6.2 h today"),
        ]
        // The kitchen's fourth step links to Water, whose goal is met at NOW.
        #expect(GoalEngine(cal: X.london).deriveGoalStatus(try b("water"), entries: try b.e("water"), now: b.now).met == true)
        for (rkey, want) in pins {
            #expect(Self.readings.trackerReading(try b(rkey), entries: try b.e(rkey), now: b.now, ctx: b.ctx) == want, "\(rkey)")
        }
    }

    @Test func noReadingSpeaksMultitrack() throws {
        let b = try Bench()
        for t in b.trackers {
            let fresh = Self.readings.trackerReading(t, entries: b.entries[t.uri] ?? [], now: b.now, ctx: b.ctx)
            let words = fresh.split(whereSeparator: { !$0.isLetter }).map(String.init)
            #expect(!fresh.contains("\u{2014}") && !words.contains("wk") && !words.contains("sess"), "\(t.rkey): \(fresh)")
            for n in 0..<7 {
                let total = Self.readings.runningTotal(t, entries: b.entries[t.uri] ?? [], date: b.day(n - 5), now: b.now, ctx: b.ctx)
                #expect(!total.text.contains("\u{2014}"), "\(t.rkey): \(total.text)")
            }
        }
    }

    /// Without the trackers a linked step reads not done, and each reader
    /// warns once, under its own name.
    @Test func withoutTheTrackersEachReaderWarnsOnce() throws {
        let b = try Bench()
        let kitchen = try b("kitchen")
        let lines = X.Lines()
        let readings = Readings(cal: X.london, locale: R.enUS, log: lines.sink)
        let bare = [readings.trackerReading(kitchen, entries: [], now: b.now, ctx: nil),
                    readings.runningTotal(kitchen, entries: [], date: b.day(0), now: b.now, ctx: nil).text,
                    readings.soloFigure(kitchen, entries: [], now: b.now, liveSeconds: 0, ctx: nil)?.fig]
        #expect(bare == ["2 of 4 steps", "2 of 4 steps", "2 of 4"])
        let callers = ["readings.trackerReading", "readings.runningTotal", "readings.soloFigure"]
        #expect(lines.all.count == 3)
        for (line, caller) in zip(lines.all, callers) {
            #expect(line.hasPrefix("warning: \(caller):"), "\(line)")
        }
        // Once each: a second read says nothing more.
        _ = readings.trackerReading(kitchen, entries: [], now: b.now, ctx: nil)
        _ = readings.soloFigure(kitchen, entries: [], now: b.now, ctx: nil)
        #expect(lines.all.count == 3)
        // With the context, nothing is said.
        let quiet = X.Lines()
        _ = Readings(cal: X.london, locale: R.enUS, log: quiet.sink).trackerReading(kitchen, entries: [], now: b.now, ctx: b.ctx)
        #expect(quiet.all.isEmpty)
    }

    /// One `ProjectModel` shared: a reader made from it warns as the app's
    /// one model does.
    @Test func aSharedProjectModelWarnsOnceForEveryReader() throws {
        let b = try Bench()
        let lines = X.Lines()
        let model = ProjectModel(cal: X.london, log: lines.sink)
        _ = Readings(project: model, locale: R.enUS).trackerReading(try b("kitchen"), entries: [], now: b.now, ctx: nil)
        _ = Readings(project: model, locale: R.enUS).trackerReading(try b("kitchen"), entries: [], now: b.now, ctx: nil)
        _ = model.projectSteps(try b("kitchen"), ctx: nil, where: "readings.trackerReading", now: b.now)
        #expect(lines.all.count == 1)
    }

    @Test func aProjectOfLinkedStepsReadsCompleteWhenTheirGoalsAre() throws {
        let b = try Bench()
        let full = Bench.tracker("project", "all-linked", ["name": "All linked", "milestones": [["id": "a", "title": "A", "trackerUri": .string(try b("water").uri)]]])
        #expect(Self.readings.soloFigure(full, entries: [], now: b.now, liveSeconds: 0, ctx: b.ctx) == SoloFigure(fig: "1 of 1", sub: "steps"))
    }

    @Test func nothingAnsweredYet() throws {
        let b = try Bench()
        #expect(Self.readings.trackerReading(try b("mood"), entries: [], now: b.now, ctx: nil) == "Not rated today")
        #expect(Self.readings.trackerReading(try b("old"), entries: [], now: b.now, ctx: nil) == "0 this week")
        // A daily streak with nothing answered reads out of what it asks, never "0 of 0".
        #expect(Self.readings.trackerReading(try b("floss"), entries: [], now: b.now, ctx: nil) == "0 of 1 done today")
        let flossOpen = Bench.tracker("number", "floss-open", ["name": "Floss open", "inputMethod": "toggle", "scale": 0])
        #expect(Self.readings.trackerReading(flossOpen, entries: [], now: b.now, ctx: nil) == "Not done yet today")
    }

    /// 04 §5.11's generated rows: a yes/no out of the days answered, and a
    /// weekly streak out of the times it asks.
    @Test func aToggleCountsOutOfWhatItAsks() throws {
        let b = try Bench()
        let r = Self.readings
        let flossOpen = Bench.tracker("number", "floss-open", ["name": "Floss open", "inputMethod": "toggle", "scale": 0])
        #expect(r.trackerReading(flossOpen, entries: [Bench.entry(flossOpen, "f0", b.day(0), 0)], now: b.now, ctx: nil) == "0 of 1 done today")
        #expect(r.trackerReading(flossOpen, entries: [Bench.entry(flossOpen, "f1", b.day(0), 1)], now: b.now, ctx: nil) == "1 of 1 done today")
        #expect(r.trackerReading(flossOpen, entries: try b.e("floss"), now: b.now, ctx: nil) == "1 of 1 done today")
        var connected = flossOpen
        connected.value["connection"] = ["collection": "app.bsky.feed.post"]
        #expect(r.trackerReading(connected, entries: [], now: b.now, ctx: nil) == "Not done yet today · auto")

        let gym = Bench.tracker("number", "gym", ["name": "Gym", "inputMethod": "toggle", "scale": 0,
                                                  "goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]])
        #expect(r.trackerReading(gym, entries: [], now: b.now, ctx: nil) == "0 of 3 done this week")
        #expect(r.trackerReading(gym, entries: [Bench.entry(gym, "g0", b.day(0), 1)], now: b.now, ctx: nil) == "1 of 3 done this week")
        // Wednesday to Saturday: more than asked, so no "of".
        let four = (-3...0).map { Bench.entry(gym, "g\($0 + 10)", b.day($0), 1) }
        #expect(r.trackerReading(gym, entries: four, now: b.now, ctx: nil) == "4 done this week")
        #expect(r.trackerReading(gym, entries: [Bench.entry(gym, "gy", b.day(-1), 0)], now: b.now, ctx: nil) == "0 of 3 done this week")
    }

    @Test func aPeriodsRunningTotal() throws {
        let b = try Bench()
        let r = Self.readings
        let total = { (rkey: String, n: Int) throws in r.runningTotal(try b(rkey), entries: try b.e(rkey), date: b.day(n), now: b.now, ctx: b.ctx) }
        #expect(try total("water", 0).text == "3 of 8 today")
        #expect(try total("water", -2).text == "8 of 8 that day")
        #expect(try total("run", -2).text == "14.1 of 20 this week")
        #expect(try total("run", -9).text == "7.5 of 20 that week")
        #expect(try total("strength", -2).text == "2 rows that day")
        #expect(try total("reading", 0).text == "1h 31m today")
        #expect(try total("water", 0).cadence == "day" && total("run", 0).cadence == "week")
        // A project's steps count its linked one, on every day of the week.
        for n in -5...1 { #expect(try total("kitchen", n).text == "3 of 4 steps") }
        // A rating has no running figure; "" is the day of now.
        #expect(try total("mood", 0) == RunningTotal(text: "", cadence: "day"))
        #expect(r.runningTotal(try b("water"), entries: try b.e("water"), date: "", now: b.now, ctx: nil).text == "3 of 8 today")
        // A key that is no day is an Invalid Date: nothing is in its period.
        #expect(r.runningTotal(try b("water"), entries: try b.e("water"), date: "garbage", now: b.now, ctx: nil).text == "0 of 8 that day")
    }

    @Test func oneEntryInWords() throws {
        let b = try Bench()
        var item = FeedItem(id: "s")
        item.substrate = "time"
        item.value = 3960
        #expect(Self.readings.entryText(try b("reading"), item: item) == "1h 06m")
    }

    @Test func aPagesHeadFigure() throws {
        let b = try Bench()
        let r = Self.readings
        let solo = { (rkey: String) throws in r.soloFigure(try b(rkey), entries: try b.e(rkey), now: b.now, liveSeconds: 0, ctx: b.ctx) }
        #expect(try solo("reading") == SoloFigure(fig: "1h 31m", sub: "today"))
        // Generated (04 §5.11): run's reach counts all time (no scope).
        #expect(try solo("run") == SoloFigure(fig: "26.8 of 20", sub: "km this week"))
        #expect(try solo("water") == SoloFigure(fig: "19 of 8", sub: "gl today"))
        #expect(try solo("coffee") == SoloFigure(fig: "1 of 2", sub: "today"))
        #expect(try solo("sleep") == SoloFigure(fig: "6.2", sub: "h"))
        #expect(try solo("weight") == nil)
        // The week of NOW, which needs `now` handed to the goal engine.
        var runWeek = try b("run")
        runWeek.value["goal"] = ["type": "reach", "basis": "value", "aggregation": "sum", "targetValue": 200,
                                 "cadence": ["frequency": "weekly"], "period": "week", "scope": "current"]
        #expect(r.soloFigure(runWeek, entries: try b.e("run"), now: b.now, ctx: nil) == SoloFigure(fig: "14.1 of 20", sub: "km this week"))
        // A running clock counts toward today; a negative one does not, NaN reads nothing.
        #expect(r.soloFigure(try b("reading"), entries: try b.e("reading"), now: b.now, liveSeconds: 600, ctx: nil)?.fig == "1h 41m")
        #expect(r.soloFigure(try b("reading"), entries: try b.e("reading"), now: b.now, liveSeconds: -30, ctx: nil)?.fig == "1h 31m")
        #expect(r.soloFigure(try b("reading"), entries: try b.e("reading"), now: b.now, liveSeconds: .nan, ctx: nil) == nil)
        #expect(r.soloFigure(try b("reading"), entries: [], now: b.now, liveSeconds: 0, ctx: nil) == nil)
    }

    @Test func oneNumberEntrysFigure() throws {
        let b = try Bench()
        let r = Self.readings
        #expect(r.figureFor(try b("floss"), entry: try b.e("floss")[0]) == "Done")
        #expect(r.figureFor(try b("floss"), entry: try b.e("floss")[1]) == "Not done")
        #expect(r.figureFor(try b("mood"), entry: try b.e("mood")[1]) == "good · 4")
        #expect(r.figureFor(try b("run"), entry: try b.e("run")[2]) == "8.0 km")
        #expect(r.figureFor(try b("floss"), entry: nil) == "Not done")
    }

    @Test func theQuickInput() throws {
        let b = try Bench()
        var weight = try b("weight")
        weight.value["inputMethod"] = "timer"
        #expect(Readings.quickInputFor(weight, healthDevice: nil) == .value)
        #expect(Readings.quickInputFor(nil, healthDevice: nil) == nil)
        #expect(Readings.quickInputFor(try b("posts"), healthDevice: nil) == nil)
        #expect(Readings.quickInputFor(try b("old"), healthDevice: nil) == nil)
        #expect(Readings.quickInputFor(try b("reading"), healthDevice: nil) == nil)
        #expect(Readings.quickInputFor(try b("mood"), healthDevice: nil) == .rating)
        // An input this app does not know is an amount.
        weight.value["inputMethod"] = "clock"
        #expect(Readings.quickInputFor(weight, healthDevice: nil) == .value)
    }

    /// `inputMethodOf(t) || 'value'` compared with `===`: a truthy
    /// `inputMethod` that is no string equals no input method, so the
    /// tracker reads as an amount wherever the JS's does, though its
    /// `String()` spells one (a sum reach of 8 a day, labels a to e, 3 logged
    /// today). Each answer measured with Node.
    @Test(arguments: [JSONValue.array(["toggle"]), .array(["counter"]), .array(["rating"]), .int(5), .object([:])])
    func anInputMethodThatIsNoStringIsNoInputMethod(_ input: JSONValue) throws {
        let b = try Bench()
        let r = Self.readings
        let t = Bench.tracker("number", "listed", ["name": "A", "inputMethod": input, "scale": 0,
                                                   "rating": ["min": 1, "max": 5, "labels": ["a", "b", "c", "d", "e"]],
                                                   "goal": ["type": "reach", "aggregation": "sum", "targetValue": 8, "cadence": ["frequency": "daily"]]])
        let es = [Bench.entry(t, "l1", b.day(0), 3)]
        var item = FeedItem(id: "l1")
        item.substrate = "number"
        item.value = 3
        #expect(r.trackerReading(t, entries: es, now: b.now, ctx: nil) == "3 of 8")
        #expect(r.runningTotal(t, entries: es, date: "", now: b.now, ctx: nil) == RunningTotal(text: "3 of 8 today", cadence: "day"))
        #expect(r.soloFigure(t, entries: es, now: b.now, ctx: nil) == SoloFigure(fig: "3 of 8", sub: "so far today"))
        #expect(r.figureFor(t, entry: es[0]) == "3")
        #expect(r.entryText(t, item: item) == "3")
        // The JS hands the value on (`["toggle"]`), which the port reads `.value`.
        #expect(Readings.quickInputFor(t, healthDevice: nil) == .value)
        #expect(r.pickerBounds(t, entries: es, now: b.now, healthDevice: nil)
            == PickerBounds(input: .value, value: 3, logged: true, min: 0, max: 15, step: 1, target: 8, scale: 0))
        #expect(r.numberWrite(t, entries: es, value: 5, now: b.now) == NumberWrite(value: 2, op: .add))
    }

    /// `labels[i] || ''`: a label that is truthy is there, whatever its
    /// `String()` spells (`${word} · `), and one that is falsy is not. A
    /// rating of 1 today, from 1 to 5; each answer measured with Node.
    @Test(arguments: [
        (JSONValue.array([.array([]), "flat", "okay"]), " · 1"), (.array([.array([.null])]), " · 1"), (.array([.array([""])]), " · 1"),
        (.array([.array(["okay"])]), "okay · 1"), (.array([.object([:])]), "[object Object] · 1"), (.array([0, "x"]), "1"),
        (.array(["", "x"]), "1"), (.array([.null, "x"]), "1"), (.array(["low", "x"]), "low · 1"),
    ] as [(JSONValue, String)])
    func aRatingsLabelByItsTruthiness(_ labels: JSONValue, _ want: String) throws {
        let b = try Bench()
        let r = Self.readings
        let t = Bench.tracker("number", "mood-labels", ["name": "Mood", "inputMethod": "rating", "scale": 0,
                                                        "rating": ["min": 1, "max": 5, "labels": labels]])
        let es = [Bench.entry(t, "m1", b.day(0), 1)]
        var item = FeedItem(id: "m1")
        item.substrate = "number"
        item.value = 1
        #expect(r.trackerReading(t, entries: es, now: b.now, ctx: nil) == want)
        #expect(r.figureFor(t, entry: es[0]) == want)
        #expect(r.entryText(t, item: item) == want)
    }

    /// A PDS does not check this app's lexicon, so a day can hold 1e308.
    /// The write and the span are the JS's doubles (Node: `{ value: -1e+308,
    /// op: 'add' }`, `max` 1.5e+308, `step` 1.5e+306); `storedValue` is the
    /// `Int64` the store takes, nil where there is none, never a trap.
    @Test func aWritePastWhatAnInt64HoldsIsNoStoredValue() throws {
        let b = try Bench()
        let r = Self.readings
        let big = Bench.tracker("number", "big", ["name": "B", "inputMethod": "value", "scale": 0,
                                                  "goal": ["type": "reach", "aggregation": "sum", "targetValue": 8]])
        let es = [Bench.entry(big, "b1", b.day(0), .double(1e308))]
        let write = r.numberWrite(big, entries: es, value: 5, now: b.now)
        #expect(write == NumberWrite(value: -1e308, op: .add))
        #expect(write.storedValue == nil)
        let span = try #require(r.pickerBounds(big, entries: es, now: b.now, healthDevice: nil))
        #expect(span.max == 1.5e308 && span.step == 1.5e306 && span.value == 1e308)
        #expect(Int(exactly: span.max) == nil)

        #expect(r.numberWrite(try b("water"), entries: try b.e("water"), value: 5, now: b.now).storedValue == 2)
        #expect(NumberWrite(value: -0.0, op: .set).storedValue == 0)
        #expect(NumberWrite(value: 2.5, op: .set).storedValue == nil)
        #expect(NumberWrite(value: .nan, op: .set).storedValue == nil && NumberWrite(value: .infinity, op: .add).storedValue == nil)
        // 2^63 is the first double past Int64.max; the one below it is held.
        #expect(NumberWrite(value: 9_223_372_036_854_775_808, op: .set).storedValue == nil)
        #expect(NumberWrite(value: 9_223_372_036_854_774_784, op: .set).storedValue == 9_223_372_036_854_774_784)
        #expect(NumberWrite(value: -9_223_372_036_854_775_808, op: .add).storedValue == .min)
    }

    /// 00 C-8: a tracker whose Apple Health link lives only on this device
    /// logs itself, so it takes no one-tap input and no picker.
    @Test func aTrackerAppleHealthFillsInTakesNoQuickInput() throws {
        let b = try Bench()
        let mood = try b("mood")
        let link: JSONObject = ["metric": "stateOfMind", "direction": "read", "linkedAt": "2026-09-12T08:00:00.000Z"]
        let device = HealthDeviceState(trackers: [mood.uri: HealthDeviceEntry(syncHere: true, metric: "stateOfMind", localLink: link)])
        #expect(Readings.quickInputFor(mood, healthDevice: nil) == .rating)
        #expect(Readings.quickInputFor(mood, healthDevice: device) == nil)
        #expect(Self.readings.pickerBounds(mood, entries: try b.e("mood"), now: b.now, healthDevice: device) == nil)
        #expect(Self.readings.pickerBounds(mood, entries: try b.e("mood"), now: b.now, healthDevice: nil) != nil)
        // Another tracker's entry on the device changes nothing here.
        let other = HealthDeviceState(trackers: [try b("water").uri: HealthDeviceEntry(syncHere: true, localLink: link)])
        #expect(Readings.quickInputFor(mood, healthDevice: other) == .rating)
    }

    @Test func theAmountPickersSpan() throws {
        let b = try Bench()
        let r = Self.readings
        let bounds = { (rkey: String, ceiling: Double) throws in
            try #require(r.pickerBounds(try b(rkey), entries: try b.e(rkey), ceiling: ceiling, now: b.now, healthDevice: nil))
        }
        let water = try bounds("water", 0)
        #expect(water.target == 8 && water.value == 3 && water.logged && water.step == 1)
        let run = try bounds("run", 0)
        #expect(run.target == 29 && run.min == 0 && run.max == 150 && run.step == 2 && !run.logged)
        #expect(try bounds("run", 500).max == 500)
        // Never past a guardrail.
        #expect(try bounds("weight", 5000).max == 1200)
        #expect(try bounds("weight", 0).min == 400 && !bounds("weight", 0).logged)
        #expect(try bounds("mood", 0) == PickerBounds(input: .rating, value: 4, logged: true, min: 1, max: 5, step: 1, target: nil, scale: 0))
        #expect(r.pickerBounds(try b("posts"), entries: try b.e("posts"), now: b.now, healthDevice: nil) == nil)
    }

    /// The rules the bench never meets, each answer measured with Node.
    @Test func theSmallerRules() throws {
        let b = try Bench()
        let r = Self.readings
        // The span is Math.ceil of 1.5 × its base, not a rounding: a best day
        // of 20.2 (stored) spans to 31.
        let amount = Bench.tracker("number", "amount", ["name": "Amount", "inputMethod": "value", "scale": 0])
        let span = r.pickerBounds(amount, entries: [Bench.entry(amount, "a1", "2026-09-18", 20.2)], now: b.now, healthDevice: nil)
        #expect(span == PickerBounds(input: .value, value: 0, logged: false, min: 0, max: 31, step: 1, target: nil, scale: 0))

        // A month runs from its 1st to its last day (new Date(y, m + 1, 0)).
        let monthly = Bench.tracker("number", "monthly", ["name": "M", "inputMethod": "toggle", "scale": 0,
                                                          "goal": ["type": "streak", "cadence": ["frequency": "monthly"]]])
        let days = ["2026-08-31", "2026-09-01", "2026-09-30", "2026-10-01"].enumerated().map { Bench.entry(monthly, "m\($0.offset)", $0.element, 1) }
        #expect(r.runningTotal(monthly, entries: days, date: "2026-09-19", now: b.now, ctx: nil) == RunningTotal(text: "2 of 2 done this month", cadence: "month"))
        #expect(r.runningTotal(monthly, entries: days, date: "2026-10-01", now: b.now, ctx: nil).text == "1 of 1 done that month")
        #expect(r.trackerReading(monthly, entries: days, now: b.now, ctx: nil) == "2 done this month")

        // A key that is no day has the year NaN: a yearly period from NaN-01-01 to NaN-12-31.
        let yearly = Bench.tracker("number", "yearly", ["name": "Y", "inputMethod": "value", "scale": 0,
                                                        "goal": ["type": "reach", "aggregation": "sum", "targetValue": 10, "cadence": ["frequency": "yearly"]]])
        let odd = [Bench.entry(yearly, "y1", "NaN-06-01", 4), Bench.entry(yearly, "y2", "2026-06-01", 3)]
        #expect(r.runningTotal(yearly, entries: odd, date: "garbage", now: b.now, ctx: nil) == RunningTotal(text: "4 of 10 that year", cadence: "year"))
        #expect(r.runningTotal(yearly, entries: odd, date: "2026-02-03", now: b.now, ctx: nil).text == "3 of 10 this year")

        // A week's mean rounds half toward +infinity (Math.round): -0.25 is -0.2.
        let scaled = Bench.tracker("number", "scaled", ["name": "N", "inputMethod": "value", "scale": 2, "unit": "kg"])
        let week = r.dates.weekWindow(anchor: b.now, now: b.now)
        #expect(r.weekNumberFigures(scaled, entries: [Bench.entry(scaled, "s1", b.day(0), -25)], window: week, now: b.now)
            == WeekNumberFigures(kept: nil, short: nil, days: 6, total: "-0.25 kg", best: "-0.25 kg", mean: "-0.2 kg", unit: "kg"))

        // One entry this week: the singular words.
        for (substrate, sub) in [("list", "note this week"), ("dataset", "row this week"), ("game", "played this week")] {
            let one = Bench.tracker(substrate, "one-\(substrate)", ["name": "One"])
            #expect(r.soloFigure(one, entries: [Bench.entry(one, "o-\(substrate)", b.day(0), 1)], now: b.now, ctx: nil) == SoloFigure(fig: "1", sub: sub))
        }

        // ` · auto` is a number tracker's only: a list that names a collection reads none.
        var garden = try b("garden")
        garden.value["connection"] = ["collection": "app.bsky.feed.post"]
        #expect(r.trackerReading(garden, entries: try b.e("garden"), now: b.now, ctx: nil) == "2 notes this week")

        // A latest reading's head is today's, whatever its cadence.
        let latest = Bench.tracker("number", "latest", ["name": "L", "inputMethod": "value", "scale": 0, "unit": "kg",
                                                        "goal": ["type": "reach", "aggregation": "latest", "targetValue": 70, "cadence": ["frequency": "weekly"]]])
        #expect(r.soloFigure(latest, entries: [Bench.entry(latest, "l1", b.day(0), 50)], now: b.now, ctx: nil) == SoloFigure(fig: "50 of 70", sub: "kg today"))
    }

    @Test func aTypedFigureIsKeptExactly() {
        #expect(Readings.typedStored("5.25 km", scale: 2) == 525)
        #expect(Readings.typedStored("", scale: 1) == nil && Readings.typedStored("abc", scale: 0) == nil)
        // parseFloat: the longest prefix that is a number.
        #expect(Readings.typedStored("1.2.3", scale: 0) == 1 && Readings.typedStored("1.2.3", scale: 1) == 12)
        #expect(Readings.typedStored("12e", scale: 0) == 12 && Readings.typedStored("1e3", scale: 0) == 1000)
        #expect(Readings.typedStored("-", scale: 0) == nil && Readings.typedStored(nil, scale: 0) == nil)
        #expect(Readings.typedStored(".5", scale: 1) == 5 && Readings.typedStored("5.", scale: 0) == 5 && Readings.typedStored(".", scale: 0) == nil)
        #expect(Readings.typedStored("1e400", scale: 0) == nil)
        // Past what an Int holds: nil (the JS writes 1e300).
        #expect(Readings.typedStored("1e300", scale: 0) == nil)
        #expect(Readings.parseFloat("+-1").isNaN && Readings.parseFloat("1-2") == 1 && Readings.parseFloat("1e+") == 1)
        #expect(Readings.parseFloat("-.5e-3") == -0.0005 && Readings.parseFloat("e5").isNaN)
    }

    @Test func theNextCeilingAndTheWrite() throws {
        #expect(Readings.nextCeiling(900, max: 600) == 1125 && Readings.nextCeiling(500, max: 600) == 0)
        let b = try Bench()
        let r = Self.readings
        // A sum goal adds (nothing logged today), and adds the difference to today.
        #expect(r.numberWrite(try b("run"), entries: try b.e("run"), value: 50, now: b.now) == NumberWrite(value: 50, op: .add))
        #expect(r.numberWrite(try b("water"), entries: try b.e("water"), value: 5, now: b.now) == NumberWrite(value: 2, op: .add))
        #expect(r.numberWrite(try b("weight"), entries: try b.e("weight"), value: 700, now: b.now) == NumberWrite(value: 700, op: .set))
    }

    @Test func aFeedItemsReading() {
        #expect(Self.readings.itemReading(nil) == "")
        var time = FeedItem(id: "t")
        time.substrate = "time"
        time.value = 3960
        time.choice = "Papers"
        #expect(Self.readings.itemReading(time) == "1h 06m · Papers")
        var amount = FeedItem(id: "a")
        amount.substrate = "number"
        amount.value = 20000
        amount.scale = 1
        amount.unit = "ml"
        #expect(Self.readings.itemReading(amount) == "2,000 ml")
    }

    @Test func notYetToday() throws {
        let b = try Bench()
        let rows = Self.readings.notYetToday(b.trackers, b.entries, now: b.now)
        // Not archived, not a project, nothing dated today.
        #expect(!rows.contains { $0.uri == (try? b("kitchen").uri) })
        #expect(!rows.contains { $0.uri == (try? b("water").uri) })
        #expect(rows.allSatisfy { !$0.name.isEmpty })
        #expect(rows.map(\.id) == rows.map(\.uri))
    }

    // MARK: - The web's answers: js-readings-bench.json

    /// Every reader of one tracker against a fixture row (the keys of
    /// readings.mjs's `answers`).
    private static func compare(_ r: Readings, _ t: TrackerRef, _ es: [EntryRef], row: JSONObject, now: Date, ctx: ProjectContext?,
                                keys: [String], lives: [Double], ceilings: [Double], values: [Double], window: WeekWindow,
                                items: [FeedItem], what: String, rows: inout Mismatches, zoned: () -> Bool = { false }) throws {
        rows.check(r.trackerReading(t, entries: es, now: now, ctx: ctx), try F.string(row["reading"]), "trackerReading(\(what))", zoneDataDiffers: zoned())
        rows.check(r.trackerReading(t, entries: es, now: now, ctx: nil), try F.string(row["bare"]), "trackerReading(\(what)), no ctx", zoneDataDiffers: zoned())
        for (key, want) in zip(keys, try F.lists(row["running"])) {
            let got = r.runningTotal(t, entries: es, date: key, now: now, ctx: ctx)
            rows.check([got.text, got.cadence], try want.map { try F.string($0) }, "runningTotal(\(what), \(key))", zoneDataDiffers: zoned())
        }
        for (live, want) in zip(lives, try F.list(row["solo"])) {
            rows.check(R.solo(r.soloFigure(t, entries: es, now: now, liveSeconds: live, ctx: ctx)), want, "soloFigure(\(what), \(live))",
                       zoneDataDiffers: zoned())
        }
        rows.check(R.solo(r.soloFigure(t, entries: es, now: now, ctx: nil)), row["soloBare"] ?? .null, "soloFigure(\(what)), no ctx",
                   zoneDataDiffers: zoned())
        rows.check(Readings.quickInputFor(t, healthDevice: nil)?.rawValue, R.quick(row["quick"]?.stringValue), "quickInputFor(\(what))")
        guard t.substrate == .number else {
            rows.check(row["figures"] == nil && row["picker"] == nil, true, "\(what): no number figures")
            if let want = row["items"] {
                rows.check(items.map { r.entryText(t, item: $0) }, try F.list(want).map { try F.string($0) }, "entryText(\(what))")
            }
            return
        }
        let figures = es.map { r.figureFor(t, entry: $0) } + [r.figureFor(t, entry: nil)]
        rows.check(figures, try F.list(row["figures"]).map { try F.string($0) }, "figureFor(\(what))")
        rows.check(R.figures(r.weekNumberFigures(t, entries: es, window: window, now: now)), row["week"] ?? .null, "weekNumberFigures(\(what))",
                   zoneDataDiffers: zoned())
        for (ceiling, want) in zip(ceilings, try F.list(row["picker"])) {
            rows.check(R.bounds(r.pickerBounds(t, entries: es, ceiling: ceiling, now: now, healthDevice: nil)), try R.bounds(want),
                       "pickerBounds(\(what), ceiling \(ceiling))", zoneDataDiffers: zoned())
        }
        for (value, want) in zip(values, try F.lists(row["writes"])) {
            rows.check(R.write(r.numberWrite(t, entries: es, value: value, now: now)), try R.write(want), "numberWrite(\(what), \(value))",
                       zoneDataDiffers: zoned())
        }
        if let want = row["items"] {
            rows.check(items.map { r.entryText(t, item: $0) }, try F.list(want).map { try F.string($0) }, "entryText(\(what))")
        }
    }

    @Test func theBenchAsTheWebReadsIt() throws {
        let fixture = try R.load("js-readings-bench")
        let b = try Bench()
        let keys = try F.list(fixture["keys"]).map { try F.string($0) }
        let week = Dates(cal: X.london, locale: R.enUS).weekWindow(anchor: b.now, now: b.now)
        let items = try F.object(fixture["itemsByTracker"])
        var rows = Mismatches()
        let rowList = try F.rows(fixture["rows"])
        rows.check(rowList.map { $0["rkey"]?.stringValue ?? "" }, b.trackers.map(\.rkey), "the bench's trackers, in order")
        for row in rowList {
            let t = try b(try F.string(row["rkey"]))
            let es = b.entries[t.uri] ?? []
            let feed = try F.list(items[t.rkey]).map(R.item)
            try Self.compare(Self.readings, t, es, row: row, now: b.now, ctx: b.ctx, keys: keys, lives: [0, 600, -30], ceilings: [0, 500, 5000],
                             values: [0, 5, 50, 700], window: week, items: feed, what: t.rkey, rows: &rows)
        }
        // The trackers the readings group and 04 §5.11 make.
        let extras = try F.rows(fixture["extras"])
        let extraTrackers = try extras.map { try JSKeptPageFixture.tracker($0["tracker"]) }
        let extraCtx = ProjectContext(trackers: b.trackers + extraTrackers, entriesByTracker: b.entries)
        for (row, t) in zip(extras, extraTrackers) {
            let es = try F.entries(row["entries"])
            try Self.compare(Self.readings, t, es, row: row, now: b.now, ctx: extraCtx, keys: keys, lives: [0], ceilings: [0], values: [5],
                             window: week, items: [], what: "\(t.rkey) over \(es.count) entries", rows: &rows)
        }
        // The landing's sample week (check-welcome).
        for landing in try F.rows(fixture["landing"]) {
            let now = JSCoreFixture.date(ms: try F.int(landing["now"]))
            let trackers = try F.list(landing["trackers"]).map { try JSKeptPageFixture.tracker($0) }
            let entries = try JSKeptPageFixture.entriesByTracker(landing["entries"])
            let ctx = ProjectContext(trackers: trackers, entriesByTracker: entries)
            let got = trackers.map { Self.readings.trackerReading($0, entries: entries[$0.uri] ?? [], now: now, ctx: ctx) }
            rows.check(got, try F.list(landing["readings"]).map { try F.string($0) }, "the landing at \(now)")
            #expect(got.contains("14.1 of 20 km"))
        }
        R.note("readings.js over the bench", rows)
        rows.report("readings.js over the bench")
        if R.committed { #expect(extras.count == 11) }
    }

    // MARK: - The web's answers: js-readings-drawn-<zone>.json

    @Test(arguments: ["london", "santiago"])
    func drawnAccountsAsTheWebReadsThem(_ zoneName: String) throws {
        let fixture = try R.load("js-readings-drawn-\(zoneName)")
        let (cal, zone, tz) = try JSKeptPageFixture.zone(fixture)
        let readings = Readings(cal: cal, locale: R.enUS)
        let dates = Dates(cal: cal, locale: R.enUS)
        var rows = Mismatches()
        var compared = 0
        for (a, account) in try F.rows(fixture["accounts"]).enumerated() {
            let nowMs = try F.int(account["now"])
            let now = JSCoreFixture.date(ms: nowMs)
            let span = try F.list(account["window"]).map { try F.int($0) }
            let window = dates.weekWindow(anchor: JSCoreFixture.date(ms: try F.int(account["anchor"])), now: now)
            rows.check([F.ms(window.start), F.ms(window.end)], [span[0], span[1]], "account \(a): the window", zoneDataDiffers: zone.differs(near: nowMs))
            let trackers = try F.list(account["trackers"]).map { try JSKeptPageFixture.tracker($0) }
            let entries = try JSKeptPageFixture.entriesByTracker(account["entries"])
            var ctx: ProjectContext?
            if let listed = account["ctx"]?.arrayValue {
                let uris = Set(listed.compactMap(\.stringValue))
                ctx = ProjectContext(trackers: trackers.filter { uris.contains($0.uri) }, entriesByTracker: entries)
            }
            let keys = try F.list(account["keys"]).map { try F.string($0) }
            let zoned = { zone.differs(near: nowMs) || zone.differs(near: nowMs - 40 * 86_400_000) || zone.differs(near: nowMs - 370 * 86_400_000) }
            let rowList = try F.rows(account["rows"])
            rows.check(rowList.count, trackers.count, "account \(a): a row for each tracker")
            for (row, t) in zip(rowList, trackers) {
                let es = entries[t.uri] ?? []
                let lives = try F.list(row["lives"]).map { try F.num($0) ?? .nan }
                let ceilings = try F.list(row["ceilings"]).map { try F.number($0) }
                let values = try F.list(row["values"]).map { try F.number($0) }
                let items = try F.list(row["itemRows"]).map(R.item)
                try Self.compare(readings, t, es, row: row, now: now, ctx: ctx, keys: keys, lives: lives, ceilings: ceilings, values: values,
                                 window: window, items: items, what: "account \(a) \(t.rkey) \(t.value)", rows: &rows, zoned: zoned)
                compared += 1
            }
            let notYet = readings.notYetToday(trackers, entries, now: now).map { [JSONValue.string($0.uri), .string($0.name), $0.label.map(JSONValue.string) ?? .null] }
            rows.check(notYet, try F.lists(account["notYet"]), "account \(a): notYetToday", zoneDataDiffers: zoned())
        }
        R.note("readings.js over accounts in \(zoneName)", rows)
        rows.report("readings.js over accounts in \(zoneName)", tz: tz)
        if R.committed { #expect(compared > 40) }
    }

    // MARK: - The web's answers: js-readings-items.json

    @Test func rowsAsTheWebReadsThem() throws {
        let fixture = try R.load("js-readings-items")
        let r = Self.readings
        var rows = Mismatches()
        let trackers = try F.list(fixture["trackers"]).map { try JSKeptPageFixture.tracker($0) }
        for row in try F.lists(fixture["entryText"]) {
            let t = try #require(trackers.first { $0.rkey == row[0].stringValue })
            let item = try R.item(row[1])
            rows.checkText(r.entryText(t, item: item), try F.string(row[2]), "entryText(\(t.rkey), \(row[1]))")
        }
        for row in try F.lists(fixture["itemReading"]) {
            let item = row[0].isNull ? nil : try R.item(row[0])
            rows.checkText(r.itemReading(item), try F.string(row[1]), "itemReading(\(row[0]))")
        }
        for row in try F.lists(fixture["typed"]) {
            let text = row[0].stringValue == "(undefined)" ? nil : row[0].stringValue
            let scale = try F.int(row[1])
            // A stored figure past what an Int holds is nil here.
            let want = try F.num(row[2]).flatMap { Int(exactly: $0) }
            rows.check(Readings.typedStored(text, scale: scale), want, "typedStored(\(row[0]), \(scale))")
        }
        for row in try F.lists(fixture["ceilings"]) {
            let got = Readings.nextCeiling(try F.num(row[0]) ?? .nan, max: try F.num(row[1]) ?? .nan)
            rows.checkNumber(got, try F.num(row[2]), "nextCeiling(\(row[0]), \(row[1]))")
        }
        let now = JSCoreFixture.date(ms: try F.int(fixture["now"]))
        let today = X.london.dayKey(now)
        for row in try F.rows(fixture["times"]) {
            let t = try JSKeptPageFixture.tracker(row["tracker"])
            let es = try F.entries(row["entries"])
            let what = "\(es.map(\.value))"
            rows.checkText(r.trackerReading(t, entries: es, now: now, ctx: nil), try F.string(row["reading"]), "trackerReading(\(what))")
            rows.checkText(r.runningTotal(t, entries: es, date: today, now: now, ctx: nil).text, try F.string(row["running"]), "runningTotal(\(what))")
            rows.check(R.solo(r.soloFigure(t, entries: es, now: now, ctx: nil)), row["solo"] ?? .null, "soloFigure(\(what))")
        }
        R.note("readings.js over rows", rows)
        rows.report("readings.js over rows")
        if R.committed {
            // 300 drawn rows, then seven figures for each of three trackers
            // whose labels or inputMethod are no strings.
            #expect(try F.list(fixture["entryText"]).count == 321 && F.list(fixture["itemReading"]).count == 251)
            #expect(trackers.filter { $0.rkey.hasSuffix("-listed") || $0.rkey.hasSuffix("-listed-input") }.count == 3)
        }
    }
}
