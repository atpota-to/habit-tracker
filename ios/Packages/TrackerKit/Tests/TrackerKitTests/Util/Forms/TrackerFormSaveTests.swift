// A settings Save over a record that moved on meanwhile, against the groups of
// the same names in `scripts/check-tracker-form.mjs`
// (`src/utils/trackerForm.js#settleDraft`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormSaveTests {
    typealias F = FormsFixture

    static let metric: JSONObject = F.object("""
    {"key":"week","label":"This week","basis":"value","aggregation":"sum","period":"week","goal":{"direction":"increase","targetValue":20}}
    """)
    static let count: JSONObject = F.object("""
    {"key":"days","label":"Days","basis":"count","aggregation":"count","period":"week","goal":{"direction":"increase","targetValue":3}}
    """)

    static func number(_ value: JSONObject) -> TrackerRef {
        F.tracker(.number, "n", ["name": "Distance", "inputMethod": "value", "scale": 0, "unit": "km", "visibility": "public"].merging(value) { $1 })
    }

    static func number(_ text: String) -> TrackerRef { number(F.object(text)) }

    /// The record a Save leaves, as the settings form writes it.
    static func saved(_ initial: TrackerDraft, _ draft: TrackerDraft, _ t: TrackerRef, _ count: Int, _ system: UnitSystem = .metric) -> JSONObject {
        let locks = TrackerForm.locks(for: t, count: count)
        var value = TrackerForm.settingsPatch(initial, draft, t, locks, system: system, cal: F.cal).applied(to: t.value)
        let goal = TrackerForm.settingsGoal(initial, draft, t, locks, goalBase: initial.goal, system: system, cal: F.cal)
        if goal.changed { value["goal"] = goal.goal?.json }
        return value
    }

    static func at(_ v: JSONObject, _ path: String) -> JSONValue? {
        path.split(separator: ".").reduce(JSONValue.object(v) as JSONValue?) { value, key in
            Int(key).map { i in value?.arrayValue.flatMap { $0.indices.contains(i) ? $0[i] : nil } } ?? value?.objectValue?[String(key)]
        }
    }

    static func precision(_ d: TrackerDraft, _ scale: Int) -> TrackerDraft { TrackerForm.setPrecision(d, scale, viewer: F.metric) }
    static func measure(_ d: TrackerDraft, _ dimension: String, _ unit: String? = nil) -> TrackerDraft {
        TrackerForm.setMeasure(d, dimension, unit: unit, system: .metric)
    }

    static func edited(_ d: TrackerDraft, _ edit: (inout TrackerDraft) -> Void) -> TrackerDraft {
        var out = d
        edit(&out)
        return out
    }

    static let amount: JSONObject = [
        "presets": [["id": "a", "value": 5, "op": "add"]], "entry": ["method": "manual", "min": 1, "max": 40, "step": 2],
        "goal": ["type": "reach", "aggregation": "sum", "targetValue": 20, "checkpoints": [["value": 10]]],
        "metrics": [.object(metric), .object(count)],
    ]

    // MARK: - An amount's precision

    @Test func figuresAreWrittenAtThePrecisionThatIsSaved() {
        let t = Self.number(Self.amount), opened = F.draft(t), tenths = Self.precision(opened, 1)
        #expect(tenths.config.presets?.first?.value == "5" && tenths.goal?.raw["targetValue"] == 200)
        // Nothing logged: all of it at one place, a count's target left.
        let free = Self.saved(opened, tenths, t, 0)
        #expect(free["scale"] == 1 && Self.at(free, "presets.0.value") == 50 && Self.at(free, "goal.targetValue") == 200
            && Self.at(free, "goal.checkpoints.0.value") == 100)
        #expect(Self.at(free, "metrics.0.goal.targetValue") == 200 && Self.at(free, "metrics.1.goal.targetValue") == 3)
        #expect(free["entry"] == ["method": "manual", "min": 10, "max": 400, "step": 20])
        // A first entry meanwhile holds the precision, so nothing moves.
        #expect(Self.saved(opened, tenths, t, 1) == t.value)
        // Figures typed at the unsaved precision are the figures they read.
        let typed = Self.edited(tenths) {
            $0.config.presets?[0].value = "7"
            $0.goal?.raw["targetValue"] = 250
            $0.metrics?[0].raw["goal"] = ["direction": "increase", "targetValue": 300]
        }
        let held = Self.saved(opened, typed, t, 1)
        #expect(held["scale"] == 0 && Self.at(held, "presets.0.value") == 7 && Self.at(held, "goal.targetValue") == 25)
        #expect(Self.at(held, "goal.checkpoints.0.value") == 10 && Self.at(held, "metrics.0.goal.targetValue") == 30)
    }

    /// A goal that counts entries is no figure of the amount's.
    @Test func aCountIsLeftAlone() {
        let d = F.pick(.amount).with(#"{"config":{"scale":0},"goal":{"type":"reach","basis":"count","targetValue":20}}"#)
        #expect(Self.precision(d, 1).goal == d.goal && Self.precision(d, 1).config.scale == 1)
    }

    /// Another device changed the precision while the form was open.
    @Test func aPrecisionChangedElsewhere() {
        let t = Self.number(Self.amount), opened = F.draft(t)
        let now = F.changed(t, """
        {"scale":1,"presets":[{"id":"a","value":50,"op":"add"}],"entry":{"method":"manual","min":10,"max":400,"step":20},
         "goal":{"type":"reach","aggregation":"sum","targetValue":200,"checkpoints":[{"value":100}]},
         "metrics":[{"key":"week","label":"This week","basis":"value","aggregation":"sum","period":"week","goal":{"direction":"increase","targetValue":200}},
                    {"key":"days","label":"Days","basis":"count","aggregation":"count","period":"week","goal":{"direction":"increase","targetValue":3}}]}
        """)
        #expect(Self.saved(opened, Self.edited(opened) { $0.name = "Miles" }, now, 0) == now.value.merging(["name": "Miles"]) { $1 })
        let more = Self.saved(opened, Self.edited(opened) {
            $0.config.presets?[0].value = "8"
            $0.goal?.raw["targetValue"] = 30
        }, now, 0)
        #expect(more["scale"] == 1 && Self.at(more, "presets.0.value") == 80 && Self.at(more, "goal.targetValue") == 300
            && Self.at(more, "goal.checkpoints.0.value") == 100)
    }

    /// 5 and 30 read 5 and 30, whatever the precision they land in.
    @Test func aFigureReadsTheSame() {
        func value(_ from: Int, _ target: Int) -> JSONObject {
            let p = Int(Scale.pow10[from])
            return ["scale": .int(from), "presets": [["id": "a", "value": .int(5 * p), "op": "add"]],
                    "goal": ["type": "limit", "aggregation": "sum", "targetValue": .int(target * p)]]
        }
        for from in 0 ... 2 { for to in 0 ... 2 { for other in 0 ... 2 { for count in 0 ... 1 {
            let opened = F.draft(Self.number(value(from, 20)))
            let mine = Self.edited(Self.precision(opened, to)) { $0.goal?.raw["targetValue"] = .int(30 * Int(Scale.pow10[to])) }
            let v = Self.saved(opened, mine, Self.number(value(other, 20)), count), p = Int(Scale.pow10[Scale.clamp(v["scale"])])
            #expect(Self.at(v, "presets.0.value") == .int(5 * p) && Self.at(v, "goal.targetValue") == .int(30 * p), "\(from) \(to) \(other) \(count)")
            if count == 1 { #expect(v["scale"] == .int(other)) }
        } } } }
    }

    // MARK: - What it measures

    @Test func aMeasureArrivingLocked() {
        let t = Self.number(#"{"presets":[{"id":"a","value":5,"op":"set"}],"goal":{"type":"reach","aggregation":"sum","targetValue":20}}"#)
        let opened = F.draft(t), metres = Self.measure(opened, "distance", "km")
        #expect(metres.goal?.raw["targetValue"] == 20_000_000)
        // Locked as a plain amount: 5 km and 20 km stay 5 and 20.
        #expect(Self.saved(opened, metres, t, 1) == t.value)
        let typed = Self.edited(metres) { $0.goal?.raw["targetValue"] = 25_000_000 }
        #expect(Self.at(Self.saved(opened, typed, t, 1), "goal.targetValue") == 25)
        let free = Self.saved(opened, metres, t, 0)
        #expect(free["dimension"] == "distance" && free["scale"] == 3 && Self.at(free, "presets.0.value") == 5_000_000
            && Self.at(free, "goal.targetValue") == 20_000_000)
        // And a record made to measure elsewhere.
        let m = Self.number(free)
        let back = Self.saved(opened, Self.edited(opened) { $0.goal?.raw["targetValue"] = 30 }, m, 3)
        #expect(back["scale"] == 3 && Self.at(back, "goal.targetValue") == 30_000_000 && Self.at(back, "presets.0.value") == 5_000_000)
        #expect(Self.saved(F.draft(m), Self.measure(F.draft(m), ""), m, 2) == m.value)
    }

    // MARK: - A form's columns

    static let lifts = F.tracker(.dataset, "d", """
    {"name":"Lifts","inputMethod":"form","visibility":"public","fields":[{"key":"weight","label":"Weight","type":"number","unit":"kg","scale":0},
       {"key":"feel","label":"Feel","type":"rating","min":1,"max":5}],
     "goal":{"type":"reach","basis":"field","key":"weight","aggregation":"latest","targetValue":90},
     "metrics":[{"key":"best","label":"Best","basis":"field","field":"weight","aggregation":"max","period":"all","goal":{"direction":"increase","targetValue":100}}]}
    """)

    static func column(_ d: TrackerDraft, _ key: String, _ edit: (inout FieldDraftRow) -> Void) -> TrackerDraft {
        var rows = d.config.fields ?? []
        for i in rows.indices where rows[i].key == key { edit(&rows[i]) }
        return TrackerForm.setColumns(d, rows, system: .metric)
    }

    @Test func aColumnKeepsItsPrecision() throws {
        let f = Self.lifts, opened = F.draft(f), tenths = Self.column(opened, "weight") { $0.scale = 1 }
        #expect(tenths.goal?.raw["targetValue"] == 900 && tenths.metrics?.first?.raw["goal"]?.objectValue?["targetValue"] == 1000)
        let free = Self.saved(opened, tenths, f, 0)
        #expect(Self.at(free, "fields.0.scale") == 1 && Self.at(free, "goal.targetValue") == 900 && Self.at(free, "metrics.0.goal.targetValue") == 1000)
        #expect(Self.saved(opened, tenths, f, 1) == f.value)
        let row = try #require(opened.config.fields?.first)
        let kilos = TrackerForm.setColumnMeasure(opened, rowId: row.id, "mass", unit: "kg", system: .metric)
        #expect(kilos.goal?.raw["targetValue"] == 900_000 && Self.saved(opened, kilos, f, 1) == f.value)
        // A rating column's range is part of its answers.
        let wide = Self.column(opened, "feel") { ($0.rating.min, $0.rating.max) = (0, 10) }
        #expect(Self.at(Self.saved(opened, wide, f, 0), "fields.1.max") == 10)
        let held = Self.saved(opened, wide, f, 1)
        #expect(Self.at(held, "fields.1.min") == 1 && Self.at(held, "fields.1.max") == 5)
    }

    // MARK: - A lock that arrives while the form is open

    @Test func whatALockPutsBack() throws {
        let t = Self.number(#"{"presets":[{"id":"a","value":5,"op":"set"}],"goal":{"type":"reach","aggregation":"sum","targetValue":20}}"#)
        let opened = F.draft(t), tenths = Self.edited(Self.precision(opened, 1)) { $0.name = "Far" }
        func locked(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ count: Int) -> TrackerDraft? {
            TrackerForm.lockedDraft(initial, d, t, TrackerForm.locks(for: t, count: count), goalBase: initial.goal, system: .metric, cal: F.cal)
        }
        #expect(locked(opened, tenths, t, 0) == nil && locked(opened, opened, t, 1) == nil)
        let held = try #require(locked(opened, tenths, t, 1))
        #expect(Scale.clamp(held.config.scale) == 0 && held.config.presets?.first?.value == "5" && held.goal?.raw["targetValue"] == 20 && held.name == "Far")
        #expect(locked(opened, held, t, 1) == nil)
        #expect(locked(opened, Self.edited(opened) { $0.inputMethod = .counter }, t, 1)?.inputMethod == .value)
        let darts = F.tracker(.game, "g", """
        {"name":"Darts","format":"solo","roundFields":[{"key":"feel","label":"Feel","type":"rating","min":1,"max":5}],
         "scoring":{"basis":"rounds"},"visibility":"public"}
        """)
        let game = F.draft(darts)
        #expect(locked(game, Self.edited(game) { $0.config.roundFields?[0].rating.max = 10 }, darts, 1)?.config.roundFields?.first?.rating.max == 5)
    }

    /// The open form follows it: the page never shows what a Save would not
    /// write.
    @Test func theOpenFormFollowsALock() {
        let t = Self.number(Self.amount)
        var s = TrackerSettingsDraft(t, viewer: F.metric, cal: F.cal)
        s.draft = Self.edited(Self.precision(s.draft, 1)) { $0.name = "Far" }
        let logged = TrackerSettingsStanding(t, entries: [F.entry("2026-10-18", ["date": "2026-10-18", "value": 5])],
                                             checkins: [], areas: [], holding: [], privateOffered: false)
        s.follow(logged, viewer: F.metric, cal: F.cal)
        #expect(Scale.clamp(s.draft.config.scale) == 0 && s.draft.goal?.raw["targetValue"] == 20 && s.draft.name == "Far")
        #expect(s.save(logged, confirmed: false, viewer: F.metric, cal: F.cal) == .write([.update(RecordPatch(["name": "Far"]))]))
    }

    // MARK: - A free amount connected at another precision

    @Test func aStoredAmountRescaled() {
        let v = F.object("""
        {"goal":{"type":"reach","targetValue":20},"presets":[{"id":"a","value":5,"op":"add"}],"entry":{"min":1,"max":40},
         "metrics":[{"key":"m","basis":"value","aggregation":"sum","period":"week","goal":{"direction":"increase","targetValue":"soon"}}]}
        """)
        let out = TrackerForm.rescaleAmount(v, from: 0, to: 2)
        #expect(Self.at(out, "goal.targetValue") == 2000 && Self.at(out, "presets.0.value") == 500 && out["entry"] == ["min": 100, "max": 4000])
        // A target that isn't a number is left, never written as 0.
        #expect(out["metrics"] == nil && TrackerForm.rescaleAmount(v, from: 1, to: 1).isEmpty)
        let days: JSONObject = ["goal": ["type": "reach", "basis": "count", "targetValue": 12]]
        #expect(TrackerForm.rescaleAmount(days, from: 0, to: 2).isEmpty)
        #expect(Self.precision(F.draft(Self.number(days)), 1).goal?.raw["targetValue"] == 12)
    }

    // MARK: - A project's steps

    @Test func onlyWhatWasChangedOfEachStep() {
        let uri = "at://did:plc:me/to.atpota.tracker.number/run"
        func step(_ id: String, _ title: String, _ order: Int, _ rest: JSONObject = [:]) -> Milestone {
            Milestone(raw: ["id": .string(id), "title": .string(title), "order": .int(order)].merging(rest) { $1 })
        }
        func ids(_ out: [Milestone]) -> [String] { out.map { $0.raw["id"]?.stringValue ?? "" } }
        func merge(_ stored: [Milestone], _ rows: [MilestoneRow], _ opened: [MilestoneRow]) -> [Milestone] {
            TrackerForm.mergeMilestones(stored: stored, rows: rows, opened: opened)
        }
        let rows = [("a", "Plan"), ("b", "Tiles"), ("c", "Paint")].map { MilestoneRow(id: $0.0, title: $0.1, link: .unlinked) }
        let stored = [step("a", "Plan", 0, ["trackerUri": .string(uri)]), step("b", "Tiles", 1, ["done": true, "doneAt": "x"]), step("c", "Paint", 2, ["done": false])]
        var rename = rows
        rename[1].title = "Lay tiles"
        // One linked meanwhile stays linked, the one renamed still done.
        let out = merge(stored, rename, rows)
        #expect(out[0].raw["trackerUri"] == .string(uri) && out[0].raw["done"] == nil)
        #expect(out[1].raw["title"] == "Lay tiles" && out[1].raw["done"] == true && out[1].raw["doneAt"] == "x")
        // Renamed, added and removed elsewhere.
        let elsewhere = [step("a", "Plan it", 0), step("n", "Grout", 1), step("c", "Paint", 2)], new = MilestoneRow(id: "z", title: "Clean up")
        let merged = merge(elsewhere, rename + [new], rows)
        #expect(merged.map { [$0.raw["id"], $0.raw["title"], $0.raw["order"]] }
            == [["a", "Plan it", 0], ["b", "Lay tiles", 1], ["n", "Grout", 2], ["c", "Paint", 3], ["z", "Clean up", 4]])
        #expect(ids(merge(elsewhere, rows + [new], rows)) == ["a", "n", "c", "z"])
        #expect(ids(merge(stored, [rows[0], rows[2]], rows)) == ["a", "c"])
        // Moved here: this order; moved elsewhere: that one.
        #expect(ids(merge(elsewhere, [rows[2], rows[0], rows[1]], rows)) == ["c", "a", "n"])
        #expect(ids(merge([step("c", "Paint", 0), step("a", "Plan", 1), step("b", "Tiles", 2)], rename, rows)) == ["c", "a", "b"])
        // Unlinked here, and linked here.
        var linked = rows
        linked[0].link = .linked(uri)
        let un = merge(stored, rows, linked)
        #expect(un[0].raw["trackerUri"] == nil && un[0].raw["done"] == false)
        var re = rows
        re[2].link = .linked(uri)
        #expect(merge(stored, re, rows)[2].raw["trackerUri"] == .string(uri) && merge(stored, re, rows)[2].raw["done"] == nil)
        // The rows open in the order they are drawn in.
        let p = F.tracker(.project, "p", #"{"name":"Kitchen","milestones":[{"id":"q","title":"Second","order":1},{"id":"p","title":"First","order":0}]}"#)
        #expect(F.draft(p).config.milestones?.map(\.id) == ["p", "q"])
    }
}
