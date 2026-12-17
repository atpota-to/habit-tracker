// URL encoding as the JS does it (docs/ios/port/06-utils-social.md §2.0.5, §3.2;
// 03-services §2.2 items 1–4, §2.5; 00-conventions §3.10, A6). Absorbs 03's
// `Net/JSEncoding.swift` and 11's `jsURIComponent`. Never
// `URLComponents.queryItems` (it leaves `+` unencoded, and its decoding leaves
// `+` as `+`) or `.urlPathAllowed` (Darwin and Linux differ): 00 §6.4 pitfalls
// 13 and 14.

import Foundation

/// `encodeURIComponent` / `decodeURIComponent`.
public enum URIComponent {
    /// `encodeURIComponent(s)`: keeps `A–Z a–z 0–9 - _ . ! ~ * ' ( )`, every
    /// other UTF-8 byte as `%XX` (uppercase hex); a space is `%20`.
    public static func encode(_ s: String) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(s.utf8.count)
        for byte in s.utf8 {
            if isUnreserved(byte) {
                out.append(byte)
            } else {
                Hex.append(byte, to: &out)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// `decodeURIComponent(s)`, or nil where JS throws `URIError`: a `%` not
    /// followed by two hex digits, or escapes that are not one well-formed
    /// UTF-8 character (a stray continuation byte, a cut sequence, an overlong
    /// form, a surrogate, past U+10FFFF). `+` stays `+`.
    public static func decode(_ s: String) -> String? {
        let bytes = Array(s.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            guard bytes[i] == UInt8(ascii: "%") else {
                out.append(bytes[i])
                i += 1
                continue
            }
            guard let lead = Hex.byte(bytes, at: i) else { return nil }
            i += 3
            if lead < 0x80 {
                out.append(lead)
                continue
            }
            let length: Int
            switch lead {
            case 0xC0...0xDF: length = 2
            case 0xE0...0xEF: length = 3
            case 0xF0...0xF7: length = 4
            default: return nil
            }
            var sequence = [lead]
            for _ in 1 ..< length {
                guard i < bytes.count, bytes[i] == UInt8(ascii: "%"), let next = Hex.byte(bytes, at: i),
                      next & 0xC0 == 0x80 else { return nil }
                sequence.append(next)
                i += 3
            }
            guard isWellFormed(sequence) else { return nil }
            out += sequence
        }
        return String(decoding: out, as: UTF8.self)
    }

    static func isUnreserved(_ b: UInt8) -> Bool {
        switch b {
        case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
             UInt8(ascii: "0")...UInt8(ascii: "9"):
            return true
        case UInt8(ascii: "-"), UInt8(ascii: "_"), UInt8(ascii: "."), UInt8(ascii: "!"), UInt8(ascii: "~"),
             UInt8(ascii: "*"), UInt8(ascii: "'"), UInt8(ascii: "("), UInt8(ascii: ")"):
            return true
        default:
            return false
        }
    }

    /// One UTF-8 sequence of 2–4 bytes (continuations already checked): no
    /// overlong form, no surrogate, nothing past U+10FFFF.
    static func isWellFormed(_ b: [UInt8]) -> Bool {
        var value: UInt32
        switch b.count {
        case 2: value = UInt32(b[0] & 0x1F)
        case 3: value = UInt32(b[0] & 0x0F)
        default: value = UInt32(b[0] & 0x07)
        }
        for byte in b.dropFirst() { value = value << 6 | UInt32(byte & 0x3F) }
        switch b.count {
        case 2: return value >= 0x80
        case 3: return value >= 0x800 && !(0xD800...0xDFFF).contains(value)
        default: return value >= 0x10000 && value <= 0x10FFFF
        }
    }
}

/// `application/x-www-form-urlencoded`, as `URLSearchParams` writes and reads it.
public enum FormURLEncoding {
    /// The `URLSearchParams` serializer for one name or value: keeps
    /// `A–Z a–z 0–9 * - . _`, a space is `+`, every other UTF-8 byte `%XX`
    /// (uppercase hex; `+` is `%2B`, `~` is `%7E`).
    public static func encode(_ s: String) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(s.utf8.count)
        for byte in s.utf8 {
            switch byte {
            case UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "*"), UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: "_"):
                out.append(byte)
            case UInt8(ascii: " "):
                out.append(UInt8(ascii: "+"))
            default:
                Hex.append(byte, to: &out)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// `new URLSearchParams(params).toString()` for XRPC and PostgREST queries
    /// (`buildXrpcUrl`, `proxyCall` GET): pairs in order, a nil value dropped
    /// (`0`, `false` and `""` kept, `""` as `key=`), each value `String(v)`
    /// (a list comma-joined). No leading `?`; `""` when nothing is left.
    public static func query(items: QueryItems) -> String {
        items.compactMap { name, value in
            value.map { encode(name) + "=" + encode($0.text) }
        }.joined(separator: "&")
    }

    /// `og.js#qs` and `appLink.js`: pairs in order, a nil OR empty value dropped.
    public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String {
        pairs.compactMap { name, value in
            guard let value, !value.isEmpty else { return nil }
            return encode(name) + "=" + encode(value)
        }.joined(separator: "&")
    }

    /// `new URLSearchParams(query)` read back as its pairs, in order (the
    /// WHATWG form parser): one leading `?` is dropped, the text is split on
    /// `&` (empty pieces skipped) and each piece at its first `=`; `+` becomes
    /// a space, then `%XX` is decoded (a `%` without two hex digits is kept as
    /// it is) and the bytes read as UTF-8 (a bad sequence becomes U+FFFD).
    public static func decodeForm(_ query: String) -> [(String, String)] {
        var bytes = Array(query.utf8)
        if bytes.first == UInt8(ascii: "?") { bytes.removeFirst() }
        var pairs: [(String, String)] = []
        for piece in bytes.split(separator: UInt8(ascii: "&"), omittingEmptySubsequences: true) {
            let name: ArraySlice<UInt8>
            let value: ArraySlice<UInt8>
            if let equals = piece.firstIndex(of: UInt8(ascii: "=")) {
                name = piece[piece.startIndex ..< equals]
                value = piece[piece.index(after: equals)...]
            } else {
                name = piece
                value = []
            }
            pairs.append((percentDecode(name), percentDecode(value)))
        }
        return pairs
    }

    /// `+` → space, then the lenient percent-decode of the URL standard.
    static func percentDecode(_ input: ArraySlice<UInt8>) -> String {
        let bytes = input.map { $0 == UInt8(ascii: "+") ? UInt8(ascii: " ") : $0 }
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var i = 0
        while i < bytes.count {
            if bytes[i] == UInt8(ascii: "%"), let byte = Hex.byte(bytes, at: i) {
                out.append(byte)
                i += 3
            } else {
                out.append(bytes[i])
                i += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }
}

/// Percent-escape helpers shared by the two encoders.
enum Hex {
    private static let digits = Array("0123456789ABCDEF".utf8)

    static func append(_ byte: UInt8, to out: inout [UInt8]) {
        out.append(UInt8(ascii: "%"))
        out.append(digits[Int(byte >> 4)])
        out.append(digits[Int(byte & 0x0F)])
    }

    /// The byte of `%XX` at `bytes[i]` (`bytes[i]` is `%`), or nil.
    static func byte(_ bytes: [UInt8], at i: Int) -> UInt8? {
        guard i + 2 < bytes.count, let high = value(bytes[i + 1]), let low = value(bytes[i + 2]) else { return nil }
        return high << 4 | low
    }

    private static func value(_ c: UInt8) -> UInt8? {
        switch c {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return c - UInt8(ascii: "0")
        case UInt8(ascii: "A")...UInt8(ascii: "F"): return c - UInt8(ascii: "A") + 10
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return c - UInt8(ascii: "a") + 10
        default: return nil
        }
    }
}
