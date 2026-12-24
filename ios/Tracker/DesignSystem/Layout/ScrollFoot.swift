// A bar the page runs on under: a flow's foot, a sticky Save, a tracker's "5 km
// · Log Run" (docs/ios/port/10-design-system.md §6.5; the web's
// `ScrollFoot.jsx`). The content dissolves into its top edge while there is
// more of it underneath.

import SwiftUI
import TrackerKit

extension View {
    /// Pins a bar to the foot of a page's `ScrollView`.
    ///
    ///     ScrollView { … }
    ///         .scrollFoot(hint: step) { Button("Next") { … }.buttonStyle(…).padding(…) }
    ///
    /// - Parameters:
    ///   - background: The bar's own colour, which the fade takes: the page's
    ///     on a phone, on iPad whatever the screen's foot sits on.
    ///   - endPadding: The page's empty room after its last row, which doesn't
    ///     count as content.
    ///   - hint: What the page is showing (a flow's step). The scroll indicator
    ///     flashes when the page opens and each time this changes, so that a
    ///     page running on says so.
    ///   - isShown: A bar that comes and goes (Save, while something is
    ///     unsaved): the page keeps its place, and what is being typed its focus.
    ///   - isFolded: A bar out of the way of what is being typed. Unlike one not
    ///     shown it is still there: a sheet its button opened stays open.
    ///   - bar: Its controls, with their own padding and hairline.
    func scrollFoot<Bar: View>(
        background: Color = Palette.page, endPadding: CGFloat = 0, hint: AnyHashable? = nil,
        isShown: Bool = true, isFolded: Bool = false, @ViewBuilder _ bar: () -> Bar
    ) -> some View {
        modifier(ScrollFootPlacement(background: background, endPadding: endPadding, hint: hint, isShown: isShown, isFolded: isFolded, bar: bar()))
    }
}

private struct ScrollFootPlacement<Bar: View>: ViewModifier {
    let background: Color
    let endPadding: CGFloat
    let hint: AnyHashable?
    let isShown: Bool
    let isFolded: Bool
    let bar: Bar
    @State private var over = false
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View {
        let endPadding = endPadding, room = edges?.room ?? 0
        content
            // A toast that stays sits over the bar: the page's end clears it.
            .safeAreaPadding(.bottom, room)
            .onScrollGeometryChange(for: Bool.self) { $0.runsUnderFoot(endPadding: endPadding, room: room) } action: { _, over in
                self.over = over
            }
            .scrollIndicatorsFlash(onAppear: hint != nil)
            .scrollIndicatorsFlash(trigger: hint)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isShown {
                    ScrollFoot(background: background, over: over && !isFolded) {
                        bar.frame(height: isFolded ? 0 : nil).opacity(isFolded ? 0 : 1).accessibilityHidden(isFolded).allowsHitTesting(!isFolded)
                    }
                    .pageFoot()
                }
            }
    }
}

extension ScrollGeometry {
    /// Whether a bar at the foot, which is the bottom inset but for `room` over
    /// it, covers any of the content.
    nonisolated func runsUnderFoot(endPadding: CGFloat, room: CGFloat = 0) -> Bool {
        ScrollEdgeState.footOver(
            hidden: ScrollEdgeState.footHidden(
                contentEnd: contentSize.height, endPadding: endPadding,
                barTop: visibleRect.maxY - contentInsets.bottom + room))
    }
}

/// The bar and its fade, for a foot placed by hand. `.scrollFoot(…)` places one
/// and measures `over`.
struct ScrollFoot<Content: View>: View {
    private let background: Color
    private let over: Bool
    private let content: Content
    @Environment(\.hardwareKeyboard) private var keyboard

    /// - Parameter over: Whether the page runs on under it now.
    init(background: Color = Palette.page, over: Bool, @ViewBuilder content: () -> Content) {
        self.background = background
        self.over = over
        self.content = content()
    }

    var body: some View {
        let fades = over && !keyboard
        content
            .frame(maxWidth: .infinity)
            .background(background)
            .overlay(alignment: .top) {
                LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
                    .frame(height: Size.fadeFoot)
                    .offset(y: -Size.fadeFoot)
                    .opacity(fades ? 1 : 0)
                    .animation(Motion.easeOut(DesignMetrics.Duration.fade), value: fades)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

#Preview("ScrollFoot") {
    ScrollView {
        VStack(alignment: .leading, spacing: Space.s4) {
            ForEach(0..<30) { Text(verbatim: "Row \($0)").type(.row) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
    .scrollFoot {
        Button("Next") {}.buttonStyle(.concept(.primary, full: true)).padding(Space.gutter)
    }
    .background(Palette.page)
}
