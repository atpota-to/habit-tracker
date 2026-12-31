// Fades where a box that scrolls inside a page hides more (docs/ios/port/
// 10-design-system.md §6.5; the web's `scrollEdges.js` and `base.css`). A page
// under a bar of its own has `.scrollFoot`; one under the system's bars has the
// system's scroll edge effect, which nothing here touches.

import SwiftUI
import TrackerKit

extension View {
    /// Fades 24 points of a `ScrollView` at each edge hiding more of it: a
    /// sheet's body, the inspector's, a row of cards.
    ///
    /// It is a mask, so not for a view that draws outside its frame. Both fades
    /// lift while a hardware keyboard is connected: they would dim the focus
    /// effect of a control near the edge.
    ///
    /// - Parameter delay: For how long none comes, where the box is still
    ///   closing on the screen: SwiftUI clips it at once to the height a new
    ///   fade has.
    func scrollEdges(_ axis: Axis = .vertical, after delay: TimeInterval = 0) -> some View {
        modifier(ScrollEdges(axis: axis, delay: delay))
    }
}

private struct ScrollEdges: ViewModifier {
    let axis: Axis
    let delay: TimeInterval
    @State private var edges = ScrollEdgeState.none
    @Environment(\.hardwareKeyboard) private var keyboard

    func body(content: Content) -> some View {
        let axis = axis
        content
            .onScrollGeometryChange(for: ScrollEdgeState.self) { $0.edges(along: axis) } action: { _, edges in
                self.edges = edges
            }
            .mask {
                EdgeFade(
                    axis: axis,
                    start: edges.moreStart && !keyboard ? Size.fadeEdge : 0,
                    end: edges.moreEnd && !keyboard ? Size.fadeEdge : 0
                )
                // Kept under Reduce Motion: nothing slides.
                .animation(
                    Motion.easeOut(DesignMetrics.Duration.fade).delay(edges.moreStart || edges.moreEnd ? delay : 0),
                    value: [edges.moreStart, edges.moreEnd, keyboard])
                // What a scroll view draws past its safe area stays drawn.
                .ignoresSafeArea()
            }
    }
}

extension ScrollGeometry {
    /// What is hidden at each end of an axis. At rest the visible rectangle
    /// starts at minus the leading inset, and the insets are part of what can
    /// be scrolled. (`containerSize` leaves the insets out.)
    nonisolated func edges(along axis: Axis) -> ScrollEdgeState {
        switch axis {
        case .vertical:
            .box(
                position: visibleRect.minY + contentInsets.top,
                contentLength: contentSize.height + contentInsets.top + contentInsets.bottom,
                viewportLength: visibleRect.height)
        case .horizontal:
            .box(
                position: visibleRect.minX + contentInsets.leading,
                contentLength: contentSize.width + contentInsets.leading + contentInsets.trailing,
                viewportLength: visibleRect.width)
        }
    }
}

/// The mask, which counts only for its opacity: clear to opaque over `start`,
/// opaque between, and clear again over `end`.
private struct EdgeFade: View {
    let axis: Axis
    let start: CGFloat
    let end: CGFloat

    var body: some View {
        let stack = axis == .vertical
            ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        stack {
            gradient([.clear, .black], start)
            Rectangle()
            gradient([.black, .clear], end)
        }
    }

    private func gradient(_ colors: [Color], _ length: CGFloat) -> some View {
        LinearGradient(
            colors: colors, startPoint: axis == .vertical ? .top : .leading,
            endPoint: axis == .vertical ? .bottom : .trailing
        )
        .frame(width: axis == .horizontal ? length : nil, height: axis == .vertical ? length : nil)
    }
}

#Preview("Scroll edges") {
    ScrollView {
        VStack(alignment: .leading) {
            ForEach(0..<30) { Text(verbatim: "Row \($0)").type(.row) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
    }
    .scrollEdges()
    .frame(height: 260)
    .background(Palette.surface)
}
