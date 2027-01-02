// The shared JSON configuration (docs/ios/port/01-model.md §4.2; 00-conventions
// §3.1). Absorbs 03's `Net/JSONBody.swift`: request bodies and responses go
// through `encode`/`decode`, Codable types (the snapshot, 02) through
// `encoder`/`decoder`.
//
// `encode` and `decode` are the JS's `JSON.stringify` and `JSON.parse`, byte
// for byte where Swift can hold the value (`JSONByteWriter`, whose bytes are
// those of `OrderedJSON`'s own writer, and `OrderedJSON`'s reader):
// numbers printed as `Number#toString` prints them, `/` unescaped, non-ASCII
// raw, a repeated key's last value kept. Two deliberate differences, both
// where the JS would lose data: an integer literal past 2^53 that fits `Int`
// stays exact (atproto integers are 64-bit; JS rounds `9007199254740993` to
// `…992`; any other spelling of a number past 2^53, `1.152921504606847e18`
// or `9007199254740993.0`, is read through its `Double` and printed as JS
// prints it), and a lone surrogate escape (`"\ud800"`), which a Swift
// `String` cannot hold, reads as U+FFFD, what the JS string becomes when it
// is sent. One difference drops what the JS keeps: a negative zero (`-0`,
// `-0.0`, `-0e5`) reads as `.int(0)`, in the Codable decoder too, where
// `JSON.parse` keeps -0; no stored record holds one (01 §4.2).
//
// `encoder` and `decoder` (Foundation's, for `Codable` types such as the
// snapshot) read and write the same values with these differences from
// `encode`/`decode`, none of which a Swift-written snapshot holds: a number
// whose exact value is an integer in `Int` range is that `.int` however it is
// spelled (`9007199254740993.0` → `.int(9007199254740993)`, where `decode`
// gives JS's `…992`; `1e16` → `.int`, where `decode` gives `.double(1e16)`,
// the same number), a number past the `Double` range (`1e400`) and a lone
// surrogate escape throw, a repeated key keeps its FIRST value (and of two
// keys equal under Unicode canonical equivalence, the first), and the writer
// spells some numbers with an exponent (`JSONValue.encode(to:)`).

import Foundation

public enum TrackerJSON {
    /// A fresh `JSONEncoder` that never escapes `/` (JS `JSON.stringify`
    /// doesn't). Tests add `.sortedKeys` to compare bytes.
    public static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.withoutEscapingSlashes]
        return e
    }

    /// A fresh `JSONDecoder` with Foundation's defaults (how it differs from
    /// `decode`: this file's header).
    public static var decoder: JSONDecoder { JSONDecoder() }

    /// JS `JSON.stringify(value)` as UTF-8: compact, numbers through
    /// `jsNumberString` (a non-finite one is `null`), keys in `OrderedJSON`'s
    /// order for an unordered object (array-index keys ascending, then the
    /// rest in UTF-16 code-unit order), so the bytes are the same on every run.
    public static func encode(_ value: JSONValue) throws -> Data {
        Data(JSONByteWriter.write(value))
    }

    /// JS `JSON.parse` (RFC 8259; a leading UTF-8 byte-order mark is skipped,
    /// as `Response#json()` skips it), the member order dropped. Throws
    /// `OrderedJSON.ParseError` on anything that is not one JSON value.
    public static func decode(_ data: Data) throws -> JSONValue {
        try OrderedJSON.parse(data).json
    }

    /// `decode` for what `encode` wrote to this device. The app's files hold
    /// records in a few layers of their own, so one as deep as an answer may be
    /// is deeper there: refused, it would take the whole file with it.
    public static func decodeKept(_ data: Data) throws -> JSONValue {
        try OrderedJSON.parse(data, nesting: OrderedJSON.maxNesting + 64).json
    }
}
