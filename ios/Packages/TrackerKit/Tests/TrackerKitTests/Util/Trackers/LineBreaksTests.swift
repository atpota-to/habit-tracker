// `LineBreaks` (docs/ios/port/12-screens-trackers.md §7.5, §7.11, §13; 00
// C-201): 12's rows, and Node 22's answers from the two one-line helpers of
// `src/screens/tracker/MetricTiles.jsx` and `History.jsx` run as they are.

import Foundation
import Testing
@testable import TrackerKit

struct LineBreaksTests {
    @Test(arguments: [
        ("All time · at least 10 km", "All time · at least 10\u{A0}km"),
        ("Target 20 km", "Target 20\u{A0}km"),
        ("All time", "All\u{A0}time"),
        ("", ""),
        ("10", "10"),
        ("At least 10", "At least\u{A0}10"),
        (" km", "\u{A0}km"),
        ("10  km", "10 \u{A0}km"),          // only the last space
        ("10 km ", "10 km "),               // nothing after the last space
        ("a 10\tkm", "a 10\tkm"),           // a tab isn't a space
        ("a 10\u{A0}km", "a 10\u{A0}km"),   // already kept
        ("a\n10 km", "a\n10\u{A0}km"),
        ("dormi 7 h 30", "dormi 7 h\u{A0}30"),
    ])
    func keepUnit(_ text: String, _ expected: String) {
        #expect(LineBreaks.keepUnit(text) == expected)
    }

    @Test func keepUnitPassesNothingThrough() {
        #expect(LineBreaks.keepUnit(nil) == nil)
    }

    @Test(arguments: [
        ("10.2 km · 52:10 · 5:07 /km", "10.2\u{A0}km · 52:10 · 5:07\u{A0}/km"),
        ("10.2 km", "10.2\u{A0}km"),
        ("", ""),
        ("52:10", "52:10"),
        ("a · b", "a · b"),
        (" · ", " · "),
        ("a ·b c", "a\u{A0}·b\u{A0}c"),                     // not a separator
        ("a · · b", "a · ·\u{A0}b"),                        // the first match takes the shared space
        ("a  ·  b", "a\u{A0} · \u{A0}b"),
    ])
    func keepParts(_ text: String, _ expected: String) {
        #expect(LineBreaks.keepParts(text) == expected)
    }
}
