import Foundation
import Testing
@testable import TrackerKit

/// `Spec` against utils/spec.js: 05 §5.4's vectors and check-tracker-models'
/// "spec" group, then every row of `js-readers-spec.json` and
/// `js-readers-spec-parse.json`. London, en_US (00 §4.6).
@Suite struct SpecTests {
    static let cal = JSReadersFixture.london
    static let locale = JSReadersFixture.locale

    static func serialize(_ t: TrackerRef?, _ hint: Substrate? = nil) -> String {
        Spec.serialize(t, substrateHint: hint, cal: cal, locale: locale)
    }

    static func parse(_ text: String) -> SpecParse {
        Spec.parse(text, cal: cal)
    }

    /// A parsed goal as JSON text, keys sorted; "null" for none.
    static func goal(_ text: String) -> String {
        JSReadersFixture.written(parse(text).value.goal.map { .object($0.raw) } ?? .null)
    }

    static func config(_ text: String, _ key: String) -> String {
        JSReadersFixture.written(parse(text).value.config.raw[key])
    }

    static func written(_ value: JSONValue) -> String { JSReadersFixture.written(value) }

    /// 05 §5.4's four records, as the exporter wrote them.
    static func records() throws -> [String: TrackerRef] {
        let fixture = try JSReadersFixture.load("js-readers-spec", as: JSSpecFixture.self)
        var out: [String: TrackerRef] = [:]
        for row in fixture.serialize where ["run", "strength", "posts", "reading"].contains(row.name) {
            out[row.name] = try JSReadersFixture.tracker(row.tracker)
        }
        return out
    }

    // MARK: 05 §5.4: serializeSpec

    @Test func serializesTheFourRecords() throws {
        let t = try Self.records()
        #expect(Self.serialize(t["run"]) == """
        name: Run
        substrate: number
        input: value
        unit: km
        label: brick
        decimals: 1
        bounds: min 0 \u{B7} max 100 \u{B7} step 0.5
        preset: Easy = 3
        preset: 5 = +5
        goal: reach 20 sum
        visibility: public
        share: every 3 logs, name only
        """)
        #expect(Self.serialize(t["strength"]) == """
        name: Strength
        about: Lifts and more
        substrate: dataset
        input: form
        column: Lift - text
        column: Reps - number
        column: Weight - number kg (1 dp) required
        column: Feel - rating [1-10]
        column: Where - choice [Gym | Home]
        rollup: Volume = reps * weight
        goal: reach field weight 100 latest
        visibility: unlisted
        engagement: mutuals
        """)
        #expect(Self.serialize(t["posts"]) == """
        name: Posts
        substrate: number
        input: counter
        goal: none
        connection: app.bsky.feed.post unique langs
        dates: indexedAt
        filter: embed.$type is app.bsky.embed.external
        filter: reply is empty
        saved in: personal
        visibility: unlisted
        """)
        #expect(Self.serialize(t["reading"]) == """
        name: Reading
        substrate: time
        input: clock
        category: Fiction
        category: Papers
        goal: limit 2h 15m daily
        visibility: unlisted
        """)
    }

    @Test func parsesTheFourBack() throws {
        let t = try Self.records()
        let run = Self.parse(Self.serialize(t["run"]))
        #expect(run.ok && run.errors.isEmpty)
        #expect(run.value.name == "Run" && run.value.description.isEmpty && run.value.substrate == .number)
        #expect(run.value.inputMethod == "value" && run.value.visibility == .public && run.value.engagement == nil)
        #expect(Self.written(run.value.goal.map { .object($0.raw) } ?? .null)
            == Self.written(["type": "reach", "aggregation": "sum", "targetValue": 200]))
        #expect(Self.written(run.value.share.map { .object($0.raw) } ?? .null)
            == Self.written(["enabled": true, "trigger": "cadence", "every": 3, "includeStreak": false]))
        #expect(run.value.color == .brick)
        #expect(run.value.config.unit == "km" && run.value.config.color == "brick" && run.value.config.scale == 1)
        #expect(Self.written(run.value.config.raw["entry"] ?? .null) == Self.written(["min": 0, "max": 1000, "step": 5]))
        #expect(Self.written(run.value.config.raw["presets"] ?? .null)
            == Self.written([["value": 30, "label": "Easy"], ["value": 50, "label": "5", "op": "add"]]))

        let strength = Self.parse(Self.serialize(t["strength"]))
        #expect(Self.written(strength.value.goal.map { .object($0.raw) } ?? .null)
            == Self.written(["type": "reach", "basis": "field", "key": "weight", "aggregation": "latest", "targetValue": 1000]))
        #expect(strength.value.engagement == .mutuals && strength.value.visibility == .unlisted)
        #expect(strength.value.share == nil && strength.value.color == nil)

        let posts = Self.parse(Self.serialize(t["posts"]))
        #expect(posts.value.goal == nil)
        #expect(Self.written(posts.value.config.raw["connection"] ?? .null) == Self.written([
            "collection": "app.bsky.feed.post", "metric": "distinct", "field": "langs", "dateField": "indexedAt",
            "filters": [["path": "embed.$type", "op": "eq", "equals": "app.bsky.embed.external"], ["path": "reply", "op": "absent"]],
        ]))

        let reading = Self.parse(Self.serialize(t["reading"]))
        #expect(Self.written(reading.value.goal.map { .object($0.raw) } ?? .null)
            == Self.written(["type": "limit", "targetValue": 8100, "direction": "decrease", "cadence": ["frequency": "daily"]]))
        #expect(Self.written(.object(reading.value.config.raw)) == Self.written(["categories": ["Fiction", "Papers"]]))
    }

    // MARK: 05 §5.4: the goal grammar

    @Test func goalGrammar() {
        func g(_ goal: String) -> String {
            Self.goal("substrate: number\ndecimals: 1\ncolumn: Weight - number kg (2 dp)\ngoal: \(goal)")
        }
        func errors(_ goal: String) -> [String] {
            Self.parse("substrate: number\ndecimals: 1\ncolumn: Weight - number kg (2 dp)\ngoal: \(goal)").errors
        }
        #expect(g("reach 2.5 h") == Self.written(["type": "reach", "targetValue": 22]))
        #expect(g("reach 5 m") == Self.written(["type": "reach", "targetValue": 3000]))
        #expect(g("reach 30s") == Self.written(["type": "reach", "targetValue": 300]))
        #expect(g("range 7-9 h") == Self.written(["type": "range", "min": 70, "max": 324000]))
        #expect(g("reach 1h30") == Self.written(["type": "reach", "targetValue": 54000]))
        #expect(g("reach 8 mean") == Self.written(["type": "reach", "aggregation": "mean", "targetValue": 80, "scope": "current"]))
        #expect(g("limit 3 weekly")
            == Self.written(["type": "limit", "targetValue": 30, "direction": "decrease", "cadence": ["frequency": "weekly"]]))
        #expect(g("streak weekly x3 80%")
            == Self.written(["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3, "rate": 80]]))
        #expect(g("reach count 10") == Self.written(["type": "reach", "basis": "count", "targetValue": 10]))
        #expect(g("range field weight 60-70") == Self.written(["type": "range", "basis": "field", "key": "weight", "min": 6000, "max": 7000]))
        // Local midnight: GMT on that date.
        #expect(g("reach 5 by 2026-10-31") == Self.written(["type": "reach", "deadline": "2026-10-31T00:00:00.000Z", "targetValue": 50]))
        // A deadline with a T is kept as written.
        #expect(g("reach 5 by 2026-10-31T10:00:00Z") == Self.written(["type": "reach", "deadline": "2026-10-31T10:00:00Z", "targetValue": 50]))
        #expect(g("open") == "null" && g("none") == "null")
        #expect(errors("open").isEmpty && errors("none").isEmpty && errors("reach 2.5 h").isEmpty)
        #expect(g("reach") == Self.written(["type": "reach", "targetValue": 0]))
        #expect(errors("reach") == ["Goal: reach needs a number."])
        #expect(g("limit daily")
            == Self.written(["type": "limit", "targetValue": 0, "direction": "decrease", "cadence": ["frequency": "daily"]]))
        #expect(errors("limit daily") == ["Goal: a limit needs a number."])
    }

    @Test func moreGoals() {
        #expect(Self.goal("substrate: number\ngoal: reach 2h 15m per 14d overall from 3 down mean") == Self.written([
            "type": "reach", "period": "rolling", "rollingWindowDays": 14, "scope": "overall", "startValue": 3,
            "direction": "decrease", "aggregation": "mean", "targetValue": 8100,
        ]))
        #expect(Self.goal("substrate: time\ngoal: reach 10 h sum per week")
            == Self.written(["type": "reach", "aggregation": "sum", "period": "week", "targetValue": 36000]))
        // Fact 18: the duration rewrite's `h` needs no word end.
        #expect(Spec.secondsWords("reach 10 hours") == "reach 36000ours")
        #expect(Spec.secondsWords("reach 2.5 h") == "reach 2.18000")
        #expect(Spec.secondsWords("range 7-9 h") == "range 7-32400")
        #expect(Spec.secondsWords("reach 8 mean 8 sum") == "reach 8 mean 8 sum")
        let hours = Self.parse("substrate: number\ngoal: reach 10 hours")
        #expect(hours.errors == ["Goal: reach needs a number."])
        #expect(JSReadersFixture.written(hours.value.goal.map { .object($0.raw) } ?? .null)
            == Self.written(["type": "reach", "targetValue": 0]))
    }

    /// check-tracker-models "goal words": a time goal written by goalLine
    /// reads back its seconds.
    @Test func timeGoalsRoundTrip() {
        let words = GoalText(cal: Self.cal, locale: Self.locale)
        for secs in [1800, 3600, 3960, 8100, 36000] {
            let goal = Goal(raw: ["type": "reach", "targetValue": .int(secs), "aggregation": "sum", "period": "week", "scope": "current"])
            let text = "name: T\nsubstrate: time\ngoal: \(words.goalLine(goal, scale: 0, substrate: .time))"
            #expect(Self.parse(text).value.goal?.targetValue == secs, "\(secs)s")
        }
    }

    // MARK: 05 §5.4: bounds, columns, filters, share

    @Test func bounds() {
        func entry(_ b: String) -> String { Self.config("substrate: number\ndecimals: 2\nbounds: \(b)", "entry") }
        #expect(entry("min 1 \u{B7} max 10 \u{B7} step 0.5") == Self.written(["min": 100, "max": 1000, "step": 50]))
        #expect(entry("min 1, max 2") == Self.written(["min": 100, "max": 200]))
        #expect(entry("MAX 4") == Self.written(["max": 400]))
        #expect(entry("min x") == "undefined")
    }

    @Test func columns() {
        func fields(_ c: String) -> String {
            let p = Self.parse("column: \(c)\ncolumn: \(c)")
            #expect(p.errors.isEmpty, "\(c): \(p.errors)")
            return JSReadersFixture.written(p.value.config.raw["fields"])
        }
        #expect(fields("Weight: number kg") == Self.written([
            ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 0],
            ["key": "weight_2", "label": "Weight", "type": "number", "unit": "kg", "scale": 0],
        ]))
        #expect(fields("Weight") == Self.written([
            ["key": "weight", "label": "Weight", "type": "number", "scale": 0],
            ["key": "weight_2", "label": "Weight", "type": "number", "scale": 0],
        ]))
        #expect(fields("Mood \u{2014} rating [0 \u{2013} 10]") == Self.written([
            ["key": "mood", "label": "Mood", "type": "rating", "min": 0, "max": 10],
            ["key": "mood_2", "label": "Mood", "type": "rating", "min": 0, "max": 10],
        ]))
        #expect(fields("Kind \u{2013} choice [a, b | c]") == Self.written([
            ["key": "kind", "label": "Kind", "type": "choice", "vocabulary": ["a", "b", "c"]],
            ["key": "kind_2", "label": "Kind", "type": "choice", "vocabulary": ["a", "b", "c"]],
        ]))
        #expect(fields("Time - duration min (1 dp)") == Self.written([
            ["key": "time", "label": "Time", "type": "duration", "unit": "min", "scale": 1],
            ["key": "time_2", "label": "Time", "type": "duration", "unit": "min", "scale": 1],
        ]))
        #expect(fields("Done - toggle required") == Self.written([
            ["key": "done", "label": "Done", "type": "toggle", "required": true],
            ["key": "done_2", "label": "Done", "type": "toggle", "required": true],
        ]))
        #expect(fields("A - number kg lbs") == Self.written([
            ["key": "a", "label": "A", "type": "number", "unit": "kg", "scale": 0],
            ["key": "a_2", "label": "A", "type": "number", "unit": "kg", "scale": 0],
        ]))
        #expect(fields("!!! - text") == Self.written([
            ["key": "f1", "label": "!!!", "type": "text"], ["key": "f2", "label": "!!!", "type": "text"],
        ]))
        // The spaced hyphen and the old em dash both separate a name.
        #expect(Self.parse("column: Weight - number kg (1 dp) required").value.config.fields?.first?.unit == "kg")
        #expect(Self.parse("column: Weight \u{2014} number kg").value.config.fields?.first?.unit == "kg")
    }

    @Test func filters() {
        func f(_ text: String) -> String { Self.written(Self.parse("substrate: number\nconnection: a.b.c\nfilter: \(text)").value.config.raw["connection"]?.objectValue?["filters"] ?? .null) }
        #expect(f("a.b is not x y") == Self.written([["path": "a.b", "op": "neq", "equals": "x y"]]))
        #expect(f("reply is empty") == Self.written([["path": "reply", "op": "absent"]]))
        #expect(f("langs contains en") == Self.written([["path": "langs", "op": "contains", "equals": "en"]]))
        #expect(f("x exists") == Self.written([["path": "x", "op": "exists"]]))
        #expect(f("path value here") == Self.written([["path": "path", "op": "eq", "equals": "value here"]]))
        #expect(f("text is") == Self.written([["path": "text", "op": "eq", "equals": ""]]))
        #expect(f(" is x") == Self.written([["path": "is", "op": "eq", "equals": "x"]]))
        // The label search is a substring search (§2.8.3).
        #expect(f("my isbn is x") == Self.written([["path": "my", "op": "eq", "equals": "bn is x"]]))
        #expect(f("this is x") == Self.written([["path": "this", "op": "eq", "equals": "x"]]))
    }

    @Test func share() {
        func s(_ text: String) -> String {
            Self.written(Self.parse("substrate: number\nshare: \(text)").value.share.map { .object($0.raw) } ?? .null)
        }
        #expect(s("off") == Self.written(["enabled": false]))
        #expect(s("on goal") == Self.written(["enabled": true, "trigger": "goal", "every": 1]))
        #expect(s("every 400 logs") == Self.written(["enabled": true, "trigger": "cadence", "every": 365]))
        #expect(s("on streak, name only") == Self.written(["enabled": true, "trigger": "streak", "every": 1, "includeStreak": false]))
        #expect(s("just the name") == Self.written(["enabled": true, "trigger": "cadence", "every": 1, "includeStreak": false]))
        #expect(s("weird") == Self.written(["enabled": true, "trigger": "cadence", "every": 1]))
    }

    // MARK: 05 §5.4: lists, labels, presets, rollups, errors

    @Test func listsAndLabels() {
        let p = Self.parse("categories: a, b\nc\nchoices: x,y\nvocabulary: z\nsubstrate: list\nlabel: Grey\ncolour: moss\nengagement: default")
        #expect(p.errors == ["Skipped \"c\": every line is a key, a colon, then a value."])
        #expect(Self.written(.object(p.value.json)) == Self.written([
            "name": "", "description": "", "substrate": "list", "inputMethod": .null, "engagement": "", "goal": .null, "share": .null,
            "color": "", "config": ["categories": ["a", "b"], "vocabulary": ["x", "y", "z"]],
        ]))
        // `label:` wins over `colour:` whatever their order.
        #expect(Self.parse("substrate: list\nlabel: plum\ncolour: moss").value.color == .plum)
        let moss = Self.parse("substrate: list\ncolour: MOSS")
        #expect(moss.ok && moss.value.color == .moss)
        #expect(Self.written(.object(moss.value.config.raw)) == Self.written(["color": "moss"]))
    }

    @Test func presetsAndRollups() {
        let p = Self.parse("input: note\nrollup: Total = a + b\nrollup: = a\nrollup: bad\npreset: = 5\npreset: Big = +2.5")
        #expect(p.errors == ["Rollup \"bad\": write it as a name, =, then a sum of columns."])
        #expect(p.value.substrate == .list)
        // Scale 0: 2.5 rounds to 3.
        #expect(Self.written(p.value.config.raw["presets"] ?? .null) == Self.written([["value": 5], ["value": 3, "label": "Big", "op": "add"]]))
        #expect(Self.written(p.value.config.raw["rollups"] ?? .null)
            == Self.written([["key": "total", "expr": "a + b", "label": "Total"], ["key": "r2", "expr": "a"]]))
    }

    @Test func errorsComeInTheJSOrder() {
        let p = Self.parse(
            "nonsense\nwhat: ever\ninput: frob\nlabel: teal\ngoal: zoom 4\nrating: high\npreset: oops\nvisibility: secret\nconnection: notanid frob\ncolumn: X - wibble")
        #expect(p.errors == [
            "Skipped \"nonsense\": every line is a key, a colon, then a value.",
            "Unknown line \"what\".",
            "Input: \"frob\" is not an input this app knows.",
            "Label: \"teal\" is not one of the colours.",
            "Rating: write it as low-high, like 1-5.",
            "Preset \"oops\": write it as a name, =, then a number.",
            "Column \"X\" has a type this can't read, so it is a number.",
            "Connection: \"notanid\" doesn't look like a collection id, like app.bsky.feed.post.",
            "Connection: \"frob\" is not a way to count. Use count, unique or sum.",
            "Goal: \"zoom\" is not a kind of goal. Use streak, reach, range or limit.",
            "Visibility: \"secret\" should be public or unlisted.",
        ])
        // Each a sentence: upper case first, no em dash.
        #expect(p.errors.allSatisfy { $0.first?.isUppercase == true && !$0.contains("\u{2014}") })
        let empty = Self.parse("")
        #expect(!empty.ok && empty.errors.first?.hasPrefix("No kind of tracker") == true)
        #expect(Self.parse("input: value\ngoal: reach 5 by soon").errors.count == 1)
        #expect(Self.parse("input: value\ngoal: reach 5 by 2026-10-31").value.goal?.deadline == "2026-10-31T00:00:00.000Z")
    }

    @Test func itemsAndVerdict() throws {
        let t = try Self.records()
        let items = Spec.items(t["reading"], cal: Self.cal, locale: Self.locale)
        #expect(items == [
            SpecItem(key: "name-0", label: "name", value: "Reading"),
            SpecItem(key: "substrate-1", label: "substrate", value: "time"),
            SpecItem(key: "input-2", label: "input", value: "clock"),
            SpecItem(key: "category-3", label: "category", value: "Fiction"),
            SpecItem(key: "category-4", label: "category", value: "Papers"),
            SpecItem(key: "goal-5", label: "goal", value: "limit 2h 15m daily"),
            SpecItem(key: "visibility-6", label: "visibility", value: "unlisted"),
        ])
        #expect(Spec.verdict("a: b\n# c\n\nd: e", errors: ["x"]) == SpecVerdict(total: 2, understood: 1, text: "1 of 2 lines understood"))
        #expect(Spec.verdict("").text == "Nothing pasted yet")
    }

    // MARK: check-tracker-models "spec"

    /// Every fixture tracker's text has no em dash and reads itself back.
    @Test func benchTrackersRoundTrip() throws {
        let fixture = try JSReadersFixture.load("js-readers-spec", as: JSSpecFixture.self)
        let models = fixture.serialize.filter { $0.name.hasPrefix("models ") }
        #expect(models.count == 16)
        for row in models {
            let t = try JSReadersFixture.tracker(row.tracker)
            let fresh = Self.serialize(t)
            #expect(!fresh.contains("\u{2014}"), "\(row.name)")
            let rp = Self.parse(fresh)
            #expect(rp.ok && rp.value.substrate == t.substrate && rp.value.name == t.tracker.name && Self.parse(fresh) == rp,
                    "\(row.name): \(rp.errors)")
        }
    }

    // MARK: The JS quirks kept

    @Test func quirks() {
        // Two of Object.prototype's keys are already lower case, so the JS
        // finds them in INPUT_METHOD_META and says nothing.
        #expect(Self.parse("input: constructor").errors == ["No kind of tracker yet. Add a substrate: or an input: line."])
        #expect(Self.parse("input: __proto__\nsubstrate: list").errors.isEmpty)
        #expect(Self.parse("input: toString").errors.first == "Input: \"tostring\" is not an input this app knows.")
        // An empty share line is a share that is off; an empty decimals line wins over scale.
        #expect(Self.parse("share:").value.share?.raw == ["enabled": false])
        #expect(Self.config("decimals:\nscale: 3\nbounds: step 2", "entry") == Self.written(["step": 2]))
    }

    // MARK: Generated (js-readers-spec*.json)

    @Test func serializeMatchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-spec", as: JSSpecFixture.self)
        var m = Mismatches()
        for row in fixture.serialize {
            let t = try JSReadersFixture.tracker(row.tracker)
            let hint = row.hint.flatMap(Substrate.init(rawValue:))
            m.checkText(Self.serialize(t, hint), row.text, row.name)
            if let want = row.items {
                let got = Spec.items(t, substrateHint: hint, cal: Self.cal, locale: Self.locale)
                m.checkText(got.map { "\($0.key)\u{1}\($0.label)\u{1}\($0.value)" }.joined(separator: "\n"),
                            want.map { "\($0.key)\u{1}\($0.label)\u{1}\($0.value)" }.joined(separator: "\n"), "items of \(row.name)")
            }
        }
        for row in fixture.bare {
            let got = Spec.serialize(value: row.value, substrate: row.hint.flatMap(Substrate.init(rawValue:)), cal: Self.cal, locale: Self.locale)
            m.checkText(got, row.text, "bare \(row.name)")
        }
        m.report("serializeSpec")
    }

    @Test func parseMatchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-spec-parse", as: JSSpecParseFixture.self)
        var m = Mismatches()
        for row in fixture.parse {
            let got = Self.parse(row.text)
            m.check(got.ok, row.ok, "ok of \(row.name)")
            m.checkText(got.errors.joined(separator: "\n"), row.errors.joined(separator: "\n"), "errors of \(row.name)")
            m.checkText(Self.written(.object(got.value.json)), Self.written(row.value), "value of \(row.name) (\(row.text.debugDescription))")
        }
        m.report("parseSpec")
    }

    @Test func verdictMatchesTheJS() throws {
        let fixture = try JSReadersFixture.load("js-readers-spec", as: JSSpecFixture.self)
        var m = Mismatches()
        for row in fixture.verdicts {
            let got = Spec.verdict(row.text, errors: row.errors)
            m.check(got, SpecVerdict(total: row.result.total, understood: row.result.understood, text: row.result.text), row.text.debugDescription)
        }
        m.report("specVerdict")
    }

    // MARK: Half a surrogate pair (00 C-60)

    /// Where the JS's cut leaves half a pair, which a Swift string cannot
    /// hold, the half is dropped (as `JSText.utf16Prefix` drops it), never
    /// made U+FFFD. The JS answers `equals: "\ude00😀"` (a capital İ lowers
    /// to two units, so the cut falls inside the pair), and an items row
    /// `{ key: "\ud83d-1", label: "\ud83d", value: "😀" }` for a name
    /// with a line feed before an emoji.
    @Test func halfAPairIsDropped() {
        let filters = Self.parse("substrate: number\nconnection: a.b.c\nfilter: İ😀 is😀😀").value.config.raw["connection"]?
            .objectValue?["filters"]
        #expect(Self.written(filters ?? .null) == Self.written([["path": "İ😀", "op": "eq", "equals": "😀"]]))
        let run = TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/a", rkey: "a", collection: TrackerCollection.number.nsid,
                             value: ["name": "Run\n😀", "inputMethod": "value"])
        let items = Spec.items(run, cal: Self.cal, locale: Self.locale)
        #expect(items.prefix(3) == [
            SpecItem(key: "name-0", label: "name", value: "Run"), SpecItem(key: "-1", label: "", value: "😀"),
            SpecItem(key: "substrate-2", label: "substrate", value: "number"),
        ])
        #expect(!items.contains { $0.label.unicodeScalars.contains("\u{FFFD}") || $0.key.unicodeScalars.contains("\u{FFFD}") })
        #expect(CodeUnitPattern.decode([0xD83D, 0x61, 0xDE00, 0xD83D, 0xDE00, 0xDE00][...]) == "a😀")
    }

    // MARK: The matcher

    /// `\s` is `JSText.isWhitespace`, unit for unit.
    @Test func spaceIsJSWhitespace() {
        for unit in UInt16.min...UInt16.max {
            let js = Unicode.Scalar(unit).map(JSText.isWhitespace) ?? false
            if CodeUnitPattern.UnitClass.isSpace(unit) != js { Issue.record("\\s of U+\(String(unit, radix: 16))") }
        }
    }

    /// A global replace that matches nothing moves on a unit, and the
    /// places the last match stepped on are tried again from its end:
    /// `"xxab".replace(/x*/g, "-")` is `"--a-b-"`, `"abc".replace(/b*?/g,
    /// "-")` is `"-a-b-c-"` (Node 22).
    @Test func emptyMatchesMoveOn() {
        let xs = CodeUnitPattern(.rep(.lit("x"), min: 0, max: nil, greedy: true))
        #expect(String(decoding: xs.replacingAll(Array("xxab".utf16)) { _ in Array("-".utf16) }, as: UTF16.self) == "--a-b-")
        let bs = CodeUnitPattern(.rep(.lit("b"), min: 0, max: nil, greedy: false))
        #expect(String(decoding: bs.replacingAll(Array("abc".utf16)) { _ in Array("-".utf16) }, as: UTF16.self) == "-a-b-c-")
    }

    /// `collapseNewlines` is a scan; it answers what `/\s*\n\s*/g` does,
    /// over drawn texts of whitespace (the lexicon's and a few that are
    /// not: U+0085, U+200B), line feeds, letters and a pair.
    @Test func collapseNewlinesIsTheRegex() {
        let pieces = ["a", "b", " ", "  ", "\n", "\r\n", "\t", "\u{A0}", "\u{2028}", "\u{2029}", "\u{3000}", "\u{FEFF}", "\u{85}", "\u{200B}", "😀"]
        var seed: UInt64 = 0x2D2D
        func next(_ n: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(n))
        }
        for _ in 0..<3000 {
            var text = ""
            for _ in 0..<(1 + next(14)) { text += pieces[next(pieces.count)] }
            let regex = String(decoding: Spec.Pattern.newlineRun.replacingAll(Array(text.utf16)) { _ in [0x20] }, as: UTF16.self)
            if Spec.collapseNewlines(text) != regex { Issue.record("collapseNewlines(\(text.debugDescription))") }
        }
        #expect(Spec.collapseNewlines("a b\n c") == "a b c" && Spec.collapseNewlines(" \n ") == " ")
    }

    /// Plain backtracking is quadratic over a long run of spaces or digits
    /// (V8 too); a place this matcher tried is not tried again, so four
    /// times the text is about four times the steps, never sixteen, and no
    /// search takes more than one step per instruction and position.
    @Test func stepsGrowLinearly() {
        func spaced(_ n: Int) -> [UInt16] { Array(("a" + String(repeating: " ", count: n) + "b").utf16) }
        func spacedEquals(_ n: Int) -> [UInt16] { Array(("a" + String(repeating: " ", count: n) + "=" + String(repeating: " ", count: n) + "x").utf16) }
        func digits(_ n: Int) -> [UInt16] { Array(String(repeating: "7", count: n).utf16) }
        func brackets(_ n: Int) -> [UInt16] { Array(String(repeating: "[", count: n).utf16) }
        func spaces(_ n: Int) -> [UInt16] { Array(String(repeating: " ", count: n).utf16) }
        let cases: [(String, CodeUnitPattern, (Int) -> [UInt16])] = [
            ("column", Spec.Pattern.column, spaced), ("preset", Spec.Pattern.preset, spaced), ("preset =", Spec.Pattern.preset, spacedEquals),
            ("rollup", Spec.Pattern.rollup, spaced), ("rating", Spec.Pattern.rating, digits), ("range", Spec.Pattern.range, digits),
            ("bracket", Spec.Pattern.bracket, brackets), ("dp", Spec.Pattern.decimalPlaces, spaces), ("newline run", Spec.Pattern.newlineRun, spaces),
            ("hours", Spec.Pattern.hours, digits), ("goal field", Spec.Pattern.goalField, spaces),
        ]
        for (name, pattern, text) in cases {
            let small = pattern.countingSteps(text(1000)).steps
            let large = pattern.countingSteps(text(4000))
            #expect(large.steps <= 5 * max(small, 1), "\(name): \(small) steps for 1000, \(large.steps) for 4000")
            #expect(large.steps <= (text(4000).count + 1) * pattern.program.count, "\(name)")
        }
    }

    /// The lines of `stepsGrowLinearly` through `parse` and `serialize`, with
    /// the JS's answers. V8 takes 0.2 to 2.6 s over each (Node 22); the
    /// matcher this one replaced took minutes in a debug build.
    @Test func longRunsAreQuick() {
        let started = ContinuousClock.now
        let sp = String(repeating: " ", count: 30000)
        func p(_ line: String) -> SpecParse { Self.parse("substrate: dataset\n" + line) }
        func fields(_ r: SpecParse) -> [JSONValue] { r.value.config.raw["fields"]?.arrayValue ?? [] }

        let column = p("column: a\(sp)b")
        #expect(column.errors.isEmpty)
        #expect(fields(column).map { $0.objectValue?["key"] } == [.string("a_b")])
        #expect(fields(column).first?.objectValue?["label"]?.stringValue?.utf16.count == 30002)
        let separated = p("column: a\(sp)- number")
        #expect(separated.errors.isEmpty && fields(separated).map { $0.objectValue?["label"] } == [.string("a")])
        #expect(p("preset: a\(sp)b").errors == ["Preset \"a\(sp)b\": write it as a name, =, then a number."])
        #expect(p("preset: a\(sp)=\(sp)x").errors == ["Preset \"a\(sp)=\(sp)x\": write it as a name, =, then a number."])
        #expect(p("rollup: a\(sp)b").errors == ["Rollup \"a\(sp)b\": write it as a name, =, then a sum of columns."])
        let digits = String(repeating: "7", count: 10000)
        #expect(p("rating: \(digits)").errors == ["Rating: write it as low-high, like 1-5."])
        #expect(p("goal: range \(digits)").errors == ["Goal: a range needs a low and a high, like 7-9."])
        let choice = p("column: K - choice \(String(repeating: "[", count: 10000))")
        #expect(choice.errors.isEmpty && fields(choice).map { $0.objectValue?["type"] } == [.string("choice")])
        #expect(Self.goal("goal: reach \(String(repeating: "1h ", count: 3000))") == Self.written(["type": "reach", "targetValue": 3600]))

        let long = TrackerRef(uri: "at://did:plc:x/to.atpota.tracker.number/a", rkey: "a", collection: TrackerCollection.number.nsid,
                              value: ["name": "D", "description": .string("a\(sp)b\(sp)\n\(sp)c")])
        let about = Self.serialize(long).split(separator: "\n", omittingEmptySubsequences: false)[1]
        #expect(about.utf16.count == 30011 && about.hasSuffix("  b c"))
        #expect(ContinuousClock.now - started < .seconds(10))
    }
}
