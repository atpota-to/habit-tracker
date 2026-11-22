import Foundation

// `String#localeCompare` (00 §3.10, 01 §4.14).
//
// JS compares with ICU's root collation: three passes over the whole
// string, first the letters (case and accents aside), then the accents,
// then the case. This file is that comparison written out for the text the
// app sorts: every ASCII string exactly, and Latin names with accents. It
// holds its own weight tables, measured from Node, and asks no collator, so
// it gives one answer on every platform. Other scripts are approximated.

/// JS `a.localeCompare(b)` with no locale and no options, as -1, 0 or 1.
///
/// What it promises, each checked against Node:
/// - ASCII: ICU's order exactly. Spaces, then punctuation, then symbols,
///   then digits, then letters; `a` before `A` before `b`; a string before
///   its own extensions; control characters count for nothing.
/// - Accents: a letter with an accent sorts with its plain letter and after
///   it (`e` < `é` < `f`), two accents in ICU's order (`é` < `è` < `ê`), and
///   an accent matters less than any letter but more than any capital.
///   `ø`, `ł`, `đ` and `ħ` sort with `o`, `l`, `d` and `h`; `æ`, `œ` and
///   `ß` as `ae`, `oe` and `ss`.
/// - Everything else is an approximation of ICU: a symbol or an emoji sorts
///   before every digit and letter, as in ICU, but its place among the
///   ASCII symbols is not ICU's; a letter of another script, and a vowel
///   sign written on one, sorts after `z` in code point order, lower case
///   before upper; a compatibility
///   character that ICU reads as letters or digits (`™` as TM, `½` as 1/2,
///   `ﬁ` as fi) is not read that way here.
///
/// Day keys, ISO timestamps and record keys are ASCII, so their order here
/// is JS's order.
public func jsLocaleCompare(_ a: String, _ b: String) -> Int {
    if a.utf8.elementsEqual(b.utf8) { return 0 }
    let left = CollationKey(a)
    let right = CollationKey(b)
    if let order = lexicographicOrder(left.primary, right.primary) { return order }
    if let order = lexicographicOrder(left.secondary, right.secondary) { return order }
    return lexicographicOrder(left.tertiary, right.tertiary) ?? 0
}

/// -1 or 1 at the first difference, a proper prefix first; nil when equal.
private func lexicographicOrder<T: Comparable>(_ a: [T], _ b: [T]) -> Int? {
    for (x, y) in zip(a, b) where x != y { return x < y ? -1 : 1 }
    if a.count == b.count { return nil }
    return a.count < b.count ? -1 : 1
}

/// A string's weights at the three levels of the comparison.
///
/// Each character gives one weight per level it counts at. A letter, digit,
/// space or symbol has a primary weight (its place in the alphabet), the
/// common secondary weight and a tertiary weight for its case. An accent
/// has no primary weight, only a secondary one, so it is passed over when
/// letters are compared and is compared once they tie. A control or format
/// character has no weight at all.
private struct CollationKey {
    var primary: [UInt64] = []
    var secondary: [UInt32] = []
    var tertiary: [UInt8] = []

    init(_ string: String) {
        // Canonical decomposition splits "é" into "e" and its accent. It
        // relies on Foundation's NFD, which Unicode's stability policy fixes
        // for every character once assigned. An ASCII string is its own NFD.
        let ascii = string.utf8.allSatisfy { $0 < 0x80 }
        let scalars = ascii ? string.unicodeScalars : string.decomposedStringWithCanonicalMapping.unicodeScalars
        for scalar in scalars { add(scalar) }
    }

    private mutating func add(_ scalar: Unicode.Scalar) {
        let value = scalar.value
        if value < 0x80 {
            addASCII(UInt8(value))
            return
        }
        if let letters = Self.strokeLetters[value] {
            // ø is o with a stroke through it: ICU weighs it as o followed by the stroke accent.
            addASCII(letters.base)
            secondary.append(Self.markWeight(letters.mark))
            tertiary.append(Self.lower)
            return
        }
        if let pair = Self.ligatures[value] {
            // æ is a, a weight that tells it from "ae", then e.
            addASCII(pair.first)
            secondary.append(Self.ligatureWeight)
            tertiary.append(Self.lower)
            addASCII(pair.second)
            return
        }
        if let index = Self.superscriptLetters.firstIndex(of: value) {
            // U+0363 to U+036F are small letters written above another: to
            // ICU each is its letter, between the lower and the upper case.
            addBase(UInt64(Self.asciiSlot[Int(Self.superscriptBases[index])]) << 32, tertiary: Self.variant)
            return
        }

        let properties = scalar.properties
        switch properties.generalCategory {
        case .control where value == 0x85, .lineSeparator, .paragraphSeparator:
            addBase(Self.slot(after: .lineBreaks) | UInt64(value), tertiary: Self.lower)
        case .control, .format:
            return
        case .nonspacingMark, .spacingMark, .enclosingMark:
            if properties.isDefaultIgnorableCodePoint { return }
            if (0x300...0x36F).contains(value) || !properties.isAlphabetic {
                secondary.append(Self.markWeight(value))
                tertiary.append(Self.lower)
            } else {
                // A vowel sign of another script (Devanagari, Thai) is a letter there.
                addBase(Self.slot(after: .letters) | UInt64(value), tertiary: Self.lower)
            }
        case .spaceSeparator:
            addBase(Self.slot(after: .space) | UInt64(value), tertiary: Self.lower)
        case .decimalNumber:
            // A digit of any script weighs as its ASCII digit.
            if let digit = properties.numericValue, digit >= 0, digit <= 9 {
                addBase(UInt64(Self.asciiSlot[Int(48 + UInt8(digit))]) << 32,
                        tertiary: (0xFF10...0xFF19).contains(value) ? Self.variant : Self.lower)
            } else {
                addBase(Self.slot(after: .digits) | UInt64(value), tertiary: Self.lower)
            }
        case .letterNumber, .otherNumber:
            addBase(Self.slot(after: .digits) | UInt64(value), tertiary: Self.lower)
        case .currencySymbol:
            addBase(Self.slot(after: .currency) | UInt64(value), tertiary: Self.lower)
        case .mathSymbol, .modifierSymbol, .otherSymbol:
            addBase(Self.slot(after: .symbols) | UInt64(value), tertiary: Self.lower)
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
             .initialPunctuation, .finalPunctuation, .otherPunctuation:
            addBase(Self.slot(after: .punctuation) | UInt64(value), tertiary: Self.lower)
        default:
            if properties.isDefaultIgnorableCodePoint { return }
            // A letter of another script, or anything unassigned: after z,
            // by the code point of its lower case form.
            let lowered = properties.lowercaseMapping.unicodeScalars.first?.value ?? value
            addBase(Self.slot(after: .letters) | UInt64(lowered), tertiary: lowered == value ? Self.lower : Self.upper)
        }
    }

    private mutating func addASCII(_ byte: UInt8) {
        let slot = Self.asciiSlot[Int(byte)]
        guard slot != 0 else { return }                       // a control character
        addBase(UInt64(slot) << 32, tertiary: byte >= 65 && byte <= 90 ? Self.upper : Self.lower)
    }

    private mutating func addBase(_ weight: UInt64, tertiary level: UInt8) {
        primary.append(weight)
        secondary.append(Self.common)
        tertiary.append(level)
    }

    // MARK: Weights

    private static let common: UInt32 = 1
    private static let lower: UInt8 = 1
    private static let variant: UInt8 = 2
    private static let upper: UInt8 = 3

    /// ICU's root order of the ASCII characters that have a weight, measured
    /// with Node (`[...chars].sort((a, b) => a.localeCompare(b))`): the five
    /// whitespace controls, then space, punctuation, symbols, the dollar
    /// sign, digits and letters. A capital shares its letter's place.
    private static let asciiOrder = "\t\n\u{0B}\u{0C}\r" + " _-,;:!?.'\"()[]{}@*/\\&#%" + "`^+<=>|~" + "$"
        + "0123456789" + "abcdefghijklmnopqrstuvwxyz"

    /// Each ASCII character's place in `asciiOrder`, from 1, doubled so a
    /// character from outside ASCII can sit between two of them. 0 for the
    /// controls that count for nothing (U+0000 to U+0008, U+000E to U+001F
    /// and U+007F).
    private static let asciiSlot: [UInt32] = {
        var slots = [UInt32](repeating: 0, count: 128)
        for (index, byte) in asciiOrder.utf8.enumerated() {
            slots[Int(byte)] = UInt32(index + 1) * 2
            if byte >= 97, byte <= 122 { slots[Int(byte) - 32] = UInt32(index + 1) * 2 }
        }
        return slots
    }()

    private enum Zone { case lineBreaks, space, punctuation, symbols, currency, digits, letters }

    /// The primary weight just after a group of ASCII characters; a code
    /// point is added to it to order the characters that share the place.
    private static func slot(after zone: Zone) -> UInt64 {
        let last: Character
        switch zone {
        case .lineBreaks: last = "\r"                          // U+0085, U+2028 and U+2029 follow CR
        case .space: last = " "                                // the other spaces follow the space
        case .punctuation: last = "%"
        case .symbols: last = "~"
        case .currency: last = "$"
        case .digits: last = "9"
        case .letters: last = "z"
        }
        return UInt64(asciiSlot[Int(last.asciiValue ?? 0)] + 1) << 32
    }

    /// The accents of U+0300 to U+0362 in ICU's root order, measured with
    /// Node by sorting "a" followed by each; the ones in one group weigh the
    /// same. (U+0340, U+0341, U+0343 and U+0344 decompose to others here,
    /// U+034F counts for nothing, and U+0363 to U+036F are letters, below.)
    private static let markOrder: [[UInt32]] = [
        [0x332], [0x313], [0x314], [0x301], [0x300], [0x306], [0x302], [0x30C], [0x30A], [0x342],
        [0x308], [0x30B], [0x303], [0x307], [0x338], [0x327], [0x328], [0x304],
        [0x30D, 0x30E, 0x312, 0x315, 0x31A, 0x33D, 0x33E, 0x33F, 0x346, 0x34A, 0x34B, 0x34C, 0x350, 0x351,
         0x352, 0x357, 0x35B, 0x35D, 0x35E],
        [0x316, 0x317, 0x318, 0x319, 0x31C, 0x31D, 0x31E, 0x31F, 0x320, 0x329, 0x32A, 0x32B, 0x32C, 0x32F,
         0x333, 0x33A, 0x33B, 0x33C, 0x347, 0x348, 0x349, 0x34D, 0x34E, 0x353, 0x354, 0x355, 0x356, 0x359,
         0x35A, 0x35C, 0x35F, 0x362],
        [0x336, 0x337], [0x335], [0x305], [0x309], [0x30F], [0x310], [0x311], [0x31B], [0x321], [0x322],
        [0x323], [0x324], [0x325], [0x326], [0x32D], [0x32E], [0x330], [0x331], [0x334], [0x339], [0x345],
        [0x358], [0x360], [0x361],
    ]

    /// U+0363 to U+036F, the combining small letters, and the letter each is.
    private static let superscriptLetters: [UInt32] = Array(0x363...0x36F)
    private static let superscriptBases = Array("aeioucdhmrtvx".utf8)

    private static let markWeights: [UInt32: UInt32] = {
        var weights: [UInt32: UInt32] = [:]
        for (index, group) in markOrder.enumerated() {
            for mark in group { weights[mark] = UInt32(index) + 2 }   // 1 is `common`
        }
        return weights
    }()

    /// The weight between the two letters of æ, œ and ß: above every accent
    /// in `markOrder` (measured), so "æ" sorts after "ae" and after "áe".
    private static let ligatureWeight = UInt32(markOrder.count) + 2

    /// An accent's secondary weight. One from outside `markOrder` (another
    /// script's) sorts after all of them, by code point.
    private static func markWeight(_ mark: UInt32) -> UInt32 {
        markWeights[mark] ?? ligatureWeight + 1 + mark
    }

    /// Letters that have no canonical decomposition but that ICU weighs as a
    /// plain letter and a stroke accent (measured with Node: `"ø"` compares
    /// equal to `"o\u{338}"`).
    private static let strokeLetters: [UInt32: (base: UInt8, mark: UInt32)] = [
        0xF8: (UInt8(ascii: "o"), 0x338), 0xD8: (UInt8(ascii: "O"), 0x338),
        0x142: (UInt8(ascii: "l"), 0x335), 0x141: (UInt8(ascii: "L"), 0x335),
        0x111: (UInt8(ascii: "d"), 0x335), 0x110: (UInt8(ascii: "D"), 0x335),
        0x127: (UInt8(ascii: "h"), 0x335), 0x126: (UInt8(ascii: "H"), 0x335),
    ]

    /// Letters that ICU weighs as two.
    private static let ligatures: [UInt32: (first: UInt8, second: UInt8)] = [
        0xE6: (UInt8(ascii: "a"), UInt8(ascii: "e")), 0xC6: (UInt8(ascii: "A"), UInt8(ascii: "E")),
        0x153: (UInt8(ascii: "o"), UInt8(ascii: "e")), 0x152: (UInt8(ascii: "O"), UInt8(ascii: "E")),
        0xDF: (UInt8(ascii: "s"), UInt8(ascii: "s")), 0x1E9E: (UInt8(ascii: "S"), UInt8(ascii: "S")),
    ]
}
