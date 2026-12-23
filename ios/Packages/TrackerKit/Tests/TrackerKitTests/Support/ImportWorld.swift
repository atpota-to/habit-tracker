// Workouts from files, their host and their phone (docs/ios/port/02-store.md
// §5.36; `check-spaces.mjs#runRouteCases`'s world): Running, whose routes are
// Public; Cycling, whose routes are in the private space and Heart rate with
// them; and Lift, a plain form. Two runs and a ride are already imported, the
// ride with a note added by hand and its route in its part. A helper, not a
// suite.

import Foundation
@testable import TrackerKit

@MainActor final class ImportWorld {
    typealias V = StoreVectors

    nonisolated static let running = V.uri("dataset", "running"), cycling = V.uri("dataset", "cycling"), lift = V.uri("dataset", "lift")
    nonisolated static let t0 = PartsWorld.t0

    /// A loop, as a file holds it: every point timed, with a height and a
    /// heart rate.
    enum Loop: CaseIterable {
        case a, b, c, d, old

        var track: [TrackPoint] {
            let (km, lat0, start) = switch self {
            case .a: (10.2, 51.5, "2026-10-10T07:00:00Z")
            case .b: (8.4, 51.52, "2026-10-11T07:00:00Z")
            case .c: (24.3, 51.6, "2026-10-12T07:00:00Z")
            case .d: (31.1, 51.4, "2026-10-13T07:00:00Z")
            case .old: (6.1, 51.45, "2026-09-20T07:00:00Z")
            }
            let radius = km * 1000 / (2 * .pi), n = 600
            return (0 ... n).map { i in
                let angle = 2 * Double.pi * Double(i) / Double(n)
                return TrackPoint(lat: lat0 + radius * sin(angle) / 111_320,
                                  lon: -0.12 + radius * (1 - cos(angle)) / (111_320 * cos(lat0 * .pi / 180)),
                                  ele: 20 + 5 * sin(angle * 3), t: ImportWorld.ms(start) + Double(i) * 6000, hr: Double(140 + i % 9))
            }
        }

        func route(_ visibility: RouteVisibility) -> JSONObject { WorkoutRoute.storedRoute(track, visibility: visibility)?.raw ?? [:] }
        var `public`: JSONObject { route(.public) }
        var `private`: JSONObject { route(.private) }
    }

    nonisolated static let old = rkey("gpx:old", "2026-09-20"), elsewhere = rkey("fit:else", "2026-10-09"), c1 = rkey("fit:c1", "2026-10-05")
    nonisolated static let r2 = rkey("gpx:a", "2026-10-10"), c2 = rkey("fit:c", "2026-10-12"), c3 = rkey("fit:d", "2026-10-13")

    let parts = PartsWorld(ride: false)
    var app: StoreWorld { parts.app }
    var store: TrackerStore { app.store }

    let oldRoute = Loop.old.public, c1Route = Loop.c.private

    init() {
        parts.put("dataset", "running", Self.workout("Running", .run, routes: .public))
        parts.put("dataset", "cycling", Self.workout("Cycling", .ride, routes: .private, private: ["hr"]))
        parts.put("dataset", "lift", PartsWorld.form("Lift", [("reps", "Reps", nil)]))
        parts.put("entry", Self.old, Self.imported(Self.running, "2026-09-20", [("distance", 6_100_000), ("moving", 1900)], ["route": .object(oldRoute)]))
        parts.put("entry", Self.elsewhere, Self.imported(Self.running, "2026-10-09", [("distance", 5_000_000)]))
        parts.put("entry", Self.c1, Self.imported(Self.cycling, "2026-10-05", [("distance", 24_300_000), ("moving", 3720)],
                                                  ["backfill": true, "note": "Felt strong"]))
        parts.put("entryPart", Self.c1, c1Part, space: V.personal)
    }

    static func signedIn(_ known: PartsWorld.Spaces = .ready) async -> ImportWorld {
        let world = ImportWorld()
        await world.parts.signIn(known)
        return world
    }

    // MARK: Records

    nonisolated static func ms(_ iso: String) -> Double { JSDate.parseMs(iso, cal: V.london) ?? 0 }
    nonisolated static func date(_ iso: String) -> Date { JSEpoch.date(ms: Int(ms(iso))) }

    /// The rkey of a workout started at seven, UTC.
    nonisolated static func rkey(_ source: String, _ day: String) -> String {
        WorkoutRoute.importRkey(source, startedAtMs: ms("\(day)T07:00:00.000Z")) ?? ""
    }

    static func workout(_ name: String, _ sport: SportID, routes: RouteVisibility?, private hidden: Set<String> = []) -> JSONObject {
        let columns = Workout.workoutColumns(Workout.sportEntry(sport.rawValue)).map { column -> JSONValue in
            var column = column
            if let key = column["key"]?.stringValue, hidden.contains(key) { column["visibility"] = "private" }
            return .object(column)
        }
        var value: JSONObject = ["$type": .string("\(V.ns).dataset"), "name": .string(name), "inputMethod": "form", "entryMode": "workout",
                                 "sport": .string(sport.rawValue), "visibility": "public", "fields": .array(columns),
                                 "share": ["enabled": true, "every": 1], "createdAt": .string(t0), "updatedAt": .string(t0)]
        if let routes { value["routes"] = ["visibility": .string(routes.rawValue)] }
        return value
    }

    static func imported(_ tracker: String, _ day: String, _ cells: PartsWorld.Cells, _ more: JSONObject = [:]) -> JSONObject {
        more.merging(["$type": .string("\(V.ns).entry"), "tracker": .string(tracker), "trackerKind": "dataset", "date": .string(day),
                      "startedAt": .string("\(day)T07:00:00.000Z"), "fields": PartsWorld.json(cells), "visibility": "public", "auto": true,
                      "createdAt": .string("\(day)T07:00:00.000Z")]) { given, _ in given }
    }

    var c1Part: JSONObject {
        ["$type": .string("\(V.ns).entryPart"), "entry": .string(V.uri("entry", Self.c1)), "tracker": .string(Self.cycling),
         "fields": PartsWorld.json([("hr", 151)]), "route": .object(c1Route), "createdAt": "2026-10-05T07:00:00.000Z"]
    }

    // MARK: Files

    /// One read from a file, started at seven on `day`, UTC.
    static func read(_ rkey: String?, _ day: String, _ cells: PartsWorld.Cells, _ route: JSONObject? = nil, end: String? = nil) -> ImportWorkout {
        ImportWorkout(rkey: rkey, startedAt: "\(day)T07:00:00.000Z", endedAt: end.map { "\(day)T\($0):00.000Z" },
                      fields: PartsWorld.cells(cells).map { .object($0.raw) }, route: route)
    }

    /// A ride's distance and moving time, and what else.
    static func ride(_ more: (String, Int)...) -> PartsWorld.Cells { [("distance", 24_300_000), ("moving", 3720)] + more }

    static let run = read(r2, "2026-10-10", [("distance", 10_200_000), ("moving", 3130), ("hr", 148), ("cadence", 170)], Loop.a.public, end: "08:00")
    static let ride2 = read(c2, "2026-10-12", ride(("hr", 139)), Loop.c.private, end: "08:10")
    static let ride3 = read(c3, "2026-10-13", ride(), Loop.d.private)

    // MARK: Asking and writing

    func tracker(_ uri: String) -> RepoRecord { store.currentTracker(uri) ?? V.row("dataset", SpaceURI.rkeyOf(uri) ?? "") }
    func row(_ uri: String, _ rkey: String) -> RepoRecord? { store.entry(rkey, of: uri) }

    @discardableResult
    func imports(_ workouts: [ImportWorkout], to uri: String, at now: String, visibility: String? = nil,
                 origin: String? = nil) async -> (got: ImportResult, step: PartsWorld.Step) {
        var got = ImportResult(ok: false)
        let step = await parts.step {
            got = $0.importWorkouts(tracker(uri), workouts, now: Self.date(now), visibility: visibility, origin: origin)
        }
        return (got, step)
    }

    /// Where the tracker's routes go from now on, and what is private.
    func set(_ uri: String, routes: RouteVisibility?, private hidden: Set<String> = []) {
        app.clock.advance(ms: 5)
        let sport = tracker(uri).value["sport"]?.stringValue.flatMap(SportID.init) ?? .run
        store.updateTracker(tracker(uri), ["routes": routes.map { .set(["visibility": .string($0.rawValue)]) } ?? .remove,
                                           "fields": .set(Self.workout("", sport, routes: nil, private: hidden)["fields"] ?? [])])
    }

    /// A tracker that fills in from Apple Health here, its workouts copied
    /// since the new year as it stands now.
    func linkToHealth(_ uri: String) {
        store.updateTracker(tracker(uri), ["health": .set(.object(HealthCase.link("workout", .read, publish: true, from: "2026-01-01").raw))])
        let consent = HealthCase.consent(sport: Workout.storedSportOf(tracker(uri)), from: "2026-01-01", copyPast: true, pastFrom: "2026-01-01",
                                         scope: HealthCopyScope.of(tracker: tracker(uri)))
        store.health.device.update(uri) {
            $0 = HealthDeviceEntry(syncHere: true, metric: "workout", receipt: HealthReceipt(wordsVersion: 1, copy: consent))
        }
    }

    /// Two private rides imported and sent, on the phone and the host.
    func importRides() async { await imports([Self.ride2, Self.ride3], to: Self.cycling, at: "2026-10-20T09:00:00Z") }
}
