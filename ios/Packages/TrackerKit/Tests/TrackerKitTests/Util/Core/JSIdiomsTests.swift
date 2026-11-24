import Foundation
import Testing
@testable import TrackerKit

/// The JS idioms of `Util/Core/JSIdioms.swift`, `JSStringMap` and the two
/// readers of an Invalid Date in `JSCalendar` (00 A6). Each expectation is
/// what Node 22 answers for the JS written beside it.
@Suite struct JSIdiomsTests {
    private static let london = JSCoreFixture.london

    /// A double bit for bit, so -0 counts; every NaN is one NaN.
    private static func bits(_ x: Double) -> String {
        x.isNaN ? "NaN" : String(x.bitPattern, radix: 16)
    }

    // MARK: - `||`

    /// `Number(x) || 0` of a number already read.
    @Test func numberOrZeroOfANumber() {
        let none: Double? = nil
        #expect(Self.bits(jsNumberOrZero(none)) == Self.bits(0))
        #expect(Self.bits(jsNumberOrZero(Double.nan)) == Self.bits(0))
        // -0 is falsy: the answer is the 0 on the right, +0.
        #expect(Self.bits(jsNumberOrZero(-0.0)) == Self.bits(0))
        #expect(jsNumberOrZero(5.0) == 5)
        #expect(jsNumberOrZero(-2.5) == -2.5)
        #expect(jsNumberOrZero(Double.infinity) == .infinity)
        #expect(jsNumberOrZero(-Double.infinity) == -.infinity)
    }

    /// `Number(x) || 0` of a record's value.
    @Test func numberOrZeroOfAValue() {
        let missing: JSONValue? = nil
        #expect(jsNumberOrZero(missing) == 0)
        let rows: [(JSONValue, Double)] = [
            (.null, 0), (.string("5"), 5), (.bool(true), 1), (.bool(false), 0), (.string("x"), 0), (.array([]), 0),
            (.array([.int(7)]), 7), (.array([.int(1), .int(2)]), 0), (.object([:]), 0), (.string(" 12 "), 12),
            (.string("Infinity"), .infinity), (.int(5), 5), (.double(-0.0), 0), (.double(.nan), 0), (.string(""), 0),
        ]
        for (value, want) in rows {
            #expect(Self.bits(jsNumberOrZero(value)) == Self.bits(want), "\(value)")
        }
    }

    /// `x || 1`.
    @Test func numberOrOne() {
        #expect(jsNumberOrOne(0) == 1)
        #expect(jsNumberOrOne(-0.0) == 1)
        #expect(jsNumberOrOne(.nan) == 1)
        #expect(jsNumberOrOne(3) == 3)
        #expect(jsNumberOrOne(-2) == -2)
        #expect(jsNumberOrOne(.infinity) == .infinity)
    }

    /// `x ? String(x) : null`.
    @Test func truthyText() {
        let missing: JSONValue? = nil
        #expect(jsTruthyText(missing) == nil)
        for falsy: JSONValue in [.null, .string(""), .int(0), .double(-0.0), .bool(false), .double(.nan)] {
            #expect(jsTruthyText(falsy) == nil, "\(falsy)")
        }
        #expect(jsTruthyText(.string("a")) == "a")
        #expect(jsTruthyText(.int(5)) == "5")
        #expect(jsTruthyText(.double(1.5)) == "1.5")
        #expect(jsTruthyText(.bool(true)) == "true")
        // An empty list is truthy, and its text is empty.
        #expect(jsTruthyText(.array([])) == "")
        #expect(jsTruthyText(.object([:])) == "[object Object]")
    }

    // MARK: - Comparisons

    /// `a >= b` and `a > b` on strings: by UTF-16 code unit.
    @Test func stringsCompareByCodeUnit() {
        // (a, b, a >= b, a > b)
        let rows: [(String, String, Bool, Bool)] = [
            ("b", "a", true, true), ("a", "a", true, false), ("a", "b", false, false), ("10", "9", false, false),
            ("", "", true, false), ("2026-10-18", "NaN-NaN-NaN", false, false), ("undefined", "2026-10-18", true, true),
            // U+FF5E against U+1F600: the emoji is two surrogates, which sort below U+FF5E, though its
            // code point (and its UTF-8) is the greater.
            ("\u{FF5E}", "\u{1F600}", true, true),
            // A composed and a decomposed e-acute are one `String` to Swift, and two to JS.
            ("\u{E9}", "e\u{301}", true, true), ("e\u{301}", "\u{E9}", false, false),
        ]
        for (a, b, atLeast, after) in rows {
            #expect(jsTextAtLeast(a, b) == atLeast, "\(a.unicodeScalars.map(\.value)) >= \(b.unicodeScalars.map(\.value))")
            #expect(jsTextAfter(a, b) == after, "\(a.unicodeScalars.map(\.value)) > \(b.unicodeScalars.map(\.value))")
        }
    }

    /// `a <= b` and `a >= b` on a record's values.
    @Test func valuesCompareAsJSComparesThem() {
        // (a, b, a <= b, a >= b)
        let rows: [(JSONValue, JSONValue, Bool, Bool)] = [
            (.int(5), .int(3), false, true),
            // Two strings by code unit; a string against a number as numbers.
            (.string("10"), .string("9"), true, false), (.string("10"), .int(9), false, true),
            (.null, .int(0), true, true), (.null, .null, true, true), (.string("abc"), .int(1), false, false),
            (.string(""), .int(0), true, true), (.bool(true), .int(1), true, true),
            // A list is the string its `String` spells: against a number a number, against a string a string.
            (.array([.int(5)]), .int(5), true, true), (.array([.int(10)]), .string("9"), true, false),
            (.object([:]), .object([:]), true, true), (.double(.nan), .double(.nan), false, false),
            (.double(1.5), .int(2), true, false),
        ]
        for (a, b, atMost, atLeast) in rows {
            let order = jsOrder(a, b)
            #expect(order.atMost == atMost, "\(a) <= \(b)")
            #expect(order.atLeast == atLeast, "\(a) >= \(b)")
        }
    }

    /// `a === b` on a record's values.
    @Test func strictEquality() {
        let missing: JSONValue? = nil
        #expect(jsStrictEquals(missing, missing))
        #expect(jsStrictEquals(.null, .null))
        #expect(!jsStrictEquals(missing, .null))
        #expect(jsStrictEquals(.int(1), .double(1)))
        #expect(jsStrictEquals(.int(0), .double(-0.0)))
        #expect(!jsStrictEquals(.int(1), .string("1")))
        #expect(jsStrictEquals(.string("a"), .string("a")))
        #expect(!jsStrictEquals(.string("\u{E9}"), .string("e\u{301}")))
        #expect(jsStrictEquals(.bool(true), .bool(true)))
        #expect(!jsStrictEquals(.bool(true), .int(1)))
        #expect(!jsStrictEquals(.double(.nan), .double(.nan)))
        // Two lists or two objects read from records are never the same one.
        #expect(!jsStrictEquals(.array([]), .array([])))
        #expect(!jsStrictEquals(.object([:]), .object([:])))
    }

    // MARK: - A JS number in a Swift value

    @Test func anIntThatCannotTrap() {
        #expect(jsInt(saturating: .nan) == 0)
        #expect(jsInt(saturating: .infinity) == .max)
        #expect(jsInt(saturating: -.infinity) == .min)
        #expect(jsInt(saturating: 1e30) == .max)
        #expect(jsInt(saturating: -1e30) == .min)
        #expect(jsInt(saturating: 0x1p63) == .max)
        #expect(jsInt(saturating: -0x1p63) == .min)
        // The doubles next to 2^63 on either side of each end.
        #expect(jsInt(saturating: (0x1p63).nextDown) == 9_223_372_036_854_774_784)
        #expect(jsInt(saturating: (-0x1p63).nextUp) == -9_223_372_036_854_774_784)
        #expect(jsInt(saturating: (-0x1p63).nextDown) == .min)
        // Cut toward zero, as `Int(_:)` cuts.
        #expect(jsInt(saturating: 2.9) == 2)
        #expect(jsInt(saturating: -2.9) == -2)
        #expect(jsInt(saturating: 0.5) == 0)
        #expect(jsInt(saturating: -0.0) == 0)
        #expect(jsInt(saturating: 42) == 42)
    }

    @Test func figuresAreEqualToThemselves() {
        let none: Double? = nil
        #expect(FigureEquality.same(none, none))
        #expect(FigureEquality.same(.nan, .nan))
        #expect(FigureEquality.same(.nan, -Double(nan: 9, signaling: false)))
        #expect(FigureEquality.same(0, -0.0))
        #expect(FigureEquality.same(1.5, 1.5))
        #expect(FigureEquality.same(.infinity, .infinity))
        #expect(!FigureEquality.same(none, 0))
        #expect(!FigureEquality.same(0, none))
        #expect(!FigureEquality.same(1, 2))
        #expect(!FigureEquality.same(.nan, 1))
        #expect(!FigureEquality.same(.infinity, -.infinity))

        func hash(_ x: Double?) -> Int {
            var hasher = Hasher()
            FigureEquality.hash(x, into: &hasher)
            return hasher.finalize()
        }
        // What is the same hashes the same.
        #expect(hash(.nan) == hash(-Double(nan: 9, signaling: false)))
        #expect(hash(0) == hash(-0.0))
        #expect(hash(none) == hash(none))
        // And nil, NaN and a number are told apart.
        #expect(Set([hash(none), hash(.nan), hash(0), hash(1)]).count == 4)
    }

    // MARK: - JSStringMap

    /// `new Map()` with `set('é', 1)`, `set('é', 2)`, `set('b', 3)`,
    /// `set('é', 4)`: `[['é', 4], ['é', 2], ['b', 3]]`.
    @Test func aMapKeepsItsOrderAndTellsKeysApartByCodeUnit() {
        var map = JSStringMap<Int>()
        #expect(map.count == 0)
        #expect(map["b"] == nil)
        map.set("\u{E9}", 1)
        map.set("e\u{301}", 2)
        map.set("b", 3)
        map.set("\u{E9}", 4)
        // Swift calls the two spellings one string.
        #expect("\u{E9}" == "e\u{301}")
        #expect(map.count == 3)
        #expect(map.keys.map { Array($0.unicodeScalars) } == [["\u{E9}"], ["e", "\u{301}"], ["b"]])
        #expect(map.values == [4, 2, 3])
        #expect(map["\u{E9}"] == 4)
        #expect(map["e\u{301}"] == 2)
        #expect(map["a"] == nil)

        // `update` starts a new key from its default and changes an old one in place.
        map.update("b", default: 100) { $0 += 1 }
        map.update("c", default: 100) { $0 += 1 }
        #expect(map.values == [4, 2, 4, 101])
        #expect(map.keys.last == "c")
        #expect(map.count == 4)
    }

    /// `[...new Set(['b', null, 'é', '', 'b', 'é', undefined, 'é'].filter(Boolean))]`
    /// with the second é decomposed: `['b', 'é', 'é']`, each spelling once,
    /// in the order it first came.
    @Test func uniqueTextsAreASetOfWhatIsTruthy() {
        let composed = "\u{E9}", decomposed = "e\u{301}"
        let got = jsUniqueTexts(["b", nil, composed, "", "b", decomposed, nil, composed])
        #expect(got.map { Array($0.unicodeScalars) } == [["b"], ["\u{E9}"], ["e", "\u{301}"]])
        #expect(jsUniqueTexts([nil, ""]).isEmpty)
        let none: [String?] = []
        #expect(jsUniqueTexts(none).isEmpty)
        #expect(CheckinText.uniqueStrings(["b", composed, "", "b", decomposed]).map { Array($0.unicodeScalars) }
            == [["b"], ["\u{E9}"], ["e", "\u{301}"]])
    }

    // MARK: - An Invalid Date

    /// `x.setDate(…)` on `new Date(2026, 9, 18, 20, 20, 5, 7)` in London.
    @Test func setDateThatCanLeaveNoDate() {
        let cal = Self.london
        let start = cal.make(2026, 9, 18, 20, 20, 5, 7)
        func set(_ day: (Double) -> Double) -> String {
            cal.settingDayOrInvalid(of: start, day).map(ISOTime.string) ?? "invalid"
        }
        // The wall time is kept (20:20:05.007 BST).
        #expect(set { $0 - 7 + 1 } == "2026-10-12T19:20:05.007Z")
        // A day that is no whole number is cut toward zero: 17.5 is the 17th, -0.5 is day 0.
        #expect(set { $0 - 0.5 } == "2026-10-17T19:20:05.007Z")
        #expect(set { $0 - 1.5 } == "2026-10-16T19:20:05.007Z")
        #expect(set { _ in -0.5 } == "2026-09-30T19:20:05.007Z")
        // Where the JS is left with an Invalid Date.
        #expect(set { _ in .nan } == "invalid")
        #expect(set { _ in .infinity } == "invalid")
        #expect(set { _ in -.infinity } == "invalid")
        #expect(set { $0 - 1e20 } == "invalid")
        #expect(set { $0 + 1e8 } == "invalid")
        // `addingDays` stops at the last Date there is instead.
        #expect(JSCoreFixture.ms(cal.addingDays(100_000_000, to: start)) == 8_640_000_000_000_000)
    }

    @Test func theKeyOfAnInvalidDate() {
        let cal = Self.london
        #expect(JSCalendar.invalidDayKey == "NaN-NaN-NaN")
        #expect(cal.dayKeyOrInvalid(nil) == "NaN-NaN-NaN")
        #expect(cal.dayKeyOrInvalid(cal.make(2026, 9, 18, 23, 59)) == "2026-10-18")
        #expect(cal.dayKeyOrInvalid(cal.settingDayOrInvalid(of: cal.make(2026, 9, 18)) { $0 - .infinity }) == "NaN-NaN-NaN")
        #expect(cal.dayKeyOrInvalid(cal.settingDayOrInvalid(of: cal.make(2026, 9, 18)) { $0 - 7 + 1 }) == "2026-10-12")
    }
}
