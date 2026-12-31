// Buttons side by side (docs/ios/port/10-design-system.md §9.3, "Flow foot"),
// or one over another when the text is too large for their words to stand in a
// row whole (§4.5).

import SwiftUI
import TrackerKit

/// The secondary at its own width, then the one that is `full` over the rest:
///
///     ButtonRow {
///         Button("Back") { … }.buttonStyle(.concept(.secondary))
///         Button("Next") { … }.buttonStyle(.concept(.primary, full: true))
///     }
struct ButtonRow<Buttons: View>: View {
    private let spacing: CGFloat
    private let even: Bool
    private let buttons: Buttons

    /// - Parameter even: All of one width, while the widest fits in it.
    init(spacing: CGFloat = 10, even: Bool = false, @ViewBuilder buttons: () -> Buttons) {
        self.spacing = spacing
        self.even = even
        self.buttons = buttons()
    }

    var body: some View { ButtonRowLayout(spacing: spacing, even: even) { buttons } }
}

/// A row while every button fits at its natural width, a column when not. A
/// `ViewThatFits` would build the buttons twice.
nonisolated struct ButtonRowLayout: Layout {
    var spacing: CGFloat
    var even = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(in offered: CGFloat?, _ subviews: Subviews) -> [CGRect] {
        guard !subviews.isEmpty else { return [] }
        var natural = subviews.map { $0.sizeThatFits(.unspecified).width }
        if even { natural = natural.map { _ in natural.max() ?? 0 } }
        let taken = natural.reduce(0, +) + spacing * CGFloat(subviews.count - 1)
        // The ones that take whatever width they are offered: `full`.
        let fulls = even ? Array(subviews.indices) : subviews.indices.filter {
            subviews[$0].sizeThatFits(ProposedViewSize(width: .infinity, height: nil)).width > natural[$0] + 0.5
        }
        if let offered, taken > offered + 0.5 {
            var y: CGFloat = 0
            return subviews.map { subview in
                let size = subview.sizeThatFits(ProposedViewSize(width: offered, height: nil))
                defer { y += size.height + spacing }
                return CGRect(origin: CGPoint(x: 0, y: y), size: size)
            }
        }
        let spare = offered.map { $0.isFinite && !fulls.isEmpty ? ($0 - taken) / CGFloat(fulls.count) : 0 } ?? 0
        let sizes = subviews.indices.map { i in
            let width = natural[i] + (fulls.contains(i) ? spare : 0)
            return CGSize(width: width, height: subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        }
        let height = sizes.map(\.height).max() ?? 0
        var x: CGFloat = 0
        return sizes.map { size in
            defer { x += size.width + spacing }
            return CGRect(origin: CGPoint(x: x, y: (height - size.height) / 2), size: size)
        }
    }
}

#Preview("ButtonRow") {
    let row = ButtonRow {
        Button("Cancel") {}.buttonStyle(.concept(.secondary))
        Button("Log 5.9 km") {}.buttonStyle(.concept(.label, full: true))
    }
    .trackerLabel(.brick)
    VStack(spacing: Space.s8) {
        row
        row.dynamicTypeSize(.accessibility5)
    }
    .padding()
}
