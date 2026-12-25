// The room a page's content stands in (docs/ios/port/10-design-system.md §6.4;
// the web's `PageColumns.jsx#PageBody`): the side gutters, and on iPad a
// widest line.

import SwiftUI

extension EnvironmentValues {
    /// The widest a page's column goes, its title's with it, for one that reads
    /// better narrow: Notifications' 680, on iPad and on a phone's side.
    @Entry var pageColumn: CGFloat = Space.contentMax
}

struct PageBody<Content: View>: View {
    private let wide: Bool
    private let bleeds: Bool
    private let content: Content
    @Environment(\.layoutMode) private var layout
    @Environment(\.pageColumn) private var column

    /// - Parameter wide: Uses the whole width, for a board beside its inspector.
    /// - Parameter bleeds: Leaves the gutters to what is in it: a solid that
    ///   goes to the edges.
    init(wide: Bool = false, bleeds: Bool = false, @ViewBuilder content: () -> Content) {
        self.wide = wide
        self.bleeds = bleeds
        self.content = content()
    }

    var body: some View {
        PageBodyLayout(isPhone: layout == .phone, isWide: wide, bleeds: bleeds, column: column) {
            VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Measures the padding from the width it is given, which on iPad is 4% of it.
nonisolated struct PageBodyLayout: Layout {
    var isPhone: Bool
    var isWide: Bool
    var bleeds = false
    var column = Space.contentMax

    /// The content's width, and how far in from the leading edge it starts.
    func content(in width: CGFloat) -> (width: CGFloat, inset: CGFloat) {
        guard !bleeds else { return (width, 0) }
        let pad = isPhone ? Space.gutter : Space.mainPad(width: width)
        let room = max(width - 2 * pad, 0)
        let content = isWide ? room : min(room, column)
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
