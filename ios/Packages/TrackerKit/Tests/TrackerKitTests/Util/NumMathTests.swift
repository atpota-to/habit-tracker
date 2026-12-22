// NumMath: `src/utils/num.js` (docs/ios/port/04-utils-core.md §2.12.4, §3.3,
// vectors §5.12). The rows marked Node were computed by Node 22 from the web
// module as it is (K2.1's differential run). `initials` slices UTF-16 code
// units as the JS does, so its results are compared code unit by code unit
// (Swift's `==` would take "É" for "E\u{301}").

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NumMathTests {
    @Test func clampRows() {
        #expect(NumMath.clamp(5, 0, 10) == 5)
        #expect(NumMath.clamp(-1, 0, 10) == 0)
        #expect(NumMath.clamp(11, 0, 10) == 10)
        // Typed: Darwin's Foundation declares more `==` overloads than Linux's.
        let clamped: Double = NumMath.clamp(2.5, 0.0, 1.0)
        #expect(clamped == 1)
        #expect(NumMath.clamp(Double.nan, 0, 10).isNaN)
    }

    @Test func snapToStepRows() {
        #expect(NumMath.snapToStep(13, step: 5, min: 0, max: 100) == 15)
        #expect(NumMath.snapToStep(0.123, step: 0.01, min: 0, max: 1) == 0.12)
        #expect(NumMath.snapToStep(150, step: 10, min: 0, max: 100) == 100)
        #expect(NumMath.snapToStep(-3, step: 2, min: 0, max: 9) == 0)
        #expect(NumMath.snapToStep(42) == 42)
    }

    /// Node: `Math.round` ties toward +∞; a step of 0 or NaN is 1; under a
    /// whole step `toFixed(6)` takes the float drift away.
    @Test func snapToStepAsTheJSRounds() {
        let rows: [(Double, Double, Double)] = [
            (-2.5, 1, -2), (2.5, 1, 3), (0.125, 0.25, 0.25), (0.3, 0.1, 0.3), (0.7, 0.1, 0.7), (7.777, 0.01, 7.78),
            (1.005, 0.01, 1), (5, 0, 5), (5, .nan, 5), (13, -5, 10), (-0.5, 1, 0), (0.123, 1e-7, 0.123),
            (1.0 / 3, 1.0 / 3, 0.333333),
        ]
        for (raw, step, want) in rows {
            #expect(NumMath.snapToStep(raw, step: step, min: -10, max: 10) == want, "snapToStep(\(raw), \(step))")
        }
    }

    @Test func ratioPctRows() {
        #expect(NumMath.ratio(5, 0, 10) == 0.5)
        #expect(NumMath.pct(5, 0, 10) == 50)
        #expect(NumMath.pctStr(5, 0, 10) == "50%")
        #expect(NumMath.ratio(5, 5, 5) == 0)
        #expect(NumMath.pctStr(20, 0, 10) == "100%")
        #expect(NumMath.ratio(-5, 0, 10) == 0)
        #expect(NumMath.ratio(5, 0, .infinity) == 0)
        // Node
        let rows: [(Double, Double, Double, String)] = [
            (1, 0, 3, "33.33%"), (2, 0, 3, "66.67%"), (.nan, 0, 1, "NaN%"), (0.12345, 0, 1, "12.35%"),
            (0.123456, 0, 1, "12.35%"), (-1, 0, 1, "0%"),
        ]
        for (v, lo, hi, want) in rows {
            #expect(NumMath.pctStr(v, lo, hi) == want, "pctStr(\(v), \(lo), \(hi))")
        }
    }

    @Test func initialsRows() {
        let rows: [(String?, String)] = [
            ("", "?"), ("mira", "MI"), ("Mira Okafor", "MO"), ("@jonas.berg", "JB"), ("a-b-c", "AB"), (nil, "?"),
            ("  ", "?"), ("jonas_berg", "JB"),
        ]
        for (name, want) in rows {
            #expect(NumMath.initials(name) == want, "initials(\(name ?? "nil"))")
        }
    }

    /// Node: JS `toUpperCase` (one letter can become two), JS whitespace,
    /// one leading `@` by code unit, and a combining mark as its own unit.
    @Test func initialsAsTheJSSlices() {
        let rows: [(String, String)] = [
            ("\u{DF}", "SS"), ("\u{DF}x", "SSX"), ("stra\u{DF}e weg", "SW"), ("\u{FB01}sh", "FIS"),
            ("\u{1C6}emal", "\u{1C4}E"), ("\u{E9}mile", "\u{C9}M"), ("e\u{301}mile", "E\u{301}"),
            ("a \u{301}b", "A\u{301}"), ("@\u{301}x", "\u{301}X"), ("@@x", "@X"), ("@", "?"), ("..", "?"),
            ("a\u{A0}b", "AB"), ("a\u{85}b", "A\u{85}"), ("a\u{200B}b", "A\u{200B}"), ("a\u{FEFF}b", "AB"),
            ("\u{131}", "I"), ("\u{130}", "\u{130}"), ("\u{1F600}", "\u{1F600}"), ("ab\u{1F600}", "AB"),
            ("\u{65E5}\u{672C} \u{8A9E}", "\u{65E5}\u{8A9E}"), ("\u{D6}d\u{F6}n", "\u{D6}D"),
            ("anne-marie smith", "AM"), ("\u{1C5} x", "\u{1C4}X"), ("\u{345}x", "\u{399}X"),
            ("\u{390}", "\u{399}\u{308}\u{301}"),
        ]
        for (name, want) in rows {
            let got = NumMath.initials(name)
            #expect(Array(got.utf16) == Array(want.utf16), "initials(\(name.unicodeScalars.map { String($0.value, radix: 16) }))")
        }
    }

    /// Where the JS cuts an astral character in half, the lone surrogate (which
    /// a Swift string can't hold) is dropped (06 §2.0.1): the JS gives
    /// `"X\u{D83D}"` and `"\u{D83D}O"`.
    @Test func initialsDropALoneSurrogate() {
        #expect(Array(NumMath.initials("x\u{1F600}").utf16) == Array("X".utf16))
        #expect(Array(NumMath.initials("\u{1F600} Okafor").utf16) == Array("O".utf16))
    }
}
