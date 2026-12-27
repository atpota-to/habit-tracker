// JS string primitives (docs/ios/port/06-utils-social.md §2.0.1, §3.2; 01-model
// §3.12; 05 §2.2.3; 00-conventions §3.10, A6). Absorbs 01's `Util/JSString.swift`
// (`clampCodePoints`, `jsSlice`, `utf8Equal`), 02/03's `jsTrim` and 05's
// `Drafts.clampText`.
//
// Lengths: JS `.length`, `slice` and `lastIndexOf` count UTF-16 code units;
// `Array.from(s)` counts code points (Unicode scalars); `Intl.Segmenter`
// counts grapheme clusters (Swift `Character`); lexicon `maxLength` counts
// UTF-8 bytes. Use the one the JS call site uses (06 §2.0.1's table).

import Foundation

public enum JSText {
    /// ECMAScript WhiteSpace + LineTerminator, what `\s`, `trim` and `trimEnd`
    /// match: U+0009…U+000D, U+0020, U+00A0, U+1680, U+2000…U+200A, U+2028,
    /// U+2029, U+202F, U+205F, U+3000, U+FEFF. Not U+0085, U+180E or U+200B
    /// (`CharacterSet.whitespacesAndNewlines` and `Unicode.Scalar.Properties.isWhitespace`
    /// both differ, 00 §6.4 pitfall 8).
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }

    /// `String#trim` (02/03's `jsTrim`).
    public static func trim(_ s: String) -> String {
        let scalars = s.unicodeScalars
        guard let first = scalars.firstIndex(where: { !isWhitespace($0) }) else { return "" }
        let last = scalars.lastIndex(where: { !isWhitespace($0) }) ?? first
        return String(scalars[first...last])
    }

    /// `String#trimEnd`.
    public static func trimEnd(_ s: String) -> String {
        let scalars = s.unicodeScalars
        guard let last = scalars.lastIndex(where: { !isWhitespace($0) }) else { return "" }
        return String(scalars[...last])
    }

    /// `s.replace(/\s+/g, ' ')`: every run of JS whitespace becomes one space.
    public static func collapseWS(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        var inRun = false
        for scalar in s.unicodeScalars {
            if isWhitespace(scalar) {
                if !inRun { out.append(" ") }
                inRun = true
            } else {
                out.append(scalar)
                inRun = false
            }
        }
        return String(out)
    }

    /// `s.replace(/\s+/g, '')`.
    public static func removeAllWhitespace(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        out.append(contentsOf: s.unicodeScalars.lazy.filter { !isWhitespace($0) })
        return String(out)
    }

    /// JS `.length`: UTF-16 code units.
    public static func utf16Count(_ s: String) -> Int {
        s.utf16.count
    }

    /// `s.slice(0, n)` in UTF-16 code units (a negative `n` counts from the end,
    /// as JS does). Where the cut falls inside a surrogate pair JS keeps a lone
    /// high surrogate; a Swift `String` cannot hold one, so it is dropped (the
    /// one deliberate deviation, 06 §2.0.1).
    public static func utf16Prefix(_ s: String, _ n: Int) -> String {
        let units = s.utf16
        let length = units.count
        let end = n < 0 ? max(length + n, 0) : min(n, length)
        var index = units.index(units.startIndex, offsetBy: end)
        if index.samePosition(in: s.unicodeScalars) == nil {
            index = units.index(before: index)
        }
        return String(s.unicodeScalars[..<index])
    }

    /// `s.lastIndexOf(needle)` as a UTF-16 offset, -1 when absent. Matches code
    /// units, as JS does (no canonical equivalence).
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int {
        let pattern = Array(String(needle).utf16)
        let units = Array(s.utf16)
        guard !pattern.isEmpty, units.count >= pattern.count else { return -1 }
        var start = units.count - pattern.count
        while start >= 0 {
            if units[start ..< start + pattern.count].elementsEqual(pattern) { return start }
            start -= 1
        }
        return -1
    }

    /// `Array.from(s)`: the code points (the JS calls them "graphemes" in places).
    public static func scalars(_ s: String) -> [Unicode.Scalar] {
        Array(s.unicodeScalars)
    }

    /// `Array.from(s).slice(0, n).join('')` (01's `clampCodePoints`; a negative
    /// `n` counts from the end, as `slice` does).
    public static func scalarPrefix(_ s: String, _ n: Int) -> String {
        let length = s.unicodeScalars.count
        let end = n < 0 ? max(length + n, 0) : min(n, length)
        return String(String.UnicodeScalarView(s.unicodeScalars.prefix(end)))
    }

    /// UTF-8 bytes (`TextEncoder().encode(s).length`, `richtext.utf8Len`;
    /// lexicon `maxLength`).
    public static func utf8Count(_ s: String) -> Int {
        s.utf8.count
    }

    /// `trackerDraft.js#clampText(s, maxGraphemes, maxBytes)`: whole grapheme
    /// clusters, at most `graphemes` of them AND at most `bytes` UTF-8 bytes,
    /// never cut mid-emoji (05 §2.2.3).
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String {
        var out = ""
        var count = 0
        var used = 0
        for character in s {
            if count >= graphemes { break }
            let size = character.utf8.count
            if bytes - used < size { break }
            out.append(character)
            count += 1
            used += size
        }
        return out
    }

    /// JS `===` on strings: code-unit equality, not Swift's canonical
    /// equivalence (NFC "é" and NFD "e\u{301}" differ, as in JS; 00 §6.4
    /// pitfall 28). For dedupe and identity on user text. The bytes are
    /// compared all at once: this runs for every entry of a long history.
    public static func utf8Equal(_ a: String, _ b: String) -> Bool {
        let same = a.utf8.withContiguousStorageIfAvailable { x in
            b.utf8.withContiguousStorageIfAvailable { y in
                guard x.count == y.count, let p = x.baseAddress, let q = y.baseAddress else { return x.count == y.count }
                return memcmp(p, q, x.count) == 0
            }
        }
        return (same ?? nil) ?? a.utf8.elementsEqual(b.utf8)
    }

    /// `s.includes(t)`: by code units, so a letter is found whatever mark
    /// follows it (`contains` compares characters); everything includes `""`.
    public static func includes(_ s: String, _ t: String) -> Bool {
        let pattern = Array(t.utf8)
        guard let first = pattern.first else { return true }
        let bytes = Array(s.utf8)
        guard pattern.count <= bytes.count else { return false }
        for i in 0 ... bytes.count - pattern.count where bytes[i] == first {
            if bytes[i ..< i + pattern.count].elementsEqual(pattern) { return true }
        }
        return false
    }

    /// `s.split(/\s+/)` of a trimmed string: its words, in order (`[]` for a
    /// blank one, where the JS would give `[""]`).
    public static func words(_ s: String) -> [String] {
        s.unicodeScalars.split(whereSeparator: isWhitespace).map { String($0) }
    }
}
