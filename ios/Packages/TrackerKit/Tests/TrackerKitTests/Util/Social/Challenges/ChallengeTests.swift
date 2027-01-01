// The challenge model (docs/ios/port/06-utils-social.md §5.15;
// scripts/check-social-models.mjs "challenge · …"). Rows marked Node were
// printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeTests {
    typealias B = SocialBench

    /// A create draft, as 05's `TrackerDraft` will read.
    struct Draft: TemplateDraft, Equatable {
        var name = ""
        var description = "about"
        var icon = ""
        var visibility: TrackerVisibility? = .unlisted
        var record: JSONObject = [:]
    }

    static func ids(_ list: [TrackerRef]) -> [String] { list.map(\.rkey) }

    static func fits(_ c: ChallengeRef?, _ list: [TrackerRef]) -> [String] {
        ids(Challenge.compatibleTrackers(c, trackers: list))
    }

    static func score(_ v: ChallengeRef, _ t: TrackerRef?, _ rows: [EntryRef]) -> GoalStatus? {
        Challenge.progress(v.challenge, tracker: t, entries: rows, now: B.NOW, engine: B.engine)
    }

    static let km = B.ch("""
        {"substrate":"number","goal":{"type":"reach","aggregation":"sum","targetValue":4000},
         "template":{"inputMethod":"value","unit":"km","scale":1}}
        """)

    // MARK: Ranking and the window

    @Test func rankDescriptor() {
        func words(_ text: String, _ viewer: UnitsViewer = B.metric) -> String {
            Challenge.rankDescriptor(ChallengeValue(raw: B.json(text)), viewer: viewer)
        }
        #expect(Challenge.rankDescriptor(nil, viewer: B.metric) == "Shared")
        #expect(Challenge.rankDescriptor(Self.km.challenge, viewer: B.metric) == "Most km")
        #expect(Challenge.rankDescriptor(Self.km.challenge, viewer: B.imperial) == "Most km")
        let rows = [
            (#"{"substrate":"project"}"#, "Most milestones"), ("{}", "Track together"),
            (#"{"goal":{"type":"streak"}}"#, "Longest streak"), (#"{"goal":{"type":"reach"}}"#, "Most progress"),
            (#"{"goal":{"type":"reach"},"template":{"unit":"km"}}"#, "Most km"),
            (#"{"goal":{"type":"reach","direction":"decrease"},"template":{"unit":"kg"}}"#, "Lowest kg"),
            (#"{"goal":{"type":"reach","direction":"decrease"}}"#, "Lowest"),
            (#"{"goal":{"type":"range"}}"#, "Best adherence"), (#"{"goal":{"type":"limit"}}"#, "Least usage"),
            (#"{"goal":{"type":"limit"},"template":{"unit":"cups"}}"#, "Least cups"),
            (#"{"goal":{"type":"other"}}"#, "Ranked by goal"),
        ]
        for (text, want) in rows { #expect(words(text) == want, "\(text)") }
        let measured = #"{"goal":{"type":"reach"},"template":{"inputMethod":"value","dimension":"distance","unit":"m","scale":3}}"#
        #expect(words(measured) == "Most km" && words(measured, B.imperial) == "Most mi")
        // Node.
        #expect(words(#"{"goal":{"type":"reach","direction":"decrease"},"template":{"inputMethod":"value","dimension":"mass","unit":"g","scale":1}}"#,
                      B.imperial) == "Lowest lb")
        #expect(words(#"{"goal":{"type":"limit"},"template":{"inputMethod":"value","dimension":"volume","unit":"ml","scale":1}}"#,
                      B.imperial) == "Least fl oz")
    }

    @Test func lifecycle() {
        func at(_ text: String, _ now: Date = B.NOW, _ cal: JSCalendar = B.cal) -> ChallengeLifecycle {
            ChallengeLifecycle(Groups.phaseOf(ChallengeValue(raw: B.json(text)), now: now, cal: cal))
        }
        #expect(at(#"{"startDate":"2026-10-19"}"#) == .upcoming)
        // Its last day is the reader's, all of it.
        #expect(at(#"{"endDate":"2026-10-18"}"#) == .active && at(#"{"endDate":"2026-10-17"}"#) == .ended)
        #expect(at(#"{"endDate":"2026-10-18T23:59:59"}"#) == .active)
        #expect(at(#"{"startDate":"2026-10-18"}"#) == .active)
        #expect(at("{}") == .active && Groups.phaseOf(nil, now: B.NOW, cal: B.cal) == .active)
        #expect(at(#"{"startDate":"nope","endDate":"nope"}"#) == .active)
        let york = JSCalendar(timeZone: TimeZone(identifier: "America/New_York")!)
        #expect(at(#"{"endDate":"2026-10-18"}"#, york.make(2026, 9, 18, 10, 0), york) == .active)
        #expect(at(#"{"endDate":"2026-10-18"}"#, york.make(2026, 9, 19, 0, 0), york) == .ended)
        #expect(ChallengeLifecycle.allCases.map(\.label) == ["Upcoming", "Active", "Ended"])
    }

    @Test func rankParticipants() {
        let rows = [ParticipantRow(id: "1", status: GoalStatus()), ParticipantRow(id: "2", status: GoalStatus(progress: 0.5)),
                    ParticipantRow(id: "3", status: GoalStatus(progress: 1)), ParticipantRow(id: "4"),
                    ParticipantRow(id: "5", status: GoalStatus(progress: 0))]
        #expect(Challenge.rankParticipants(rows).map(\.id) == ["3", "2", "5", "1", "4"])
        #expect(Challenge.rankParticipants(["b", "a"]) { _ in 1 } == ["b", "a"])
    }

    // MARK: Templates

    @Test func templates() {
        #expect(Challenge.templateKeys == ["inputMethod", "unit", "scale", "dimension", "rating", "vocabulary", "categories",
                                           "fields", "rollups", "milestones"])
        #expect(Challenge.substrates == [.number, .time, .list, .dataset, .project])
        let base: JSONObject = ["inputMethod": "value", "unit": "km", "scale": 1]
        #expect(Challenge.templateFromTracker(B.run) == base)
        #expect(Challenge.templateFromTracker(B.lifts)
            == ["inputMethod": "form", "fields": B.lifts.value["fields"]!, "rollups": B.lifts.value["rollups"]!])
        #expect(Challenge.templateFromTracker(nil) == [:])
        var nulled = B.run
        nulled.value = ["unit": .null, "inputMethod": "value", "name": "x"]
        #expect(Challenge.templateFromTracker(nulled) == ["inputMethod": "value", "unit": .null])

        #expect(Challenge.templateFromDraft(Draft(), buildFields: { _ in ["substrate": "number", "unit": "km", "scale": 2, "junk": 1] })
            == ["unit": "km", "scale": 2])
        // The name, the description and the visibility the serializer sees.
        let seen = Seen()
        _ = Challenge.templateFromDraft(Draft()) { d in seen.add(d); return [:] }
        _ = Challenge.templateFromDraft(Draft(name: "Run")) { d in seen.add(d); return [:] }
        #expect(seen.drafts == [Draft(name: " ", description: "", visibility: .public),
                                Draft(name: "Run", description: "", visibility: .public)])
    }

    /// The drafts a closure was given.
    final class Seen {
        var drafts: [Draft] = []
        func add(_ d: Draft) { drafts.append(d) }
    }

    @Test func buildTemplate() {
        let base: JSONObject = ["inputMethod": "value", "unit": "km", "scale": 1]
        let glyph = B.with(B.run, ["icon": "🏃"])
        #expect(Challenge.buildTemplate(tracker: glyph) == base.merging(["icon": "🏃"]) { $1 })
        #expect(Challenge.buildTemplate(tracker: B.run) == base)
        let stored = B.ch(#"{"template":{"inputMethod":"clock","kept":{"a":null}}}"#)
        #expect(Challenge.buildTemplate(challenge: stored) == stored.value["template"]?.objectValue)
        #expect(Challenge.buildTemplate(challenge: B.ch("{}")) == nil)
        let seen = Seen()
        let out = Challenge.buildTemplate(draft: Draft(), icon: "🏃") { d in
            seen.add(d)
            return ["substrate": "number", "inputMethod": "value", "unit": "km"]
        }
        #expect(out == ["inputMethod": "value", "unit": "km"] && seen.drafts.map(\.icon) == ["🏃"])
        // A tracker wins over a challenge, and both over a draft.
        #expect(Challenge.buildTemplate(tracker: glyph, challenge: stored, draft: Draft(), buildFields: { _ in [:] })?["icon"] == "🏃")
        #expect(Challenge.buildTemplate(challenge: stored, draft: Draft(), buildFields: { _ in [:] })?["inputMethod"] == "clock")
    }

    /// The draft New challenge edits, through the real serializer: what Node 22
    /// gives for the same drafts.
    @Test func aTemplateFromARealDraft() {
        func template(_ d: TrackerDraft, _ system: UnitSystem = .metric) -> JSONObject? {
            Challenge.buildTemplate(draft: d) { FormsFixture.built($0, system) }
        }
        let base: JSONObject = ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
        let amount = FormsFixture.pick(.amount).with(#"{"visibility":"unlisted","color":"moss","description":"Out"}"#)
        #expect(template(TrackerForm.setMeasure(amount, "distance", unit: "yd", system: .metric)) == base)
        #expect(template(TrackerForm.setMeasure(amount, "distance", unit: "mi", system: .imperial), .imperial) == base)
        #expect(template(amount.with(#"{"config":{"unit":"pages","scale":0}}"#)) == ["inputMethod": "value", "unit": "pages", "scale": 0])
        for sport in Workout.sportIds {
            var d = TrackerForm.pickSport(FormsFixture.pick(.workout), sport, system: .metric)
            d.config.fields = d.config.fields?.map { $0.key == "hr" ? TrackerForm.withColumnVisibility($0, .private) : $0 }
            #expect(template(d) == ["inputMethod": "form", "entryMode": "workout", "sport": .string(sport),
                                    "fields": .array(Workout.workoutColumns(Workout.sportEntry(sport)).map(JSONValue.object))])
        }
    }

    @Test func metricOf() {
        let m = Challenge.metric(tracker: B.with(B.run, ["scale": 9]))
        #expect(m == ChallengeMetric(substrate: "number", inputMethod: "value", scale: 6, unit: "km"))
        let c = B.ch(#"{"substrate":"time","template":{"inputMethod":"clock","scale":-3}}"#)
        #expect(Challenge.metric(challenge: c) == ChallengeMetric(substrate: "time", inputMethod: "clock"))
        #expect(Challenge.metric(tracker: B.run, challenge: c).substrate == "number")
        let fields = B.list(#"[{"label":"Reps","type":"number"}]"#), rollups = B.list(#"[{"label":"X","expr":"reps"}]"#)
        let draft = ChallengeMetricDraft(substrate: "dataset", inputMethod: "form",
                                         config: ["scale": "3", "unit": "kg", "fields": .array(fields), "rollups": .array(rollups)])
        let raw = Challenge.metric(draft: draft)
        #expect(raw.scale == 3 && raw.unit == "kg" && raw.fields == fields && raw.rollups == rollups)
        final class Keys { var seen: [[String]] = []; var columns: [[JSONValue]] = [] }
        let keys = Keys()
        let ser = Challenge.metric(draft: draft, serializeFields: { list in
            list.map { .object((["key": "reps"] as JSONObject).merging($0.objectValue ?? [:]) { $1 }) }
        }, serializeRollups: { _, numeric, columns in
            keys.seen.append(numeric)
            keys.columns.append(columns)
            return nil
        })
        #expect(keys.seen == [["reps"]] && ser.rollups == [] && keys.columns == [ser.fields])
        #expect(Challenge.metric() == ChallengeMetric())
        #expect(ChallengeMetric().json == B.json(#"{"inputMethod":null,"scale":0,"unit":"","rating":null,"fields":[],"rollups":[]}"#))
        let mood = Challenge.metric(tracker: B.mood)
        #expect(mood.rating?.max == 5 && mood.json["rating"] == ["min": 1, "max": 5])
    }

    @Test func goalAggregation() {
        func agg(_ text: String, _ substrate: String) -> GoalAggregation? {
            Challenge.goalAggregation(Goal(raw: B.json(text)), substrate: substrate)
        }
        #expect(agg(#"{"type":"reach"}"#, "number") == .latest)
        #expect(agg(#"{"type":"reach","aggregation":"mean"}"#, "time") == .mean)
        #expect(agg(#"{"type":"reach","aggregation":"mean"}"#, "game") == .sum)
        #expect(agg(#"{"type":"reach","aggregation":"mean"}"#, "list") == .sum)
        #expect(agg(#"{"type":"reach","aggregation":"mean","basis":"count"}"#, "dataset") == .sum)
        #expect(agg(#"{"type":"limit"}"#, "number") == nil && Challenge.goalAggregation(nil, substrate: "number") == nil)
    }

    // MARK: Compatible trackers (D-3)

    @Test func compatible() {
        #expect(Self.fits(Self.km, B.trackers) == ["run"])
        let variants: [(String, TrackerRef, Bool)] = [
            ("archived", B.with(B.run, ["archivedAt": "2026-10-01T00:00:00Z"]), false),
            ("unlisted", B.with(B.run, ["visibility": "unlisted"]), false),
            ("no visibility", B.with(B.run, without: ["visibility"]), false),
            ("other unit", B.with(B.run, ["unit": "mi"]), false),
            ("unit case and spaces", B.with(B.run, ["unit": " KM "]), true),
            ("other scale", B.with(B.run, ["scale": 2]), false),
            ("latest goal", B.with(B.run, ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 50]]), false),
            ("default goal", B.with(B.run, ["goal": ["type": "reach", "targetValue": 50]]), false),
            ("streak goal", B.with(B.run, ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]]), true),
            ("no goal", B.with(B.run, without: ["goal"]), true),
            ("in a space", B.T("number", "run2", B.run.value, space: B.SPACE), false),
            ("another substrate", B.T("time", "clock", #"{"unit":"km","scale":1}"#), false),
        ]
        for (what, t, want) in variants { #expect(Self.fits(Self.km, [t]).count == (want ? 1 : 0), "\(what)") }
        #expect(Self.fits(B.ch(#"{"substrate":"number","goal":{"type":"streak"},"template":{"inputMethod":"toggle","scale":0}}"#),
                          B.trackers) == ["stretch"])
        let list = B.ch(#"{"substrate":"list","goal":{"type":"reach","targetValue":30},"template":{"inputMethod":"note"}}"#)
        #expect(Self.fits(list, B.trackers) == ["garden"])
        #expect(Self.fits(list, [B.with(B.garden, ["goal": ["type": "reach", "aggregation": "mean", "targetValue": 2]])]).count == 1)
        func form(_ goal: String) -> ChallengeRef {
            B.ch(#"{"substrate":"dataset","goal":\#(goal),"template":{"inputMethod":"form"}}"#)
        }
        #expect(Self.fits(form(#"{"type":"reach","basis":"rollup","key":"volume","aggregation":"sum"}"#), [B.lifts]).count == 1)
        #expect(Self.fits(form(#"{"type":"reach","basis":"rollup","key":"tonnage","aggregation":"sum"}"#), [B.lifts]).isEmpty)
        #expect(Self.fits(form(#"{"type":"reach","basis":"field","key":"reps","aggregation":"sum"}"#), [B.lifts]).count == 1)
        #expect(Self.fits(form(#"{"type":"reach","basis":"count"}"#), [B.lifts]).count == 1)
        #expect(Self.fits(nil, B.trackers) == [] && Self.fits(RepoRecord(uri: "", rkey: "", collection: "", value: [:]), B.trackers) == [])
    }

    @Test func compatibleInAGroup() {
        let inGroup = B.ch("""
            {"substrate":"number","visibility":"unlisted","goal":{"type":"reach","aggregation":"sum"},"template":{"unit":"km","scale":1}}
            """, uri: "\(B.GROUP)/\(B.MIRA)/\(B.NS).challenge/c2", space: B.GROUP)
        let groupRun = B.T("number", "grun", B.run.value.merging(["visibility": "unlisted"]) { $1 }, space: B.GROUP)
        let personal = B.T("number", "prun", B.run.value, space: B.SPACE)
        #expect(Self.fits(inGroup, [B.run, groupRun, personal]) == ["grun"])
        #expect(Challenge.compatibleTrackers(inGroup, trackers: [B.run, groupRun], spaceOf: { space, _ in space }).count == 1)
        // A record that names its space only in its URI, as an optimistic one may.
        var bare = groupRun
        bare.space = nil
        #expect(Self.fits(inGroup, [bare]) == ["grun"])
        #expect(Self.fits(Self.km, [bare]) == [])
    }

    @Test func compatibleInputs() {
        func pub(_ t: TrackerRef) -> TrackerRef { B.with(t, ["visibility": "public"]) }
        let streak = B.ch("""
            {"substrate":"number","goal":{"type":"streak","cadence":{"frequency":"daily"}},"template":{"inputMethod":"toggle","scale":0}}
            """)
        #expect(Self.fits(streak, [B.with(B.water, without: ["unit"]), pub(B.mood), B.stretch]) == ["stretch"])
        func count(_ template: String) -> ChallengeRef {
            B.ch(#"{"substrate":"number","goal":{"type":"reach","aggregation":"sum","targetValue":40},"template":\#(template)}"#)
        }
        let waters = [B.water, B.with(B.water, ["inputMethod": "value"], rkey: "water2"),
                      B.with(B.water, without: ["inputMethod"], rkey: "water3"),
                      B.with(B.water, ["inputMethod": "timer"], rkey: "water4")]
        #expect(Self.fits(count(#"{"inputMethod":"counter","unit":"glasses","scale":0}"#), waters) == ["water", "water2", "water3", "water4"])
        #expect(Self.fits(count(#"{"unit":"glasses","scale":0}"#), [B.water]).count == 1)
        #expect(Self.fits(count(#"{"inputMethod":"toggle","unit":"glasses","scale":0}"#), [B.water]).isEmpty)

        let rate = B.ch("""
            {"substrate":"number","goal":{"type":"reach","aggregation":"mean","targetValue":4},
             "template":{"inputMethod":"rating","scale":0,"rating":{"min":1,"max":5}}}
            """)
        let moods = [pub(B.mood), B.with(pub(B.mood), ["rating": ["min": 1, "max": 10]], rkey: "mood10"),
                     B.with(pub(B.mood), without: ["rating"], rkey: "moodNo"),
                     B.with(pub(B.mood), ["rating": ["min": 1, "max": 5, "labels": ["Bad", "Meh", "OK", "Good", "Great"]]], rkey: "moodW")]
        #expect(Self.fits(rate, moods) == ["mood", "moodNo", "moodW"])

        let notes = B.ch(#"{"substrate":"list","goal":{"type":"reach","targetValue":30},"template":{"inputMethod":"note"}}"#)
        #expect(Self.fits(notes, [B.garden, B.with(B.garden, ["inputMethod": "composer"], rkey: "g2"),
                                  B.with(B.garden, ["inputMethod": "choice", "vocabulary": ["A"]], rkey: "g3")]) == ["garden", "g2", "g3"])
        #expect(Self.fits(B.ch(#"{"substrate":"project","template":{}}"#), [B.shed]).count == 1)
    }

    @Test func compatibleColumns() {
        let text = #"{"key":"exercise","label":"Exercise","type":"text"}"#
        let reps = #"{"key":"reps","label":"Reps","type":"number","scale":0}"#
        func weight(_ unit: String = "kg", _ scale: Int = 1) -> String {
            #"{"key":"weight","label":"Weight","type":"number","unit":"\#(unit)","scale":\#(scale)}"#
        }
        let tpl = "[\(text),\(reps),\(weight())]"
        func bound(_ basis: String, _ key: String) -> ChallengeRef {
            B.ch("""
                {"substrate":"dataset","goal":{"type":"reach","basis":"\(basis)","key":"\(key)","aggregation":"sum"},
                 "template":{"inputMethod":"form","fields":\(tpl),"rollups":[{"key":"volume","label":"Volume","expr":"reps * weight"}]}}
                """)
        }
        func ds(_ rkey: String, _ fields: String, _ expr: String = "reps * weight") -> TrackerRef {
            B.T("dataset", rkey, #"{"name":"x","inputMethod":"form","fields":\#(fields),"rollups":[{"key":"volume","expr":"\#(expr)"}]}"#)
        }
        let all = [ds("same", tpl, "reps*weight"), ds("lbs", "[\(text),\(reps),\(weight("lb"))]"),
                   ds("fine", "[\(text),\(reps),\(weight("kg", 2))]"),
                   ds("text", #"[\#(text),{"key":"reps","label":"Reps","type":"text"},\#(weight())]"#),
                   ds("other", tpl, "reps + weight")]
        #expect(Self.fits(bound("field", "weight"), all) == ["same", "text", "other"])
        #expect(Self.fits(bound("field", "reps"), all) == ["same", "lbs", "fine", "other"])
        #expect(Self.fits(bound("rollup", "volume"), all) == ["same"])
        let feel = B.ch("""
            {"substrate":"dataset","goal":{"type":"reach","basis":"field","key":"feel","aggregation":"mean"},
             "template":{"inputMethod":"form","fields":[{"key":"feel","type":"rating"}]}}
            """)
        #expect(Self.fits(feel, [ds("r5", #"[{"key":"feel","type":"rating","rating":{"min":1,"max":5}}]"#),
                                 ds("r10", #"[{"key":"feel","type":"rating","rating":{"min":1,"max":10}}]"#)]) == ["r5"])
        let old = B.ch("""
            {"substrate":"dataset","goal":{"type":"reach","basis":"field","key":"weight","aggregation":"sum"},"template":{"inputMethod":"form"}}
            """)
        #expect(Self.fits(old, all).count == all.count)
    }

    // MARK: Units (D-24, D-25)

    static func measured(_ rkey: String, _ extra: JSONObject = [:]) -> TrackerRef {
        B.T("number", rkey, (["name": .string(rkey), "inputMethod": "value", "dimension": "distance", "unit": "m",
                              "scale": 3] as JSONObject).merging(extra) { $1 })
    }

    @Test func measuredTemplates() {
        let base: JSONObject = ["inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
        #expect(Challenge.templateFromTracker(Self.measured("mrun")) == base)
        #expect(Challenge.templateFromTracker(Self.measured("yards", ["unitOverride": "yd"])) == base)
        let free: JSONObject = ["inputMethod": "value", "unit": "m", "scale": 3]
        #expect(Challenge.templateFromTracker(Self.measured("conn", ["connection": ["collection": "app.bsky.feed.post", "metric": "count"]])) == free)
        #expect(Challenge.templateFromTracker(Self.measured("odd", ["dimension": "furlongs"])) == free)
        let pinned = B.T("dataset", "pc", """
            {"inputMethod":"form",
             "fields":[{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1,"unitOverride":"lb",
                        "precision":{"unit":"lb","places":0}}],
             "rollups":[{"key":"vol","label":"Volume","expr":"weight * 2","dimension":"mass","unit":"g"}]}
            """)
        let tpl = Challenge.templateFromTracker(pinned)
        #expect(tpl["fields"]?.arrayValue == B.list(#"[{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1}]"#))
        #expect(tpl["rollups"] == pinned.value["rollups"])
        let draft = Challenge.templateFromDraft(Draft()) { _ in
            (["inputMethod": "value"] as JSONObject).merging(Units.measureFields("distance", picked: "yd", system: .metric)!) { $1 }
        }
        #expect(draft == base)

        let kms = Self.measured("kms", ["unit": "km", "scale": 1])
        let m = Challenge.metric(tracker: kms)
        #expect(m.dimension == "distance" && m.unit == "m" && m.scale == 3)
        #expect(Challenge.metric(tracker: B.run).dimension == nil)
        #expect(Challenge.metric(challenge: B.ch(["substrate": "number", "template": .object(base)])).dimension == "distance")
        let dm = Challenge.metric(draft: ChallengeMetricDraft(substrate: "number", inputMethod: "value",
                                                              config: ["dimension": "mass", "unit": "kg", "scale": 1]))
        #expect(dm.dimension == "mass" && dm.unit == "g" && dm.scale == 1)
        #expect(Challenge.metric(draft: ChallengeMetricDraft(substrate: "number", inputMethod: "counter", config: ["dimension": "mass"])).dimension == nil)
        // Node.
        let mi = Challenge.metric(draft: ChallengeMetricDraft(substrate: "number", inputMethod: "value",
                                                              config: ["dimension": "distance", "unit": "mi", "scale": 2]))
        #expect(mi.unit == "m" && mi.scale == 3 && mi.dimension == "distance")
        #expect(Challenge.metric(challenge: B.ch(["substrate": "dataset", "template": .object(base)])).json["dimension"] == nil)
    }

    @Test func compatibleMeasures() {
        let base = #"{"inputMethod":"value","dimension":"distance","unit":"m","scale":3}"#
        let km = B.ch(#"{"substrate":"number","goal":{"type":"reach","aggregation":"sum","targetValue":100000000},"template":\#(base)}"#)
        let mrun = Self.measured("mrun"), kms = Self.measured("kms", ["unit": "km", "scale": 1])
        let pool = [mrun, Self.measured("yards", ["unitOverride": "yd"]), Self.measured("miles", ["unitOverride": "mi"]), kms,
                    Self.measured("lift", ["dimension": "mass", "unit": "g", "scale": 1]), B.run]
        #expect(Self.fits(km, pool) == ["mrun", "yards", "miles", "kms"])
        #expect(Self.fits(Self.km, [mrun, kms, B.run]) == ["run"])
        #expect(Self.fits(km, [B.run]) == [])
        let mass = #"{"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1}"#
        let field = B.ch("""
            {"substrate":"dataset","goal":{"type":"reach","basis":"field","key":"weight","aggregation":"sum"},
             "template":{"inputMethod":"form","fields":[\(mass)]}}
            """)
        func ds(_ rkey: String, _ extra: String) -> TrackerRef {
            B.T("dataset", rkey, #"{"inputMethod":"form","fields":[{"key":"weight","label":"Weight","type":"number",\#(extra)}]}"#)
        }
        #expect(Self.fits(field, [ds("kg", #""dimension":"mass","unit":"g","scale":1"#),
                                  ds("lbpin", #""dimension":"mass","unit":"g","scale":1,"unitOverride":"lb""#),
                                  ds("free", #""unit":"g","scale":1"#),
                                  ds("dist", #""dimension":"distance","unit":"m","scale":3"#)]) == ["kg", "lbpin"])
    }

    // MARK: Private columns (P8.3, D-26)

    static func cols(_ hr: String? = nil, _ cal: String? = nil) -> JSONValue {
        func column(_ text: String, _ visibility: String?) -> JSONValue {
            var o = B.json(text)
            o["visibility"] = visibility.map(JSONValue.string)
            return .object(o)
        }
        return .array([column(#"{"key":"distance","label":"Distance","type":"number","unit":"km","scale":1}"#, nil),
                       column(#"{"key":"hr","label":"Heart rate","type":"number","scale":0}"#, hr),
                       column(#"{"key":"cal","label":"Calories","type":"number","scale":0}"#, cal)])
    }

    static let rollups: JSONValue = [["key": "effort", "label": "Effort", "expr": "hr * 2"],
                                     ["key": "burn", "label": "Burn", "expr": "cal + distance"]]

    static func ride(_ rkey: String, _ hr: String? = nil, _ cal: String? = nil, _ extra: JSONObject = [:],
                     space: String? = nil) -> TrackerRef {
        B.T("dataset", rkey, (["name": "Ride", "inputMethod": "form", "fields": cols(hr, cal), "rollups": rollups] as JSONObject)
            .merging(extra) { $1 }, space: space)
    }

    static func rideChallenge(_ goal: String, uri: String = "at://\(B.MIRA)/\(B.NS).challenge/p1", space: String? = nil) -> ChallengeRef {
        B.ch(["substrate": "dataset", "goal": .object(B.json(goal)),
              "template": ["inputMethod": "form", "fields": cols(), "rollups": rollups]], uri: uri, space: space)
    }

    static func bound(_ basis: String, _ key: String) -> String {
        #"{"type":"reach","basis":"\#(basis)","key":"\#(key)","aggregation":"sum"}"#
    }

    static func rideRow(_ t: TrackerRef, _ rkey: String, _ date: String, _ hr: Int) -> EntryRef {
        B.E(t, rkey, #"{"date":"\#(date)","fields":[{"key":"distance","value":300},{"key":"hr","value":\#(hr)},{"key":"cal","value":400}]}"#)
    }

    @Test func privateColumnsNeverInATemplate() {
        let priv = Self.ride("priv", "private", "unlisted")
        #expect(Challenge.templateFromTracker(priv)["fields"] == Self.cols())
        #expect(Challenge.buildTemplate(tracker: priv)["fields"] == Self.cols())
        #expect(Challenge.templateFromDraft(Draft()) { _ in ["inputMethod": "form", "fields": Self.cols("private", "unlisted")] }["fields"]
            == Self.cols())
        let older = B.ch(["template": ["inputMethod": "form", "fields": Self.cols("private")]])
        #expect(Challenge.buildTemplate(challenge: older) == ["inputMethod": "form", "fields": Self.cols()])
        #expect(older.value["template"]?.objectValue?["fields"] == Self.cols("private"))
    }

    @Test func privateColumnsNeverCount() {
        let pool = [Self.ride("pub"), Self.ride("hrPriv", "private"), Self.ride("hrOff", "unlisted"), Self.ride("calPriv", nil, "private")]
        #expect(Self.fits(Self.rideChallenge(Self.bound("field", "hr")), pool) == ["pub", "hrOff", "calPriv"])
        #expect(Self.fits(Self.rideChallenge(Self.bound("rollup", "effort")), pool) == ["pub", "hrOff", "calPriv"])
        #expect(Self.fits(Self.rideChallenge(Self.bound("rollup", "burn")), pool) == ["pub", "hrPriv", "hrOff"])
        #expect(Self.fits(Self.rideChallenge(Self.bound("field", "distance")), pool) == Self.ids(pool))
        #expect(Self.fits(Self.rideChallenge(#"{"type":"reach","basis":"count"}"#), pool) == Self.ids(pool))
        let group = Self.rideChallenge(Self.bound("field", "hr"), uri: "\(B.GROUP)/\(B.MIRA)/\(B.NS).challenge/p2", space: B.GROUP)
        let groupRide = Self.ride("gride", "private", nil, ["visibility": "unlisted"], space: B.GROUP)
        #expect(Self.fits(group, [groupRide]) == ["gride"])
        let scored = Self.score(group, groupRide, [Self.rideRow(groupRide, "e1", "2026-10-05", 150)])
        #expect(scored?.stopped == nil && scored?.current == 150)
    }

    @Test func stopped() throws {
        let priv = Self.ride("hrPriv", "private"), off = Self.ride("hrOff", "unlisted"), pub = Self.ride("pub")
        let hr = Self.rideChallenge(Self.bound("field", "hr"))
        let rows = { (t: TrackerRef) in [Self.rideRow(t, "e1", "2026-10-05", 150), Self.rideRow(t, "e2", "2026-10-06", 140)] }
        let stopped = try #require(Self.score(hr, priv, rows(priv)))
        #expect(stopped == GoalStatus(type: "reach", label: "", indeterminate: true,
                                      stopped: ChallengeCountProblem(key: "hr", label: "Heart rate")))
        #expect(stopped.stopped?.code == "private")
        #expect(!"\(stopped)".contains("150") && !"\(stopped)".contains("290"))
        // A row joined with its part is still never read.
        let entry = B.E(priv, "e3", #"{"date":"2026-10-05","fields":[{"key":"distance","value":300}]}"#)
        let part = RepoRecord(uri: "\(B.SPACE)/\(B.DID)/\(B.NS).entryPart/e3", rkey: "e3", collection: "\(B.NS).entryPart",
                              space: B.SPACE, value: ["entry": .string(entry.uri), "tracker": .string(priv.uri),
                                                      "fields": [["key": "hr", "value": 187]], "createdAt": "2026-10-05T08:00:00.000Z"])
        let joined = try #require(FieldPrivacy.joinPart(entry, part, tracker: priv))
        #expect(joined.part != nil && Self.score(hr, priv, [joined]) == stopped)
        #expect(Self.score(Self.rideChallenge(Self.bound("rollup", "effort")), priv, rows(priv))?.stopped
            == ChallengeCountProblem(key: "effort", label: "Effort"))
        let counts = try #require(Self.score(hr, off, rows(off)))
        #expect(counts.stopped == nil && counts.current == 290 && !counts.indeterminate)
        #expect(Self.score(hr, pub, [Self.rideRow(pub, "e1", "2026-10-05", 150)])?.current == 150)
        #expect(Self.score(Self.rideChallenge(Self.bound("field", "distance")), priv, rows(priv))?.stopped == nil)

        #expect(Challenge.stoppedWords(stopped, trackerName: "Ride") == "Heart rate is private now, so Ride doesn’t count here.")
        #expect(Challenge.stoppedWords(stopped, trackerName: "") == "Heart rate is private now, so your tracker doesn’t count here.")
        #expect(Challenge.stoppedWords(counts, trackerName: "Ride") == "" && Challenge.stoppedWords(nil, trackerName: "Ride") == "")
        // Node.
        func words(_ key: String, _ label: String, _ name: String?) -> String {
            Challenge.stoppedWords(GoalStatus(stopped: ChallengeCountProblem(key: key, label: label)), trackerName: name)
        }
        #expect(words("hr", "", "  ") == "hr is private now, so your tracker doesn’t count here.")
        #expect(words("", "", "Ride") == "What it counts is private now, so Ride doesn’t count here.")
        #expect(words("hr", " Heart rate ", " Ride ") == "Heart rate is private now, so Ride doesn’t count here.")
    }

    @Test func stoppedEchoesTheGoal() {
        // Node: the goal's `type` and `direction` as they are stored.
        let priv = Self.ride("hrPriv", "private")
        func status(_ extra: JSONObject) -> GoalStatus? {
            let goal = (["basis": "field", "key": "hr"] as JSONObject).merging(extra) { $1 }
            return Self.score(B.ch(["substrate": "dataset", "goal": .object(goal)]), priv, [])
        }
        for (raw, want) in [("sideways" as JSONValue, "sideways"), ("", "none"), (.null, "none"), (5, "5")] {
            #expect(status(["type": raw])?.type == want)
        }
        #expect(status([:])?.type == "none" && status([:])?.direction == nil)
        #expect(status(["type": "reach", "direction": "increase"])?.direction == "increase")
        #expect(status(["type": "limit", "direction": "sideways"])?.direction == "sideways")
        #expect(status(["direction": ""])?.direction == "" && status(["direction": .null])?.direction == nil)
    }

    // MARK: Scoring

    @Test func ownGoalCountsTheWindow() throws {
        func books(_ goal: JSONObject, createdAt: String = "2026-09-01T08:00:00.000Z") -> TrackerRef {
            B.T("number", "books", ["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0,
                                    "goal": .object((["type": "reach", "aggregation": "sum", "direction": "increase",
                                                      "targetValue": 100] as JSONObject).merging(goal) { $1 }),
                                    "createdAt": .string(createdAt)])
        }
        func rows(_ t: TrackerRef) -> [EntryRef] {
            [B.E(t, "b1", #"{"date":"2026-10-05","value":3}"#), B.E(t, "b2", #"{"date":"2026-10-20","value":2}"#),
             B.E(t, "b3", #"{"date":"2026-09-20","value":7}"#)]
        }
        func own(_ t: TrackerRef) -> Double? { B.engine.deriveGoalStatus(t, entries: rows(t), now: B.NOW).current }
        func scored(_ t: TrackerRef, _ extra: String = "{}") -> GoalStatus? { Self.score(B.ch(extra), t, rows(t)) }
        let started = books(["countFrom": "start", "startDate": "2026-10-15T12:00:00.000Z"])
        #expect(own(started) == 2)
        #expect(scored(started)?.current == 5 && scored(started)?.target == 100 && scored(started)?.label == "5 / 100 books")
        #expect(scored(books([:]))?.current == 5)
        let withGoal = scored(started, #"{"goal":{"type":"reach","aggregation":"sum","targetValue":4}}"#)
        #expect(withGoal?.current == 5 && withGoal?.target == 4 && withGoal?.met == true)
        #expect(started.goal?.countFromRaw == "start" && started.goal?.startDate == "2026-10-15T12:00:00.000Z")
        // Node.
        #expect(scored(started, #"{"goal":{}}"#)?.current == 5)
        let only = books(["startDate": "2026-10-15T12:00:00.000Z"])
        #expect(own(only) == 12 && scored(only)?.current == 5)
        let all = books(["countFrom": "all", "startDate": "2026-10-15T12:00:00.000Z"])
        #expect(own(all) == 12 && scored(all)?.current == 5)
        let created = books(["countFrom": "start"], createdAt: "2026-10-10T08:00:00.000Z")
        #expect(own(created) == 2 && scored(created)?.current == 5)
        let early = books(["countFrom": "start", "startDate": "2026-09-01T12:00:00.000Z"])
        #expect(own(early) == 12 && scored(early)?.current == 5)
        #expect(Self.score(B.ch("{}", window: false), started, rows(started))?.current == 12)
        #expect(Self.score(B.ch("{}"), nil, []) == nil)
        #expect(Challenge.progress(nil, tracker: started, entries: [], now: B.NOW, engine: B.engine) == nil)
    }

    @Test func projects() {
        let steps = B.T("project", "p", #"{"milestones":[{"done":true},{"done":true,"trackerUri":"at://x"},{"title":"b"},null]}"#)
        let s = Self.score(B.ch(#"{"substrate":"project"}"#), steps, [])
        #expect(s == GoalStatus(type: "project", met: false, progress: 0.25, current: 1, target: 4, unit: "milestones",
                                label: "1 / 4 milestones"))
        let none = Self.score(B.ch(#"{"substrate":"project"}"#), B.T("project", "p", "{}"), [])
        #expect(none?.met == false && none?.progress == nil && none?.label == "0 / 0 milestones")
    }

    // MARK: Workouts (P8.5, D-28)

    @Test func workoutTemplates() {
        let running = B.workout("running", "run", ["icon": "🏃", "fields": B.ownedRun])
        let tpl = Challenge.templateFromTracker(running)
        #expect(tpl == ["inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": B.columns("run")])
        #expect(running.value["fields"] == B.ownedRun)
        #expect(Challenge.buildTemplate(tracker: running) == tpl.merging(["icon": "🏃"]) { $1 })
        #expect(Challenge.templateFromTracker(B.workout("kayak", "kayak"))["sport"] == "kayak")
        let bare = Challenge.templateFromTracker(B.workout("bare", nil))
        #expect(bare["entryMode"] == "workout" && bare["sport"] == nil)
        #expect(Challenge.buildTemplate(challenge: B.ch(["template": .object(tpl)])) == tpl)
        let swim = Challenge.templateFromDraft(Draft()) { _ in B.workout("s", "swim").value }
        #expect(swim == ["inputMethod": "form", "entryMode": "workout", "sport": "swim", "fields": B.columns("swim")])
        let form = B.T("dataset", "lift", #"{"name":"Lift","inputMethod":"form","fields":[{"key":"reps","label":"Reps","type":"number"}]}"#)
        #expect(Challenge.templateFromTracker(form) == ["inputMethod": "form", "fields": form.value["fields"]!])
        #expect(Challenge.templateFromTracker(B.with(form, ["entryMode": "generic", "sport": "run"]))["entryMode"] == nil)
        let darts = B.T("game", "darts", """
            {"name":"Darts","inputMethod":"scorecard","entryMode":"cricket","format":"versus",
             "roundFields":[{"key":"marks","label":"Marks","type":"number"}]}
            """)
        #expect(Challenge.templateFromTracker(darts) == ["inputMethod": "scorecard"])

        let swims = B.workout("swim", "swim", ["name": "Pool swims"]), ride = B.workout("ride", "ride", ["name": "Cycling"])
        let ms = Challenge.metric(tracker: swims)
        #expect(ms.entryMode == "workout" && ms.sport == "swim" && ms.json.keys.sorted()
            == ["entryMode", "fields", "inputMethod", "rating", "rollups", "scale", "sport", "substrate", "unit"])
        let fromTpl = Challenge.metric(challenge: B.ch(["substrate": "dataset", "template": .object(Challenge.templateFromTracker(swims))]))
        let fromDraft = Challenge.metric(draft: ChallengeMetricDraft(substrate: "dataset", inputMethod: "form", config:
            ["entryMode": "workout", "sport": "swim", "fields": B.columns("swim")]))
        #expect(fromTpl == ms && fromDraft.entryMode == "workout" && fromDraft.sport == "swim")
        func unit(_ m: ChallengeMetric, _ viewer: UnitsViewer) -> String {
            Figures.figureUnit(FigureHolder(jsObject: m.json), FigureOpts(field: .column("distance")), viewer: viewer)
        }
        let rm = Challenge.metric(tracker: ride)
        #expect(unit(ms, B.metric) == "m" && unit(fromTpl, B.metric) == "m" && unit(rm, B.metric) == "km")
        #expect(unit(ms, B.imperial) == "yd" && unit(fromDraft, B.imperial) == "yd" && unit(rm, B.imperial) == "mi")
        for m in [Challenge.metric(tracker: form), Challenge.metric(tracker: darts),
                  Challenge.metric(challenge: B.ch(#"{"substrate":"number","template":{"inputMethod":"value","entryMode":"workout"}}"#))] {
            #expect(m.entryMode == nil && m.sport == nil)
        }
    }

    @Test func workoutChallenges() {
        let running = Challenge.templateFromTracker(B.workout("running", "run", ["fields": B.ownedRun]))
        let swim = B.workout("swim", "swim", ["name": "Pool swims"]), ride = B.workout("ride", "ride", ["name": "Cycling"])
        let freeKm = B.T("dataset", "freeKm", """
            {"name":"Log","inputMethod":"form","fields":[{"key":"distance","label":"Distance","type":"number","unit":"km","scale":1}]}
            """)
        let pinned = B.workout("pinned", "run", ["fields": B.columns("run", ["distance": ["unitOverride": "mi"]])])
        let pool = [B.workout("mine", "run"), ride, swim, freeKm, pinned]
        func challenge(_ goal: String, _ template: JSONObject) -> ChallengeRef {
            B.ch(["substrate": "dataset", "goal": .object(B.json(goal)), "template": .object(template)])
        }
        let distance = #"{"type":"reach","basis":"field","key":"distance","aggregation":"sum","targetValue":100000000}"#
        let count = #"{"type":"reach","basis":"count"}"#
        #expect(Self.fits(challenge(distance, running), pool) == ["mine", "pinned"])
        #expect(Self.fits(challenge(count, running), pool) == ["mine", "pinned"])
        var anySport = running
        anySport["sport"] = nil
        #expect(Self.fits(challenge(count, anySport), pool) == ["mine", "ride", "swim", "pinned"])
        #expect(Self.fits(challenge(count, Challenge.templateFromTracker(freeKm)), pool) == Self.ids(pool))
        #expect(Self.fits(challenge(Self.bound("field", "cadence"), Challenge.templateFromTracker(ride)), pool) == ["ride"])

        let mine = pool[0]
        let rows = [B.E(mine, "a", #"{"date":"2026-10-05","fields":[{"key":"distance","value":10200000},{"key":"moving","value":3130}]}"#),
                    B.E(mine, "b", #"{"date":"2026-10-05","fields":[{"key":"distance","value":5000000}]}"#),
                    B.E(mine, "c", #"{"date":"2026-09-30","fields":[{"key":"distance","value":8000000}]}"#)]
        let s = Self.score(challenge(distance, running), mine, rows)
        #expect(s?.stopped == nil && s?.current == 15200 && s?.target == 100_000)
        #expect(Self.score(challenge(distance, running), B.workout("hrPriv", "run", ["fields": B.ownedRun]), rows)?.stopped == nil)
    }
}
