// A finger on a toast (docs/ios/port/11-screens-home-checkin.md §2.10, "Pushed
// away"). What counts as a drag is TrackerKit's `ToastSwipe`, with its tests.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

struct ToastDragTests {
    private let undo = CGRect(x: 250, y: 700, width: 70, height: 44)
    private let words = CGPoint(x: 60, y: 720), onUndo = CGPoint(x: 280, y: 720)

    private func dragged(from start: CGPoint, _ moves: [CGSize], top: Bool = false) -> ToastDrag {
        var drag = ToastDrag()
        for move in moves { drag.move(from: start, by: move, controls: [undo], top: top) }
        return drag
    }

    @Test func itFollowsTheWayItFirstWent() {
        #expect(dragged(from: words, [CGSize(width: 5, height: 2)]).offset == .init())
        // Down, and the finger wandering sideways after.
        let drag = dragged(from: words, [CGSize(width: 2, height: 9), CGSize(width: 40, height: 30)])
        #expect(drag.offset == .init(dy: 30) && !drag.takesPress())
    }

    /// A finger that shifts as it presses Undo is pressing it, wherever the
    /// toast's buttons have gone since.
    @Test func aPressOnAButtonStaysOne() {
        var drag = dragged(from: onUndo, [CGSize(width: 9, height: 8)])
        #expect(drag.offset == .init() && drag.takesPress())
        #expect(!drag.end(after: 0.1, top: false) && drag.takesPress())
        #expect(dragged(from: onUndo, [CGSize(width: 9, height: 8), CGSize(width: 20, height: 8)]).offset == .init(dx: 20))
    }

    @Test func letGoItGoesOrSettlesBack() {
        let now = ContinuousClock.now
        var far = dragged(from: words, [CGSize(width: -60, height: 0)])
        #expect(far.end(after: 2, top: false, now: now) && far.offset == .init(dx: -60))
        var short = dragged(from: words, [CGSize(width: 30, height: 0)])
        #expect(!short.end(after: 2, top: false, now: now) && short.offset == .init())
        // The button it was over isn't pressed as it lets go, and is after.
        #expect(!short.takesPress(now: now) && short.takesPress(now: now + .seconds(1)))
        // Taken away by the system, however far it had come.
        var taken = dragged(from: words, [CGSize(width: 0, height: -90)], top: true)
        #expect(!taken.end(after: nil, top: true) && taken.offset == .init())
    }
}
