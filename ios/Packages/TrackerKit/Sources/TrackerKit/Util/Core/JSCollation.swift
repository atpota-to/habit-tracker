import Foundation

// `String#localeCompare` (00 §3.10, 01 §4.14).
//
// JS compares with ICU's root collation: three passes over the whole
// string, first the letters (case and accents aside), then the accents,
// then the case. This file is that comparison written out for the text the
// app sorts: every ASCII string exactly, Latin names with any letter of the
// Latin alphabets, and the punctuation a phone types. It holds its own
// weight tables, measured from Node, and asks no collator, so it gives one
// answer on every platform. Other scripts are approximated.

/// JS `a.localeCompare(b)` with no locale and no options, as -1, 0 or 1.
///
/// What it promises, each checked against Node:
/// - ASCII: ICU's order exactly. Spaces, then punctuation, then symbols,
///   then digits, then letters; `a` before `A` before `b`; a string before
///   its own extensions; control characters count for nothing. The fullwidth
///   forms (U+FF01 to U+FF5E) sort with their ASCII characters.
/// - Accents: a letter with an accent sorts with its plain letter and after
///   it (`e` < `é` < `f`), two accents in ICU's order (`é` < `è` < `ê`), and
///   an accent matters less than any letter but more than any capital.
/// - The other Latin letters: every letter of Latin-1 Supplement, Latin
///   Extended-A and -B, IPA Extensions, Spacing Modifier Letters and Latin
///   Extended Additional, and the capital or small form of each, has ICU's
///   place. `ø`, `ł`, `đ`, `ħ`, `ð`, `ŀ` and `ſ` sort with `o`, `l`, `d`,
///   `h`, `d`, `l` and `s`; `æ`, `œ`, `ß`, `ĳ` and the other double letters
///   as their two letters; `ª`, `º` and `ʰ` as `a`, `o` and `h`; the rest
///   between two letters of the alphabet (`ı` after `i`, `ŋ` after `n`, `ə`
///   and `ɛ` after `e`, the ʻokina after `h`, `þ` after `z`).
/// - What a phone's keyboard types in place of ASCII: every sign of Latin-1
///   Supplement, Spacing Modifier Letters and General Punctuation has ICU's
///   place. `’` and `”` sort with `'` and `"`, any space with the space,
///   `…` as three full stops, `–` and `—` just after the hyphen, `¿` after
///   `?`, `½` as 1⁄2.
/// - Everything else is an approximation of ICU: any other symbol, or an
///   emoji, sorts before every digit and letter, as in ICU, but its place
///   among the ASCII symbols is not ICU's; a letter of another script or of
///   a later Latin block (Latin Extended-C and -D, the phonetic
///   extensions), and a vowel sign written on one, sorts after `z` in code
///   point order, lower case before upper; a compatibility character from
///   outside those blocks that ICU reads as letters or digits (`™` as TM,
///   `ﬁ` as fi, `①` as 1) is not read that way here.
///
/// Day keys, ISO timestamps and record keys are ASCII, so their order here
/// is JS's order. Two ASCII strings are compared in place, with no
/// allocation: every sort of records comes through here.
public func jsLocaleCompare(_ a: String, _ b: String) -> Int {
    if let order = compareASCII(a, b, throughCase: true) { return order }
    if a.utf8.elementsEqual(b.utf8) { return 0 }
    let left = CollationKey(a)
    let right = CollationKey(b)
    if let order = lexicographicOrder(left.primary, right.primary) { return order }
    if let order = lexicographicOrder(left.secondary, right.secondary) { return order }
    return lexicographicOrder(left.tertiary, right.tertiary) ?? 0
}

/// JS `a.localeCompare(b, 'en', { sensitivity: 'base' })`, as -1, 0 or 1:
/// the first of the three passes alone, so letters decide and neither an
/// accent nor a capital does (`"Résumé"` and `"resume"` give 0; a space or
/// a hyphen still counts). With the same promises as `jsLocaleCompare`.
public func jsLocaleCompareBase(_ a: String, _ b: String) -> Int {
    if let order = compareASCII(a, b, throughCase: false) { return order }
    return lexicographicOrder(CollationKey(a).primary, CollationKey(b).primary) ?? 0
}

/// -1 or 1 at the first difference, a proper prefix first; nil when equal.
private func lexicographicOrder<T: Comparable>(_ a: [T], _ b: [T]) -> Int? {
    for (x, y) in zip(a, b) where x != y { return x < y ? -1 : 1 }
    if a.count == b.count { return nil }
    return a.count < b.count ? -1 : 1
}

/// The whole comparison for two ASCII strings, read byte by byte with no
/// key built: the same answer as comparing two `CollationKey`s, which for
/// ASCII comes to the first place the letters differ, then the first place
/// their case does (`throughCase`), a string before its own extensions.
///
/// nil as soon as a byte outside ASCII has to be weighed. A difference found
/// before that byte stands, because each character adds its weights after
/// the ones before it and never changes them.
private func compareASCII(_ a: String, _ b: String, throughCase: Bool) -> Int? {
    var left = a.utf8.makeIterator()
    var right = b.utf8.makeIterator()
    var caseOrder = 0
    while true {
        // The next byte on each side that weighs something.
        var x = left.next()
        while let byte = x, byte < 0x80, CollationKey.asciiSlot[Int(byte)] == 0 { x = left.next() }
        var y = right.next()
        while let byte = y, byte < 0x80, CollationKey.asciiSlot[Int(byte)] == 0 { y = right.next() }
        switch (x, y) {
        case (nil, nil):
            return throughCase ? caseOrder : 0
        case (nil, let y?):
            return y < 0x80 ? -1 : nil
        case (let x?, nil):
            return x < 0x80 ? 1 : nil
        case (let x?, let y?):
            guard x < 0x80, y < 0x80 else { return nil }
            let slotX = CollationKey.asciiSlot[Int(x)]
            let slotY = CollationKey.asciiSlot[Int(y)]
            if slotX != slotY { return slotX < slotY ? -1 : 1 }
            // One place, two bytes: a letter, small on one side and capital on the other.
            if caseOrder == 0, x != y { caseOrder = x > y ? -1 : 1 }
        }
    }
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
        var previous: UInt32 = 0
        for scalar in scalars {
            add(scalar, after: previous)
            previous = scalar.value
        }
    }

    /// `previous` is the scalar just before this one, 0 at the start.
    private mutating func add(_ scalar: Unicode.Scalar, after previous: UInt32) {
        let value = scalar.value
        if value < 0x80 {
            addASCII(UInt8(value))
            return
        }
        // The blocks the tables draw on: up to Spacing Modifier Letters,
        // Latin Extended Additional, General Punctuation, and Latin
        // Extended-C and -D for capitals.
        if value < 0x300 || (0x1E00...0x1EFF).contains(value) || (0x2000...0x206F).contains(value)
            || (0x2C60...0x2C7F).contains(value) || (0xA720...0xA7FF).contains(value),
            addTabled(value, after: previous) {
            return
        }
        if (0xFF01...0xFF5E).contains(value) {
            // A fullwidth form is its ASCII character, told apart at the third level.
            let byte = UInt8(value - 0xFEE0)
            addBase(UInt64(Self.asciiSlot[Int(byte)]) << 32, tertiary: byte >= 65 && byte <= 90 ? Self.wideUpper : Self.wide)
            return
        }
        if let index = Self.superscriptLetters.firstIndex(of: value) {
            // U+0363 to U+036F are small letters written above another: to
            // ICU each is its letter, between the lower and the upper case.
            addBase(UInt64(Self.asciiSlot[Int(Self.superscriptBases[index])]) << 32, tertiary: Self.compat)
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
            // Every space is the space, told apart at the third level
            // (measured: the ideographic space, then the spaces of a width,
            // then the ones that do not break).
            let level = value == 0x3000 ? Self.wide : value == 0xA0 || value == 0x2007 || value == 0x202F ? Self.noBreak : Self.compat
            addBase(UInt64(Self.asciiSlot[0x20]) << 32, tertiary: level)
        case .decimalNumber:
            // A digit of any script weighs as its ASCII digit. (The fullwidth digits were taken above.)
            if let digit = properties.numericValue, digit >= 0, digit <= 9 {
                addBase(UInt64(Self.asciiSlot[Int(48 + UInt8(digit))]) << 32, tertiary: Self.lower)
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
            addBase(Self.unplacedLetter(scalar), tertiary: Self.unplacedIsUpper(scalar) ? Self.upper : Self.lower)
        }
    }

    /// Adds a character that is in one of the tables below; false when it is
    /// in none (an accent, a letter or a sign the tables do not hold).
    private mutating func addTabled(_ value: UInt32, after previous: UInt32) -> Bool {
        if value == 0xB7, previous == 0x6C || previous == 0x4C {
            // "l·" (Catalan col·lecció) is ŀ: the dot right after an l is its
            // accent. Anywhere else it is a sign, placed below.
            secondary.append(Self.heavyWeight)
            tertiary.append(Self.lower)
            return true
        }
        if let place = Self.placed[value] {
            addBase(place.primary, tertiary: place.second ? Self.upper : Self.lower)
            return true
        }
        if let letters = Self.markedLetters[value] {
            // ø is o with a stroke through it: ICU weighs it as o followed by the stroke accent.
            addASCII(letters.base)
            secondary.append(letters.weight)
            tertiary.append(Self.lower)
            return true
        }
        if let pair = Self.ligatures[value] {
            // æ is a, a weight that tells it from "ae", then e.
            addASCII(pair.first)
            secondary.append(Self.ligatureWeight)
            tertiary.append(Self.lower)
            addASCII(pair.second)
            return true
        }
        if let spelling = Self.spelled[value] {
            // ĳ is i then j, each told from the plain letter at the third level.
            for (index, scalar) in spelling.letters.enumerated() {
                addLetter(scalar, tertiary: index == 0 ? spelling.first : spelling.rest)
            }
            if let mark = spelling.mark {
                secondary.append(Self.markWeight(mark))
                tertiary.append(Self.lower)
            }
            return true
        }
        if let quote = Self.quotes[value] {
            // ’ is the apostrophe, told apart at the second level.
            primary.append(UInt64(Self.asciiSlot[Int(quote.base)]) << 32)
            secondary.append(quote.weight)
            tertiary.append(Self.lower)
            return true
        }
        return false
    }

    private mutating func addASCII(_ byte: UInt8) {
        let slot = Self.asciiSlot[Int(byte)]
        guard slot != 0 else { return }                       // a control character
        addBase(UInt64(slot) << 32, tertiary: byte >= 65 && byte <= 90 ? Self.upper : Self.lower)
    }

    /// A letter or a sign of a spelling, at a third-level weight of the caller's.
    private mutating func addLetter(_ scalar: Unicode.Scalar, tertiary level: UInt8) {
        if scalar.value < 0x80 {
            addBase(UInt64(Self.asciiSlot[Int(scalar.value)]) << 32, tertiary: level)
        } else if let place = Self.placed[scalar.value] {
            addBase(place.primary, tertiary: level)
        } else {
            addBase(Self.unplacedLetter(scalar), tertiary: level)
        }
    }

    private mutating func addBase(_ weight: UInt64, tertiary level: UInt8) {
        primary.append(weight)
        secondary.append(Self.common)
        tertiary.append(level)
    }

    // MARK: Weights

    private static let common: UInt32 = 1

    // The third level, in the order of the Unicode Collation Algorithm's
    // own table (UTS #10 §7.2), which Node confirms: a < ａ < the letter of
    // "ĳ" < A < Ａ < the letter of "Ĳ" < ª, and 1 < １ < ¹ < the 1 of "½".
    private static let lower: UInt8 = 2
    private static let wide: UInt8 = 3
    private static let compat: UInt8 = 4
    private static let upper: UInt8 = 8
    private static let wideUpper: UInt8 = 9
    private static let compatUpper: UInt8 = 10
    private static let superscript: UInt8 = 20
    private static let noBreak: UInt8 = 27
    private static let fraction: UInt8 = 30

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
    static let asciiSlot: [UInt32] = {
        var slots = [UInt32](repeating: 0, count: 128)
        for (index, byte) in asciiOrder.utf8.enumerated() {
            slots[Int(byte)] = UInt32(index + 1) * 2
            if byte >= 97, byte <= 122 { slots[Int(byte) - 32] = UInt32(index + 1) * 2 }
        }
        return slots
    }()

    private enum Zone { case lineBreaks, punctuation, symbols, currency, digits, letters }

    /// The primary weight just after a group of ASCII characters; a code
    /// point is added to it to order the characters that share the place.
    private static func slot(after zone: Zone) -> UInt64 {
        let last: Character
        switch zone {
        case .lineBreaks: last = "\r"                          // U+0085, U+2028 and U+2029 follow CR
        case .punctuation: last = "%"
        case .symbols: last = "~"
        case .currency: last = "$"
        case .digits: last = "9"
        case .letters: last = "z"
        }
        return UInt64(asciiSlot[Int(last.asciiValue ?? 0)] + 1) << 32
    }

    /// A letter that no table places, or anything unassigned: after z, by
    /// the code point of its lower case form.
    private static func unplacedLetter(_ scalar: Unicode.Scalar) -> UInt64 {
        let lowered = scalar.properties.lowercaseMapping.unicodeScalars.first?.value ?? scalar.value
        return slot(after: .letters) | UInt64(lowered)
    }

    private static func unplacedIsUpper(_ scalar: Unicode.Scalar) -> Bool {
        (scalar.properties.lowercaseMapping.unicodeScalars.first?.value ?? scalar.value) != scalar.value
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

    /// An accent's secondary weight. One from outside `markOrder` (another
    /// script's) sorts after all of them, by code point.
    private static func markWeight(_ mark: UInt32) -> UInt32 {
        markWeights[mark] ?? UInt32(markOrder.count) + 2 + mark
    }

    /// The weight between the two letters of æ, œ and ß, and the weight
    /// that makes ð, ŀ and ſ more than d, l and s: above every accent there
    /// is (measured: no mark of any script sorts after "æ" or "ð"), so "æ"
    /// sorts after "ae" and after "áe". The long s is heavier still: "ß"
    /// sorts before "ſs".
    private static let ligatureWeight: UInt32 = .max - 1
    private static let heavyWeight: UInt32 = .max

    /// Letters that have no canonical decomposition but that ICU weighs as a
    /// plain letter and an accent: ø ł đ ħ with a stroke (measured with
    /// Node: `"ø"` compares equal to `"o\u{338}"`), and ð, ŀ and ſ with a
    /// weight of their own, past every accent.
    private static let markedLetters: [UInt32: (base: UInt8, weight: UInt32)] = [
        0xF8: (UInt8(ascii: "o"), markWeight(0x338)), 0xD8: (UInt8(ascii: "O"), markWeight(0x338)),
        0x142: (UInt8(ascii: "l"), markWeight(0x335)), 0x141: (UInt8(ascii: "L"), markWeight(0x335)),
        0x111: (UInt8(ascii: "d"), markWeight(0x335)), 0x110: (UInt8(ascii: "D"), markWeight(0x335)),
        0x127: (UInt8(ascii: "h"), markWeight(0x335)), 0x126: (UInt8(ascii: "H"), markWeight(0x335)),
        0xF0: (UInt8(ascii: "d"), heavyWeight), 0xD0: (UInt8(ascii: "D"), heavyWeight),
        0x140: (UInt8(ascii: "l"), heavyWeight), 0x13F: (UInt8(ascii: "L"), heavyWeight),
        0x17F: (UInt8(ascii: "s"), heavyWeight),
    ]

    /// Letters that ICU weighs as two, with a secondary weight between them.
    private static let ligatures: [UInt32: (first: UInt8, second: UInt8)] = [
        0xE6: (UInt8(ascii: "a"), UInt8(ascii: "e")), 0xC6: (UInt8(ascii: "A"), UInt8(ascii: "E")),
        0x153: (UInt8(ascii: "o"), UInt8(ascii: "e")), 0x152: (UInt8(ascii: "O"), UInt8(ascii: "E")),
        0xDF: (UInt8(ascii: "s"), UInt8(ascii: "s")), 0x1E9E: (UInt8(ascii: "S"), UInt8(ascii: "S")),
    ]

    /// A character that ICU reads as other letters or signs, the same at
    /// the first two levels and told apart at the third: `first` is the
    /// third-level weight of its first letter and `rest` of the others (they
    /// differ in title case, ǈ); `mark` is an accent on the last.
    private struct Spelling {
        var letters: [Unicode.Scalar]
        var first: UInt8
        var rest: UInt8
        var mark: UInt32?
    }

    /// Measured with Node: "ij" < "iJ" < "ĳ" < "Ij" < "IJ" < "Ĳ", "ǳ" equal
    /// to "ʣ", "LJ" < "ǈ" < "Ǉ", "A" < "ª", "H" < "ʰ", "..." < "…".
    private static let spelled: [UInt32: Spelling] = {
        var table: [UInt32: Spelling] = [:]
        func add(_ forms: String, as spelling: String, _ level: UInt8, first: UInt8? = nil, mark: UInt32? = nil) {
            for scalar in forms.unicodeScalars {
                table[scalar.value] = Spelling(letters: Array(spelling.unicodeScalars), first: first ?? level, rest: level, mark: mark)
            }
        }
        // Two letters in one: small, in title case, capital.
        let pairs: [(String, small: String, title: String, capital: String)] = [
            ("ij", "ĳ", "", "Ĳ"), ("lj", "ǉ", "ǈ", "Ǉ"), ("nj", "ǌ", "ǋ", "Ǌ"), ("dz", "ǳʣ", "ǲ", "Ǳ"), ("ts", "ʦƾ", "", ""),
            ("ls", "ʪ", "", ""), ("lz", "ʫ", "", ""), ("db", "ȸ", "", ""), ("qp", "ȹ", "", ""), ("zw", "ƍ", "", ""),
            ("ll", "ỻ", "", "Ỻ"), ("dʑ", "ʥ", "", ""), ("dʒ", "ʤ", "", ""), ("fŋ", "ʩ", "", ""), ("tɕ", "ʨ", "", ""),
            ("tʃ", "ʧ", "", ""), ("\u{2BC}n", "ŉ", "", ""), ("a\u{2BE}", "ẚ", "", ""), ("\u{3BC}", "\u{B5}", "", ""),
        ]                                                    // ʼ + n; a + ʾ; the micro sign is the Greek mu
        for (spelling, small, title, capital) in pairs {
            add(small, as: spelling, compat)
            add(title, as: spelling, compat, first: compatUpper)
            add(capital, as: spelling, compatUpper)
        }
        // ǆ, ǅ and Ǆ are "dž" in the same three forms.
        add("ǆ", as: "dz", compat, mark: 0x30C)
        add("ǅ", as: "dz", compat, first: compatUpper, mark: 0x30C)
        add("Ǆ", as: "dz", compatUpper, mark: 0x30C)
        // Signs that are a run of others: the dot leaders and the ellipsis
        // are full stops, the double and triple primes are primes (U+2032)
        // or reversed primes (U+2035), and a fraction is its digits around
        // the fraction slash (U+2044).
        add("\u{2024}", as: ".", compat)
        add("\u{2025}", as: "..", compat)
        add("…", as: "...", compat)
        add("\u{2033}", as: "\u{2032}\u{2032}", compat)
        add("\u{2034}", as: "\u{2032}\u{2032}\u{2032}", compat)
        add("\u{2057}", as: "\u{2032}\u{2032}\u{2032}\u{2032}", compat)
        add("\u{2036}", as: "\u{2035}\u{2035}", compat)
        add("\u{2037}", as: "\u{2035}\u{2035}\u{2035}", compat)
        add("‼", as: "!!", compat)
        add("⁇", as: "??", compat)
        add("⁈", as: "?!", compat)
        add("⁉", as: "!?", compat)
        add("¼", as: "1\u{2044}4", fraction)
        add("½", as: "1\u{2044}2", fraction)
        add("¾", as: "3\u{2044}4", fraction)
        // The ordinal indicators, the modifier letters and three digits are
        // a letter or a digit written above the line.
        let raised: [(String, String)] = [
            ("ª", "a"), ("º", "o"), ("ʰ", "h"), ("ʱ", "ɦ"), ("ʲ", "j"), ("ʳ", "r"), ("ʴ", "ɹ"), ("ʵ", "ɻ"), ("ʶ", "ʁ"),
            ("ʷ", "w"), ("ʸ", "y"), ("ˠ", "ɣ"), ("ˡ", "l"), ("ˢ", "s"), ("ˣ", "x"), ("ˤ", "ʕ"), ("¹", "1"), ("²", "2"),
            ("³", "3"),
        ]
        for (form, plain) in raised { add(form, as: plain, superscript) }
        return table
    }()

    /// The curly quotation marks, U+2018 to U+201F: to ICU each is the
    /// straight one with a secondary weight, in this order (measured):
    /// ' ‘ ’ ‚ ‛ and " “ ” „ ‟.
    private static let quotes: [UInt32: (base: UInt8, weight: UInt32)] = [
        0x2018: (0x27, 2), 0x2019: (0x27, 3), 0x201A: (0x27, 4), 0x201B: (0x27, 5),
        0x201C: (0x22, 2), 0x201D: (0x22, 3), 0x201E: (0x22, 4), 0x201F: (0x22, 5),
    ]

    /// The characters ICU gives a place of their own between two ASCII
    /// characters, measured with Node (ICU 78).
    ///
    /// The letters: every letter of Latin-1 Supplement, Latin Extended-A and
    /// -B, IPA Extensions, Spacing Modifier Letters and Latin Extended
    /// Additional that is not a plain letter with accents and is in no table
    /// above, with its capital or small form from a later block. The signs:
    /// every sign of Latin-1 Supplement, Spacing Modifier Letters (fifteen of
    /// its letters are signs to ICU: ʹ ˆ ˈ ː) and General Punctuation that is
    /// in no table above.
    ///
    /// Each row is the ASCII character they follow, then the characters in
    /// ICU's order, a space between two places. Two characters with no space
    /// between share a place and differ at the third level: a small letter
    /// and its capital, the hyphen and the hyphen that does not break. A
    /// character that looks like an ASCII one is spelled by its number.
    private static let placedOrder: [(after: Character, characters: String)] = [
        (" ", "‾"),
        ("_", "‗"),
        // Hyphen and non-breaking hyphen, figure dash, en dash, em dash, horizontal bar, swung dash.
        ("-", "\u{2010}\u{2011} \u{2012} \u{2013} \u{2014} \u{2015} \u{2053}"),
        (";", "⁏"),
        ("!", "¡"),
        ("?", "¿ ‽"),
        (".", "· ⁕ ⁖ ⁘ ⁙ ⁚ ⁛ ⁜ ⁝ ⁞"),
        ("'", "‹ ›"),
        ("\"", "« »"),
        ("}", "⁅ ⁆ ‖ § ¶ ⁋"),
        ("*", "⁎ ⁑"),
        ("&", "⁊"),
        // By number: the hyphenation point and the hyphen bullet (U+2027, U+2043), the prime and the reversed prime (U+2032, U+2035).
        ("%", "‰ ‱ † ‡ • ‣ \u{2027} \u{2043} ⁌ ⁍ \u{2032} \u{2035} ‸ ※ ‿ ⁔ ⁀ ⁐ ⁁ ⁂"),
        ("`", "´ ˜"),
        // The spacing accents, then what is left of Spacing Modifier Letters
        // in code point order (signs to ICU, letters or not: ʹ ˆ ˈ ˗), then
        // the degree, copyright and registered signs.
        ("^", "¯ ˘ ˙ ¨ ˚ ˝ ¸ ˛ " + run(0x2B9...0x2BA, 0x2C2...0x2CF, 0x2D2...0x2D7, 0x2DE...0x2DF, 0x2E5...0x2ED, 0x2EF...0x2FF) + " ° © ®"),
        ("+", "± ÷ ×"),
        (">", "¬"),
        ("|", "¦"),
        // The commercial minus, the fraction slash, the two length marks of
        // Spacing Modifier Letters, the currency sign and the cent.
        ("~", "⁒ \u{2044} \u{2D0} \u{2D1} ¤ ¢"),
        ("a", "ⱥȺ ɐⱯ ɑⱭ ɒⱰ"),
        ("b", "ʙ ƀɃ ɓƁ ƃƂ"),
        ("c", "ȼȻ ƈƇ ɕ"),
        ("d", "ɖƉ ɗƊ ƌƋ ȡ ẟ"),
        ("e", "ɇɆ ǝƎ əƏ ɛƐ ɘ ɚ ɜꞫ ɝ ɞ ʚ ɤꟋ"),
        ("f", "ƒƑ"),
        ("g", "ɡꞬ ɢ ǥǤ ɠƓ ʛ ɣƔ ƣƢ"),
        // By number: the ʻokina and the reversed comma (U+02BB, U+02BD).
        ("h", "ʜ ƕǶ ɦꞪ ɧ \u{2BB} \u{2BD}"),
        ("i", "ı ɪꞮ ɨƗ ɩƖ"),
        ("j", "ȷ ɉɈ ʝꞲ ɟ ʄ"),
        ("k", "ƙƘ ʞꞰ"),
        ("l", "ʟ ƚȽ ɫⱢ ɬꞭ ɭ ȴ ɮ ƛꟜ ʎ"),
        ("m", "ɱⱮ"),
        ("n", "ɴ ɲƝ ƞȠ ɳ ȵ ŋŊ"),
        ("o", "ɶ ɔƆ ɵƟ ɷ ȣȢ"),
        ("p", "ƥƤ ɸ"),
        ("q", "ʠ ɋɊ ĸ"),
        ("r", "ʀƦ ɍɌ ɹ ɺ ɻ ɼ ɽⱤ ɾ ɿ ʁ"),
        ("s", "ʂꟅ ȿⱾ ẜ ẝ ʃƩ ƪ ʅ ʆ"),
        ("t", "ŧŦ ⱦȾ ƫ ƭƬ ʈƮ ȶ ʇꞱ"),
        ("u", "ʉɄ ɥꞍ ʮ ʯ ɯƜ ɰ ʊƱ"),
        ("v", "ʋƲ ỽỼ ʌɅ"),
        ("w", "ʍ"),
        ("y", "ʏ ɏɎ ƴƳ ỿỾ ȝȜ"),
        // By number: the modifier glottal stop, apostrophe, double
        // apostrophe and right half ring (U+02C0, U+02BC, U+02EE, U+02BE);
        // the left half ring and the reversed glottal stop (U+02BF, U+02C1);
        // the four clicks (U+01C0 to U+01C3).
        ("z", "ƶƵ ȥȤ ʐ ʑ ɀⱿ ʒƷ ƹƸ ƺ ʓ þÞ ƿǷ ƻ ƨƧ ƽƼ ƅƄ ʔ ɂɁ \u{2C0} \u{2BC} \u{2EE} \u{2BE} ʕ \u{2BF} \u{2C1} ʡ ʢ ʖ"
            + " \u{1C0} \u{1C1} \u{1C2} \u{1C3} ʗ ʘ ʬ ʭ"),
    ]

    /// The characters of some code point ranges, a space between each two.
    private static func run(_ ranges: ClosedRange<UInt32>...) -> String {
        ranges.joined().compactMap { Unicode.Scalar($0).map(String.init) }.joined(separator: " ")
    }

    /// `placedOrder` by code point: the place after an ASCII character,
    /// counted from 1, and whether this is the second character of its
    /// place. (A character no table places follows its group's last ASCII
    /// character with its code point for a count, which is more than any
    /// count here.)
    private static let placed: [UInt32: (primary: UInt64, second: Bool)] = {
        var table: [UInt32: (primary: UInt64, second: Bool)] = [:]
        for row in placedOrder {
            let gap = UInt64(asciiSlot[Int(row.after.asciiValue ?? 0)] + 1) << 32
            for (index, place) in row.characters.split(separator: " ").enumerated() {
                for (position, scalar) in place.unicodeScalars.enumerated() {
                    table[scalar.value] = (gap | UInt64(index + 1), position > 0)
                }
            }
        }
        return table
    }()
}
