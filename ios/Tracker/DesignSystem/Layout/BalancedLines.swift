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
    /// two need not take a line more. Words that take one line have nothing to
    /// even out, and words held to one ("6 to go") are never cut to it.
    static func narrowest(_ width: CGFloat, word: CGFloat = 0, oneLine: CGFloat = 0, height: (CGFloat) -> CGFloat) -> CGFloat {
        guard width.isFinite, word < width else { return width }
        let most = height(width)
        if most <= oneLine + 0.5 { return width }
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
        // Asked how wide it could be, it has no measure to even out in.
        let offered = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? bounds.width
        let word = subviews.dropFirst().first?.sizeThatFits(.unspecified).width.rounded(.up) ?? 0
        let width = Self.narrowest(offered, word: word, oneLine: text.sizeThatFits(.unspecified).height) {
            text.sizeThatFits(ProposedViewSize(width: $0, height: nil)).height
        }
        text.place(at: bounds.origin, proposal: ProposedViewSize(width: width, height: nil))
        // Only measured.
        for word in subviews.dropFirst() { word.place(at: bounds.origin, proposal: .zero) }
    }
}
