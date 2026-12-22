// The challenge suites' fixtures (docs/ios/port/06-utils-social.md §5.0;
// scripts/check-social-models.mjs, at 20:12 on Sunday 18 October 2026 in
// London), and the small makers the group, space and share suites read too. A
// helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

enum SocialBench {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let us = Locale(identifier: "en_US")
    static let gb = Locale(identifier: "en_GB")
    static let words = DateWords(locale: us, cal: cal)
    static let NOW = cal.make(2026, 9, 18, 20, 12)
    static let NS = "to.atpota.tracker"
    static let DID = "did:plc:alex"
    static let MIRA = "did:plc:mira"
    static let SPACE = "at://\(DID)/space/\(NS).personal/self"
    static let GROUP = "at://\(DID)/space/\(NS).group/3kgroup"
    static let metric = UnitsViewer(system: .metric, did: DID)
    static let imperial = UnitsViewer(system: .imperial, did: DID)
    static let engine = GoalEngine(cal: cal, viewer: metric)

    /// JSON text as the object it is.
    static func json(_ text: String) -> JSONObject {
        try! TrackerJSON.decode(Data(text.utf8)).objectValue!
    }

    static func list(_ text: String) -> [JSONValue] {
        try! TrackerJSON.decode(Data(text.utf8)).arrayValue!
    }

    /// `T(substrate, rkey, value, { did, space })`.
    static func T(_ kind: String, _ rkey: String, _ value: JSONObject, did: String = DID, space: String? = nil) -> TrackerRef {
        FriendsBench.record(kind, rkey, did: did, space: space,
                            ["$type": .string("\(NS).\(kind)"), "visibility": "public",
                             "createdAt": "2026-09-01T08:00:00.000Z"].merging(value) { $1 })
    }

    static func T(_ kind: String, _ rkey: String, _ text: String, did: String = DID, space: String? = nil) -> TrackerRef {
        T(kind, rkey, json(text), did: did, space: space)
    }

    /// `E(tracker, rkey, value)`.
    static func E(_ t: TrackerRef, _ rkey: String, _ value: JSONObject) -> EntryRef {
        var base: JSONObject = ["$type": .string("\(NS).entry"), "tracker": .string(t.uri)]
        base["trackerKind"] = (t.substrate?.rawValue).map(JSONValue.string)
        base["visibility"] = t.value["visibility"]
        return FriendsBench.record("entry", rkey, did: DID, space: t.space, base.merging(value) { $1 })
    }

    static func E(_ t: TrackerRef, _ rkey: String, _ text: String) -> EntryRef { E(t, rkey, json(text)) }

    /// A challenge record from Mira, or from whoever the URI names.
    static func ch(_ value: JSONObject, uri: String = "at://\(MIRA)/\(NS).challenge/c1", space: String? = nil,
                   name: String = "Autumn kilometres", window: Bool = true) -> ChallengeRef {
        var base: JSONObject = ["name": .string(name), "visibility": "public"]
        if window {
            base["startDate"] = "2026-10-01"
            base["endDate"] = "2026-10-31"
        }
        return RepoRecord(uri: uri, rkey: String(uri.split(separator: "/").last ?? ""), collection: "\(NS).challenge",
                          space: space, value: base.merging(value) { $1 })
    }

    static func ch(_ text: String, uri: String = "at://\(MIRA)/\(NS).challenge/c1", space: String? = nil,
                   name: String = "Autumn kilometres", window: Bool = true) -> ChallengeRef {
        ch(json(text), uri: uri, space: space, name: name, window: window)
    }

    /// `{ ...record, rkey, value: { ...value, …patch } }`, the keys in `without` gone.
    static func with(_ r: RepoRecord, _ patch: JSONObject = [:], without: [String] = [], rkey: String? = nil) -> RepoRecord {
        var out = r
        out.value.merge(patch) { $1 }
        for key in without { out.value[key] = nil }
        if let rkey { out.rkey = rkey }
        return out
    }

    static let run = T("number", "run", """
        {"name":"Run","inputMethod":"value","unit":"km","scale":1,"color":"brick",
         "goal":{"type":"reach","aggregation":"sum","targetValue":2000,"period":"week"}}
        """)
    static let water = T("number", "water", #"{"name":"Water","inputMethod":"counter","unit":"glasses","scale":0,"color":"slate"}"#)
    static let stretch = T("number", "stretch", #"{"name":"Stretch","inputMethod":"toggle","scale":0}"#)
    static let mood = T("number", "mood", """
        {"name":"Mood","inputMethod":"rating","scale":0,"rating":{"min":1,"max":5},"visibility":"unlisted"}
        """)
    static let read = T("time", "read", #"{"name":"Reading","inputMethod":"clock","categories":["Papers","Novel"],"color":"plum"}"#)
    static let garden = T("list", "garden", #"{"name":"Garden log","inputMethod":"note"}"#)
    static let lifts = T("dataset", "lifts", """
        {"name":"Lifts","inputMethod":"form",
         "fields":[{"key":"exercise","label":"Exercise","type":"text"},{"key":"reps","label":"Reps","type":"number","scale":0}],
         "rollups":[{"key":"volume","label":"Volume","expr":"reps * 2"}]}
        """)
    static let shed = T("project", "shed", """
        {"name":"Shed","milestones":[{"id":"m1","title":"Pour the base","done":true,"order":0},{"id":"m2","title":"Walls","order":1}]}
        """)
    static let secret = T("number", "secret", #"{"name":"Secret","inputMethod":"value","unit":"mg","scale":0}"#, space: SPACE)
    static let trackers = [run, water, stretch, mood, read, garden, lifts, shed, secret]

    /// `workoutColumns(sport)`, some columns changed.
    static func columns(_ sport: String, _ patch: [String: JSONObject] = [:]) -> JSONValue {
        .array(Workout.workoutColumns(Workout.sportEntry(sport)).map { column in
            .object(column.merging(column["key"]?.stringValue.flatMap { patch[$0] } ?? [:]) { $1 })
        })
    }

    /// `wk(rkey, sport, extra)`: a workout, its sport left out when nil.
    static func workout(_ rkey: String, _ sport: String?, _ extra: JSONObject = [:]) -> TrackerRef {
        var value: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout",
                                 "fields": columns(sport ?? "run"),
                                 "metrics": .array(Workout.defaultMetrics(Workout.sportEntry(sport)).map(JSONValue.object))]
        value["sport"] = sport.map(JSONValue.string)
        return T("dataset", rkey, value.merging(extra) { $1 })
    }

    /// The columns their owner changed: a private heart rate, a pinned distance.
    static let ownedRun = columns("run", ["hr": ["visibility": "private"], "distance": ["unitOverride": "mi"]])
}
