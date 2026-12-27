// TIDs, the record keys of trackers, appended entries and most other records
// (docs/ios/port/01-model.md §3.3, §4.12; `src/utils/tid.js` at ddecb23:
// `tidFrom`, `generateTid`, `generateRkey`). A TID is
// `(micros << 10 | clockId & 0x3ff)` as 13 base32-sortable characters, most
// significant first, so TIDs sort as strings by time and then by clock id.

import Foundation
import Synchronization

public enum TID {
    /// `234567abcdefghijklmnopqrstuvwxyz` (tid.js `B32_SORTABLE`).
    static let sortable = Array("234567abcdefghijklmnopqrstuvwxyz".utf8)

    /// `Number.MAX_SAFE_INTEGER` (2^53 − 1), the largest `micros` `tidFrom` takes.
    public static let maxMicros = 9_007_199_254_740_991

    /// `trackerStore.js#TID_RE`: 13 sortable characters whose top bit is clear.
    static func isTID(_ s: String) -> Bool {
        let chars = Array(s.utf8)
        return chars.count == 13 && sortable.prefix(16).contains(chars[0]) && chars.allSatisfy(sortable.contains)
    }

    /// The two parts `encode` made one of; nil for what isn't a TID.
    static func parts(of tid: String) -> (micros: Int, clockId: Int)? {
        guard isTID(tid) else { return nil }
        let n = tid.utf8.reduce(UInt64(0)) { $0 << 5 | UInt64(sortable.firstIndex(of: $1) ?? 0) }
        return (Int(n >> 10), Int(n & 0x3ff))
    }

    /// The microseconds since 1970 a TID was made of: when an imported workout
    /// started (`WorkoutRoute.importRkey`). nil for what isn't a TID.
    public static func micros(of tid: String) -> Int? { parts(of: tid)?.micros }

    /// `(micros << 10 | clockId & 0x3ff)` as 13 characters, most significant
    /// first. Bits shifted past 64 are dropped (only a `micros` of 2^54 or more
    /// loses any; `from` never passes one).
    public static func encode(micros: UInt64, clockId: UInt16) -> String {
        var n = (micros << 10) | UInt64(clockId & 0x3ff)
        var chars = [UInt8](repeating: 0, count: 13)
        for i in stride(from: 12, through: 0, by: -1) {
            chars[i] = sortable[Int(n & 31)]
            n >>= 5
        }
        return String(decoding: chars, as: UTF8.self)
    }

    /// `tidFrom(micros, clockId)`: a TID from its two parts, pure. nil unless
    /// `0 <= micros <= 2^53 − 1` (`Number.isSafeInteger`), so the first
    /// character is one of `234567ab`. The clock id keeps its low 10 bits,
    /// two's complement, as JS `(Number(clockId) || 0) & 0x3ff` does
    /// (`-1` → 1023, `1024` → 0, `4_294_967_301` → 5). Caller: 09
    /// `route.importRkey`, an imported workout's rkey.
    public static func from(micros: Int, clockId: Int = 0) -> String? {
        guard micros >= 0, micros <= maxMicros else { return nil }
        return encode(micros: UInt64(micros), clockId: UInt16(clockId & 0x3ff))
    }

    /// The same for JS numbers read off JSON. nil unless `micros` is finite,
    /// integral and in range (`-0` reads as 0). The clock id is JS ToInt32:
    /// truncated toward zero, taken modulo 2^32; NaN and ±∞ are 0 (`1.7` → 1,
    /// `-1.5` → 1023, `1e20` → 0).
    public static func from(micros: Double, clockId: Double = 0) -> String? {
        guard micros.isFinite, micros == micros.rounded(.towardZero),
              micros >= 0, micros <= Double(maxMicros) else { return nil }
        let clock = clockId.isFinite
            ? Int(clockId.rounded(.towardZero).truncatingRemainder(dividingBy: 4_294_967_296)) : 0
        return from(micros: Int(micros), clockId: clock)
    }
}

/// tid.js's free-function spelling of `TID.from(micros:clockId:)`.
public func tidFrom(micros: Int, clockId: Int = 0) -> String? {
    TID.from(micros: micros, clockId: clockId)
}

/// The process-wide, strictly increasing TID source: tid.js's module state
/// (`_lastMicros`, `_clockId`) behind a `Mutex`. With `SystemStoreClock` and
/// `SystemIDSource`, the only TrackerKit code that reads the system clock or a
/// random source (00-conventions §3.8, C-31).
public final class TIDGenerator: Sendable {
    public static let shared = TIDGenerator()

    /// 0…1023: a larger value passed to `init` keeps its low 10 bits.
    public let clockId: UInt16
    private let last = Mutex<Int>(0)

    public init(clockId: UInt16 = .random(in: 0 ..< 1024)) {
        self.clockId = clockId & 0x3ff
    }

    /// `generateTid()`: `micros = Date.now() * 1000`, bumped to the last one
    /// plus 1 when not strictly greater, so a clock that stands still or runs
    /// backwards never gives an equal or smaller TID (and a clock before 1970
    /// gives 1, 2, …, as the JS's `_lastMicros = 0` start does).
    ///
    /// Past 2255 (`micros` above 2^53 − 1) the JS `tidFrom` returns null; this
    /// keeps encoding the low bits instead of failing, a case no device reaches.
    public func next(now: Date = Date()) -> String {
        let wanted = JSEpoch.ms(now) * 1000                     // whole ms (±8.64e15 at most), so no overflow
        let micros = last.withLock { last -> Int in
            let micros = wanted <= last ? last + 1 : wanted
            last = micros
            return micros
        }
        return TID.encode(micros: UInt64(micros), clockId: clockId)
    }
}

/// A fresh TID from `TIDGenerator.shared`.
public func generateTid() -> String {
    TIDGenerator.shared.next()
}

/// tid.js `generateRkey` (an alias of `generateTid`, anisota's name). A
/// function, not a global `let` of function type.
public func generateRkey() -> String {
    generateTid()
}
