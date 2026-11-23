import Foundation
import Synchronization

// utils/tid.js#generateTid (01 §3.3, §4.12): the record key of every tracker,
// folder, challenge, comment and board, and of time, list, dataset and game
// entries. Thirteen characters that sort by the time they were made.

/// A TID's characters.
public enum TID {
    /// tid.js `B32_SORTABLE`: base32 in an order that sorts as the number
    /// does. Not the alphabet of `Base32`.
    static let sortable = Array("234567abcdefghijklmnopqrstuvwxyz".utf8)

    /// `micros << 10 | clockId & 0x3ff` as 13 characters, five bits each,
    /// most significant first.
    ///
    /// Thirteen characters hold 65 bits. The JS shifts a BigInt, so the
    /// 65th is bit 54 of `micros`; it is read from there, and the answer is
    /// the JS's for every `micros` (a date past the year 2540 sets it).
    public static func encode(micros: UInt64, clockId: UInt16) -> String {
        var low = (micros << 10) | UInt64(clockId & 0x3ff)
        var chars = [UInt8](repeating: 0, count: 13)
        for i in stride(from: 12, through: 1, by: -1) {
            chars[i] = sortable[Int(low & 31)]
            low >>= 5
        }
        // What is left of `low` is bits 60...63; bit 64 joins them.
        chars[0] = sortable[Int(low | ((micros >> 54) & 1) << 4)]
        return String(decoding: chars, as: UTF8.self)
    }
}

/// tid.js's module state (`_lastMicros`, `_clockId`) as an object: TIDs that
/// only ever grow, from any thread.
///
/// The app uses `shared`. A test makes its own with a clock id and passes
/// each `now`.
public final class TIDGenerator: Sendable {
    /// The process's one generator. With `SystemStoreClock` and
    /// `SystemIDSource` it is the only TrackerKit code that reads the clock
    /// or a random source (00 §3.8).
    public static let shared = TIDGenerator()

    /// 0...1023, drawn once: what keeps two devices writing in the same
    /// microsecond apart.
    public let clockId: UInt16

    /// The microseconds of the last TID handed out.
    private let last = Mutex<UInt64>(0)

    public init(clockId: UInt16 = .random(in: 0..<1024)) {
        self.clockId = clockId
    }

    /// The next TID. Its time is `now` in whole milliseconds, as
    /// microseconds (`Date.now() * 1000`), or one more than the last TID's
    /// when that is not later: a second call in the same millisecond, or a
    /// clock that went backwards, still gives a larger TID.
    public func next(now: Date = Date()) -> String {
        let ms = JSTime.ms(now)
        // Whole numbers. The JS counts in doubles, which hold the same
        // number for any date before the year 2255.
        let wanted: UInt64 = ms > 0 ? UInt64(ms) * 1000 : 0
        let micros = last.withLock { held in
            let value = wanted > held ? wanted : held + 1
            held = value
            return value
        }
        return TID.encode(micros: micros, clockId: clockId)
    }
}

/// tid.js#generateTid: a TID from the process's generator, at the time of
/// the call.
public func generateTid() -> String {
    TIDGenerator.shared.next()
}

/// tid.js#generateRkey, the JS's other name for `generateTid`.
public func generateRkey() -> String {
    generateTid()
}
