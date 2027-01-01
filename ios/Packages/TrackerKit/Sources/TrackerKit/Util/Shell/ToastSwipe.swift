// A toast pushed away with a finger (docs/ios/port/11-screens-home-checkin.md
// §2.10; the web's `utils/toastSwipe.js`): when a touch on it stops being a
// press and is a drag, where it is drawn while a finger has it, and whether
// letting go sends it away. Lengths in points, times in seconds.
//
// A finger pressing a button rolls, and the point the screen reports moves
// with it. So a touch that went down on the toast's action or its close button
// stays a press for twice as far as one on its words.

import Foundation

public enum ToastSwipe {
    public enum Axis: Sendable, Hashable {
        case x, y
    }

    /// How far it has been taken from its place.
    public struct Offset: Sendable, Hashable {
        public var dx: Double
        public var dy: Double

        public init(dx: Double = 0, dy: Double = 0) {
            self.dx = dx
            self.dy = dy
        }
    }

    /// How far a touch that went down on the words travels before it is a drag.
    public static let swipeSlop = 8.0
    /// For one that went down on a control: a press for longer.
    public static let pressSlop = 16.0
    /// Past this, letting go sends the toast away.
    public static let swipeAway = 48.0
    /// Points a second: a quick flick sends it away from `flickFrom`.
    public static let flick = 400.0
    public static let flickFrom = 16.0
    /// How much of a finger's move the toast follows away from its edge.
    public static let resist = 0.2

    /// The axis a touch that has gone this far drags the toast along; nil while
    /// it is still a press.
    /// - Parameter onControl: It went down on the action or the close button.
    public static func axis(_ dx: Double, _ dy: Double, onControl: Bool = false) -> Axis? {
        if hypot(dx, dy) < (onControl ? pressSlop : swipeSlop) { return nil }
        return abs(dx) > abs(dy) ? .x : .y
    }

    /// Where a dragged toast is drawn. It moves along its axis only; up or down
    /// it follows toward its edge and resists the other way.
    /// - Parameter top: It sits in the top half of the window.
    public static func offset(_ axis: Axis, _ dx: Double, _ dy: Double, top: Bool = false) -> Offset {
        if axis == .x { return Offset(dx: dx) }
        let out = top ? min(0, dy) : max(0, dy)
        return Offset(dy: out != 0 ? out : dy * resist)
    }

    /// How far it has gone the way it leaves; negative against its edge.
    public static func far(_ axis: Axis, _ offset: Offset, top: Bool = false) -> Double {
        if axis == .x { return abs(offset.dx) }
        return top ? -offset.dy : offset.dy
    }

    /// Whether letting go sends it away: past `swipeAway`, or a quick flick
    /// from `flickFrom`. Short of that it settles back.
    /// - Parameter seconds: How long the touch lasted.
    public static func sendsAway(_ axis: Axis, _ offset: Offset, top: Bool, seconds: Double) -> Bool {
        let far = far(axis, offset, top: top)
        return far > swipeAway || (far > flickFrom && far / max(0.001, seconds) > flick)
    }

    /// How much of it shows while it is dragged.
    public static func opacity(_ offset: Offset) -> Double { max(0.35, 1 - hypot(offset.dx, offset.dy) / 180) }
}
