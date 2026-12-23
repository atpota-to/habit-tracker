// The card a list of trackers stands on over iPad's canvas
// (docs/ios/port/12-screens-trackers.md §2.3, §3.4; the web's `.card`,
// `.list`): Trackers' list and an area's. On a phone the page is the surface.

import SwiftUI
import TrackerKit

extension View {
    /// On iPad, a surface card round the rows; nothing on a phone.
    func listCard() -> some View { modifier(ListCard()) }
}

private struct ListCard: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        let isDrawn = layout == .desktop
        content
            .padding(isDrawn ? EdgeInsets(top: Space.s3, leading: Space.s5, bottom: Space.s3, trailing: Space.s5) : EdgeInsets())
            .background(isDrawn ? Palette.surface : .clear, in: .rounded(Radius.card))
            .outerRing(isDrawn ? Palette.fill2 : .clear, width: 1, in: .rounded(Radius.card))
    }
}
