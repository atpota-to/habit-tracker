// The feed suites' fixtures (docs/ios/port/06-utils-social.md §5.0, §5.7,
// §5.8): scripts/check-social-models.mjs's account at 20:12, and
// scripts/check-friends.mjs's rows and preview account at 20:20, both Sunday
// 18 October 2026 in London. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

enum FriendsBench {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let us = Locale(identifier: "en_US")
    static let dates = Dates(cal: cal, words: DateWords(locale: us, cal: cal))
    static let model = CheckinModel(cal: cal)
    static let NOW = cal.make(2026, 9, 18, 20, 20)
    static let NS = "to.atpota.tracker"

    /// You, as check-friends signs in.
    static let ME = "did:plc:preview7harness7fixturez"
    static let mira = Person(did: "did:plc:preview7friend7mira", handle: "miraokafor.bsky.social", name: "Mira Okafor")
    static let jonas = Person(did: "did:plc:preview7friend7jonas", handle: "jonasberg.bsky.social", name: "Jonas Berg")
    static let metric = UnitsViewer(system: .metric, did: ME)
    static let imperial = UnitsViewer(system: .imperial, did: ME)
    static let asMira = UnitsViewer(system: .metric, did: mira.did)

    struct Person {
        var did: String, handle: String, name: String
    }

    /// The time of a local `YYYY-MM-DDTHH:mm:ss`.
    static func ms(_ local: String) -> Double { JSDate.parseMs(local, cal: cal)! }

    static func iso(_ local: String) -> String { ISOTime.string(JSEpoch.date(ms: Int(ms(local)))) }

    static func record(_ kind: String, _ rkey: String, did: String = ME, space: String? = nil,
                       _ value: JSONObject) -> RepoRecord {
        let nsid = "\(NS).\(kind)"
        return RepoRecord(uri: space.map { "\($0)/\(did)/\(nsid)/\(rkey)" } ?? "at://\(did)/\(nsid)/\(rkey)", rkey: rkey,
                          collection: nsid, space: space, value: value)
    }

    // MARK: check-friends' rows

    /// An AppView row, as `FeedService` shapes one. `n` numbers its rkey.
    static func row(_ n: Int, _ who: Person, _ name: String, _ color: String = "", substrate: String = "number",
                    inputMethod: String = "value", value: Double? = nil, unit: String = "", scale: Int = 0,
                    note: String = "", at: String, engagement: String? = nil, choice: String = "",
                    fields: [JSONObject]? = nil, schema: [JSONObject]? = nil, trackerUri: String? = nil) -> FeedItem {
        let digits = String(n)
        let uri = "at://\(who.did)/\(NS).entry/3k" + String(repeating: "0", count: 11 - digits.count) + digits
        let slug = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return FeedItem(id: uri, uri: uri, trackerUri: trackerUri ?? "at://\(who.did)/\(NS).\(substrate)/\(slug)",
                        actorDid: who.did, actorHandle: who.handle, actorName: who.name, substrate: substrate,
                        inputMethod: inputMethod, engagement: engagement, name: name, color: color, unit: unit,
                        scale: scale, fieldSchema: schema?.map(FieldDef.init(raw:)), date: String(at.prefix(10)),
                        createdAt: at, indexedAt: at, value: value, note: note, choice: choice,
                        fields: fields?.map(FieldValue.init(raw:)), likeCount: 0, likedByMe: false, commentCount: 0)
    }

    static let miraEvening = [
        row(1, mira, "Run", "brick", value: 84, unit: "km", scale: 1, note: "Canal loop, finally dry.",
            at: "2026-10-18T20:05:00"),
        row(2, mira, "Water", "slate", inputMethod: "counter", value: 8, unit: "glasses", at: "2026-10-18T20:08:00"),
        row(3, mira, "Meditate", "moss", inputMethod: "toggle", value: 1, at: "2026-10-18T20:10:00"),
        row(4, mira, "Reading", "plum", substrate: "time", inputMethod: "clock", value: 2400, at: "2026-10-18T20:12:00"),
    ]
    static let miraMorning = [
        row(5, mira, "Stretch", "moss", inputMethod: "toggle", value: 1, at: "2026-10-18T07:40:00"),
    ]
    static let jonasMorning = [
        row(6, jonas, "Run", "brick", value: 120, unit: "km", scale: 1, at: "2026-10-18T07:30:00"),
        row(7, jonas, "Sleep", substrate: "time", inputMethod: "clock", value: 24600, at: "2026-10-18T07:35:00"),
        row(8, jonas, "Stretch", "moss", inputMethod: "toggle", value: 1, at: "2026-10-18T07:40:00"),
        row(9, jonas, "Pushups", "kraft", inputMethod: "toggle", value: 0, at: "2026-10-18T07:41:00"),
    ]

    /// Mira's 5.23 km run, in metres.
    static let miraRun: FeedItem = {
        var item = row(10, mira, "Run", "brick", value: 5_230_000, unit: "m", scale: 3, at: "2026-10-18T19:10:00",
                       trackerUri: "at://\(mira.did)/\(NS).number/run")
        item.dimension = "distance"
        return item
    }()

    static let LIFT: [JSONObject] = [
        ["key": "exercise", "label": "Exercise", "type": "text"],
        ["key": "sets", "label": "Sets", "type": "number"],
        ["key": "reps", "label": "Reps", "type": "number"],
        ["key": "weight", "label": "Weight", "type": "number", "unit": "g", "scale": 1, "dimension": "mass"],
    ]
    static let LIFT_ROW: [JSONObject] = [
        ["key": "exercise", "text": "Squat"], ["key": "sets", "value": 5], ["key": "reps", "value": 5],
        ["key": "weight", "value": 800_000],
    ]

    // MARK: A form with private columns

    static let PERSONAL = "at://\(ME)/space/\(NS).personal/self"
    static let RIDE_COLS: [JSONObject] = [
        ["key": "route", "label": "Route", "type": "text"],
        ["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 1],
        ["key": "hr", "label": "Heart rate", "type": "number", "unit": "bpm", "visibility": "private"],
        ["key": "kcal", "label": "Calories", "type": "number", "unit": "kcal", "visibility": "unlisted"],
    ]

    static func ride(_ columns: [JSONObject] = RIDE_COLS) -> TrackerRef {
        record("dataset", "ride", ["name": "Ride", "inputMethod": "form", "color": "slate", "visibility": "public",
                                   "fields": .array(columns.map(JSONValue.object))])
    }

    static func fields(_ list: [JSONObject]) -> JSONValue { .array(list.map(JSONValue.object)) }

    /// One stored row, joined with its part when it holds a private heart rate.
    static func rideRow(_ rkey: String, route: String, distance: Int, hr: Int? = nil, kcal: Int? = nil,
                        inPart: Bool = true, visibility: String = "public", tracker: TrackerRef? = nil) throws -> EntryRef {
        let t = tracker ?? ride(), at = "2026-10-18T19:30:00"
        var own: [JSONObject] = [["key": "route", "text": .string(route)], ["key": "distance", "value": .int(distance)]]
        if let kcal { own.append(["key": "kcal", "value": .int(kcal)]) }
        if let hr, !inPart { own.append(["key": "hr", "value": .int(hr)]) }
        let entry = record("entry", rkey, ["tracker": .string(t.uri), "trackerKind": "dataset", "date": "2026-10-18",
                                           "fields": fields(own), "visibility": .string(visibility),
                                           "createdAt": .string(at)])
        guard let hr, inPart else { return entry }
        return try joined(entry, t, fields: [["key": "hr", "value": .int(hr)]])
    }

    static func joined(_ entry: EntryRef, _ t: TrackerRef, fields list: [JSONObject],
                       route: RouteValue? = nil) throws -> EntryRef {
        var value: JSONObject = ["entry": .string(entry.uri), "tracker": .string(t.uri), "fields": fields(list),
                                 "createdAt": entry.value["createdAt"] ?? ""]
        if let route { value["route"] = route.json }
        let part = record("entryPart", entry.rkey, space: PERSONAL, value)
        return try #require(FieldPrivacy.joinPart(entry, part, tracker: t))
    }

    // MARK: Workouts

    static let RUN_FIELDS: [JSONObject] = [
        ["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130], ["key": "hr", "value": 148],
    ]

    /// `visible` sets a column's own visibility.
    static func workout(_ did: String, _ sport: String, _ name: String, _ visible: [String: String] = [:],
                        routes: String? = nil, rkey: String? = nil, color: String = "brick") throws -> TrackerRef {
        let columns = Workout.workoutColumns(try #require(Workout.sports.first { $0.id?.rawValue == sport })).map { column in
            var column = column
            if let own = column["key"]?.stringValue.flatMap({ visible[$0] }) { column["visibility"] = .string(own) }
            return column
        }
        var value: JSONObject = ["name": .string(name), "inputMethod": "form", "entryMode": "workout",
                                 "sport": .string(sport), "color": .string(color), "visibility": "public",
                                 "fields": fields(columns)]
        if let routes { value["routes"] = ["visibility": .string(routes)] }
        return record("dataset", rkey ?? sport, did: did, value)
    }

    static func workoutRow(_ t: TrackerRef, _ rkey: String, _ list: [JSONObject] = RUN_FIELDS,
                           at: String = "2026-10-18T07:40:00", route: RouteValue? = nil) -> EntryRef {
        let did = String(t.uri.dropFirst(5).prefix { $0 != "/" })
        var value: JSONObject = ["tracker": .string(t.uri), "trackerKind": "dataset", "date": .string(String(at.prefix(10))),
                                 "fields": fields(list), "visibility": "public", "createdAt": .string(at)]
        if let route { value["route"] = route.json }
        return record("entry", rkey, did: did, value)
    }

    /// An 8 km loop as a watch records it.
    static let LOOP: [GeoPoint] = (0 ... 600).map { i in
        let a = Double(i) / 600 * 2 * Double.pi
        return GeoPoint(lat: 51.52 + 0.0105 * sin(a), lon: -0.105 + 0.0168 * (cos(a) - 1))
    }
    static let PUBLIC_ROUTE = WorkoutRoute.storedRoute(LOOP, visibility: .public)!
    static let PUBLIC_LINE = PUBLIC_ROUTE.polyline!
    static let PRIVATE_ROUTE = WorkoutRoute.storedRoute(LOOP, visibility: .private)!

    /// Someone's entry, read cold off their PDS.
    static func cold(_ entry: EntryRef, _ tracker: TrackerRef?, _ profile: ActorSummary? = nil) throws -> FeedItem {
        try #require(FeedItem.fromRecords(entryURI: entry.uri, entry: entry.entry, tracker: tracker?.tracker,
                                          trackerURI: tracker?.uri, trackerSpace: tracker?.space, profile: profile))
    }

    // MARK: The preview account

    /// The artboard's snapshot, read once.
    static let preview: Preview = try! Preview()

    struct Preview: Sendable {
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]]
        var checkins: CheckinsValue
        var records: [OccurrenceRecord]
        /// The two October challenges, and yours in them.
        var challenges: [ChallengeRef]
        var participations: [ParticipantRef]

        init() throws {
            let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
            let variant = file.objectValue?["variants"]?.objectValue?["artboard"]?.objectValue
            let snapshot = try #require(variant?["snapshot"]?.objectValue)
            func read(_ v: JSONValue) throws -> RepoRecord {
                let o = try #require(v.objectValue), uri = try #require(o["uri"]?.stringValue)
                return RepoRecord(uri: uri, rkey: try #require(o["rkey"]?.stringValue),
                                  collection: String(uri.split(separator: "/")[2]),
                                  value: try #require(o["value"]?.objectValue))
            }
            trackers = try #require(snapshot["trackers"]?.arrayValue).map(read)
            entries = try #require(snapshot["entriesByTracker"]?.objectValue).mapValues { try ($0.arrayValue ?? []).map(read) }
            checkins = CheckinsValue(raw: try #require(snapshot["checkins"]?.objectValue?["value"]?.objectValue))
            records = try #require(snapshot["checkinRecords"]?.arrayValue).map { OccurrenceRecord(try read($0)) }
            challenges = try #require(snapshot["challenges"]?.arrayValue).map(read)
            participations = try #require(snapshot["participations"]?.arrayValue).map(read)
        }

        func tracker(_ name: String) throws -> TrackerRef {
            try #require(trackers.first { $0.value["name"] == .string(name) })
        }

        /// A tracker as the discovery view returns it.
        func row(_ name: String) throws -> DiscoveryRow {
            let t = try tracker(name)
            return DiscoveryRow(uri: t.uri, did: ME, handle: "alexrivera.bsky.social", kind: t.substrate?.rawValue,
                                name: name, record: t.value)
        }

        func entries(_ name: String) throws -> [EntryRef] { entries[try tracker(name).uri] ?? [] }

        /// Your own items as the Friends feed builds them.
        var own: [FeedItem] {
            FeedItem.mine(trackers: trackers, entriesByTracker: entries, did: ME, handle: "alexrivera.bsky.social", now: NOW)
                .filter { $0.type == .entry }
                .map { item in
                    var item = item
                    item.id = item.uri ?? ""
                    item.actorName = "Alex Rivera"
                    return FriendsFeed.decorateOwnItem(item, tracker: item.tracker?.tracker, defaultEngagement: "everyone")
                }
        }
    }
}
