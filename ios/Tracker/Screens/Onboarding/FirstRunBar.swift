// The top row of first run on a phone (docs/ios/port/11-screens-home-checkin.md
// §9, "Chrome"; `FirstRun.jsx`'s header and `useSyncFit.js`).

import SwiftUI
import TrackerKit

/// The app's mark, or Back; the sync words, when there are any; then where you
/// are and Skip. Its words stop growing before the accessibility sizes, so a
/// long press shows either button large.
struct FirstRunBar: View {
    /// Skip says what it skips.
    static let skipLabel = "Skip setting up. You can do it later from Settings"

    let model: FirstRunViewModel
    let back: () -> Void

    var body: some View {
        let state = model.state
        FirstRunBarLayout {
            ZStack(alignment: .leading) {
                if state.canGoBack {
                    Button(action: back) {
                        HStack(spacing: 2) {
                            ConceptIconView(.chevronLeft, size: 22)
                            Text(verbatim: "Back").type(.row)
                        }
                        .padding(.horizontal, Space.s2)
                    }
                    .buttonStyle(BarButtonStyle())
                    .accessibilityShowsLargeContentViewer {
                        ConceptIconView(.chevronLeft)
                        Text(verbatim: "Back")
                    }
                    .disabled(state.busy != nil)
                    // The bar's words stay a bar's size, so a long press shows
                    // them large.
                    .accessibilityShowsLargeContentViewer {
                        ConceptIconView(.chevronLeft)
                        Text(verbatim: "Back")
                    }
                    .transition(.opacity)
                } else {
                    BrandMark().padding(.leading, 14).transition(.opacity)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // From left to right, though Skip is the tallest.
            .accessibilitySortPriority(3)
            // One view wherever it is put: making another would lose what it
            // was about to say of the connection.
            HStack(spacing: 0) { SyncStatusView() }.accessibilitySortPriority(2)
            HStack(spacing: Space.s1) {
                Text(verbatim: state.count).type(.secondary, weight: .bold)
                    .foregroundStyle(Palette.dim)
                    .contentTransition(.opacity)
                    .lineLimit(1)
                    .accessibilityShowsLargeContentViewer()
                    .accessibilitySortPriority(1)
                Button("Skip") { model.skip() }
                    .buttonStyle(.concept(.text, size: .sm, busy: state.busy == .skip))
                    .disabled(state.busy != nil && state.busy != .skip)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(Text(verbatim: Self.skipLabel))
                    .accessibilityShowsLargeContentViewer { Text(verbatim: "Skip") }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(EdgeInsets(top: 10, leading: Space.s2, bottom: 0, trailing: Space.s2))
        .accessibilityElement(children: .contain)
        .background { Palette.page.ignoresSafeArea(edges: .top) }
    }
}

/// Its start, its sync words and its end in one row, the words before the end.
/// When they don't fit there whole they take a line of their own under it, at
/// the title's edge.
nonisolated struct FirstRunBarLayout: Layout {
    private static let gap: CGFloat = 8
    private static let lineGap: CGFloat = 4
    private static let lineInset: CGFloat = 14

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let natural = subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(2 * Self.gap, +)
        let width = proposal.width.map { $0.isFinite ? $0 : natural } ?? natural
        return CGSize(width: width, height: Self.frames(sizes(subviews, in: width), in: width).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, Self.frames(sizes(subviews, in: bounds.width), in: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    /// Each at its own width, or wrapped where that is wider than the line.
    private func sizes(_ subviews: Subviews, in width: CGFloat) -> [CGSize] {
        let line = max(width - 2 * Self.lineInset, 0)
        return subviews.map { part in
            let whole = part.sizeThatFits(.unspecified)
            return whole.width <= line ? whole : part.sizeThatFits(ProposedViewSize(width: line, height: nil))
        }
    }

    /// Where its three parts go: the start, the sync words (no width while
    /// there are none), the end.
    static func frames(_ sizes: [CGSize], in width: CGFloat) -> [CGRect] {
        guard sizes.count == 3 else { return [] }
        let start = sizes[0], sync = sizes[1], end = sizes[2]
        let fits = sync.width == 0 || start.width + sync.width + end.width + 2 * gap <= width
        let row = max(Size.target, start.height, end.height, fits ? sync.height : 0)
        func inRow(_ size: CGSize, x: CGFloat) -> CGRect {
            CGRect(x: x, y: (row - size.height) / 2, width: size.width, height: size.height)
        }
        let line = CGSize(width: min(sync.width, width - 2 * lineInset), height: sync.height)
        return [
            inRow(start, x: 0),
            fits ? inRow(sync, x: width - end.width - gap - sync.width)
                : CGRect(origin: CGPoint(x: lineInset, y: row + lineGap), size: line),
            inRow(end, x: width - end.width),
        ]
    }
}
