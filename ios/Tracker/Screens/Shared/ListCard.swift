// The card a list stands on over iPad's canvas
// (docs/ios/port/12-screens-trackers.md §2.3, §3.4, §8.3; the web's `.card`,
// `.list`): Trackers' list, an area's, and one while its order is changed
// (`OrderList`). On a phone the page is the surface.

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
            .background(isDrawn ? Palette.surface : .clear)
            // A row swiped aside stays in the card; on a phone it leaves by the
            // screen's edge.
            .clipShape(isDrawn ? AnyShape(.rounded(Radius.card)) : AnyShape(Unclipped()))
            .outerRing(isDrawn ? Palette.fill2 : .clear, width: 1, in: .rounded(Radius.card))
    }
}

/// Wider than any page: a shape in both layouts keeps the rows the same views
/// when an iPad's window changes size.
nonisolated private struct Unclipped: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -2000, dy: -2000)) }
}
