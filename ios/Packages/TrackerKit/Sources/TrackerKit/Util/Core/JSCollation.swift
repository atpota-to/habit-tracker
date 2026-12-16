// `String#localeCompare` (docs/ios/port/01-model.md §4.14; 00-conventions §3.10,
// C-19): the ICU root collation that V8 uses with the default locale, rebuilt
// here so the order is the same on Linux and Darwin (Foundation's ICU differs
// between them). Every JS `localeCompare` on names and free text goes through
// `jsLocaleCompare`; day keys and ISO timestamps may use `<` (their bytes sort
// the same).
//
// The shape is the Unicode Collation Algorithm at tertiary strength with
// non-ignorable punctuation (ICU root's defaults): each string becomes
// collation elements (primary, secondary, tertiary); primaries are compared
// first (a proper prefix sorts first), then secondaries (accents, unaccented
// first), then tertiaries (lowercase before uppercase, a plain form before a
// compatibility form). Exact for ASCII, for Latin letters with accents (by
// canonical decomposition), and for the punctuation, symbols, currency and
// extra Latin letters in `primaryGroups`; an approximation elsewhere (other
// scripts sort after Latin in roughly ICU's script order, by code point within
// a script). The tables were read from Node 22 (ICU 78.3) and are data, not
// rules to edit by hand: regenerate them from Node if ICU moves.

import Foundation

/// `a.localeCompare(b)` in the ICU root collation: -1, 0 or 1. Strings that
/// differ only in ignorable characters (U+200B, U+00AD, a variation selector,
/// most controls) or in normalization compare 0, as in JS.
public func jsLocaleCompare(_ a: String, _ b: String) -> Int {
    if JSText.utf8Equal(a, b) { return 0 }
    return JSCollation.key(a).compare(JSCollation.key(b))
}

enum JSCollation {
    struct Element {
        var primary: UInt64
        var secondary: UInt16
        var tertiary: UInt16
    }

    struct Key {
        var primaries: [UInt64] = []
        var secondaries: [UInt16] = []
        var tertiaries: [UInt16] = []

        mutating func append(_ e: Element) {
            if e.primary != 0 { primaries.append(e.primary) }
            secondaries.append(e.secondary)
            tertiaries.append(e.tertiary)
        }

        func compare(_ other: Key) -> Int {
            if let c = Key.lexicographic(primaries, other.primaries) { return c }
            if let c = Key.lexicographic(secondaries, other.secondaries) { return c }
            return Key.lexicographic(tertiaries, other.tertiaries) ?? 0
        }

        private static func lexicographic<T: Comparable>(_ a: [T], _ b: [T]) -> Int? {
            for (x, y) in zip(a, b) where x != y { return x < y ? -1 : 1 }
            return a.count == b.count ? nil : (a.count < b.count ? -1 : 1)
        }
    }

    /// The secondary weight of a base character ("common"); every accent is above it.
    static let common: UInt16 = 1

    /// The collation key of a string.
    static func key(_ s: String) -> Key {
        var key = Key()
        if s.utf8.allSatisfy({ $0 < 0x80 }) {
            for scalar in s.unicodeScalars { appendElements(of: scalar, compat: false, into: &key) }
            return key
        }
        for scalar in s.decomposedStringWithCanonicalMapping.unicodeScalars {
            appendElements(of: scalar, compat: false, into: &key)
        }
        return key
    }

    // MARK: Elements of one (canonically decomposed) scalar

    static func appendElements(of scalar: Unicode.Scalar, compat: Bool, into key: inout Key) {
        let v = scalar.value
        let bump: UInt16 = compat ? 1 : 0
        if let entry = table[v] {
            key.append(Element(primary: entry.primary, secondary: common, tertiary: entry.tertiary + bump))
            if entry.secondary != 0 { key.append(Element(primary: 0, secondary: entry.secondary, tertiary: 0)) }
            return
        }
        if isIgnorable(scalar) { return }
        if let rank = accentRank(v) {
            key.append(Element(primary: 0, secondary: rank, tertiary: 0))
            return
        }
        if let variant = secondaryVariants[v], let base = table[variant.base] {
            key.append(Element(primary: base.primary, secondary: common, tertiary: base.tertiary + bump))
            key.append(Element(primary: 0, secondary: variant.secondary, tertiary: 0))
            return
        }
        if let expansion = expansions[v] {
            for (index, part) in expansion.bases.enumerated() {
                if index == 1 { key.append(Element(primary: 0, secondary: expansion.secondary, tertiary: 0)) }
                if let base = table[part] {
                    key.append(Element(primary: base.primary, secondary: common, tertiary: base.tertiary + bump))
                }
            }
            return
        }
        let properties = scalar.properties
        let category = properties.generalCategory
        if category == .decimalNumber, let value = properties.numericValue, let digit = table[0x30 + UInt32(value)] {
            key.append(Element(primary: digit.primary, secondary: common, tertiary: digit.tertiary + 1 + bump))
            return
        }
        // Katakana is a tertiary variant of hiragana in ICU root.
        if (0x30A1...0x30F6).contains(v), let hiragana = Unicode.Scalar(v - 0x60) {
            key.append(Element(primary: band(.letters, scriptKey(hiragana.value)), secondary: common, tertiary: 2 + bump))
            return
        }
        if !compat, let parts = compatibilityParts(scalar, category: category) {
            for part in parts { appendElements(of: part, compat: true, into: &key) }
            return
        }
        let upper = properties.changesWhenLowercased
        var tertiary: UInt16 = (upper ? 4 : 0) + bump
        let primary: UInt64
        switch category {
        case .spaceSeparator, .lineSeparator, .paragraphSeparator:
            primary = table[0x20]!.primary
            tertiary = 2 + bump
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
             .initialPunctuation, .finalPunctuation, .otherPunctuation:
            primary = band(.punctuation, UInt64(v))
        case .mathSymbol, .modifierSymbol, .otherSymbol:
            primary = band(.symbols, UInt64(v))
        case .currencySymbol:
            primary = band(.currency, UInt64(v))
        case .decimalNumber, .letterNumber, .otherNumber:
            primary = band(.numbers, UInt64(v))
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark:
            let base = upper ? (properties.lowercaseMapping.unicodeScalars.first ?? scalar) : scalar
            primary = isLatin(base.value) ? band(.latin, UInt64(base.value)) : band(.letters, scriptKey(base.value))
        default:
            primary = band(.unassigned, UInt64(v))
        }
        key.append(Element(primary: primary, secondary: common, tertiary: tertiary))
    }

    /// Completely ignorable in ICU root: controls other than the whitespace in
    /// the table, format characters (U+200B, U+200D, U+00AD, U+FEFF…),
    /// variation selectors and U+034F.
    static func isIgnorable(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x034F, 0xFE00...0xFE0F, 0xE0100...0xE01EF, 0x180B...0x180F: return true
        default: break
        }
        switch scalar.properties.generalCategory {
        case .control, .format: return true
        default: return false
        }
    }

    /// The secondary weight of an accent: ICU's order for U+0300…U+036F
    /// (`markRanks`), then the other combining-mark blocks for Latin, Greek and
    /// Cyrillic, and the kana voicing marks, after them by code point.
    static func accentRank(_ v: UInt32) -> UInt16? {
        switch v {
        case 0x0300...0x036F:
            let rank = markRanks[Int(v - 0x0300)]
            return rank == 0 ? nil : UInt16(rank) * 4
        case 0x1AB0...0x1AFF, 0x1DC0...0x1DFF, 0x20D0...0x20FF, 0xFE20...0xFE2F, 0x3099, 0x309A:
            return 400 + UInt16(v & 0x0FFF)
        default:
            return nil
        }
    }

    /// NFKD of a character the tables don't know, when it lands on characters
    /// they do (fullwidth and circled letters, ligatures, superscripts, `™`,
    /// `…`, U+00A0 and the other spaces): sorted as those, one tertiary step up.
    static func compatibilityParts(_ scalar: Unicode.Scalar, category: Unicode.GeneralCategory) -> [Unicode.Scalar]? {
        if category == .modifierSymbol { return nil }
        let parts = Array(String(scalar).decomposedStringWithCompatibilityMapping.unicodeScalars)
        guard parts.count >= 1, parts != [scalar] else { return nil }
        if parts[0] == " " && category != .spaceSeparator { return nil }
        return parts
    }

    static func isLatin(_ v: UInt32) -> Bool {
        switch v {
        case 0x00C0...0x024F, 0x0250...0x02AF, 0x1D00...0x1DBF, 0x1E00...0x1EFF, 0x2C60...0x2C7F,
             0xA720...0xA7FF, 0xAB30...0xAB6F, 0xFF21...0xFF5A:
            return true
        default:
            return false
        }
    }

    /// Roughly ICU root's script order: by code point, except Georgian (just
    /// before Armenian), Hangul jamo (just before kana) and CJK extension A
    /// (after the unified ideographs). The low bits keep the code point order
    /// inside a script.
    static func scriptKey(_ v: UInt32) -> UInt64 {
        let effective: UInt32
        switch v {
        case 0x10A0...0x10FF, 0x1C90...0x1CBF, 0x2D00...0x2D2F: effective = 0x052F
        case 0x1100...0x11FF, 0xA960...0xA97F, 0xD7B0...0xD7FF: effective = 0x303F
        case 0x3400...0x4DBF: effective = 0xA000
        default: effective = v
        }
        return UInt64(effective) << 21 | UInt64(v)
    }

    // MARK: Primary weights

    /// Where a character the table doesn't name sorts: after the table group
    /// named, ordered by `minor` inside the band.
    enum Band: CaseIterable {
        case punctuation   // after ″, before ` (non-ASCII punctuation)
        case symbols       // after ~, before ¤
        case currency      // after ₽, before 0
        case numbers       // after 9, before a
        case latin         // after þ (other Latin letters)
        case letters       // other scripts
        case unassigned    // private use, unassigned, surrogates

        var after: UInt32 {
            switch self {
            case .punctuation: return 0x2033
            case .symbols: return 0x7E
            case .currency: return 0x20BD
            case .numbers: return 0x39
            case .latin: return 0xFE
            case .letters: return 0xFE
            case .unassigned: return 0xFE
            }
        }
    }

    static func band(_ band: Band, _ minor: UInt64) -> UInt64 {
        let group = table[band.after]!.group
        let sub: UInt64
        switch band {
        case .letters: sub = 2
        case .unassigned: sub = 3
        default: sub = 1
        }
        return UInt64(group) << 48 | sub << 44 | (minor & 0xFFF_FFFF_FFFF)
    }

    struct Entry {
        var group: Int
        var primary: UInt64
        var secondary: UInt16
        var tertiary: UInt16
    }

    /// Every character of `primaryGroups` by scalar value.
    static let table: [UInt32: Entry] = {
        var out: [UInt32: Entry] = [:]
        for (groupIndex, group) in primaryGroups.enumerated() {
            let groupNumber = groupIndex + 1
            let primary = UInt64(groupNumber) << 48
            let quotes = group.hasPrefix("'") || group.hasPrefix("\"")
            for (index, scalar) in group.unicodeScalars.enumerated() {
                out[scalar.value] = Entry(
                    group: groupNumber, primary: primary,
                    secondary: quotes && index > 0 ? 240 + UInt16(index) : 0,
                    tertiary: quotes ? 0 : UInt16(index) * 4)
            }
        }
        return out
    }()

    /// ICU root's primary order of whitespace, ASCII and the common non-ASCII
    /// punctuation, symbols, currency and extra Latin letters: one string per
    /// primary weight, ascending; inside a string the tertiary order (lowercase
    /// first), except the two quote groups, whose later members are secondary
    /// variants of `'` and `"`. From Node 22 (ICU 78.3).
    static let primaryGroups: [String] = [
        "\t", "\n", "\u{0B}", "\u{0C}", "\r", "\u{85}", "\u{2028}", "\u{2029}", " ",
        "_", "-", "\u{2010}\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", ",", ";", ":",
        "!", "\u{A1}", "?", "\u{BF}", ".", "\u{B7}", "'\u{2018}\u{2019}\u{201A}\u{201B}", "\u{2039}",
        "\u{203A}", "\"\u{201C}\u{201D}\u{201E}\u{201F}", "\u{AB}", "\u{BB}", "(", ")", "[", "]", "{",
        "}", "\u{A7}", "\u{B6}", "@", "*", "/", "\\", "&", "#", "%", "\u{2030}", "\u{2031}", "\u{2020}",
        "\u{2021}", "\u{2022}", "\u{2032}", "\u{2033}", "`", "\u{B4}", "\u{2DC}", "^", "\u{AF}",
        "\u{2D8}", "\u{2D9}", "\u{A8}", "\u{2DA}", "\u{2DD}", "\u{B8}", "\u{2DB}", "\u{B0}", "\u{A9}",
        "\u{AE}", "\u{2190}", "\u{2192}", "\u{2191}", "\u{2193}", "\u{2194}", "+", "\u{B1}", "\u{F7}",
        "\u{D7}", "<", "=", ">", "\u{AC}", "|", "\u{A6}", "~", "\u{A4}", "\u{A2}", "$", "\u{A3}",
        "\u{A5}", "\u{E3F}", "\u{20A9}", "\u{20AA}", "\u{20AB}", "\u{20AC}", "\u{20B9}", "\u{20BA}",
        "\u{20BD}", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "aA", "bB", "cC", "dD", "eE",
        "\u{259}", "fF", "\u{192}", "gG", "\u{263}", "hH", "iI", "\u{131}", "jJ", "kK", "lL", "mM",
        "nN", "\u{14B}", "oO", "pP", "qQ", "\u{138}", "rR", "sS", "tT", "\u{167}", "uU", "vV", "wW",
        "xX", "yY", "zZ", "\u{292}", "\u{FE}",
    ]

    /// ICU root's secondary order of U+0300…U+036F (rank 1 sorts first; marks
    /// of one rank are equal at the accent level; 0 = ignorable, U+034F).
    static let markRanks: [UInt8] = [
        5, 4, 7, 14, 19, 24, 6, 15, 11, 25, 9, 13, 8, 20, 20, 26, 27, 28, 20, 2, 3, 20, 21, 21, 21, 21,
        20, 29, 21, 21, 21, 21, 21, 30, 31, 32, 33, 34, 35, 17, 18, 21, 21, 21, 21, 36, 37, 21, 38, 39,
        1, 21, 40, 23, 22, 22, 16, 41, 21, 21, 21, 20, 20, 20, 5, 4, 10, 2, 12, 42, 20, 21, 21, 21, 20,
        20, 20, 21, 21, 0, 20, 20, 20, 21, 21, 21, 21, 20, 43, 21, 21, 20, 21, 20, 20, 21, 44, 45, 21,
        46, 49, 51, 53, 56, 47, 48, 50, 52, 54, 55, 57, 58,
    ]

    /// Letters ICU sorts as a base letter with an accent of its own (đ, ð, ø,
    /// ł, ħ, ſ): the base and the accent's secondary weight, placed among the
    /// marks' (`rank × 4`, or 2 below a rank it sorts just before).
    static let secondaryVariants: [UInt32: (base: UInt32, secondary: UInt16)] = [
        0x111: (0x64, 92), 0x110: (0x44, 92), 0xF0: (0x64, 182), 0xD0: (0x44, 182),
        0xF8: (0x6F, 64), 0xD8: (0x4F, 64), 0x142: (0x6C, 92), 0x141: (0x4C, 92),
        0x127: (0x68, 92), 0x126: (0x48, 92), 0x17F: (0x73, 182),
    ]

    /// Letters ICU sorts as two (ß as "ss", æ as "ae", œ as "oe") with a
    /// secondary weight between them.
    static let expansions: [UInt32: (bases: [UInt32], secondary: UInt16)] = [
        0xDF: ([0x73, 0x73], 218), 0xE6: ([0x61, 0x65], 194), 0xC6: ([0x41, 0x45], 194),
        0x153: ([0x6F, 0x65], 194), 0x152: ([0x4F, 0x45], 194),
    ]
}
