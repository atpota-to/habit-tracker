// `ScrollEdgeState` (docs/ios/port/10-design-system.md §6.5, §13): the
// groups "box", "bounce" and "foot", Node 22's readings of
// `src/ui/scrollEdges.js` at `7ad3c23` run on fake elements. "bounce" holds
// the position to the scroll range first; where the web's own reading (its
// `abs`) differs, the row says so.

import Foundation
import Testing
@testable import TrackerKit

struct ScrollEdgeStateTests {
    private static let neither = ScrollEdgeState.none
    private static let start = ScrollEdgeState(moreStart: true, moreEnd: false)
    private static let end = ScrollEdgeState(moreStart: false, moreEnd: true)
    private static let both = ScrollEdgeState(moreStart: true, moreEnd: true)

    @Test(arguments: [
        // a box 400 long over 600 of content
        (0, 600, 400, end), (1, 600, 400, end),
        (1.5, 600, 400, both), (100, 600, 400, both), (198, 600, 400, both),
        (199, 600, 400, start), (199.5, 600, 400, start), (200, 600, 400, start),
        // content that fits, or nearly
        (0, 400, 400, neither), (0, 401, 400, neither),
        (0, 401.5, 400, end), (0, 402, 400, end),
        // sideways, 1000 over 300
        (0, 1000, 300, end), (150, 1000, 300, both), (699, 1000, 300, start), (700, 1000, 300, start),
    ] as [(Double, Double, Double, ScrollEdgeState)])
    func box(_ position: Double, _ content: Double, _ viewport: Double, _ expected: ScrollEdgeState) {
        #expect(ScrollEdgeState.box(position: position, contentLength: content, viewportLength: viewport) == expected)
    }

    @Test(arguments: [
        (-1.5, 600, 400, end),      // the web: both
        (-30, 600, 400, end),       // the web: both
        (200.5, 600, 400, start), (230, 600, 400, start),
        (-20, 400, 400, neither),   // the web: start only
        (20, 400, 400, neither),    // the web: start only
        (-150, 1000, 300, end),     // the web: both
        (750, 1000, 300, start),
    ] as [(Double, Double, Double, ScrollEdgeState)])
    func bounce(_ position: Double, _ content: Double, _ viewport: Double, _ expected: ScrollEdgeState) {
        #expect(ScrollEdgeState.box(position: position, contentLength: content, viewportLength: viewport) == expected)
    }

    /// Content shorter than its box has nowhere to go.
    @Test func contentShorterThanTheBox() {
        for position in [-20.0, 0, 20] {
            #expect(ScrollEdgeState.box(position: position, contentLength: 100, viewportLength: 400) == .init(moreStart: false, moreEnd: false))
        }
    }

    @Test(arguments: [
        (700, 0, 700, 0, false), (701, 0, 700, 1, false), (701.5, 0, 700, 1.5, true),
        (716, 0, 700, 16, true), (717, 0, 700, 17, true), (900, 0, 700, 200, true),
        (740, 24, 700, 16, true), (740, 40, 700, 0, false), (740, 23, 700, 17, true),
        (650, 0, 700, -50, false),
    ] as [(Double, Double, Double, Double, Bool)])
    func foot(_ contentEnd: Double, _ endPadding: Double, _ barTop: Double, _ hidden: Double, _ over: Bool) {
        let h = ScrollEdgeState.footHidden(contentEnd: contentEnd, endPadding: endPadding, barTop: barTop)
        #expect(h == hidden)
        #expect(ScrollEdgeState.footOver(hidden: h) == over)
    }

    @Test func slack() {
        #expect(ScrollEdgeState.slack == 1)
    }
}
