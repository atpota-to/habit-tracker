// A workout's route, and what the GPX and FIT import shares with the app:
// `src/utils/route.js` (docs/ios/port/09-utils-workouts-routes.md §2.1, §3.2).
//
// A ROUTE IS A SIMPLIFIED LINE, NEVER THE FULL TRACK: `{ polyline, trimmed? }`
// and nothing else (Google's encoded polyline at precision 5, at most 500
// points; `trimmed` the metres cut from each end, on a public route).
// `storedRoute` is the only producer of a route a caller writes. The full
// track lives only in memory while a file is read.
//
// Pure: no clock (`now` is a parameter, epoch milliseconds, C-181), no
// store. Only the import calls the readers (`GpxReader`, `FitDecoder`);
// everything else calls this.

import Foundation

/// inTimeOrder's input: `GeoPoint` and 09's `TrackPoint`.
public protocol RouteTimed {
    /// Epoch milliseconds.
    var t: Double? { get }
}

/// A position and its time: route.js's point (only lat, lon and t are ever read).
public struct GeoPoint: Sendable, Hashable, RouteTimed {
    public var lat: Double
    public var lon: Double
    /// Epoch milliseconds.
    public var t: Double?

    public init(lat: Double, lon: Double, t: Double? = nil) {
        self.lat = lat
        self.lon = lon
        self.t = t
    }
}

/// `routeBounds`' result.
public struct RouteBounds: Sendable, Hashable {
    public var minLat: Double
    public var maxLat: Double
    public var minLon: Double
    public var maxLon: Double

    public init(minLat: Double, maxLat: Double, minLon: Double, maxLon: Double) {
        self.minLat = minLat
        self.maxLat = maxLat
        self.minLon = minLon
        self.maxLon = maxLon
    }
}

/// `projectRoute`'s result: a route in a box, y down (north up).
public struct RouteProjection: Sendable, Hashable {
    public struct Point: Sendable, Hashable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) {
            self.x = x
            self.y = y
        }
    }

    public struct Box: Sendable, Hashable {
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
        public init(x: Double, y: Double, width: Double, height: Double) {
            self.x = x
            self.y = y
            self.width = width
            self.height = height
        }
    }

    /// An SVG path, `"M99.7 100L87.8 53.7L0.3 0"` (each number `jsNumberString`).
    public var d: String
    /// C-188: the points `d` prints, in order (rounded, a repeat left out). Swift only.
    public var points: [Point]
    public var start: Point
    public var end: Point
    /// The drawn line's box.
    public var box: Box
    public var width: Double
    public var height: Double
    /// `"0 0 100 100"`.
    public var viewBox: String

    public init(d: String, points: [Point], start: Point, end: Point, box: Box, width: Double, height: Double,
                viewBox: String) {
        self.d = d
        self.points = points
        self.start = start
        self.end = end
        self.box = box
        self.width = width
        self.height = height
        self.viewBox = viewBox
    }
}

/// `importTimes`' result.
public struct ImportTimes: Sendable, Hashable {
    /// The local day of `startedAt` (`cal.dayKey`).
    public var date: String
    /// ISO, re-printed (`…T07:00:00.000Z`).
    public var startedAt: String
    /// nil when unknown or before the start.
    public var endedAt: String?
    /// `startedAt`, so importing it again writes the same record.
    public var createdAt: String
    /// It started more than 48 h before `now`, or `now` is missing.
    public var backfill: Bool

    public init(date: String, startedAt: String, endedAt: String?, createdAt: String, backfill: Bool) {
        self.date = date
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.createdAt = createdAt
        self.backfill = backfill
    }
}

public enum WorkoutRoute {
    // MARK: Constants (route.js 1.1)

    /// `ROUTE_TRIM_METRES`: the metres cut along the path from each end of a public route.
    public static let trimMetres = 500
    /// `ROUTE_TRIM_MARGIN`: cut this much further, so the encoding's rounding never brings an end inside it.
    public static let trimMargin = 5
    /// `ROUTE_JITTER_METRES`: a point counts along the path once it is this far from the last one counted.
    public static let jitterMetres = 5.0
    /// `ROUTE_SPIKE_SPEED` (m/s).
    public static let spikeSpeed = 30.0
    /// `ROUTE_SPIKE_METRES`.
    public static let spikeMetres = 200.0
    /// `ROUTE_SPIKE_FACTOR`.
    public static let spikeFactor = 20.0
    /// `ROUTE_SPIKE_GAP` (s).
    public static let spikeGap = 300.0
    /// `ROUTE_END_POINTS`.
    public static let endPoints = 10
    /// `ROUTE_END_SECONDS`.
    public static let endSeconds = 30.0
    /// `ROUTE_SPIKE_SHARE`.
    public static let spikeShare = 0.1
    /// `ROUTE_MAX_POINTS`: the most points a stored route keeps.
    public static let maxPoints = 500
    /// `ROUTE_MAX_CHARS`: the lexicon's `#route.polyline` maxLength.
    public static let maxChars = 7200
    /// `ROUTE_LEXICON_POINTS`: the most points a route read from a record may decode to.
    public static let lexiconPoints = 600
    /// `ROUTE_PRECISION`.
    public static let precision = 5
    /// `OG_ROUTE_MAX_CHARS`.
    public static let ogMaxChars = 600
    /// `OG_ROUTE_EXTRA_TRIM`.
    public static let ogExtraTrim = 25.0
    /// `IMPORT_BACKFILL_MS`: 48 h.
    public static let importBackfillMs = 172_800_000.0
    /// `IMPORT_ACCEPT`: the file picker's list.
    public static let importAccept = ".gpx,.fit,application/gpx+xml,application/vnd.ant.fit"
    /// `SAME_WORKOUT_SECONDS`.
    public static let sameWorkoutSeconds = 60.0
    /// `SAME_WORKOUT_RATIO`.
    public static let sameWorkoutRatio = 0.02

    static let earthRadius = 6_371_008.8
    static let rad = Double.pi / 180

    // MARK: Points

    static func validPos(_ lat: Double, _ lon: Double) -> Bool {
        lat.isFinite && lon.isFinite && abs(lat) <= 90 && abs(lon) <= 180
    }

    /// A position a device recorded: exactly 0, 0 is a placeholder, never a place.
    static func realPos(_ p: GeoPoint) -> Bool {
        validPos(p.lat, p.lon) && !(p.lat == 0 && p.lon == 0)
    }

    /// The points with a valid position (finite, |lat| <= 90, |lon| <= 180), in order.
    public static func positions(_ points: [GeoPoint]) -> [GeoPoint] {
        points.filter { validPos($0.lat, $0.lon) }
    }

    /// The points with a valid position, as `GeoPoint`s keeping their time;
    /// a point with no position (a FIT record) is left out.
    public static func positions(_ points: [TrackPoint]) -> [GeoPoint] {
        var out: [GeoPoint] = []
        out.reserveCapacity(points.count)
        for p in points {
            guard let lat = p.lat, let lon = p.lon, validPos(lat, lon) else { continue }
            out.append(GeoPoint(lat: lat, lon: lon, t: p.t))
        }
        return out
    }

    /// A stable sort by `t` when every point carries a finite time, else the
    /// list as it is; the same list when already in order.
    public static func inTimeOrder<P: RouteTimed>(_ points: [P]) -> [P] {
        var sorted = true
        for i in points.indices {
            guard let t = points[i].t, t.isFinite else { return points }
            if i > 0, let prev = points[i - 1].t, t < prev { sorted = false }
        }
        return sorted ? points : points.stableSorted { $0.t! < $1.t! }
    }

    // MARK: Distance

    /// The great-circle distance between two points, in metres.
    public static func haversine(_ a: GeoPoint, _ b: GeoPoint) -> Double {
        let dLat = (b.lat - a.lat) * rad
        let dLon = (b.lon - a.lon) * rad
        let sLat = sin(dLat / 2)
        let sLon = sin(dLon / 2)
        // JS: sin(dLat/2) ** 2 + cos(a) * cos(b) * sin(dLon/2) ** 2 (`**` binds first).
        let s = sLat * sLat + cos(a.lat * rad) * cos(b.lat * rad) * (sLon * sLon)
        return 2 * earthRadius * asin(min(1, s.squareRoot()))
    }

    /// The length of a path in metres (the points with a position; 0 for fewer than two).
    public static func pathDistance(_ points: [GeoPoint]) -> Double {
        let pts = positions(points)
        var d = 0.0
        if pts.count < 2 { return d }
        for i in 1..<pts.count { d += haversine(pts[i - 1], pts[i]) }
        return d
    }

    /// Cumulative distance along `pts`, counting a point once it is `jitter` from the last counted one.
    static func alongFiltered(_ pts: [GeoPoint], _ jitter: Double) -> [Double] {
        var out = [Double](repeating: 0, count: pts.count)
        var anchor = 0
        var total = 0.0
        if pts.count < 2 { return out }
        for i in 1..<pts.count {
            let d = haversine(pts[anchor], pts[i])
            if d >= jitter {
                total += d
                anchor = i
            }
            out[i] = total
        }
        return out
    }

    // MARK: Simplifying

    /// Local metres (equirectangular about the middle latitude).
    private static func localXY(_ pts: [GeoPoint]) -> (xs: [Double], ys: [Double]) {
        var lo = Double.infinity
        var hi = -Double.infinity
        for p in pts {
            if p.lat < lo { lo = p.lat }
            if p.lat > hi { hi = p.lat }
        }
        let k = cos(((lo + hi) / 2) * rad)
        var xs = [Double](repeating: 0, count: pts.count)
        var ys = [Double](repeating: 0, count: pts.count)
        for i in pts.indices {
            xs[i] = pts[i].lon * rad * earthRadius * k
            ys[i] = pts[i].lat * rad * earthRadius
        }
        return (xs, ys)
    }

    /// The squared distance from (px, py) to the segment (ax, ay)-(bx, by).
    private static func segDist2(_ px: Double, _ py: Double, _ ax: Double, _ ay: Double,
                                 _ bx: Double, _ by: Double) -> Double {
        let dx = bx - ax
        let dy = by - ay
        let len = dx * dx + dy * dy
        var t = len > 0 ? ((px - ax) * dx + (py - ay) * dy) / len : 0
        if t < 0 { t = 0 } else if t > 1 { t = 1 }
        let ex = ax + t * dx - px
        let ey = ay + t * dy - py
        return ex * ex + ey * ey
    }

    /// The most points, counted once for each segment they are measured
    /// against, one simplifying goes over. A day of a watch's points takes a
    /// few million; a line made to split at its last point every time would
    /// take the square of its length, hours for one file.
    static let maxMeasures = 100_000_000

    /// nil once `left` has run out.
    private static func douglasPeucker(_ pts: [GeoPoint], _ tolerance: Double, left: inout Int) -> [GeoPoint]? {
        let n = pts.count
        if n <= 2 { return pts }
        let (xs, ys) = localXY(pts)
        var keep = [Bool](repeating: false, count: n)
        keep[0] = true
        keep[n - 1] = true
        let tol2 = tolerance * tolerance
        var stack = [0, n - 1]
        while !stack.isEmpty {
            let b = stack.removeLast()
            let a = stack.removeLast()
            left -= b - a
            guard left > 0 else { return nil }
            var max = -1.0
            var at = -1
            var i = a + 1
            while i < b {
                let d = segDist2(xs[i], ys[i], xs[a], ys[a], xs[b], ys[b])
                if d > max {
                    max = d
                    at = i
                }
                i += 1
            }
            if at > 0 && max > tol2 {
                keep[at] = true
                stack.append(contentsOf: [a, at, at, b])
            }
        }
        var out: [GeoPoint] = []
        for i in 0..<n where keep[i] { out.append(pts[i]) }
        return out
    }

    /// A path simplified (Douglas-Peucker on local metres) to at most
    /// `maxPoints` (0 means 500, at least 2), its tolerance (metres) raised
    /// by half until it fits. Both ends kept; the points with a position only.
    public static func simplify(_ points: [GeoPoint], maxPoints: Int = 500, tolerance: Double = 1) -> [GeoPoint] {
        let pts = positions(points)
        let max = Swift.max(2, maxPoints == 0 ? Self.maxPoints : maxPoints)
        var tol = tolerance > 0 ? tolerance : 1
        var left = maxMeasures
        guard var out = douglasPeucker(pts, tol, left: &left) else { return evenly(pts, max) }
        while out.count > max {
            tol *= 1.5
            guard let next = douglasPeucker(out, tol, left: &left) else { return evenly(out, max) }
            out = next
        }
        return out
    }

    /// `count` of a longer list, both ends and those evenly between them.
    private static func evenly(_ pts: [GeoPoint], _ count: Int) -> [GeoPoint] {
        guard pts.count > count else { return pts }
        return (0 ..< count).map { pts[$0 * (pts.count - 1) / (count - 1)] }
    }

    // MARK: Trimming

    /// A path with `metres` cut along it from each end (NaN or a negative:
    /// no cut), distance counted on the path filtered of `jitter`; [] when
    /// fewer than two points would be left.
    public static func trimEnds(_ points: [GeoPoint], metres: Double = 500, jitter: Double = 0) -> [GeoPoint] {
        let pts = positions(points)
        if pts.count < 2 { return [] }
        let cut = jsMax(0, metres.isNaN ? 0 : metres)
        if cut == 0 { return pts }
        let j = jsMax(0, jitter.isNaN ? 0 : jitter)
        let fwd = alongFiltered(pts, j)
        let bwd = alongFiltered(pts.reversed(), j)
        let n = pts.count
        var out: [GeoPoint] = []
        for i in 0..<n where fwd[i] >= cut && bwd[n - 1 - i] >= cut { out.append(pts[i]) }
        return out.count >= 2 ? out : []
    }

    // MARK: The encoded polyline

    /// `10 ** precision`, as V8 computes it for the precisions the app uses.
    private static func factor(_ precision: Int) -> Double {
        pow(10, Double(precision))
    }

    /// One signed value, in JS doubles (exact for every value a position gives).
    /// A value that is not finite (a precision past 300, where the JS never
    /// returns) writes nothing rather than trap.
    private static func encodeSigned(_ v: Double, into out: inout [UInt8]) {
        var z = v < 0 ? -2 * v - 1 : 2 * v
        guard z.isFinite else { return }
        while z >= 32 {
            out.append(UInt8(z.truncatingRemainder(dividingBy: 32) + 32 + 63))
            z = (z / 32).rounded(.down)
        }
        out.append(UInt8(z + 63))
    }

    /// Points in Google's encoded polyline algorithm at `precision`, latitude
    /// before longitude: ASCII 63 to 126, `""` for no points.
    public static func encodePolyline(_ points: [GeoPoint], precision: Int = 5) -> String {
        let f = factor(precision)
        var out: [UInt8] = []
        var pLat = 0.0
        var pLon = 0.0
        for p in positions(points) {
            let lat = jsRound(p.lat * f)
            let lon = jsRound(p.lon * f)
            encodeSigned(lat - pLat, into: &out)
            encodeSigned(lon - pLon, into: &out)
            pLat = lat
            pLon = lon
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// The points of a polyline, or nil when it is malformed (a character out
    /// of range, a value cut short or past 2^35, an odd count, a position off
    /// the globe). `""` is `[]`.
    static func decodeStrict(_ s: String?, precision: Int = 5) -> [GeoPoint]? {
        guard let s else { return nil }
        let f = factor(precision)
        var vals: [Double] = []
        var acc = 0.0
        var mul = 1.0
        var open = false
        for unit in s.utf16 {
            let c = Int(unit) - 63
            if c < 0 || c > 63 { return nil }
            acc += Double(c % 32) * mul
            if c >= 32 {
                mul *= 32
                open = true
                if mul > 34_359_738_368 { return nil }      // 2 ** 35
                continue
            }
            vals.append(acc.truncatingRemainder(dividingBy: 2) != 0 ? -(acc + 1) / 2 : acc / 2)
            acc = 0
            mul = 1
            open = false
        }
        if open || vals.count % 2 != 0 { return nil }
        var out: [GeoPoint] = []
        out.reserveCapacity(vals.count / 2)
        var lat = 0.0
        var lon = 0.0
        var i = 0
        while i < vals.count {
            lat += vals[i]
            lon += vals[i + 1]
            let p = GeoPoint(lat: lat / f, lon: lon / f)
            if !validPos(p.lat, p.lon) { return nil }
            out.append(p)
            i += 2
        }
        return out
    }

    /// A polyline's points at `precision`; [] when it is nil, empty or malformed.
    public static func decodePolyline(_ s: String?, precision: Int = 5) -> [GeoPoint] {
        decodeStrict(s, precision: precision) ?? []
    }

    /// Is this a route a record may carry (the lexicon's `#route`): an object
    /// with `polyline` (a well-formed precision-5 polyline of 2 to 600 points,
    /// at most 7200 characters) and optionally `trimmed` (a whole number, 0 or
    /// more), and nothing else.
    public static func isRouteShape(_ raw: JSONValue?) -> Bool {
        guard case let .object(o)? = raw else { return false }
        for key in o.keys where key != "polyline" && key != "trimmed" { return false }
        if let trimmed = o["trimmed"] {
            switch trimmed {
            case let .int(n): if n < 0 { return false }
            case let .double(d): if !(d.isFinite && d.rounded(.towardZero) == d && d >= 0) { return false }
            default: return false
            }
        }
        guard case let .string(s)? = o["polyline"] else { return false }
        let length = s.utf16.count
        guard length >= 2, length <= maxChars, let pts = decodeStrict(s) else { return false }
        return pts.count >= 2 && pts.count <= lexiconPoints
    }

    /// `isRouteShape` over the record object's raw keys (an unknown key fails it).
    public static func isRouteShape(_ route: RouteValue?) -> Bool {
        isRouteShape(route.map { JSONValue.object($0.raw) })
    }

    /// A route a public entry may carry: a route shape that says at least 500 m were cut from each end.
    public static func isPublicRoute(_ route: RouteValue?) -> Bool {
        guard let route, isRouteShape(route) else { return false }
        switch route.raw["trimmed"] {
        case let .int(n)?: return n >= trimMetres
        case let .double(d)?: return d >= Double(trimMetres)
        default: return false
        }
    }

    /// Does a polyline go anywhere (not every point at one place, once rounded)?
    private static func hasLength(_ polyline: String) -> Bool {
        pathDistance(decodeStrict(polyline) ?? []) > 0
    }

    /// The polyline of at most 500 points (fewer if needed) that fits 7200 characters, or nil.
    private static func fitPolyline(_ pts: [GeoPoint]) -> String? {
        var max = maxPoints
        while max >= 2 {
            let s = encodePolyline(simplify(pts, maxPoints: max))
            if s.utf16.count <= maxChars { return s }
            max = Int((Double(max) * 0.8).rounded(.down))
        }
        return nil
    }

    // MARK: The ends

    /// A track with the bad fixes at its ends dropped (a piece cut off at an
    /// end by an implausible hop, when it holds at most 10 % of the points or
    /// 10): the track's own points, contiguous; [] when nothing is left.
    public static func despike(_ points: [GeoPoint]) -> [GeoPoint] {
        let pts = positions(points)
        let n = pts.count
        if n < 3 { return pts }
        var hops = [Double](repeating: 0, count: n - 1)
        for i in 0..<(n - 1) { hops[i] = haversine(pts[i], pts[i + 1]) }
        let median = hops.sorted()[(n - 1) >> 1]
        let far = jsMax(spikeMetres, spikeFactor * median)
        func jump(_ i: Int) -> Bool {
            if hops[i] > far { return true }
            guard let a = pts[i].t, a.isFinite, let b = pts[i + 1].t, b.isFinite else { return false }
            let dt = (b - a) / 1000
            return dt > spikeGap || (dt > 0 && hops[i] / dt > spikeSpeed)
        }
        let limit = Swift.max(endPoints, Int((Double(n) * spikeShare).rounded(.down)))
        var from = 0
        for i in 0..<Swift.min(limit, n - 1) where jump(i) { from = i + 1 }
        var to = n - 1
        let low = Swift.max(0, n - 1 - limit)
        if n - 2 >= low {
            for i in stride(from: n - 2, through: low, by: -1) where jump(i) { to = i }
        }
        return to - from >= 1 ? Array(pts[from...to]) : []
    }

    /// The points that stand for the door at each end (duplicates allowed:
    /// only `contains` reads them).
    static func endMarks(_ full: [GeoPoint], _ core: [GeoPoint]) -> [GeoPoint] {
        var marks: [GeoPoint] = []
        for list in [full, core] {
            let k = Swift.min(endPoints, list.count)
            for i in 0..<k {
                marks.append(list[i])
                marks.append(list[list.count - 1 - i])
            }
        }
        var t0: Double?
        var t1: Double?
        for p in core {
            guard let t = p.t, t.isFinite else { continue }
            if t0 == nil { t0 = t }
            t1 = t
        }
        let span = endSeconds * 1000
        if let t0, let t1 {
            // Signed, as the JS (09 §2.1.7): a point before t0 or after t1 is marked however far.
            for p in core {
                guard let t = p.t, t.isFinite, t - t0 <= span || t1 - t <= span else { continue }
                marks.append(p)
            }
        }
        return marks
    }

    static let maxCrossings = 50_000_000

    /// A path with more cut from each end until its first and last points are
    /// at least `metres` as the crow flies from every point of `ends`; [] when
    /// fewer than two are left. A pass near an end mid-way is kept. A path
    /// that isn't clear within `maxCrossings` distances is cut whole: a file
    /// whose points all say one time is nothing but ends, each to be measured
    /// against every other.
    public static func clearOfEnds(_ points: [GeoPoint], ends: [GeoPoint], metres: Double = 500) -> [GeoPoint] {
        let pts = positions(points)
        let marks = positions(ends)
        var left = maxCrossings
        func near(_ p: GeoPoint) -> Bool {
            guard left > 0 else { return true }
            let at = marks.firstIndex { haversine(p, $0) < metres }
            left -= at ?? marks.count
            return at != nil
        }
        var i = 0
        var j = pts.count - 1
        while i <= j && near(pts[i]) { i += 1 }
        while j >= i && near(pts[j]) { j -= 1 }
        return j - i >= 1 ? Array(pts[i...j]) : []
    }

    // MARK: The stored route

    /// THE route a workout writes, from its full track, for the tracker's
    /// routes setting: public `{ polyline, trimmed: 500 }` (the bad fixes at
    /// the ends dropped, 505 m cut along the path and on until clear of every
    /// point recorded at either end, then simplified and encoded, the decoded
    /// ends checked), private `{ polyline }` (the whole track simplified), nil
    /// for off, a track too short to keep anything, or one with no length.
    /// The only producer of a route a caller writes.
    public static func storedRoute(_ points: [GeoPoint], visibility: RouteVisibility?) -> RouteValue? {
        guard let visibility else { return nil }
        let full = inTimeOrder(positions(points).filter(realPos))
        if full.count < 2 { return nil }
        if visibility == .private {
            guard let polyline = fitPolyline(full), hasLength(polyline) else { return nil }
            return RouteValue(raw: ["polyline": .string(polyline)])
        }
        let cut = Double(trimMetres + trimMargin)
        let trim = Double(trimMetres)
        let core = despike(full)
        if core.count < 2 { return nil }
        let ends = endMarks(full, core)
        let kept = clearOfEnds(trimEnds(core, metres: cut, jitter: jitterMetres), ends: ends, metres: cut)
        if kept.count < 2 { return nil }
        guard let polyline = fitPolyline(kept), let dec = decodeStrict(polyline), dec.count >= 2,
              pathDistance(dec) > 0 else { return nil }
        let first = dec[0]
        let last = dec[dec.count - 1]
        if cut - haversine(first, kept[0]) < trim { return nil }
        if cut - haversine(last, kept[kept.count - 1]) < trim { return nil }
        if ends.contains(where: { haversine(first, $0) < trim || haversine(last, $0) < trim }) { return nil }
        return RouteValue(raw: ["polyline": .string(polyline), "trimmed": .int(trimMetres)])
    }

    /// `storedRoute` of a file's points (those with no position left out).
    public static func storedRoute(_ points: [TrackPoint], visibility: RouteVisibility?) -> RouteValue? {
        storedRoute(positions(points), visibility: visibility)
    }

    /// The OG card's coarse line, from a stored public route's polyline: cut
    /// 25 m further from each end, simplified to `maxPoints` (at least 2),
    /// encoded at `precision` and at most `maxChars` long, fewer points if
    /// needed; nil when malformed or too short.
    public static func coarseRoute(_ polyline: String?, maxPoints: Int = 80, precision: Int = 4,
                                   maxChars: Int = 600) -> String? {
        guard let pts = decodeStrict(polyline), pts.count >= 2 else { return nil }
        let kept = trimEnds(pts, metres: ogExtraTrim)
        if kept.count < 2 { return nil }
        var max = Swift.max(2, maxPoints)
        while max >= 2 {
            let s = encodePolyline(simplify(kept, maxPoints: max), precision: precision)
            if s.utf16.count <= maxChars { return s }
            max = Int((Double(max) * 0.8).rounded(.down))
        }
        return nil
    }

    // MARK: Drawing

    /// A route's bounds; nil for no points.
    public static func routeBounds(_ points: [GeoPoint]) -> RouteBounds? {
        bounds(positions(points))
    }

    /// The bounds of a polyline at `precision`; nil when it has no points.
    public static func routeBounds(polyline: String, precision: Int = 5) -> RouteBounds? {
        bounds(decodePolyline(polyline, precision: precision))
    }

    private static func bounds(_ pts: [GeoPoint]) -> RouteBounds? {
        if pts.isEmpty { return nil }
        var b = RouteBounds(minLat: .infinity, maxLat: -.infinity, minLon: .infinity, maxLon: -.infinity)
        for p in pts {
            if p.lat < b.minLat { b.minLat = p.lat }
            if p.lat > b.maxLat { b.maxLat = p.lat }
            if p.lon < b.minLon { b.minLon = p.lon }
            if p.lon > b.maxLon { b.maxLon = p.lon }
        }
        return b
    }

    /// `Math.round(n * 10 ** d) / 10 ** d`, `-0` as `0`.
    private static func roundTo(_ n: Double, _ d: Int) -> Double {
        let f = pow(10, Double(d))
        let r = jsRound(n * f) / f
        return r == 0 ? 0 : r
    }

    /// A route projected into a `width` x `height` box less `pad` each side:
    /// equirectangular, longitude scaled by the cosine of the middle latitude,
    /// the aspect kept and the line centred, y down. nil for fewer than two
    /// points or a route that is one place.
    public static func projectRoute(_ points: [GeoPoint], width: Double = 100, height: Double = 100,
                                    pad: Double = 0, decimals: Int = 1) -> RouteProjection? {
        project(positions(points), width: width, height: height, pad: pad, decimals: decimals)
    }

    /// `projectRoute` of a polyline at `precision`.
    public static func projectRoute(polyline: String, width: Double = 100, height: Double = 100,
                                    pad: Double = 0, precision: Int = 5, decimals: Int = 1) -> RouteProjection? {
        project(decodePolyline(polyline, precision: precision), width: width, height: height, pad: pad,
                decimals: decimals)
    }

    private static func project(_ pts: [GeoPoint], width: Double, height: Double, pad: Double,
                                decimals: Int) -> RouteProjection? {
        guard pts.count >= 2, let b = bounds(pts) else { return nil }
        let k = cos(((b.minLat + b.maxLat) / 2) * rad)
        let spanX = (b.maxLon - b.minLon) * k
        let spanY = b.maxLat - b.minLat
        if !(spanX > 0) && !(spanY > 0) { return nil }
        let innerW = jsMax(0, width - 2 * pad)
        let innerH = jsMax(0, height - 2 * pad)
        let scale = jsMin(spanX > 0 ? innerW / spanX : .infinity, spanY > 0 ? innerH / spanY : .infinity)
        let drawnW = spanX * scale
        let drawnH = spanY * scale
        let left = pad + (innerW - drawnW) / 2
        let top = pad + (innerH - drawnH) / 2
        func at(_ p: GeoPoint) -> RouteProjection.Point {
            RouteProjection.Point(x: roundTo(left + (p.lon - b.minLon) * k * scale, decimals),
                                  y: roundTo(top + (b.maxLat - p.lat) * scale, decimals))
        }
        var d = ""
        var drawn: [RouteProjection.Point] = []
        var last: RouteProjection.Point?
        for p in pts {
            let q = at(p)
            if let last, last.x == q.x, last.y == q.y { continue }
            d += (last == nil ? "M" : "L") + jsNumberString(q.x) + " " + jsNumberString(q.y)
            drawn.append(q)
            last = q
        }
        return RouteProjection(
            d: d, points: drawn, start: at(pts[0]), end: at(pts[pts.count - 1]),
            box: RouteProjection.Box(x: roundTo(left, decimals), y: roundTo(top, decimals),
                                     width: roundTo(drawnW, decimals), height: roundTo(drawnH, decimals)),
            width: width, height: height,
            viewBox: "0 0 " + jsNumberString(width) + " " + jsNumberString(height))
    }

    // MARK: Keying an import

    /// FNV-1a, 32 bits, over the UTF-16 code units (nil is `""`).
    public static func hash32(_ s: String?) -> UInt32 {
        var h: UInt32 = 0x811c_9dc5
        for unit in (s ?? "").utf16 {
            h ^= UInt32(unit)
            h = h &* 0x0100_0193
        }
        return h
    }

    /// An imported workout's rkey: a TID from its start (epoch ms, truncated,
    /// as microseconds) and a 10-bit clock id from its source id's hash. nil
    /// without a source id, for a start not finite or before 1970, or past
    /// `Number.MAX_SAFE_INTEGER` microseconds.
    public static func importRkey(_ sourceId: String?, startedAtMs: Double?) -> String? {
        guard let sourceId, !sourceId.isEmpty, let ms = startedAtMs, ms.isFinite, ms >= 0 else { return nil }
        return TID.from(micros: ms.rounded(.towardZero) * 1000, clockId: Double(hash32(sourceId) & 0x3ff))
    }

    /// `importRkey` of a start string, read as `Date.parse` (`JSDate.parseMs`, C-115).
    public static func importRkey(_ sourceId: String?, startedAt: String?, cal: JSCalendar) -> String? {
        importRkey(sourceId, startedAtMs: JSDate.parseMs(startedAt, cal: cal))
    }

    /// Are two distances (metres, both above 0) within `ratio` of the larger?
    public static func sameDistance(_ a: Double?, _ b: Double?, ratio: Double = 0.02) -> Bool {
        guard let a, a > 0, let b, b > 0 else { return false }
        return abs(a - b) <= ratio * jsMax(a, b)
    }

    /// Are two workouts the same one from different sources: starts within
    /// `seconds`, and distances within `ratio` of the larger (without a
    /// distance on either, the start alone)?
    public static func sameWorkout(startedAtA: String?, distanceA: Double?, startedAtB: String?,
                                   distanceB: Double?, seconds: Double = 60, ratio: Double = 0.02,
                                   cal: JSCalendar) -> Bool {
        guard let ta = JSDate.parseMs(startedAtA, cal: cal), let tb = JSDate.parseMs(startedAtB, cal: cal)
        else { return false }
        if abs(ta - tb) > seconds * 1000 { return false }
        guard let da = distanceA, da > 0, let db = distanceB, db > 0 else { return true }
        return sameDistance(da, db, ratio: ratio)
    }

    /// An import's times; nil without a start. `nowMs` nil (or not finite)
    /// makes it a backfill, as the JS's missing `now`.
    public static func importTimes(startedAt: String?, endedAt: String?, nowMs: Double?,
                                   cal: JSCalendar) -> ImportTimes? {
        guard let ms = JSDate.parseMs(startedAt, cal: cal), let started = ISOTime.string(ms: ms) else { return nil }
        let date = cal.dayKey(JSEpoch.date(ms: Int(ms)))
        var ended: String?
        if let end = JSDate.parseMs(endedAt, cal: cal), end >= ms { ended = ISOTime.string(ms: end) }
        let backfill: Bool
        if let at = nowMs, at.isFinite { backfill = at - ms > importBackfillMs } else { backfill = true }
        return ImportTimes(date: date, startedAt: started, endedAt: ended, createdAt: started, backfill: backfill)
    }

    // MARK: JS Math.max and Math.min (two arguments)

    /// `Math.max(a, b)`: NaN when either is, `+0` over `-0`.
    static func jsMax(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        if a == 0 && b == 0 { return a.sign == .plus ? a : b }
        return a > b ? a : b
    }

    /// `Math.min(a, b)`: NaN when either is, `-0` over `+0`.
    static func jsMin(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        if a == 0 && b == 0 { return a.sign == .minus ? a : b }
        return a < b ? a : b
    }
}
