// The records `scripts/check-tracker-form.mjs` builds its cases on (05 §5.3,
// 07 §5.6): the measured run, the trackers with metrics, and the ride whose
// columns say who can see them. A helper, not a suite.

import Foundation
@testable import TrackerKit

enum FormsFixture {
    static let cal = StoreVectors.london
    static let locale = Locale(identifier: "en_US")
    static let metric = UnitsViewer(system: .metric, did: StoreVectors.me)
    static let imperial = UnitsViewer(system: .imperial, did: StoreVectors.me)
    /// `NOW_M`: Sunday 18 October 2026.
    static let nowM = at("2026-10-18T20:20:00Z")

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: cal)! }
    static func object(_ text: String) -> JSONObject { StoreVectors.object(text) }

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        let collection = "to.atpota.tracker.\(substrate.rawValue)"
        return TrackerRef(uri: space.map { "\($0)/did:plc:me/\(collection)/\(rkey)" } ?? "at://did:plc:me/\(collection)/\(rkey)",
                          rkey: rkey, collection: collection, space: space, value: value)
    }

    static func tracker(_ substrate: Substrate, _ rkey: String, _ text: String, space: String? = nil) -> TrackerRef {
        tracker(substrate, rkey, object(text), space: space)
    }

    /// The record with some values changed; null takes a key away.
    static func changed(_ t: TrackerRef, _ text: String) -> TrackerRef {
        var value = t.value
        for (key, next) in object(text) { value[key] = next.isNull ? nil : next }
        return TrackerRef(uri: t.uri, rkey: t.rkey, collection: t.collection, space: t.space, value: value)
    }

    static func entry(_ rkey: String, _ value: JSONObject, part: JoinedPart? = nil) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                 collection: "to.atpota.tracker.entry", value: value, part: part)
    }

    // MARK: - Drafts

    /// `pickKind(draft, id)`, on the metric system.
    static func pick(_ id: KindID, from draft: TrackerDraft = .empty) -> TrackerDraft {
        TrackerForm.pickKind(draft, id, viewer: metric)
    }

    /// A stored tracker as a settings draft.
    static func draft(_ t: TrackerRef, _ viewer: UnitsViewer = metric) -> TrackerDraft {
        TrackerForm.draftFromTracker(t, viewer: viewer, cal: cal)
    }

    /// What a draft would store.
    static func built(_ d: TrackerDraft, _ system: UnitSystem = .metric, now: Date = nowM) -> JSONObject {
        Drafts.buildFields(d, now: now, system: system, cal: cal)
    }

    /// `settingsPatch(initial, draft, tracker, locks)`.
    static func patch(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, count: Int? = nil,
                      _ system: UnitSystem = .metric) -> RecordPatch {
        TrackerForm.settingsPatch(initial, d, t, count.map { TrackerForm.locks(for: t, count: $0) }, system: system, cal: cal)
    }

    // MARK: - Metrics

    /// `measuredRun(extra)`: a distance in metres at 3, 20 km a week.
    static let measuredRun = tracker(.number, "run", """
    {"name":"Run","inputMethod":"value","dimension":"distance","unit":"m","scale":3,
     "presets":[{"id":"p1","value":5000000,"op":"set"},{"id":"p2","value":1609344,"op":"set"}],
     "goal":{"type":"reach","aggregation":"sum","targetValue":20000000,"period":"week","scope":"current"}}
    """)

    static let runMetrics = """
    [{"key":"this-month","label":"This month","basis":"value","aggregation":"sum","period":"month"},
     {"key":"longest-day","label":"Longest day","basis":"value","aggregation":"max","period":"all",
      "goal":{"type":"reach","targetValue":10000000,"direction":"increase"}},
     {"key":"days","label":"Days logged this month","basis":"count","aggregation":"count","period":"month",
      "goal":{"type":"reach","targetValue":12,"direction":"increase"}}]
    """

    /// `metricRun(extra)`: the run with three metrics, no goal, no quick picks.
    static let metricRun = changed(measuredRun, "{\"goal\":null,\"presets\":null,\"metrics\":\(runMetrics)}")

    /// `RUN_ENTRIES`: five days in October (47.6 km), a longer one in September.
    static let runEntries: [EntryRef] = [
        ("2026-09-20", 12.4), ("2026-10-02", 10), ("2026-10-09", 12.1), ("2026-10-12", 5.2), ("2026-10-14", 12.1),
        ("2026-10-18", 8.2),
    ].map { (day: String, km: Double) in
        entry(day, ["date": .string(day), "value": .int(Int(jsRound(km * 1_000_000))), "trackerKind": "number",
                    "createdAt": .string("\(day)T07:00:00.000Z")])
    }

    static let strengthMetrics = """
    [{"key":"week-volume","label":"This week’s volume","basis":"rollup","field":"volume","aggregation":"sum","period":"week"},
     {"key":"heaviest","label":"Heaviest","basis":"field","field":"weight","aggregation":"max","period":"all"}]
    """

    /// `metricStrength(metrics)`.
    static func metricStrength(_ metrics: String = strengthMetrics) -> TrackerRef {
        tracker(.dataset, "strength", """
        {"name":"Strength","inputMethod":"form","fields":[{"key":"exercise","label":"Exercise","type":"text"},
          {"key":"sets","label":"Sets","type":"number","scale":0},{"key":"reps","label":"Reps","type":"number","scale":0},
          {"key":"weight","label":"Weight","type":"number","dimension":"mass","unit":"g","scale":1}],
         "rollups":[{"key":"volume","label":"Volume","expr":"sets * reps * weight"}],"metrics":\(metrics)}
        """)
    }

    static let metricReading = tracker(.time, "reading", """
    {"name":"Reading","inputMethod":"clock","categories":["Fiction","Non-fiction"],"metrics":[{"key":"fiction-week",
      "label":"Fiction this week","basis":"value","choice":"Fiction","aggregation":"sum","period":"week"}]}
    """)

    static let metricRide = tracker(.dataset, "ride", """
    {"name":"Ride","inputMethod":"form","fields":[
       {"key":"distance","label":"Distance","type":"number","dimension":"distance","unit":"m","scale":3},
       {"key":"moving","label":"Moving time","type":"duration","unit":"min","scale":0}],
     "metrics":[
       {"key":"week-distance","label":"This week’s distance","basis":"field","field":"distance","aggregation":"sum",
        "period":"week","goal":{"type":"reach","targetValue":60000000,"direction":"increase"}},
       {"key":"longest-ride","label":"Longest ride","basis":"field","field":"distance","aggregation":"max","period":"all"},
       {"key":"speed","label":"Speed","basis":"ratio","field":"distance","over":"moving","aggregation":"sum",
        "period":"all","goal":{"type":"reach","targetValue":6944444,"direction":"increase"}},
       {"key":"pace","label":"Pace this month","basis":"ratio","field":"moving","over":"distance","aggregation":"sum",
        "period":"month","goal":{"type":"reach","targetValue":150000,"direction":"decrease"}}]}
    """)

    /// `RIDE_ROWS`: 30 km in 70 minutes, 20 km in 50.
    static let rideRows = [("2026-10-13", 30, 70), ("2026-10-16", 20, 50)].map { day, km, minutes in
        entry(day, [
            "date": .string(day), "trackerKind": "dataset", "createdAt": .string("\(day)T08:00:00.000Z"),
            "fields": [["key": "distance", "value": .int(km * 1_000_000)], ["key": "moving", "value": .int(minutes)]],
        ])
    }

    static func byKey(_ list: [MetricDef]?, _ key: String) -> MetricDef? {
        list?.first { $0.raw["key"] == .string(key) }
    }
    static func metrics(_ t: TrackerRef) -> [MetricDef] {
        (t.value["metrics"]?.arrayValue ?? []).compactMap(MetricDef.init(json:))
    }
    static func metrics(_ text: String) -> [MetricDef] {
        (StoreVectors.json(text).arrayValue ?? []).compactMap(MetricDef.init(json:))
    }
    /// A metric's stored target.
    static func target(_ m: MetricDef?) -> Int? { m?.raw["goal"]?.objectValue?["targetValue"]?.intValue }

    // MARK: - Private fields

    /// `rideOf(vis, extra)`: a public form with Heart rate private and
    /// Calories off your profile, unless `vis` says otherwise.
    static func rideOf(_ vis: [String: String] = ["hr": "private", "kcal": "unlisted"],
                       _ extra: JSONObject = [:], space: String? = nil) -> TrackerRef {
        var columns = StoreVectors.json("""
        [{"key":"distance","label":"Distance","type":"number","dimension":"distance","unit":"m","scale":3},
         {"key":"moving","label":"Moving time","type":"duration","unit":"min","scale":0},
         {"key":"hr","label":"Heart rate","type":"number","unit":"bpm","scale":0},
         {"key":"kcal","label":"Calories","type":"number","unit":"kcal","scale":0}]
        """).arrayValue?.compactMap(\.objectValue) ?? []
        for i in columns.indices {
            columns[i]["visibility"] = columns[i]["key"]?.stringValue.flatMap { vis[$0] }.map(JSONValue.string)
        }
        let value: JSONObject = ["name": "Ride", "inputMethod": "form", "visibility": "public",
                                 "fields": .array(columns.map(JSONValue.object))]
        return tracker(.dataset, "ride", value.merging(extra) { $1 }, space: space)
    }
}
