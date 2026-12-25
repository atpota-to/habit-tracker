// The bar at the foot of a phone's page whose top is a solid (docs/ios/port/
// 12-screens-trackers.md §7.2, 13-screens-social-you.md §7.4; `.stickyFoot`):
// what the page is for, in the tab bar's place under a hairline. It goes while
// something is typed on the page, as the web's lies under the keyboard: over the
// keys, "End the match" would stand where "Add round 3" does.
//
//     SolidPage(…) { … } panel: { … }
//         .pageFootBar(isShown: hasFoot && layout == .phone) { TrackerFootView(tracker: tracker) }

import SwiftUI
import TrackerKit

extension View {
    /// - Parameter isShown: Without it the page keeps the tab bar.
    func pageFootBar(isShown: Bool = true, @ViewBuilder foot: () -> some View) -> some View {
        modifier(PageFootBar(isShown: isShown, foot: foot()))
    }
}

private struct PageFootBar<Foot: View>: ViewModifier {
    let isShown: Bool
    let foot: Foot
    /// The home indicator's room, under the bar's own.
    @State private var safeBottom: CGFloat = 0
    @State private var hasKeyboard = false
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View {
        // One view with the bar and without: an iPad's window made narrower, or
        // a tracker taken out of the archive, keeps its page.
        content
            .scrollFoot(endPadding: isShown ? Space.s6 : 0, isShown: isShown && !isTyping) {
                foot
                    .padding(EdgeInsets(top: Space.s3, leading: Space.gutter, bottom: max(30 - safeBottom, Space.s3), trailing: Space.gutter))
                    .hairline(.top)
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
            }
            .hidesTabBar(isShown)
            // More than the home indicator, or a hardware keyboard's bar.
            .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 160 } action: { hasKeyboard = $0 }
    }

    /// Not while a sheet is up: it may be the foot's own, which would go with it.
    private var isTyping: Bool { hasKeyboard && edges?.isSheetOpen != true }
}
