// The room a page's content stands in (docs/ios/port/10-design-system.md §6.4;
// the web's `PageColumns.jsx#PageBody`): the side gutters, and on iPad a
// widest line.

import SwiftUI

extension EnvironmentValues {
    /// A page's own widest line, narrower than `Space.contentMax`.
    @Entry fileprivate var pageMeasure: CGFloat?
}

extension View {
    /// Has a page's header and its content share a column this wide on iPad: a
    /// form's 680 (the web's `.column`).
    func pageMeasure(_ width: CGFloat) -> some View { environment(\.pageMeasure, width) }
}

struct PageBody<Content: View>: View {
    private let wide: Bool
    private let content: Content
    @Environment(\.layoutMode) private var layout
    @Environment(\.pageMeasure) private var measure

    /// - Parameter wide: Uses the whole width, for a board beside its inspector.
    init(wide: Bool = false, @ViewBuilder content: () -> Content) {
        self.wide = wide
        self.content = content()
    }

    var body: some View {
        PageBodyLayout(isPhone: layout == .phone, isWide: wide, measure: measure) {
            VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Measures the padding from the width it is given, which on iPad is 4% of it.
nonisolated struct PageBodyLayout: Layout {
    var isPhone: Bool
    var isWide: Bool
    /// The page's own widest line.
    var measure: CGFloat?

    /// The content's width, and how far in from the leading edge it starts.
    func content(in width: CGFloat) -> (width: CGFloat, inset: CGFloat) {
        let pad = isPhone ? Space.gutter : Space.mainPad(width: width)
        let room = max(width - 2 * pad, 0)
        let content = isWide ? room : min(room, measure ?? Space.contentMax)
        return (content, (width - content) / 2)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let body = subviews.first else { return .zero }
        guard let width = proposal.width, width.isFinite else {
            let ideal = body.sizeThatFits(.unspecified)
            return CGSize(width: ideal.width + 2 * Space.gutter, height: ideal.height)
        }
        let height = body.sizeThatFits(ProposedViewSize(width: content(in: width).width, height: proposal.height)).height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (width, inset) = content(in: bounds.width)
        // At no height, as it was measured: a stack that is offered one
        // shares it out, and cuts the lines of the largest text.
        subviews.first?.place(
            at: CGPoint(x: bounds.minX + inset, y: bounds.minY), proposal: ProposedViewSize(width: width, height: nil))
    }
}

#Preview("PageBody") {
    ScrollView {
        PageBody { Color.gray.frame(height: 200) }
    }
}
