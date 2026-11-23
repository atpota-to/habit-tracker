// JS string primitives (00 §3.10, 06 §2.0.1, 01 §3.12): what `trim`,
// `/\s+/`, `.length`, `slice`, `lastIndexOf`, `Array.from`, a UTF-8 byte
// count, `Intl.Segmenter`, `toLowerCase` and `===` do to a string. A JS
// string is UTF-16 code units; a Swift `String` is Unicode scalars, so each
// function says which unit it counts.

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
    /// negative `n` counts back from the end. Any `Int` is taken (`Int.min`
    /// leaves nothing, as `slice(0, -Infinity)` does).
    public static func scalarPrefix(_ s: String, _ n: Int) -> String {
        let scalars = s.unicodeScalars
        if n >= 0 { return String(scalars.prefix(n)) }
        // -n would overflow for Int.min: no string is that long.
        return String(scalars.dropLast(n == .min ? .max : -n))
    }

    /// The UTF-8 byte length (a lexicon `maxLength`, a facet's byte offset).
    public static func utf8Count(_ s: String) -> Int {
        s.utf8.count
    }

    /// trackerDraft.js#graphemesOf: the grapheme clusters of `s`, as
    /// `Intl.Segmenter` cuts them.
    ///
    /// A cluster is a Swift `Character`, with one addition. Unicode joins a
    /// consonant, a joining sign and the next consonant into one cluster
    /// (Khmer ស្រ, Burmese မ္ဘ, Hindi क्ष), and the standard library, whose
    /// tables come with the operating system, knows that rule for six
    /// scripts where the JS engines know it for twenty. The rule is written
    /// out here with its own tables, so those clusters are whole whatever
    /// the standard library knows. (One difference from Node is left: since
    /// Unicode 16 a Kirat Rai vowel sign, U+16D63, joins as a Hangul vowel
    /// does, which no table here covers.)
    public static func graphemes(_ s: String) -> [Substring] {
        var out: [Substring] = []
        var start = s.startIndex
        while start < s.endIndex {
            let end = clusterEnd(in: s, from: start)
            out.append(s[start..<end])
            start = end
        }
        return out
    }

    /// trackerDraft.js#clampText: the longest prefix of at most `graphemes`
    /// grapheme clusters and at most `bytes` UTF-8 bytes, cut between
    /// clusters (those of `graphemes(_:)`), so never inside an emoji or a
    /// stack of consonants.
    public static func clampText(_ s: String, graphemes: Int, bytes: Int = .max) -> String {
        var end = s.startIndex
        var kept = 0
        var used = 0
        while end < s.endIndex, kept < graphemes {
            let next = clusterEnd(in: s, from: end)
            let size = s[end..<next].utf8.count
            guard size <= bytes - used else { break }
            used += size
            kept += 1
            end = next
        }
        return String(s[..<end])
    }

    /// JS `String#toLowerCase()`: each code point's lower-case mapping, and a
    /// capital sigma that ends a word as the final form "ς" (U+03C2), which
    /// is the one rule of `toLowerCase` that looks at a letter's neighbours.
    /// "ΟΔΟΣ" is "οδος", "ΟΔΟΣ ΑΛΦΑ" is "οδος αλφα" and "Σ" alone is "σ".
    ///
    /// Swift's `lowercased()` maps code point by code point and so writes
    /// every capital sigma as "σ" (U+03C3): use this wherever the JS lowers
    /// text a person typed before comparing or searching it. Like the JS it
    /// reads no locale ("I" is "i" everywhere, never the Turkish "ı").
    public static func lowercased(_ s: String) -> String {
        let scalars = s.unicodeScalars
        var out = String.UnicodeScalarView()
        for index in scalars.indices {
            let scalar = scalars[index]
            if scalar == capitalSigma {
                out.append(isFinalSigma(at: index, in: scalars) ? "\u{3C2}" : "\u{3C3}")
            } else {
                // One scalar at a time: `append(contentsOf:)` on a scalar
                // view copies the whole text for every call.
                for mapped in scalar.properties.lowercaseMapping.unicodeScalars { out.append(mapped) }
            }
        }
        return String(out)
    }

    /// JS `a === b` on strings: the same code units. Swift's `==` calls
    /// "é" and "e" followed by U+0301 equal; JS does not. Use this where the JS keeps
    /// two spellings apart (a vocabulary's or a category list's dedupe,
    /// `includes`, a distribution's keys).
    public static func utf8Equal(_ a: String, _ b: String) -> Bool {
        a.utf8.elementsEqual(b.utf8)
    }

    /// JS `s.includes(needle)`: is `needle` in `s`, code unit for code unit?
    /// Swift's own `contains` goes by character, where "é" holds no "e"
    /// however it is typed and "e" followed by U+0301 equals "é". The empty
    /// string is in every string.
    public static func includes(_ s: String, _ needle: String) -> Bool {
        let pin = Array(needle.utf8)
        guard let first = pin.first else { return true }
        let hay = Array(s.utf8)
        guard hay.count >= pin.count else { return false }
        // UTF-8 starts every character on a byte no other position can
        // hold, so a match of bytes is a match of whole characters, as a
        // match of UTF-16 units is.
        for start in 0...(hay.count - pin.count) where hay[start] == first {
            if hay[start..<(start + pin.count)].elementsEqual(pin) { return true }
        }
        return false
    }

    // MARK: The final sigma

    private static let capitalSigma: Unicode.Scalar = "\u{3A3}"

    /// Unicode's Final_Sigma condition (SpecialCasing.txt) as ICU, and so
    /// V8, applies it: the nearest character before the sigma that is not
    /// case-ignorable is a cased letter, and the nearest one after it is not.
    ///
    /// A character that is both cased and case-ignorable (a modifier letter
    /// such as "ʰ", the combining iota U+0345) is passed over like any other
    /// case-ignorable one: "ʰΣ" is "ʰσ", and "aΣʰ" is "aςʰ".
    private static func isFinalSigma(at index: String.UnicodeScalarView.Index, in scalars: String.UnicodeScalarView) -> Bool {
        var before = index
        var precededByCased = false
        while before > scalars.startIndex {
            before = scalars.index(before: before)
            let properties = scalars[before].properties
            if properties.isCaseIgnorable { continue }
            precededByCased = properties.isCased
            break
        }
        guard precededByCased else { return false }
        var after = scalars.index(after: index)
        while after < scalars.endIndex {
            let properties = scalars[after].properties
            if !properties.isCaseIgnorable { return !properties.isCased }
            after = scalars.index(after: after)
        }
        return true
    }

    // MARK: Grapheme clusters

    /// Where the cluster that starts at `start` ends: after its `Character`,
    /// and after each further one that Unicode's conjunct rule joins to it.
    private static func clusterEnd(in s: String, from start: String.Index) -> String.Index {
        var end = s.index(after: start)
        while end < s.endIndex, joinsConjunct(s[start..<end], s[end]) { end = s.index(after: end) }
        return end
    }

    /// UAX #29 rule GB9c: no break between a consonant, any run of joining
    /// signs and marks with a joining sign among them, and the consonant
    /// that follows. `cluster` is what comes before the place asked about.
    private static func joinsConjunct(_ cluster: Substring, _ next: Character) -> Bool {
        guard let first = next.unicodeScalars.first, isConjunctConsonant(first.value) else { return false }
        var linked = false
        for scalar in cluster.unicodeScalars.reversed() {
            if conjunctLinkers.contains(scalar.value) {
                linked = true
            } else if scalar.value == 0x200D || (scalar.properties.isGraphemeExtend && scalar.value != 0x200C) {
                continue
            } else {
                return linked && isConjunctConsonant(scalar.value)
            }
        }
        return false
    }

    /// The joining signs (Indic_Conjunct_Break=Linker): the viramas of
    /// Devanagari, Bengali, Gujarati, Oriya, Telugu, Malayalam, Myanmar,
    /// Khmer, Tai Tham, Balinese, Sundanese, Javanese, Meetei Mayek,
    /// Kharoshthi, Chakma, Tulu-Tigalari, Dives Akuru, Zanabazar Square,
    /// Soyombo and Kawi. Measured with Node (Unicode 17): the marks that
    /// `Intl.Segmenter` keeps in one cluster between two "क" (U+0915).
    private static let conjunctLinkers: Set<UInt32> = [
        0x94D, 0x9CD, 0xACD, 0xB4D, 0xC4D, 0xD4D, 0x1039, 0x17D2, 0x1A60, 0x1B44, 0x1BAB, 0xA9C0, 0xAAF6, 0x10A3F,
        0x11133, 0x113D0, 0x1193E, 0x11A47, 0x11A99, 0x11F42,
    ]

    /// The consonants those signs join (Indic_Conjunct_Break=Consonant), in
    /// code point order. Measured with Node: the 911 characters that
    /// `Intl.Segmenter` keeps in one cluster with U+094D and "क" after them.
    private static let conjunctConsonants: [ClosedRange<UInt32>] = [
        0x915...0x939, 0x958...0x95F, 0x978...0x97F, 0x995...0x9A8, 0x9AA...0x9B0, 0x9B2...0x9B2, 0x9B6...0x9B9,
        0x9DC...0x9DD, 0x9DF...0x9DF, 0x9F0...0x9F1, 0xA95...0xAA8, 0xAAA...0xAB0, 0xAB2...0xAB3, 0xAB5...0xAB9,
        0xAF9...0xAF9, 0xB15...0xB28, 0xB2A...0xB30, 0xB32...0xB33, 0xB35...0xB39, 0xB5C...0xB5D, 0xB5F...0xB5F,
        0xB71...0xB71, 0xC15...0xC28, 0xC2A...0xC39, 0xC58...0xC5A, 0xD15...0xD3A, 0x1000...0x102A, 0x103F...0x103F,
        0x1050...0x1055, 0x105A...0x105D, 0x1061...0x1061, 0x1065...0x1066, 0x106E...0x1070, 0x1075...0x1081,
        0x108E...0x108E, 0x1780...0x17B3, 0x1A20...0x1A54, 0x1B0B...0x1B0C, 0x1B13...0x1B33, 0x1B45...0x1B4C,
        0x1B83...0x1BA0, 0x1BAE...0x1BAF, 0x1BBB...0x1BBD, 0xA989...0xA98B, 0xA98F...0xA9B2, 0xA9E0...0xA9E4,
        0xA9E7...0xA9EF, 0xA9FA...0xA9FE, 0xAA60...0xAA6F, 0xAA71...0xAA73, 0xAA7A...0xAA7A, 0xAA7E...0xAA7F,
        0xAAE0...0xAAEA, 0xABC0...0xABDA, 0x10A00...0x10A00, 0x10A10...0x10A13, 0x10A15...0x10A17, 0x10A19...0x10A35,
        0x11103...0x11126, 0x11144...0x11144, 0x11147...0x11147, 0x11380...0x11389, 0x1138B...0x1138B,
        0x1138E...0x1138E, 0x11390...0x113B5, 0x11900...0x11906, 0x11909...0x11909, 0x1190C...0x11913,
        0x11915...0x11916, 0x11918...0x1192F, 0x11A00...0x11A00, 0x11A0B...0x11A32, 0x11A50...0x11A50,
        0x11A5C...0x11A83, 0x11F04...0x11F10, 0x11F12...0x11F33,
    ]

    private static func isConjunctConsonant(_ value: UInt32) -> Bool {
        // No consonant is below U+0915: most text is answered by this one comparison.
        guard value >= 0x915 else { return false }
        var low = 0
        var high = conjunctConsonants.count - 1
        while low <= high {
            let middle = (low + high) / 2
            let range = conjunctConsonants[middle]
            if value < range.lowerBound {
                high = middle - 1
            } else if value > range.upperBound {
                low = middle + 1
            } else {
                return true
            }
        }
        return false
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
