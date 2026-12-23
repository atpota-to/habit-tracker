// A headline broken into even lines (docs/ios/port/10-design-system.md §4.2,
// "Text wrapping"; the web's `text-wrap: balance`): the landing's, first run's
// questions, a check-in card's question and its hero's words.

import SwiftUI

/// CSS's `text-wrap: balance` for the first text in it: as many lines as its
/// width gives, in the narrowest measure that keeps to them, so the last line
/// is no shorter than it has to be. The second is `stacked` words in the same
/// type, hidden: the widest of them is what no measure may break.
///
///     BalancedLines {
///         Text(verbatim: question).type(.question)
///         Text(verbatim: BalancedLines.stacked(question)).type(.question).hidden()
///     }
nonisolated struct BalancedLines: Layout {
    /// The words one over another, as wide as the longest.
    static func stacked(_ words: String) -> String {
        words.split(whereSeparator: \.isWhitespace).joined(separator: "\n")
    }

    /// The narrowest width, to half a point, at which `height` is no more than
    /// at `width`; no less than `word`, the longest word's, since one broken in
    /// two need not take a line more.
    static func narrowest(_ width: CGFloat, word: CGFloat = 0, height: (CGFloat) -> CGFloat) -> CGFloat {
        guard word < width else { return width }
        let most = height(width)
        if word > 0, height(word) <= most { return word }
        var (tooNarrow, fits) = (word, width)
        while fits - tooNarrow > 0.5 {
            let middle = (tooNarrow + fits) / 2
            if height(middle) > most { tooNarrow = middle } else { fits = middle }
        }
        return fits
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let text = subviews.first else { return }
        let width = proposal.width ?? bounds.width
        let height = { text.sizeThatFits(ProposedViewSize(width: $0, height: nil)).height }
        // One line has nothing to even out, and a figure held to its line would
        // only shrink in a narrower measure.
        let isOneLine = height(width) <= height(.infinity)
        let word = subviews.dropFirst().first?.sizeThatFits(.unspecified).width.rounded(.up) ?? 0
        let measure = isOneLine ? width : Self.narrowest(width, word: word, height: height)
        text.place(at: bounds.origin, proposal: ProposedViewSize(width: measure, height: nil))
        // Only measured.
        for word in subviews.dropFirst() { word.place(at: bounds.origin, proposal: .zero) }
    }
}
