// What a scroll edge hides (docs/ios/port/10-design-system.md §6.5, §13):
// `src/ui/scrollEdges.js`' rules over measured geometry. The app's
// `.scrollEdges(_:)` and `ScrollFoot` measure with `onScrollGeometryChange`
// and draw the fades; nothing here draws. The web's `much` (hidden > 16)
// drove only the arrow and is not ported.

import Foundation

public struct ScrollEdgeState: Equatable, Sendable {
    /// More is hidden before the visible part (above, or on the leading side).
    public var moreStart: Bool
    /// More is hidden after it.
    public var moreEnd: Bool

    public init(moreStart: Bool, moreEnd: Bool) {
        self.moreStart = moreStart
        self.moreEnd = moreEnd
    }

    /// Everything fits.
    public static let none = ScrollEdgeState(moreStart: false, moreEnd: false)
    /// The web's `> 1`: a pixel's slack either way.
    public static let slack = 1.0

    /// `watchScrollEdges`, with the position held to the scroll range, so a
    /// bounce reads as the end it passed (the web's `abs` reads a pull past
    /// the start as more on both sides). `position` runs from the leading
    /// (or top) edge.
    public static func box(position: Double, contentLength: Double, viewportLength: Double) -> ScrollEdgeState {
        let room = contentLength - viewportLength
        let pos = min(max(position, 0), max(room, 0))
        return ScrollEdgeState(moreStart: pos > slack, moreEnd: room - pos > slack)
    }

    /// `useFootOver`'s measure: how far the content runs on under the bar's
    /// top edge, its own end padding not counted. Negative when it stops
    /// short of the bar.
    public static func footHidden(contentEnd: Double, endPadding: Double, barTop: Double) -> Double {
        contentEnd - endPadding - barTop
    }

    /// `useFootOver`'s `over`: whether the bar covers any content.
    public static func footOver(hidden: Double) -> Bool {
        hidden > slack
    }
}
