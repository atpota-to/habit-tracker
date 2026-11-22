// JS string primitives (00 §3.10, 06 §2.0.1, 01 §3.12): what `trim`,
// `/\s+/`, `.length`, `slice`, `lastIndexOf`, `Array.from`, a UTF-8 byte
// count and `===` do to a string. A JS string is UTF-16 code units; a Swift
// `String` is Unicode scalars, so each function says which unit it counts.

public enum JSText {
    /// ECMAScript WhiteSpace and LineTerminator: what `\s` matches and what
    /// `trim` strips. 25 scalars: tab, LF, VT, FF, CR, space, U+00A0, U+1680,
    /// U+2000 to U+200A, U+2028, U+2029, U+202F, U+205F, U+3000 and U+FEFF.
    ///
    /// Not U+0085, U+180E or U+200B. `CharacterSet.whitespacesAndNewlines`
    /// and `Unicode.Scalar.Properties.isWhitespace` both differ from this
    /// set, so nothing in TrackerKit trims with them.
    public static func isWhitespace(_ s: Unicode.Scalar) -> Bool {
        switch s.value {
        case 0x09...0x0D, 0x20, 0xA0, 0x1680, 0x2000...0x200A, 0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF:
            return true
        default:
            return false
        }
    }

    /// `String#trim()`.
    public static func trim(_ s: String) -> String {
        let scalars = s.unicodeScalars
        var start = scalars.startIndex
        var end = scalars.endIndex
        while start < end, isWhitespace(scalars[start]) { start = scalars.index(after: start) }
        while start < end {
            let last = scalars.index(before: end)
            guard isWhitespace(scalars[last]) else { break }
            end = last
        }
        return String(scalars[start..<end])
    }

    /// `String#trimEnd()`.
    public static func trimEnd(_ s: String) -> String {
        let scalars = s.unicodeScalars
        var end = scalars.endIndex
        while end > scalars.startIndex {
            let last = scalars.index(before: end)
            guard isWhitespace(scalars[last]) else { break }
            end = last
        }
        return String(scalars[..<end])
    }

    /// `s.replace(/\s+/g, ' ')`: each run of whitespace becomes one space.
    public static func collapseWS(_ s: String) -> String {
        replacingWhitespaceRuns(in: s, with: " ")
    }

    /// `s.replace(/\s+/g, '')`.
    public static func removeAllWhitespace(_ s: String) -> String {
        replacingWhitespaceRuns(in: s, with: nil)
    }

    /// JS `.length`: UTF-16 code units. An emoji outside the BMP counts 2.
    public static func utf16Count(_ s: String) -> Int {
        s.utf16.count
    }

    /// JS `s.slice(0, n)`: the first `n` UTF-16 code units; a negative `n`
    /// counts back from the end, as `slice` does.
    ///
    /// The one deliberate difference from JS: where the cut falls inside a
    /// surrogate pair JS keeps the lone high surrogate, which a Swift
    /// `String` cannot hold, so that unit is dropped (06 §2.0.1).
    public static func utf16Prefix(_ s: String, _ n: Int) -> String {
        let units = s.utf16
        let count = units.count
        var end = n < 0 ? max(count + n, 0) : min(n, count)
        if end > 0, end < count,
           UTF16.isLeadSurrogate(units[units.index(units.startIndex, offsetBy: end - 1)]) {
            end -= 1
        }
        return String(s[..<units.index(units.startIndex, offsetBy: end)])
    }

    /// JS `s.lastIndexOf(needle)`: the UTF-16 offset of the last place
    /// `needle` starts, or -1.
    public static func utf16LastIndex(of needle: Character, in s: String) -> Int {
        let units = Array(s.utf16)
        let wanted = Array(String(needle).utf16)
        guard !wanted.isEmpty, units.count >= wanted.count else { return -1 }
        var start = units.count - wanted.count
        while start >= 0 {
            if units[start..<(start + wanted.count)].elementsEqual(wanted) { return start }
            start -= 1
        }
        return -1
    }

    /// JS `Array.from(s)`: the code points.
    public static func scalars(_ s: String) -> [Unicode.Scalar] {
        Array(s.unicodeScalars)
    }

    /// JS `Array.from(s).slice(0, n).join('')`: the first `n` code points; a
    /// negative `n` counts back from the end.
    public static func scalarPrefix(_ s: String, _ n: Int) -> String {
        let scalars = s.unicodeScalars
        if n >= 0 { return String(scalars.prefix(n)) }
        return String(scalars.dropLast(min(-n, scalars.count)))
    }

    /// The UTF-8 byte length (a lexicon `maxLength`, a facet's byte offset).
    public static func utf8Count(_ s: String) -> Int {
        s.utf8.count
    }

    /// trackerDraft.js#clampText: the longest prefix of at most `graphemes`
    /// grapheme clusters and at most `bytes` UTF-8 bytes, cut between
    /// clusters, so never inside an emoji. A Swift `Character` is the
    /// cluster `Intl.Segmenter` gives the JS.
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String {
        var end = s.startIndex
        var kept = 0
        var used = 0
        while end < s.endIndex, kept < graphemes {
            let next = s.index(after: end)
            let size = s[end..<next].utf8.count
            guard size <= bytes - used else { break }
            used += size
            kept += 1
            end = next
        }
        return String(s[..<end])
    }

    /// JS `a === b` on strings: the same code units. Swift's `==` calls
    /// "é" and "e" followed by U+0301 equal; JS does not. Use this where the JS keeps
    /// two spellings apart (a vocabulary's or a category list's dedupe,
    /// `includes`, a distribution's keys).
    public static func utf8Equal(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }

    private static func replacingWhitespaceRuns(in s: String, with replacement: Unicode.Scalar?) -> String {
        var out = String.UnicodeScalarView()
        var inRun = false
        for scalar in s.unicodeScalars {
            if isWhitespace(scalar) {
                if !inRun, let replacement { out.append(replacement) }
                inRun = true
            } else {
                out.append(scalar)
                inRun = false
            }
        }
        return String(out)
    }
}
