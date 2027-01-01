// What `scripts/check-shell.mjs` asserts of `utils/toastSwipe.js`, in points
// and seconds.

import Testing
@testable import TrackerKit

@Suite struct ToastSwipeTests {
    @Test func aTouchIsADragOnceItHasTravelled() {
        #expect(ToastSwipe.axis(0, 0) == nil && ToastSwipe.axis(5, 5) == nil)
        #expect(ToastSwipe.axis(8, 0) == .x && ToastSwipe.axis(-8, 0) == .x)
        #expect(ToastSwipe.axis(0, 8) == .y && ToastSwipe.axis(3, -12) == .y)
        #expect(ToastSwipe.axis(7, 6) == .x && ToastSwipe.axis(6, 7) == .y)
        #expect(ToastSwipe.axis(7.9, 0) == nil)
    }

    /// A finger that shifts as it presses Undo is still pressing it.
    @Test func onAControlItIsAPressForTwiceAsFar() {
        for (dx, dy) in [(7.0, 6.0), (10, 8), (3, 12), (-9, 4), (15.9, 0)] { #expect(ToastSwipe.axis(dx, dy, onControl: true) == nil) }
        #expect(ToastSwipe.axis(16, 0, onControl: true) == .x && ToastSwipe.axis(0, 16, onControl: true) == .y)
        #expect(ToastSwipe.pressSlop >= 2 * ToastSwipe.swipeSlop)
        #expect(ToastSwipe.pressSlop < ToastSwipe.swipeAway && ToastSwipe.pressSlop <= ToastSwipe.flickFrom)
    }

    @Test func itFollowsTowardItsEdgeAndResistsTheOtherWay() {
        typealias Offset = ToastSwipe.Offset
        #expect(ToastSwipe.offset(.x, 30, 9) == Offset(dx: 30) && ToastSwipe.offset(.x, -30, 9, top: true) == Offset(dx: -30))
        #expect(ToastSwipe.offset(.y, 4, 30) == Offset(dy: 30) && ToastSwipe.offset(.y, 4, -30) == Offset(dy: -30 * 0.2))
        #expect(ToastSwipe.offset(.y, 4, -30, top: true) == Offset(dy: -30))
        #expect(ToastSwipe.offset(.y, 4, 30, top: true) == Offset(dy: 30 * 0.2))
        #expect(ToastSwipe.far(.x, Offset(dx: -30)) == 30 && ToastSwipe.far(.y, Offset(dy: 30)) == 30)
        #expect(ToastSwipe.far(.y, Offset(dy: -30), top: true) == 30 && ToastSwipe.far(.y, Offset(dy: -6)) < 0)
    }

    @Test func lettingGoSendsItAwayOrItSettlesBack() {
        func goes(_ axis: ToastSwipe.Axis, _ by: Double, top: Bool = false, in seconds: Double) -> Bool {
            ToastSwipe.sendsAway(axis, axis == .x ? .init(dx: by) : .init(dy: by), top: top, seconds: seconds)
        }
        #expect(goes(.x, 49, in: 2) && goes(.x, -49, in: 2) && goes(.y, 49, in: 2) && goes(.y, -49, top: true, in: 2))
        #expect(!goes(.x, 48, in: 2) && !goes(.x, 30, in: 2))
        // 30 points in 65 ms is a flick, from more than 16 points.
        #expect(goes(.x, 30, in: 0.065) && !goes(.x, 16, in: 0.005))
        #expect(!goes(.y, -6, in: 0.005) && !goes(.y, 6, top: true, in: 0.005))
        #expect(goes(.x, 30, in: 0))
    }

    @Test func itFadesAsItGoes() {
        #expect(ToastSwipe.opacity(.init()) == 1 && ToastSwipe.opacity(.init(dx: 90)) == 0.5 && ToastSwipe.opacity(.init(dy: 400)) == 0.35)
    }
}
