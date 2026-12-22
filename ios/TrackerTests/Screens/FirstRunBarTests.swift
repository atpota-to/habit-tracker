// First run's top row on a phone: where the sync words stand
// (docs/ios/port/11-screens-home-checkin.md §9; `useSyncFit.js`).

import CoreGraphics
import Testing

@testable import Tracker

@Suite struct FirstRunBarTests {
    private let start = CGSize(width: 130, height: 34), end = CGSize(width: 110, height: 44)

    private func frames(_ sync: CGSize, width: CGFloat) -> [CGRect] { FirstRunBarLayout.frames([start, sync, end], in: width) }

    @Test func wordsThatFitStandBeforeTheCount() {
        let sync = CGSize(width: 81, height: 32), at = frames(sync, width: 361)
        #expect(at[0] == CGRect(x: 0, y: 5, width: 130, height: 34))
        #expect(at[1] == CGRect(x: 361 - 110 - 8 - 81, y: 6, width: 81, height: 32))
        #expect(at[2] == CGRect(x: 251, y: 0, width: 110, height: 44))
        // To the point: 130 + 8 + 105 + 8 + 110.
        #expect(frames(CGSize(width: 105, height: 32), width: 361)[1].minY == 6)
        #expect(frames(CGSize(width: 105.5, height: 32), width: 361)[1].minY == 48)
    }

    @Test func wordsThatDoNotTakeALineUnderTheRow() {
        let at = frames(CGSize(width: 240, height: 32), width: 361)
        #expect(at[1] == CGRect(x: 14, y: 48, width: 240, height: 32))
        #expect(at[0].midY == 22 && at[2].midY == 22, "the row stays as it was")
        // Longer than the page: they wrap within it.
        #expect(frames(CGSize(width: 900, height: 32), width: 361)[1].width == 333)
    }

    @Test func noWordsTakeNoRoom() {
        #expect(frames(.zero, width: 200).map(\.maxY).max() == 44)
    }
}
