// WorkoutRoute: `src/utils/route.js` (docs/ios/port/09-utils-workouts-routes.md
// §2.1, §3.2, vectors §5.1; check-routes.mjs). The tracks A, L, zig and B
// are §5.1.5's, built as the spec's scripts build them (checked against
// Node 22 from the web module); §5.1.12's 45 tracks are read from S0.8's
// `route-tracks.json`. Rows marked Node were computed by Node 22 with
// `TZ=Europe/London` from the web module (K2.1b's differential run).

import Foundation
import Testing
@testable import TrackerKit

enum RouteTracks {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    /// 2026-10-17T07:00:00Z.
    static let t0 = 1_792_220_400_000.0

    /// 31 points due north from (51.5, -0.1), 0.001° apart, 30 s apart from `t0`.
    static let a: [GeoPoint] = (0..<31).map { GeoPoint(lat: 51.5 + Double($0) * 0.001, lon: -0.1, t: t0 + Double($0) * 30_000) }
    /// A, then 30 points east along 51.53 at 0.0015°.
    static let l: [GeoPoint] = a + (0..<30).map {
        GeoPoint(lat: 51.53, lon: -0.1 + Double($0 + 1) * 0.0015, t: t0 + Double(31 + $0) * 30_000)
    }
    /// 11 points north 0.001° apart, the odd ones 0.0001° east.
    static let zig: [GeoPoint] = (0..<11).map { GeoPoint(lat: 51.5 + Double($0) * 0.001, lon: -0.1 + ($0 % 2 == 1 ? 0.0001 : 0)) }
    /// 101 points north 0.001° apart, 10 s apart.
    static let b: [GeoPoint] = (0..<101).map { GeoPoint(lat: 51.5 + Double($0) * 0.001, lon: -0.1, t: t0 + Double($0) * 10_000) }
    /// Google's example.
    static let google = [GeoPoint(lat: 38.5, lon: -120.2), GeoPoint(lat: 40.7, lon: -120.95), GeoPoint(lat: 43.252, lon: -126.453)]
    static let googleLine = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"

    static func untimed(_ pts: [GeoPoint]) -> [GeoPoint] { pts.map { GeoPoint(lat: $0.lat, lon: $0.lon) } }

    /// The indices in `source` of the points of `result`.
    static func indices(_ result: [GeoPoint], in source: [GeoPoint]) -> [Int] {
        result.map { p in source.firstIndex(of: p) ?? -1 }
    }

    static func p(_ lat: Double, _ lon: Double) -> GeoPoint { GeoPoint(lat: lat, lon: lon) }

    /// `route-tracks.json` (S0.8), its tracks as objects.
    static func tracks() throws -> [JSONObject] {
        let top = try TrackerJSON.decode(Fixtures.data("route-tracks.json")).objectValue ?? [:]
        return (top["tracks"]?.arrayValue ?? []).compactMap(\.objectValue)
    }

    /// A track's points: `[String(lat), String(lon), t]`.
    static func points(_ track: JSONObject) -> [GeoPoint] {
        (track["points"]?.arrayValue ?? []).compactMap { row in
            guard let r = row.arrayValue, r.count == 3, let lat = r[0].stringValue.flatMap(Double.init),
                  let lon = r[1].stringValue.flatMap(Double.init) else { return nil }
            return GeoPoint(lat: lat, lon: lon, t: r[2].doubleValue)
        }
    }

    static func track(_ name: String) throws -> JSONObject {
        try #require(try tracks().first { $0["name"]?.stringValue == name })
    }
}

@Suite struct WorkoutRouteTests {
    typealias T = RouteTracks
    typealias W = WorkoutRoute
    let cal = RouteTracks.london

    // MARK: 5.1.1 Constants

    @Test func constants() {
        #expect(W.trimMetres == 500)
        #expect(W.trimMargin == 5)
        #expect(W.jitterMetres == 5)
        #expect(W.spikeSpeed == 30)
        #expect(W.spikeMetres == 200)
        #expect(W.spikeFactor == 20)
        #expect(W.spikeGap == 300)
        #expect(W.endPoints == 10)
        #expect(W.endSeconds == 30)
        #expect(W.spikeShare == 0.1)
        #expect(W.maxPoints == 500)
        #expect(W.maxChars == 7200)
        #expect(W.lexiconPoints == 600)
        #expect(W.precision == 5)
        #expect(W.ogMaxChars == 600)
        #expect(W.ogExtraTrim == 25)
        #expect(W.importBackfillMs == 172_800_000)
        #expect(W.sameWorkoutSeconds == 60)
        #expect(W.sameWorkoutRatio == 0.02)
        #expect(W.importAccept == ".gpx,.fit,application/gpx+xml,application/vnd.ant.fit")
    }

    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout"))
    func lexiconRoute() throws {
        guard let set = try LexiconSet.load() else { return }
        let route = try #require(dig(set.doc("entry"), "defs", "route")?.objectValue)
        let props = try #require(route["properties"]?.objectValue)
        #expect(Set(props.keys) == ["polyline", "trimmed"])
        #expect(dig(.object(props), "polyline", "type") == "string")
        #expect(dig(.object(props), "polyline", "maxLength")?.intValue == W.maxChars)
        #expect(dig(.object(props), "trimmed", "type") == "integer")
        #expect(dig(.object(props), "trimmed", "minimum")?.intValue == 0)
        let settings = try #require(dig(set.doc("dataset"), "defs", "routeSettings", "properties", "visibility", "knownValues"))
        #expect(settings.arrayValue?.compactMap(\.stringValue) == Workout.routeVisibilities.map(\.rawValue))
    }

    // MARK: 5.1.2 Points and distance

    @Test func haversineAndPath() {
        #expect(W.haversine(T.p(0, 0), T.p(1, 0)) == 111_195.0802335329)
        #expect(W.haversine(T.p(51.5, -0.1), T.p(48.85, 2.35)) == 342_401.2200030364)
        #expect(W.haversine(T.p(51.5, -0.1), T.p(51.501, -0.1)) == 111.19508023327376)
        #expect(W.haversine(T.p(51.5, -0.1), T.p(51.5, -0.099)) == 69.22056496693065)
        #expect(W.haversine(T.p(0, 0), T.p(0, 180)) == 20_015_114.442035925)
        let three = [T.p(51.5, -0.1), T.p(51.501, -0.1), T.p(51.501, -0.099)]
        #expect(W.pathDistance(three) == 180.4141263661543)
        let noisy = [T.p(51.5, -0.1), T.p(91, 0), T.p(51.501, -0.1), T.p(.nan, 0), T.p(0, 181), T.p(51.501, -0.099)]
        #expect(W.pathDistance(noisy) == 180.4141263661543)
        #expect(W.pathDistance([T.p(51.5, -0.1)]) == 0)
        #expect(W.pathDistance([]) == 0)
        // Node: the tracks' lengths (§5.1.5).
        #expect(W.pathDistance(T.a) == 3335.852407006114)
        #expect(W.pathDistance(T.l) == 6448.726991859336)
    }

    @Test func positions() {
        let input = [T.p(51.5, -0.1), T.p(51.6, -0.2), T.p(90, -180), T.p(91, 0), T.p(0, 181), T.p(.nan, 0),
                     T.p(0, .infinity), T.p(-90, 180)]
        #expect(W.positions(input) == [T.p(51.5, -0.1), T.p(51.6, -0.2), T.p(90, -180), T.p(-90, 180)])
        // A file's points: no position left out, the time kept.
        let track = [TrackPoint(lat: 51.5, lon: -0.1, t: 5), TrackPoint(lat: nil, lon: nil, t: 6),
                     TrackPoint(lat: 51.5, lon: nil), TrackPoint(lat: 95, lon: 0), TrackPoint(lat: 0, lon: 0, ele: 3, t: 7)]
        #expect(W.positions(track) == [GeoPoint(lat: 51.5, lon: -0.1, t: 5), GeoPoint(lat: 0, lon: 0, t: 7)])
    }

    // MARK: 5.1.3 The polyline

    @Test func encode() {
        #expect(W.encodePolyline(T.google) == T.googleLine)
        #expect(W.encodePolyline(T.google, precision: 4) == "o}nV~sjhA_~i@vsM_zp@jnjB")
        #expect(W.encodePolyline(T.google, precision: 6) == "_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI")
        #expect(W.encodePolyline([]) == "")
        #expect(W.encodePolyline([T.p(51.5, -0.1)]) == "_riyH~oR")
        #expect(W.encodePolyline([T.p(0, 0)]) == "??")
        #expect(W.encodePolyline([T.p(-0.000001, 0.000004), T.p(0.000005, -0.000005)]) == "??A?")
        let ties = [T.p(0.000005, -0.000005), T.p(1.000005, -1.000005), T.p(-0.000025, 0.000025)]
        #expect(W.encodePolyline(ties) == "A?_ibE~hbEdibEeibE")
        #expect(W.decodePolyline("A?_ibE~hbEdibEeibE") == [T.p(0.00001, 0), T.p(1.00001, -1), T.p(-0.00002, 0.00003)])
        #expect(W.encodePolyline([T.p(51.5, -0.1), T.p(51.51, -0.11), T.p(51.52, -0.1)]) == "_riyH~oRo}@n}@o}@o}@")
        let poles = [T.p(89.99999, -179.99999), T.p(-89.99999, 179.99999)]
        #expect(W.encodePolyline(poles) == "}bidP|fsia@zfsia@{ngtcA")
        #expect(W.decodePolyline("}bidP|fsia@zfsia@{ngtcA") == poles)
        let north = [T.p(80, 0), T.p(80.1, 0)]
        #expect(W.encodePolyline(north, precision: 6) == "__yqwC?_ibE?")
        #expect(W.decodePolyline("__yqwC?_ibE?") == [])
        #expect(W.decodePolyline("__yqwC?_ibE?", precision: 6) == north)
        // Invalid points are skipped, as positions does.
        #expect(W.encodePolyline([T.p(.nan, 0), T.p(51.5, -0.1), T.p(100, 0)]) == "_riyH~oR")
    }

    @Test func decode() {
        #expect(W.decodePolyline(T.googleLine) == T.google)
        for bad in ["?", "_", "_p~iF~ps|U_", " abc", "A\u{100}", String(T.googleLine.dropLast()), "42",
                    "~~~~~~~~?", "_______???", "________???"] {
            #expect(W.decodePolyline(bad) == [], "\(bad)")
        }
        #expect(W.decodePolyline(nil) == [])
        #expect(W.decodePolyline("") == [])
        #expect(W.decodePolyline("??") == [T.p(0, 0)])
        #expect(W.decodePolyline("@@") == [T.p(-0.00001, -0.00001)])
        // Node: seven continuation characters reach 2^35 (allowed), but the value is off the globe.
        #expect(W.decodePolyline("~~~~~~~??").isEmpty)
        #expect(W.decodePolyline("\u{1F600}").isEmpty)
    }

    // MARK: 5.1.4 isRouteShape, isPublicRoute

    private func shape(_ raw: JSONObject) -> [Bool] {
        let route = RouteValue(raw: raw)
        return [W.isRouteShape(route), W.isPublicRoute(route)]
    }

    @Test func routeShape() {
        let g: JSONValue = .string(T.googleLine)
        #expect(shape(["polyline": g]) == [true, false])
        #expect(shape(["polyline": g, "trimmed": 0]) == [true, false])
        #expect(shape(["polyline": g, "trimmed": .double(-0.0)]) == [true, false])
        #expect(shape(["polyline": g, "trimmed": 500]) == [true, true])
        #expect(shape(["polyline": g, "trimmed": .double(500)]) == [true, true])
        let same: JSONValue = .string(W.encodePolyline([T.p(51.5, -0.1), T.p(51.5, -0.1)]))
        #expect(same == "_riyH~oR??")
        #expect(shape(["polyline": same]) == [true, false])
        #expect(shape(["polyline": same, "trimmed": 500]) == [true, true])
        for bad: JSONObject in [
            ["polyline": g, "trimmed": 500.5], ["polyline": g, "trimmed": -1], ["polyline": g, "trimmed": "500"],
            ["polyline": g, "trimmed": .null], ["polyline": g, "t": 5], ["polyline": g, "extra": .null],
            ["trimmed": 500], ["polyline": ""], ["polyline": "_riyH~oR"], ["polyline": "_p~iF~ps|U_"],
            ["polyline": 42], ["polyline": .string(String(repeating: "?", count: 7201))],
        ] {
            #expect(shape(bad) == [false, false], "\(bad)")
        }
        #expect(!W.isRouteShape(nil as JSONValue?))
        #expect(!W.isRouteShape(nil as RouteValue?))
        #expect(!W.isPublicRoute(nil))
        #expect(!W.isRouteShape(.string(T.googleLine)))
        #expect(!W.isRouteShape(.array([g])))
        #expect(!W.isRouteShape(.null))
        #expect(W.isRouteShape(.object(["polyline": g, "trimmed": 800])))
        #expect(shape(["polyline": g, "trimmed": 800]) == [true, true])
        #expect(shape(["polyline": g, "trimmed": 499]) == [true, false])
        let p600 = (0..<600).map { T.p(51.5 + Double($0) * 1e-5, -0.1) }
        let p601 = (0..<601).map { T.p(51.5 + Double($0) * 1e-5, -0.1) }
        let s600 = W.encodePolyline(p600), s601 = W.encodePolyline(p601)
        #expect(s600.count == 1206)
        #expect(s601.count == 1208)
        #expect(W.isRouteShape(.object(["polyline": .string(s600)])))
        #expect(!W.isRouteShape(.object(["polyline": .string(s601)])))
    }

    // MARK: 5.1.5 simplify, trimEnds, clearOfEnds, inTimeOrder

    @Test func trimEnds() {
        let mid = Array(5...25)
        #expect(T.indices(W.trimEnds(T.a, metres: 500), in: T.a) == mid)
        #expect(T.indices(W.trimEnds(T.a, metres: 500, jitter: 5), in: T.a) == mid)
        #expect(W.trimEnds(T.a, metres: 0) == T.a)
        #expect(W.trimEnds(T.a, metres: .nan) == T.a)
        #expect(W.trimEnds(T.a, metres: -5) == T.a)
        #expect(W.trimEnds(T.a, metres: 1600) == [])
        #expect(W.trimEnds(T.a, metres: 2000) == [])
        #expect(W.trimEnds([T.a[0]], metres: 0) == [])
        #expect(W.trimEnds(T.a, metres: .infinity) == [])
        // Three points keep at most the middle one: [].
        #expect(W.trimEnds(Array(T.a.prefix(3)), metres: 1) == [])
    }

    @Test func clearOfEnds() {
        let a = T.a
        #expect(T.indices(W.clearOfEnds(a, ends: [a[0], a[30]], metres: 505), in: a) == Array(5...25))
        let marks = Array(a[0...9]) + Array(a[21...30])
        #expect(T.indices(W.clearOfEnds(a, ends: marks, metres: 505), in: a) == [14, 15, 16])
        #expect(W.clearOfEnds(a, ends: [a[15]], metres: 2000) == [])
        #expect(W.clearOfEnds(a, ends: []) == a)
    }

    @Test func simplify() {
        #expect(T.indices(W.simplify(T.a), in: T.a) == [0, 30])
        #expect(T.indices(W.simplify(T.l), in: T.l) == [0, 30, 60])
        #expect(T.indices(W.simplify(T.l, maxPoints: 2), in: T.l) == [0, 60])
        let all = Array(0...10)
        #expect(T.indices(W.simplify(T.zig), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: 3), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: 0), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: -1), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, maxPoints: 0), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: 10), in: T.zig) == [0, 10])
        #expect(T.indices(W.simplify(T.zig, maxPoints: 5, tolerance: 3), in: T.zig) == [0, 1, 10])
        // A negative maxPoints means 2.
        #expect(T.indices(W.simplify(T.zig, maxPoints: -4), in: T.zig) == [0, 10])
        let p = T.p(51.5, -0.1), q = T.p(51.6, -0.1)
        #expect(W.simplify([p]) == [p])
        #expect(W.simplify([p, q]) == [p, q])
        #expect(W.simplify([]) == [])
    }

    @Test func inTimeOrder() {
        func labelled(_ times: [Double?]) -> [GeoPoint] {
            times.enumerated().map { GeoPoint(lat: Double($0.offset + 1), lon: 0, t: $0.element) }
        }
        func labels(_ pts: [GeoPoint]) -> [Int] { pts.map { Int($0.lat) } }
        #expect(labels(W.inTimeOrder(labelled([3000, 1000, nil, 2000, 1000]))) == [1, 2, 3, 4, 5])
        #expect(labels(W.inTimeOrder(labelled([nil, nil, nil]))) == [1, 2, 3])
        #expect(labels(W.inTimeOrder(labelled([5, 5, 4]))) == [3, 1, 2])
        #expect(labels(W.inTimeOrder(labelled([5, .nan, 4]))) == [1, 2, 3])
        #expect(labels(W.inTimeOrder(labelled([5, .infinity, 4]))) == [1, 2, 3])
        #expect(labels(W.inTimeOrder(labelled([3000, 1000, 2000]))) == [2, 3, 1])
        #expect(W.inTimeOrder(T.a) == T.a)
        let file = [TrackPoint(lat: 1, lon: 0, t: 20), TrackPoint(lat: 2, lon: 0, t: 10)]
        #expect(W.inTimeOrder(file).map(\.lat) == [2, 1])
    }

    // MARK: 5.1.6 despike

    @Test func despike() {
        let a = T.a
        #expect(W.despike(a) == a)
        let stale = GeoPoint(lat: 51.47, lon: -0.1, t: T.t0 - 1000)               // 3.3 km, 1 s before
        let dropped = W.despike([stale] + a)
        #expect(dropped.count == 31)
        #expect(dropped.first == a[0])
        let last = GeoPoint(lat: 51.54, lon: -0.1, t: a[30].t! + 1000)            // 1.1 km on, 1 s after
        #expect(W.despike(a + [last]).count == 31)
        let south = GeoPoint(lat: 51.4995, lon: -0.1, t: T.t0 - 3_600_000)        // 55 m, an hour before
        #expect(W.despike([south] + a).count == 31)
        #expect(W.despike([GeoPoint(lat: 51.4995, lon: -0.1, t: T.t0 - 30_000)] + a).count == 32)
        let u = T.untimed(a)
        #expect(W.despike([T.p(51.47, -0.1)] + u).count == 31)
        let near = T.p(51.49865, -0.1)
        #expect(W.haversine(near, u[0]) == 150.11335831551213)
        #expect(W.despike([near] + u).count == 32)
        let jump = a.enumerated().map { $0.offset >= 15 ? GeoPoint(lat: $0.element.lat, lon: $0.element.lon + 0.0288, t: $0.element.t) : $0.element }
        #expect(W.despike(jump).count == 31)
        #expect(W.despike(Array(a.prefix(2))) == Array(a.prefix(2)))
        #expect(W.despike([T.p(.nan, 0), a[0], T.p(0, 200)]) == [a[0]])
    }

    // MARK: 5.1.7 storedRoute

    private func stored(_ pts: [GeoPoint], _ v: RouteVisibility?) -> JSONObject? {
        W.storedRoute(pts, visibility: v)?.raw
    }

    @Test func storedRoutePublicAndPrivate() {
        #expect(stored(T.a, .public) == ["polyline": "oilyH~oRoK?", "trimmed": 500])
        #expect(W.decodePolyline("oilyH~oRoK?") == [T.p(51.514, -0.1), T.p(51.516, -0.1)])
        #expect(stored(T.untimed(T.a), .public) == ["polyline": "oilyH~oRoK?", "trimmed": 500])
        #expect(stored(T.a, .private) == ["polyline": "_riyH~oRozD?"])
        #expect(W.decodePolyline("_riyH~oRozD?") == [T.p(51.5, -0.1), T.p(51.53, -0.1)])
        #expect(stored(T.a, nil) == nil)
        for word in ["off", "unlisted", "Public", "true"] {
            #expect(stored(T.a, RouteVisibility(rawValue: word)) == nil, "\(word)")
        }
        #expect(stored(T.b, .public) == ["polyline": "oilyH~oR_aM?", "trimmed": 500])
        #expect(W.decodePolyline("oilyH~oR_aM?") == [T.p(51.514, -0.1), T.p(51.586, -0.1)])
        #expect(stored(T.l, .public) == ["polyline": "oilyH~oR_cB??_uC", "trimmed": 500])
        #expect(W.decodePolyline("oilyH~oR_cB??_uC") == [T.p(51.514, -0.1), T.p(51.53, -0.1), T.p(51.53, -0.076)])
        #expect(stored(T.l, .private) == ["polyline": "_riyH~oRozD??gxG"])
        #expect(W.decodePolyline("_riyH~oRozD??gxG") == [T.p(51.5, -0.1), T.p(51.53, -0.1), T.p(51.53, -0.055)])
        let swapped = Array(T.l[31...]) + Array(T.l[..<31])
        #expect(stored(swapped, .public) == stored(T.l, .public))
        let zeroFirst = [GeoPoint(lat: 0, lon: 0, t: T.t0 - 5000)] + T.b
        #expect(stored(zeroFirst, .public) == stored(T.b, .public))
        #expect(stored(zeroFirst, .private) == stored(T.b, .private))
        let still = Array(repeating: T.p(51.5, -0.1), count: 50)
        #expect(stored(still, .private) == nil)
        #expect(stored(still, .public) == nil)
        let short = (0..<10).map { T.p(51.5 + Double($0) * 0.001, -0.1) }
        #expect(stored(short, .public) == nil)
        #expect(stored(short, .private) == ["polyline": "_riyH~oRgw@?"])
        #expect(stored([T.a[0]], .public) == nil)
        #expect(stored([], .private) == nil)
        // The key order the JS writes is polyline, then trimmed: a JSONObject has none to keep.
        #expect(W.storedRoute(T.a, visibility: .public)?.trimmed == 500)
        #expect(W.storedRoute(T.a, visibility: .private)?.trimmed == nil)
    }

    @Test func storedRouteSignedEndMarks() {
        // B with its first point's time removed and point 17's 100 s before point 1's.
        var before = T.b
        before[0].t = nil
        before[17].t = before[1].t! - 100_000
        #expect(stored(before, .public) == ["polyline": "o{myH~oR_oK?", "trimmed": 500])
        #expect(W.decodePolyline("o{myH~oR_oK?") == [T.p(51.522, -0.1), T.p(51.586, -0.1)])
        var after = T.b
        after[0].t = nil
        after[17].t = after[1].t! + 100_000
        #expect(stored(after, .public) == stored(T.b, .public))
        var late = T.b
        late[0].t = nil
        late[83].t = late[100].t! + 100_000
        #expect(stored(late, .public) == ["polyline": "oilyH~oR_oK?", "trimmed": 500])
        #expect(W.decodePolyline("oilyH~oR_oK?") == [T.p(51.514, -0.1), T.p(51.578, -0.1)])
    }

    @Test func storedRouteOfTrackPoints() {
        let file = T.a.map { TrackPoint(lat: $0.lat, lon: $0.lon, ele: 12, t: $0.t, hr: 150) } + [TrackPoint(lat: nil, lon: nil)]
        #expect(W.storedRoute(file, visibility: .public)?.raw == ["polyline": "oilyH~oRoK?", "trimmed": 500])
        #expect(W.storedRoute(file, visibility: .private)?.raw == ["polyline": "_riyH~oRozD?"])
    }

    // MARK: 5.1.8 coarseRoute

    @Test func coarse() throws {
        let encodedL = W.encodePolyline(T.l)
        #expect(encodedL.count == 188)
        #expect(W.coarseRoute(encodedL) == "c{l^n}@cQ??eZ")
        #expect(W.decodePolyline("c{l^n}@cQ??eZ", precision: 4) == [T.p(51.501, -0.1), T.p(51.53, -0.1), T.p(51.53, -0.0565)])
        #expect(W.coarseRoute(encodedL, maxChars: 6) == nil)
        #expect(W.coarseRoute(encodedL, maxChars: 5) == nil)
        #expect(W.coarseRoute(W.encodePolyline(T.a)) == "c{l^n}@oP?")
        #expect(W.coarseRoute(T.googleLine) == nil)
        #expect(W.coarseRoute(W.storedRoute(T.b, visibility: .public)?.polyline) == nil)
        #expect(W.coarseRoute(W.storedRoute(T.l, visibility: .public)?.polyline) == nil)
        #expect(W.coarseRoute(W.encodePolyline([T.p(51.5, -0.1), T.p(51.5002, -0.1)])) == nil)
        for bad: String? in ["", "?", "_p~iF~ps|U_", nil] {
            #expect(W.coarseRoute(bad) == nil, "\(String(describing: bad))")
        }
        // maxPoints 0 means 2 here (no `||`): the ends of what the cut keeps.
        #expect(W.coarseRoute(encodedL, maxPoints: 0) == W.coarseRoute(encodedL, maxPoints: 2))
        let morning = try T.track("run-morning.gpx#0")
        let publicLine = try #require(dig(.object(morning), "public", "polyline")?.stringValue)
        let line = try #require(W.coarseRoute(publicLine))
        #expect(line.count == 152)
        #expect(W.decodePolyline(line, precision: 4).count == 72)
        #expect(line.hasPrefix("sme[|chRS?I?QBSDQFQJ"))
        #expect(line == morning["coarse"]?.stringValue)
    }

    // MARK: 5.1.9 routeBounds, projectRoute

    @Test func bounds() {
        #expect(W.routeBounds(T.google) == RouteBounds(minLat: 38.5, maxLat: 43.252, minLon: -126.453, maxLon: -120.2))
        #expect(W.routeBounds(polyline: T.googleLine) == RouteBounds(minLat: 38.5, maxLat: 43.252, minLon: -126.453, maxLon: -120.2))
        #expect(W.routeBounds([]) == nil)
        #expect(W.routeBounds(polyline: "?") == nil)
    }

    private typealias P = RouteProjection.Point

    @Test func project() throws {
        let g = try #require(W.projectRoute(T.google))
        #expect(g.d == "M99.7 100L87.8 53.7L0.3 0")
        #expect(g.points == [P(x: 99.7, y: 100), P(x: 87.8, y: 53.7), P(x: 0.3, y: 0)])
        #expect(g.start == P(x: 99.7, y: 100))
        #expect(g.end == P(x: 0.3, y: 0))
        #expect(g.box == RouteProjection.Box(x: 0.3, y: 0, width: 99.5, height: 100))
        #expect(g.viewBox == "0 0 100 100")
        #expect(g.width == 100 && g.height == 100)
        #expect(W.projectRoute(polyline: T.googleLine) == g)
        let small = try #require(W.projectRoute(T.google, width: 64, height: 48, pad: 5))
        #expect(small.d == "M50.9 43L46.4 25.4L13.1 5")
        #expect(small.box == RouteProjection.Box(x: 13.1, y: 5, width: 37.8, height: 38))
        #expect(small.viewBox == "0 0 64 48")
        let lPublic = try #require(W.storedRoute(T.l, visibility: .public)?.polyline)
        let lp = try #require(W.projectRoute(polyline: lPublic, width: 160, height: 100, pad: 7))
        #expect(lp.d == "M39.9 93L39.9 7L120.1 7")
        #expect(lp.box == RouteProjection.Box(x: 39.9, y: 7, width: 80.3, height: 86))
        let lPrivate = try #require(W.storedRoute(T.l, visibility: .private)?.polyline)
        let lq = try #require(W.projectRoute(polyline: lPrivate, width: 320, height: 180, pad: 10, decimals: 2))
        #expect(lq.d == "M85.32 170L85.32 10L234.68 10")
        #expect(lq.box == RouteProjection.Box(x: 85.32, y: 10, width: 149.35, height: 160))
        let east = try #require(W.projectRoute([T.p(51.5, -0.1), T.p(51.5, -0.09)], width: 100, height: 50))
        #expect(east.d == "M0 25L100 25")
        #expect(east.box == RouteProjection.Box(x: 0, y: 25, width: 100, height: 0))
        let north = try #require(W.projectRoute([T.p(51.5, -0.1), T.p(51.51, -0.1)], width: 100, height: 50))
        #expect(north.d == "M50 50L50 0")
        #expect(north.box == RouteProjection.Box(x: 50, y: 0, width: 0, height: 50))
        let skip = try #require(W.projectRoute([T.p(0, 0), T.p(0, 0.00001), T.p(0, 1), T.p(1, 1)], width: 10, height: 10, decimals: 0))
        #expect(skip.d == "M0 10L10 10L10 0")
        #expect(skip.points == [P(x: 0, y: 10), P(x: 10, y: 10), P(x: 10, y: 0)])
        let empty = try #require(W.projectRoute([T.p(0, 0), T.p(1, 1)], width: 10, height: 10, pad: 5))
        #expect(empty.d == "M5 5")
        #expect(empty.start == P(x: 5, y: 5) && empty.end == P(x: 5, y: 5))
        #expect(empty.points == [P(x: 5, y: 5)])
        #expect(W.projectRoute([T.p(51.5, -0.1)]) == nil)
        #expect(W.projectRoute([T.p(51.5, -0.1), T.p(51.5, -0.1)]) == nil)
        #expect(W.projectRoute(polyline: "?") == nil)
        let morning = try T.track("run-morning.gpx#0")
        let publicLine = try #require(dig(.object(morning), "public", "polyline")?.stringValue)
        let m = try #require(W.projectRoute(polyline: publicLine, width: 64, height: 48, pad: 5))
        #expect(m.start == P(x: 43.9, y: 20.1))
        // C-188: d is exactly the points as M and L commands.
        let rebuilt = m.points.enumerated().map { ($0.offset == 0 ? "M" : "L") + jsNumberString($0.element.x) + " " + jsNumberString($0.element.y) }.joined()
        #expect(rebuilt == m.d)
    }

    // MARK: 5.1.10 hash32, importRkey

    @Test func hash32() {
        #expect(W.hash32("") == 2_166_136_261)
        #expect(W.hash32(nil) == 2_166_136_261)
        #expect(W.hash32("a") == 3_826_002_220)
        #expect(W.hash32("foobar") == 3_214_735_720)
        #expect(W.hash32("fit:1") == 3_422_898_537)
        #expect(W.hash32("fit:2") == 3_372_565_680)
        #expect(W.hash32("é") == 1_812_687_940)
        #expect(W.hash32("😀") == 3_409_036_472)
        #expect(W.hash32("gpx:0badf00d") == 2_856_192_109)
        #expect(W.hash32("fit:a1b2c3d4") == 4_150_226_530)
        #expect(W.hash32("gpx:run-morning.gpx:2026-10-20T07:00:00Z") == 122_858_431)
    }

    @Test func importRkey() {
        let id = "gpx:run-morning.gpx:2026-10-20T07:00:00Z"
        #expect(W.importRkey(id, startedAt: "2026-10-20T07:00:00Z", cal: cal) == "3myc2qxaj22xz")
        #expect(W.importRkey("fit:123456789", startedAt: "2026-10-20T07:00:00Z", cal: cal) == "3myc2qxaj22v3")
        #expect(W.importRkey("x", startedAtMs: 1_792_479_600_000) == "3myc2qxaj226b")
        #expect(W.importRkey("x", startedAtMs: 1_792_479_600_000.9) == "3myc2qxaj226b")
        #expect(W.importRkey("x", startedAt: "2026-10-20T08:00:00", cal: cal) == "3myc2qxaj226b")
        #expect(W.importRkey("x", startedAt: "2026-10-20T07:00:00.123Z", cal: cal) == "3myc2qxeb5s6b")
        #expect(W.importRkey("x", startedAt: "2026-10-20", cal: cal) == "3mybdbwnk226b")
        #expect(W.importRkey("x", startedAtMs: 0) == "222222222226b")
        #expect(W.importRkey("x", startedAt: "2255-06-05T23:47:34.740Z", cal: cal) == "bzzzzzzzz326b")
        #expect(W.importRkey("x", startedAtMs: 9_007_199_254_740.999) == "bzzzzzzzz326b")
        #expect(W.importRkey("x", startedAt: "2255-06-05T23:47:34.741Z", cal: cal) == nil)
        #expect(W.importRkey("x", startedAtMs: 9_007_199_254_741) == nil)
        #expect(W.importRkey("x", startedAtMs: -1) == nil)
        #expect(W.importRkey("x", startedAt: "nope", cal: cal) == nil)
        #expect(W.importRkey("x", startedAt: nil, cal: cal) == nil)
        #expect(W.importRkey("x", startedAtMs: nil) == nil)
        #expect(W.importRkey("x", startedAtMs: .nan) == nil)
        #expect(W.importRkey("x", startedAtMs: .infinity) == nil)
        #expect(W.importRkey("", startedAtMs: 1_792_479_600_000) == nil)
        #expect(W.importRkey(nil, startedAtMs: 1_792_479_600_000) == nil)
        // Node: -0 is not below 0; -0.5 is, and the sign is read before the
        // truncation, so it keys nothing (as -1e-300 does).
        #expect(W.importRkey("x", startedAtMs: -0.0) == "222222222226b")
        #expect(W.importRkey("x", startedAtMs: -0.5) == nil)
        #expect(W.importRkey("x", startedAtMs: -1e-300) == nil)
        #expect(W.importRkey("x", startedAtMs: 0.5) == "222222222226b")
    }

    // MARK: 5.1.11 importTimes, sameWorkout, sameDistance

    private let now = 1_792_486_800_000.0   // 2026-10-20T09:00:00Z

    @Test func importTimes() throws {
        let t = try #require(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: "2026-10-20T07:52:10Z", nowMs: now, cal: cal))
        #expect(t == ImportTimes(date: "2026-10-20", startedAt: "2026-10-20T07:00:00.000Z",
                                 endedAt: "2026-10-20T07:52:10.000Z", createdAt: "2026-10-20T07:00:00.000Z", backfill: false))
        let late = try #require(W.importTimes(startedAt: "2026-10-17T23:30:00Z", endedAt: "2026-10-18T00:20:00Z", nowMs: now, cal: cal))
        #expect(late.date == "2026-10-18")
        #expect(late.backfill)
        #expect(W.importTimes(startedAt: "2026-10-18T08:59:59Z", endedAt: nil, nowMs: now, cal: cal)?.backfill == true)
        #expect(W.importTimes(startedAt: "2026-10-18T09:00:00Z", endedAt: nil, nowMs: now, cal: cal)?.backfill == false)
        let back = try #require(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: "2026-10-20T06:00:00Z", nowMs: now, cal: cal))
        #expect(back.endedAt == nil)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: "nope", nowMs: now, cal: cal)?.endedAt == nil)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: "2026-10-20T07:00:00Z", nowMs: now, cal: cal)?.endedAt
            == "2026-10-20T07:00:00.000Z")
        #expect(W.importTimes(startedAt: "2026-01-15T23:30:00Z", endedAt: nil, nowMs: now, cal: cal)?.date == "2026-01-15")
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00.5Z", endedAt: nil, nowMs: now, cal: cal)?.startedAt
            == "2026-10-20T07:00:00.500Z")
        #expect(W.importTimes(startedAt: "nope", endedAt: nil, nowMs: now, cal: cal) == nil)
        #expect(W.importTimes(startedAt: nil, endedAt: nil, nowMs: now, cal: cal) == nil)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: nil, nowMs: nil, cal: cal)?.backfill == true)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: nil, nowMs: .nan, cal: cal)?.backfill == true)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: nil, nowMs: now, cal: cal)?.backfill == false)
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: nil, nowMs: now, cal: cal)?.createdAt
            == "2026-10-20T07:00:00.000Z")
    }

    /// Node: a local time on London's DST days, V8's lenient forms, the last instant.
    @Test func importTimesDstAndLenient() throws {
        func times(_ s: String) -> ImportTimes? { W.importTimes(startedAt: s, endedAt: s, nowMs: now, cal: cal) }
        // 01:30 on 29 March is no London time: V8 reads it an hour on, as 02:30 BST.
        for s in ["2026-03-29T01:30:00", "2026-03-29T02:30:00"] {
            let t = try #require(times(s))
            #expect(t == ImportTimes(date: "2026-03-29", startedAt: "2026-03-29T01:30:00.000Z", endedAt: "2026-03-29T01:30:00.000Z",
                                     createdAt: "2026-03-29T01:30:00.000Z", backfill: true), "\(s)")
            #expect(W.importRkey("x", startedAt: s, cal: cal) == "3mi5yq4ypk26b")
        }
        #expect(times("2026-03-29T00:30:00")?.startedAt == "2026-03-29T00:30:00.000Z")
        #expect(times("2026-03-29T00:59:59Z")?.date == "2026-03-29")
        // 01:30 on 25 October happens twice: V8 takes the first, in BST.
        let twice = try #require(times("2026-10-25T01:30:00"))
        #expect(twice == ImportTimes(date: "2026-10-25", startedAt: "2026-10-25T00:30:00.000Z", endedAt: "2026-10-25T00:30:00.000Z",
                                     createdAt: "2026-10-25T00:30:00.000Z", backfill: false))
        #expect(W.importRkey("x", startedAt: "2026-10-25T01:30:00", cal: cal) == "3mynxc6kwk26b")
        #expect(times("2026-10-25T00:59:59Z")?.date == "2026-10-25")
        #expect(times("2026-10-25T01:00:00Z")?.date == "2026-10-25")
        // T24:00 is read, as the next midnight (C-180).
        #expect(times("2026-10-17T24:00:00Z")?.startedAt == "2026-10-18T00:00:00.000Z")
        #expect(times("2026-10-17T24:00:00Z")?.date == "2026-10-18")
        #expect(W.importRkey("x", startedAt: "2026-10-17T24:00:00Z", cal: cal) == "3my4ce3q2226b")
        // C-180: V8 rolls an impossible day on (2 March, "3mfzx4dpk226b"); iOS reads no time.
        #expect(times("2026-02-30T00:00:00Z") == nil)
        #expect(W.importRkey("x", startedAt: "2026-02-30T00:00:00Z", cal: cal) == nil)
        #expect(!W.sameWorkout(startedAtA: "2026-02-30T00:00:00Z", distanceA: nil, startedAtB: "2026-02-30T00:00:00Z",
                               distanceB: nil, cal: cal))
        // The last instant a Date holds: printed in the extended year, keyed by no TID.
        let last = try #require(times("+275760-09-13T00:00:00Z"))
        #expect(last.startedAt == "+275760-09-13T00:00:00.000Z")
        #expect(last.date == "275760-09-13")
        #expect(!last.backfill)
        #expect(W.importRkey("x", startedAt: "+275760-09-13T00:00:00Z", cal: cal) == nil)
        // Before 1970: the JS's unpadded year in the local day (London's
        // offset then was -0:01:15), and no key (a negative time).
        #expect(times("-000001-01-01T00:00:00Z")?.date == "-2-12-31")
        #expect(times("-000001-01-01T00:00:00Z")?.startedAt == "-000001-01-01T00:00:00.000Z")
        #expect(times("0000-01-01T00:00:00Z")?.date == "-1-12-31")
        #expect(W.importRkey("x", startedAt: "0000-01-01T00:00:00Z", cal: cal) == nil)
        // C-180 and 01's `.model`: forms V8 also reads are no time here (Node
        // keys "2026" 3mbd3542k226b, "2026-10" 3mwrkggvc226b, the space form
        // and "+0100" 3mybxfnza226b, RFC 1123 3myc2qxaj226b). An import's
        // times are always `toISOString`'s, so none of these reaches it.
        for s in ["2026", "2026-10", "2026-10-20 07:00:00", "2026-10-20T07:00:00+0100", "Tue, 20 Oct 2026 07:00:00 GMT",
                  "2026-02-29", "October 20, 2026 07:00"] {
            #expect(times(s) == nil, "\(s)")
            #expect(W.importRkey("x", startedAt: s, cal: cal) == nil, "\(s)")
        }
        #expect(W.importTimes(startedAt: "2026-10-20T07:00:00Z", endedAt: "2026-10-20 08:00:00", nowMs: now, cal: cal)?.endedAt == nil)
    }

    /// 09 §5.1.11's C-181 instants, which a `Date` round trip misses: the
    /// whole millisecond and its string give one key, and print back (Node).
    @Test func importKeysOfC181Instants() {
        for (ms, s, key) in [(1_091_356_063_327.0, "2004-08-01T10:27:43.327Z", "2z2molbosss6b"),
                             (440_526_994_317.0, "1983-12-17T16:36:34.317Z", "2gkp2rk7bqc6b")] {
            #expect(W.importRkey("x", startedAtMs: ms) == key)
            #expect(W.importRkey("x", startedAt: s, cal: cal) == key)
            let t = W.importTimes(startedAt: s, endedAt: s, nowMs: now, cal: cal)
            #expect(t?.startedAt == s && t?.endedAt == s && t?.createdAt == s && t?.backfill == true)
        }
    }

    /// Options no caller passes, read as Node reads them (verify-K2.1b's
    /// differential run): a NaN option is the default or none, an infinite
    /// one keeps nothing or everything, and a huge `maxPoints` traps nothing.
    @Test func oddOptions() {
        let all = Array(0...10)
        #expect(T.indices(W.simplify(T.zig, tolerance: .nan), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: 1e-300), in: T.zig) == all)
        #expect(T.indices(W.simplify(T.zig, tolerance: .infinity), in: T.zig) == [0, 10])
        #expect(T.indices(W.simplify(T.a, maxPoints: 2_147_483_648), in: T.a) == [0, 30])
        #expect(T.indices(W.simplify(T.a, maxPoints: .max), in: T.a) == [0, 30])
        #expect(W.coarseRoute(W.encodePolyline(T.l), maxPoints: .max) == "c{l^n}@cQ??eZ")
        #expect(W.coarseRoute(W.encodePolyline(T.l), maxChars: .max) == "c{l^n}@cQ??eZ")
        let ends = [T.a[0], T.a[30]]
        #expect(W.clearOfEnds(T.a, ends: ends, metres: .nan) == T.a)
        #expect(W.clearOfEnds(T.a, ends: ends, metres: -5) == T.a)
        #expect(W.clearOfEnds(T.a, ends: ends, metres: .infinity) == [])
        #expect(T.indices(W.trimEnds(T.a, metres: 500, jitter: .nan), in: T.a) == Array(5...25))
        #expect(W.trimEnds(T.a, metres: 500, jitter: .infinity) == [])
        #expect(W.trimEnds(T.a, metres: 1, jitter: 1e300) == [])
    }

    private func same(_ b: String?, _ db: Double?, seconds: Double = 60, ratio: Double = 0.02,
                      a: String? = "2026-10-20T07:00:00Z") -> Bool {
        W.sameWorkout(startedAtA: a, distanceA: 10_000, startedAtB: b, distanceB: db, seconds: seconds, ratio: ratio, cal: cal)
    }

    @Test func sameWorkoutAndDistance() {
        #expect(same("2026-10-20T07:01:00Z", 10_200))
        #expect(!same("2026-10-20T07:01:00.001Z", 10_000))
        #expect(same("2026-10-20T06:59:00Z", 9800))
        #expect(!same("2026-10-20T07:00:00Z", 9795))
        #expect(!same("2026-10-20T07:00:00Z", 10_205))
        #expect(same("2026-10-20T07:00:00Z", 10_204.08))
        #expect(same("2026-10-20T07:00:30Z", nil))
        #expect(same("2026-10-20T07:00:30Z", 0))
        #expect(!same("nope", 10_000))
        #expect(!same("2026-10-20T07:00:30Z", 10_000, seconds: 10))
        #expect(same("2026-10-20T07:00:00Z", 10_500, ratio: 0.05))
        #expect(!same("2026-10-20T07:00:00Z", 10_000, a: nil))
        #expect(W.sameDistance(10_000, 10_200))
        #expect(W.sameDistance(10_000, 10_201))
        #expect(!W.sameDistance(0, 0))
        #expect(!W.sameDistance(-1, 5))
        #expect(!W.sameDistance(5, .nan))
        #expect(!W.sameDistance(5, nil))
        #expect(W.sameDistance(100, 98))
        #expect(!W.sameDistance(100, 97.9))
        #expect(W.sameDistance(5, 5, ratio: 0))
    }

    // MARK: 5.1.12 The 45 tracks of route-tracks.json

    @Test func routeTracks() throws {
        let tracks = try T.tracks()
        #expect(tracks.count == 45)
        var mismatched: [String] = []
        var publics = 0, coarses = 0
        for track in tracks {
            let name = track["name"]?.stringValue ?? "?"
            let pts = T.points(track)
            #expect(pts.count == track["points"]?.arrayValue?.count, "\(name)")
            let distance = try #require(track["pathDistance"]?.stringValue.flatMap(Double.init))
            let ours = W.pathDistance(pts)
            if abs(ours - distance) > 1e-12 * distance { mismatched.append("\(name) pathDistance \(ours) \(distance)") }
            let pub = W.storedRoute(pts, visibility: .public)
            let wantPublic = dig(.object(track), "public", "polyline")?.stringValue
            if pub?.polyline != wantPublic { mismatched.append("\(name) public") }
            if let pub {
                publics += 1
                if pub.raw != ["polyline": .string(wantPublic ?? ""), "trimmed": 500] { mismatched.append("\(name) public keys") }
                // Each decoded end is at least 500 m from both ends of what despike keeps.
                let core = W.despike(W.inTimeOrder(pts.filter { !($0.lat == 0 && $0.lon == 0) }))
                let dec = W.decodePolyline(pub.polyline)
                if let first = dec.first, let last = dec.last, let c0 = core.first, let c1 = core.last {
                    for end in [first, last] where W.haversine(end, c0) < 500 || W.haversine(end, c1) < 500 {
                        mismatched.append("\(name) an end within 500 m")
                    }
                }
            }
            if W.storedRoute(pts, visibility: .private)?.polyline != dig(.object(track), "private", "polyline")?.stringValue {
                mismatched.append("\(name) private")
            }
            let coarse = W.coarseRoute(wantPublic)
            if coarse != nil { coarses += 1 }
            if coarse != track["coarse"]?.stringValue { mismatched.append("\(name) coarse") }
        }
        #expect(mismatched == [])
        #expect(publics == 36)
        #expect(coarses == 36)
    }

    // MARK: Files made to be slow

    /// Each point further out than the last on the other side splits the line
    /// at its last point every time. 2 MB of it took 43 s; it is thinned evenly.
    @Test func aLineThatSplitsAtItsLastPoint() throws {
        let pts = (0 ..< 30_000).map { GeoPoint(lat: Double($0 % 2 == 0 ? $0 : -$0) / 20_000, lon: Double($0) / 20_000) }
        var line: [GeoPoint] = []
        #expect(cpuSeconds { line = W.simplify(pts) } < 10)
        #expect(line.count == 500 && line.first == pts.first && line.last == pts.last)
        #expect(W.storedRoute(pts, visibility: .private)?.polyline != nil)
    }

    /// Points that all say one time are all its ends, so no line is clear of
    /// them: the answer an ordinary length gives, without the square of it.
    @Test func aTrackThatIsAllEnds() {
        func track(_ n: Int) -> [GeoPoint] { (0 ..< n).map { GeoPoint(lat: 51 + Double($0) / 20_000, lon: 0, t: 1_790_000_000_000) } }
        #expect(W.storedRoute(track(2_000), visibility: .public) == nil)
        let long = track(60_000)
        var route: RouteValue?
        #expect(cpuSeconds { route = W.storedRoute(long, visibility: .public) } < 20)
        #expect(route == nil)
    }
}
