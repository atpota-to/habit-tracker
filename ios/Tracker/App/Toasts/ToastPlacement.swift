// Where toasts sit, and the room one that stays asks of the page
// (docs/ios/port/10-design-system.md §9.7 "Placement"; `src/ui/Toast.module.css`,
// `src/app/effects/Toaster.jsx`). Everything is measured in the window, from
// its own edges.

import SwiftUI
import TrackerKit

nonisolated struct ToastPlacement: Equatable, Sendable {
    /// What is in front, as far as a toast minds it.
    struct Page: Equatable, Sendable {
        var size: CGSize
        var safeTop: CGFloat = 0
        /// What a small iPad window's own buttons take of its corner, under
        /// `safeTop` (`windowControls`).
        var controls = CGSize.zero
        /// The home indicator's, or the keyboard's.
        var safeBottom: CGFloat = 0
        /// The keyboard alone.
        var keyboard: CGFloat = 0
        var layout: LayoutMode = .phone
        var isSheetOpen = false
        /// The bottom of a check-in's bar; nil on any other page.
        var checkinBar: CGFloat?
        /// What the page's bars take from the window's bottom: the tab bar, the
        /// clock over it, the keyboard.
        var bottomInset: CGFloat = 0
        /// Where the page's own foot begins.
        var footTop: CGFloat?
        /// The end of the page's main column; nil on a page without one.
        var columnMaxX: CGFloat?
        /// Text at one of the accessibility sizes.
        var isLargeText = false
    }

    var edge: VerticalEdge
    /// From that edge of the window.
    var inset: CGFloat
    var alignment: HorizontalAlignment
    /// From the sides.
    var side: CGFloat
    var width: CGFloat
    /// One that stays comes first, whenever it came.
    var staysFirst = false

    /// Between two toasts.
    static let gap = Space.s2
    /// The least a toast is wide on iPad, beside the page's column.
    static let bandMin: CGFloat = 280
    private static let widest: CGFloat = 420
    /// The check-in's column.
    private static let checkinColumn: CGFloat = 640

    init(_ page: Page) {
        let width = page.size.width
        if page.layout == .phone {
            alignment = .center
            side = Space.gutter
            self.width = max(0, min(Size.dialogMax, width - 2 * Space.gutter))
            if page.isSheetOpen {
                // A sheet fills the bottom of the screen, its foot where the
                // tab bar was.
                (edge, inset) = (.top, Self.top(page, from: (width - self.width) / 2) + Space.s2)
            } else if let bar = page.checkinBar {
                // The card carries its controls to the bottom.
                (edge, inset, staysFirst) = (.top, bar + Space.s2, true)
            } else {
                (edge, inset) = (.bottom, Self.floor(page) + Space.s3)
            }
        } else {
            alignment = .trailing
            side = Space.s6
            let most = min(Self.widest, max(0, width - 2 * Space.s6))
            if page.isLargeText {
                // The band is too narrow for a word of it: the toast lies over
                // the page, as wide as one gets.
                self.width = most
            } else if page.isSheetOpen {
                // The band beside the dialog in the middle.
                self.width = min(most, max(Self.bandMin, (width - Size.dialogMax) / 2 - Space.s6 - Space.s4))
            } else if page.checkinBar != nil {
                self.width = min(most, max(Self.bandMin, (width - Self.checkinColumn) / 2 - Space.s6 - Space.s4))
            } else {
                self.width = min(most, max(Self.bandMin, Self.band(page) ?? Self.widest))
            }
            if page.isSheetOpen ? page.isLargeText : page.checkinBar != nil {
                // Too wide to lie beside the dialog, it keeps off its foot.
                (edge, inset) = (.top, Self.top(page, from: width - side - self.width) + Space.s3)
            } else {
                (edge, inset) = (.bottom, page.keyboard + Space.s6)
            }
        }
    }

    /// How much of the window's bottom the page in front already keeps clear.
    static func floor(_ page: Page) -> CGFloat {
        max(page.footTop.map { page.size.height - $0 } ?? 0, page.bottomInset, page.safeBottom)
    }

    /// Where a toast that begins at `x` can start: under the window's buttons,
    /// where it would lie beneath them.
    private static func top(_ page: Page, from x: CGFloat) -> CGFloat {
        page.safeTop + (x < page.controls.width ? page.controls.height : 0)
    }

    /// The room right of the page's main column; nil without one.
    private static func band(_ page: Page) -> CGFloat? { page.columnMaxX.map { page.size.width - $0 - Space.s6 - Space.s4 } }

    // MARK: Room for one that stays

    /// A toast as the stack holds it.
    struct Item: Equatable, Sendable {
        var height: CGFloat
        var stays: Bool
    }

    /// The order they are drawn in, top to bottom: as they came, but on a
    /// phone's check-in the ones that stay come first.
    func ordered<T>(_ toasts: [T], stays: (T) -> Bool) -> [T] {
        staysFirst ? toasts.filter(stays) + toasts.filter { !stays($0) } : toasts
    }

    /// How far the end of the page moves up, over what it already keeps clear,
    /// for the toasts that stay in `items` (in the order they are drawn).
    /// - Parameter was: the room as it stands, kept while a sheet has them at
    ///   the top.
    func room(for items: [Item], on page: Page, was: CGFloat) -> CGFloat {
        guard let first = items.firstIndex(where: \.stays) else { return 0 }
        if page.isSheetOpen, edge == .top { return page.checkinBar == nil ? was : 0 }
        // A check-in's toasts are at the top; a wide enough band keeps them
        // beside the column.
        if page.checkinBar != nil { return 0 }
        if page.layout == .desktop, let band = Self.band(page), band >= max(Self.bandMin, width) { return 0 }
        return max(0, (inset + Self.height(items[first...]) + Space.s4 - Self.floor(page)).rounded(.up))
    }

    /// How far what is under a phone's check-in bar moves down for them.
    func hold(for items: [Item], on page: Page, was: CGFloat) -> CGFloat {
        guard page.layout == .phone, page.checkinBar != nil, let last = items.lastIndex(where: \.stays) else { return 0 }
        if page.isSheetOpen { return was }
        return (Space.s2 + Self.height(items[...last]) + Self.gap).rounded(.up)
    }

    private static func height(_ items: ArraySlice<Item>) -> CGFloat {
        items.reduce(0) { $0 + $1.height } + gap * CGFloat(max(0, items.count - 1))
    }
}
