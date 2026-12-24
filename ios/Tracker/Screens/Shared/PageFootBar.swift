// The bar at the foot of a phone's page whose top is a solid (docs/ios/port/
// 12-screens-trackers.md §7.2, 13-screens-social-you.md §7.4; `.stickyFoot`):
// what the page is for, in the tab bar's place under a hairline.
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

    func body(content: Content) -> some View {
        if isShown {
            content
                .scrollFoot(endPadding: Space.s6) {
                    foot
                        .padding(EdgeInsets(top: Space.s3, leading: Space.gutter, bottom: max(30 - safeBottom, Space.s3), trailing: Space.gutter))
                        .hairline(.top)
                        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
                }
                .hidesTabBar()
        } else {
            content
        }
    }
}
