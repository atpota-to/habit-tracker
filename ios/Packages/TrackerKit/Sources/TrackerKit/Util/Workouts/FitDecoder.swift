// A FIT file's workouts: `routeParse.js#parseFit` and its helpers
// (docs/ios/port/09-utils-workouts-routes.md §2.2.4 to §2.2.7, §3.3). A
// minimal decoder: the header and both CRCs, definition and data messages,
// little and big endian, compressed timestamp headers, developer fields
// skipped, chained files read in turn. Each session is a workout holding the
// records in its time; a file of records with no session is one workout.
//
// Never traps: every read is inside one `withUnsafeBytes`, at 0-based
// offsets, behind `need(n)` or the header checks. The one error the JS
// throws without a code (`iso`'s RangeError for a float time outside
// ±8.64e15 ms) is `.damaged` here, and only the times the JS prints are
// printed (the file_id's `time_created`, the activity's `timestamp`, each
// workout's start and end).

import Foundation

/// A FIT lap: its start and timestamp (epoch ms, never printed), elapsed
/// and timer time (s) and distance (m).
public struct FitLap: Sendable, Hashable {
    public var start: Double?
    public var ts: Double?
    public var elapsed: Double?
    public var timer: Double?
    public var distance: Double?

    public init(start: Double? = nil, ts: Double? = nil, elapsed: Double? = nil, timer: Double? = nil,
                distance: Double? = nil) {
        self.start = start
        self.ts = ts
        self.elapsed = elapsed
        self.timer = timer
        self.distance = distance
    }
}

/// The first file_id message: as read, `timeCreated` ISO.
public struct FitFileId: Sendable, Hashable {
    public var type: SourceValue?
    public var manufacturer: SourceValue?
    public var product: SourceValue?
    public var serialNumber: SourceValue?
    public var timeCreated: String?

    public init(type: SourceValue? = nil, manufacturer: SourceValue? = nil, product: SourceValue? = nil,
                serialNumber: SourceValue? = nil, timeCreated: String? = nil) {
        self.type = type
        self.manufacturer = manufacturer
        self.product = product
        self.serialNumber = serialNumber
        self.timeCreated = timeCreated
    }
}

/// The last activity message.
public struct FitActivity: Sendable, Hashable {
    /// ISO.
    public var timestamp: String?
    /// Seconds.
    public var timer: Double?
    /// As read.
    public var sessions: SourceValue?

    public init(timestamp: String? = nil, timer: Double? = nil, sessions: SourceValue? = nil) {
        self.timestamp = timestamp
        self.timer = timer
        self.sessions = sessions
    }
}

public enum FitDecoder {
    /// `FIT_EPOCH`: seconds from the Unix epoch to 1989-12-31T00:00:00Z.
    public static let epoch = 631_065_600.0

    /// `SEMI`: degrees per semicircle.
    static let semi = 180.0 / 2_147_483_648.0
    /// `FIT_MIN_DATE`: a date_time below it is seconds since power-on, not a date.
    static let minDate = 268_435_456.0

    private static let crcTable: [UInt16] = [
        0x0000, 0xCC01, 0xD801, 0x1400, 0xF001, 0x3C00, 0x2800, 0xE401,
        0xA001, 0x6C00, 0x7800, 0xB401, 0x5000, 0x9C01, 0x8801, 0x4400,
    ]

    /// `fitCrc`: CRC-16/ARC by nibbles over `range`, from 0.
    static func crc(_ bytes: UnsafeRawBufferPointer, _ range: Range<Int>) -> UInt16 {
        var crc: UInt16 = 0
        for i in range {
            let b = bytes[i]
            var tmp = crcTable[Int(crc & 0xF)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ crcTable[Int(b & 0xF)]
            tmp = crcTable[Int(crc & 0xF)]
            crc = (crc >> 4) & 0x0FFF
            crc = crc ^ tmp ^ crcTable[Int((b >> 4) & 0xF)]
        }
        return crc
    }

    /// `parseFit`: a FIT file's workouts. `.unknown` for fewer than 12
    /// bytes or no FIT header; `.damaged` for a CRC that doesn't match, a
    /// file cut short, a data message with no definition, or a printed time
    /// outside the Date range. `cal` is unused (FIT times are UTC).
    public static func parse(_ bytes: Data, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile {
        try bytes.withUnsafeBytes { buffer in
            Result { () throws(FileProblem) -> ParsedWorkoutFile in try parse(buffer) }
        }.get()
    }

    private static func parse(_ u8: UnsafeRawBufferPointer) throws(FileProblem) -> ParsedWorkoutFile {
        let length = u8.count
        if length < 12 { throw .unknown }
        var acc = Accumulator()
        var pos = 0
        var files = 0
        while pos < length {
            let hs = Int(u8[pos])
            let isFit = length - pos >= 12 && hs >= 12 && u8[pos + 8] == 0x2E && u8[pos + 9] == 0x46
                && u8[pos + 10] == 0x49 && u8[pos + 11] == 0x54
            if !isFit {
                if files > 0 { break } // trailing bytes after a whole file
                throw .unknown
            }
            let dataSize = Int(uint32(u8, pos + 4, little: true))
            let start = pos + hs
            let end = start + dataSize
            if hs > length - pos || end + 2 > length { throw .damaged }
            if hs >= 14 {
                let hcrc = uint16(u8, pos + 12, little: true)
                if hcrc != 0 && hcrc != crc(u8, pos..<(pos + 12)) { throw .damaged }
            }
            if uint16(u8, end, little: true) != crc(u8, pos..<end) { throw .damaged }
            var reader = MessageReader(u8: u8, start: start, end: end)
            try reader.read(into: &acc)
            pos = end + 2
            files += 1
        }
        return try workouts(acc)
    }

    // MARK: Bytes

    private static func uint16(_ u8: UnsafeRawBufferPointer, _ p: Int, little: Bool) -> UInt16 {
        let a = UInt16(u8[p]), b = UInt16(u8[p + 1])
        return little ? a | b << 8 : a << 8 | b
    }

    private static func uint32(_ u8: UnsafeRawBufferPointer, _ p: Int, little: Bool) -> UInt32 {
        var v: UInt32 = 0
        for i in 0..<4 {
            let byte = UInt32(u8[p + (little ? 3 - i : i)])
            v = v << 8 | byte
        }
        return v
    }

    private static func uint64(_ u8: UnsafeRawBufferPointer, _ p: Int, little: Bool) -> UInt64 {
        var v: UInt64 = 0
        for i in 0..<8 {
            let byte = UInt64(u8[p + (little ? 7 - i : i)])
            v = v << 8 | byte
        }
        return v
    }

    /// `readField`: a field's first element, nil for an unknown or 64-bit
    /// base, a size below the base's, an invalid sentinel or a non-finite
    /// float. A string's bytes are Latin-1, up to a NUL; `''` is nil.
    private static func readField(_ u8: UnsafeRawBufferPointer, _ p: Int, size: Int, base: UInt8,
                                  little: Bool) -> SourceValue? {
        if base == 7 {
            var s = String.UnicodeScalarView()
            var i = 0
            while i < size, u8[p + i] != 0 {
                s.append(Unicode.Scalar(u8[p + i]))
                i += 1
            }
            return s.isEmpty ? nil : .text(String(s))
        }
        let (bs, invalid): (Int, Double?) = switch base {
        case 0, 2, 13: (1, 0xFF)
        case 1: (1, 0x7F)
        case 3: (2, 0x7FFF)
        case 4: (2, 0xFFFF)
        case 5: (4, 0x7FFF_FFFF)
        case 6: (4, 0xFFFF_FFFF)
        case 8: (4, nil)
        case 9: (8, nil)
        case 10, 11, 12: (base == 10 ? 1 : base == 11 ? 2 : 4, 0)
        case 14, 15, 16: (8, nil)
        default: (0, nil)
        }
        if bs == 0 || size < bs { return nil }
        let v: Double
        switch base {
        case 0, 2, 10, 13: v = Double(u8[p])
        case 1: v = Double(Int8(bitPattern: u8[p]))
        case 3: v = Double(Int16(bitPattern: uint16(u8, p, little: little)))
        case 4, 11: v = Double(uint16(u8, p, little: little))
        case 5: v = Double(Int32(bitPattern: uint32(u8, p, little: little)))
        case 6, 12: v = Double(uint32(u8, p, little: little))
        case 8:
            let f = Double(Float32(bitPattern: uint32(u8, p, little: little)))
            return f.isFinite ? .number(f) : nil
        case 9:
            let f = Float64(bitPattern: uint64(u8, p, little: little))
            return f.isFinite ? .number(f) : nil
        default:
            return nil // 64-bit integers: nothing read here needs them
        }
        return v == invalid ? nil : .number(v)
    }

    // MARK: Messages

    private struct Field {
        var num: UInt8
        var size: Int
        var base: UInt8
    }

    private struct Definition {
        var global: UInt16
        var little: Bool
        var fields: [Field]
        var size: Int
        var devSize: Int
    }

    /// A record before its session takes it: the point and its message number.
    private struct Record {
        var point: TrackPoint
        var seq: Int
    }

    private struct Lap {
        var lap: FitLap
        var seq: Int
    }

    private struct Session {
        var start: Double?
        var ts: Double?
        var sport: SourceValue?
        var subSport: SourceValue?
        var elapsed: Double?
        var timer: Double?
        var moving: Double?
        var distance: Double?
        var calories: SourceValue?
        var hr: Double?
        var hrMax: Double?
        var cadence: Double?
        var ascent: SourceValue?
        var seq: Int
    }

    private struct Accumulator {
        var fileId: FitFileId?
        var activity: FitActivity?
        var records: [Record] = []
        var sessions: [Session] = []
        var laps: [Lap] = []
    }

    /// One data message's fields by number (a later field with the same number wins).
    private struct Message {
        var values = [SourceValue?](repeating: nil, count: 256)
        var touched: [UInt8] = []

        subscript(_ num: Int) -> SourceValue? { values[num] }

        mutating func set(_ num: UInt8, _ v: SourceValue?) {
            values[Int(num)] = v
            touched.append(num)
        }

        mutating func clear() {
            for n in touched { values[Int(n)] = nil }
            touched.removeAll(keepingCapacity: true)
        }

        /// The field when it is a finite number (`isNum`).
        func num(_ n: Int) -> Double? { values[n]?.finite }
    }

    /// `readFitMessages` over one file's data, `start ..< end`: its own
    /// definitions, last timestamp and message counter.
    private struct MessageReader {
        let u8: UnsafeRawBufferPointer
        let end: Int
        var p: Int
        var defs = [Definition?](repeating: nil, count: 16)
        var lastTs: Double?
        var seq = 0
        var msg = Message()

        init(u8: UnsafeRawBufferPointer, start: Int, end: Int) {
            self.u8 = u8
            self.p = start
            self.end = end
        }

        func need(_ n: Int) throws(FileProblem) {
            if p + n > end { throw .damaged }
        }

        mutating func read(into acc: inout Accumulator) throws(FileProblem) {
            while p < end {
                let h = u8[p]
                p += 1
                if h & 0x80 == 0 && h & 0x40 != 0 {
                    try define(h)
                    continue
                }
                let compressed = h & 0x80 != 0
                let local = compressed ? Int((h >> 5) & 0x03) : Int(h & 0x0F)
                guard let def = defs[local] else { throw .damaged }
                try need(def.size + def.devSize)
                msg.clear()
                for f in def.fields {
                    msg.set(f.num, FitDecoder.readField(u8, p, size: f.size, base: f.base, little: def.little))
                    p += f.size
                }
                p += def.devSize
                if compressed {
                    let offset = Double(h & 0x1F)
                    if let last = lastTs {
                        let low = last.truncatingRemainder(dividingBy: 32)
                        var ts = last - low + offset
                        if offset < low { ts += 32 }
                        lastTs = ts
                        msg.set(253, .number(ts))
                    }
                } else if let ts = msg.num(253) {
                    lastTs = ts
                }
                try FitDecoder.message(def.global, msg, &acc, seq)
                seq += 1
            }
        }

        /// A definition message: its fields, and the developer fields' size to skip.
        mutating func define(_ h: UInt8) throws(FileProblem) {
            try need(5)
            let dev = h & 0x20 != 0
            let local = Int(h & 0x0F)
            let little = u8[p + 1] == 0
            let global = FitDecoder.uint16(u8, p + 2, little: little)
            let n = Int(u8[p + 4])
            p += 5
            try need(n * 3)
            var fields: [Field] = []
            fields.reserveCapacity(n)
            var size = 0
            for _ in 0..<n {
                fields.append(Field(num: u8[p], size: Int(u8[p + 1]), base: u8[p + 2] & 0x1F))
                size += Int(u8[p + 1])
                p += 3
            }
            var devSize = 0
            if dev {
                try need(1)
                let nd = Int(u8[p])
                p += 1
                try need(nd * 3)
                for _ in 0..<nd {
                    devSize += Int(u8[p + 1])
                    p += 3
                }
            }
            defs[local] = Definition(global: global, little: little, fields: fields, size: size, devSize: devSize)
        }
    }

    /// `fitTime`: a date_time (s since the FIT epoch) in epoch ms; nil below `minDate`.
    private static func fitTime(_ s: Double?) -> Double? {
        guard let s, s >= minDate else { return nil }
        return (s + epoch) * 1000
    }

    /// `scaled`: `v / scale - offset` for a number.
    private static func scaled(_ v: Double?, _ scale: Double, _ offset: Double = 0) -> Double? {
        v.map { $0 / scale - offset }
    }

    /// `iso`: nil (or a time not finite, which `isNum` turns away) stays
    /// nil; a finite time outside the Date range is the JS's RangeError,
    /// `.damaged`.
    private static func iso(_ ms: Double?) throws(FileProblem) -> String? {
        guard let ms, ms.isFinite else { return nil }
        guard let s = ISOTime.string(ms: ms) else { throw .damaged }
        return s
    }

    private static func isNum(_ x: Double?) -> Bool { x?.isFinite ?? false }

    /// `fitMessage`: what each known message gives (2.2.6).
    private static func message(_ global: UInt16, _ m: Message, _ acc: inout Accumulator, _ seq: Int)
        throws(FileProblem) {
        switch global {
        case 0:
            if acc.fileId == nil {
                acc.fileId = FitFileId(type: m[0], manufacturer: m[1], product: m[2], serialNumber: m[3],
                                       timeCreated: try iso(fitTime(m.num(4))))
            }
        case 20:
            let lat = m.num(0).map { $0 * semi }
            let lon = m.num(1).map { $0 * semi }
            var hasPos = false
            if let lat, let lon { hasPos = WorkoutRoute.realPos(GeoPoint(lat: lat, lon: lon)) }
            let cad = m.num(4).map { $0 + (m.num(53).map { $0 / 128 } ?? 0) }
            let point = TrackPoint(
                lat: hasPos ? lat : nil, lon: hasPos ? lon : nil,
                ele: scaled(m.num(78), 5, 500) ?? scaled(m.num(2), 5, 500),
                t: fitTime(m.num(253)),
                hr: m.num(3).flatMap { $0 > 0 ? $0 : nil },
                cad: cad,
                dist: scaled(m.num(5), 100),
                speed: scaled(m.num(73), 1000) ?? scaled(m.num(6), 1000),
                seg: 0)
            acc.records.append(Record(point: point, seq: seq))
        case 19:
            acc.laps.append(Lap(lap: FitLap(start: fitTime(m.num(2)), ts: fitTime(m.num(253)),
                                            elapsed: scaled(m.num(7), 1000), timer: scaled(m.num(8), 1000),
                                            distance: scaled(m.num(9), 100)),
                                seq: seq))
        case 18:
            acc.sessions.append(Session(
                start: fitTime(m.num(2)), ts: fitTime(m.num(253)), sport: m[5], subSport: m[6],
                elapsed: scaled(m.num(7), 1000), timer: scaled(m.num(8), 1000), moving: scaled(m.num(59), 1000),
                distance: scaled(m.num(9), 100), calories: m[11],
                hr: m.num(16).flatMap { $0 > 0 ? $0 : nil }, hrMax: m.num(17).flatMap { $0 > 0 ? $0 : nil },
                cadence: m.num(18).map { $0 + (m.num(92).map { $0 / 128 } ?? 0) },
                ascent: m[22], seq: seq))
        case 34:
            acc.activity = FitActivity(timestamp: try iso(fitTime(m.num(253))), timer: scaled(m.num(0), 1000),
                                       sessions: m[1])
        default:
            break
        }
    }

    // MARK: Sessions into workouts

    /// The sessions' order (2.2.7): `both starts numbers ? a.start - b.start
    /// : a.seq - b.seq`, sorted as V8's `Array.prototype.sort` does for fewer
    /// than 64 (one run, then a binary insertion sort), 01's stable sort for
    /// more (the two agree unless some sessions have a start and some don't).
    private static func ordered(_ sessions: [Session]) -> [Session] {
        func cmp(_ a: Session, _ b: Session) -> Double {
            if isNum(a.start) && isNum(b.start) { return a.start! - b.start! }
            return Double(a.seq - b.seq)
        }
        let n = sessions.count
        if n < 2 { return sessions }
        if n >= 64 { return sessions.stableSorted { cmp($0, $1) < 0 } }
        var a = sessions
        // CountAndMakeRun(0, n).
        var run = 2
        let descending = cmp(a[1], a[0]) < 0
        var previous = a[1]
        var i = 2
        while i < n {
            let order = cmp(a[i], previous)
            if descending ? order >= 0 : order < 0 { break }
            previous = a[i]
            run += 1
            i += 1
        }
        if descending { a[0..<run].reverse() }
        // BinaryInsertionSort(0, run, n).
        var start = run
        while start < n {
            var left = 0
            var right = start
            let pivot = a[start]
            while left < right {
                let mid = left + ((right - left) >> 1)
                if cmp(pivot, a[mid]) < 0 { right = mid } else { left = mid + 1 }
            }
            var q = start
            while q > left {
                a[q] = a[q - 1]
                q -= 1
            }
            a[left] = pivot
            start += 1
        }
        return a
    }

    /// `fitWorkouts`: each session (in order) with the records in its time
    /// (timed) or since the previous session (untimed), its laps and totals;
    /// with no session, one workout of every record.
    private static func workouts(_ acc: Accumulator) throws(FileProblem) -> ParsedWorkoutFile {
        var workouts: [ParsedWorkout] = []
        var prevSeq = -1
        for s in ordered(acc.sessions) {
            let timed = isNum(s.start) && isNum(s.elapsed)
            let endMs: Double? = timed ? s.start! + s.elapsed! * 1000 : s.ts
            let picked: [TrackPoint]
            if timed {
                let from = s.start!, to = endMs!
                picked = acc.records.compactMap { r in
                    guard let t = r.point.t, t.isFinite, t >= from, t <= to else { return nil }
                    return r.point
                }
            } else {
                picked = acc.records.compactMap { r in r.seq > prevSeq && r.seq < s.seq ? r.point : nil }
            }
            let recs = WorkoutRoute.inTimeOrder(picked)
            prevSeq = s.seq
            let laps = acc.laps.compactMap { l -> FitLap? in
                let inside: Bool
                if timed, let ls = l.lap.start, ls.isFinite {
                    inside = ls >= s.start! && ls <= endMs!
                } else {
                    inside = l.seq < s.seq
                }
                return inside ? l.lap : nil
            }
            let startMs = isNum(s.start) ? s.start : recs.first { isNum($0.t) }?.t
            let lastT = recs.last { isNum($0.t) }?.t
            workouts.append(ParsedWorkout(
                sport: WorkoutFile.sportFromFit(s.sport), sourceSport: s.sport, subSport: s.subSport, name: nil,
                startedAt: try iso(startMs), endedAt: try iso(isNum(endMs) ? endMs : lastT),
                points: recs,
                totals: WorkoutTotals(distance: s.distance, elapsed: s.elapsed, timer: s.timer, moving: s.moving,
                                      ascent: s.ascent, hr: s.hr, hrMax: s.hrMax, cadence: s.cadence,
                                      calories: s.calories),
                laps: laps))
        }
        if acc.sessions.isEmpty && !acc.records.isEmpty {
            let recs = WorkoutRoute.inTimeOrder(acc.records.map(\.point))
            var first: Double?
            var last: Double?
            for p in recs {
                guard let t = p.t, t.isFinite else { continue }
                if first == nil || t < first! { first = t }
                if last == nil || t > last! { last = t }
            }
            workouts.append(ParsedWorkout(
                sport: nil, sourceSport: nil, subSport: nil, name: nil,
                startedAt: try iso(first), endedAt: try iso(last),
                points: recs, totals: nil, laps: acc.laps.map(\.lap)))
        }
        return ParsedWorkoutFile(format: .fit, name: nil, time: acc.fileId?.timeCreated, fileId: acc.fileId,
                                 activity: acc.activity, workouts: workouts)
    }
}
