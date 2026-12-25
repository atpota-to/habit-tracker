// Where the parts of a check-in's card go (docs/ios/port/10-design-system.md
// §9.11; D2, DD2): one under another, or, in a page that is wide and short,
// which a phone on its side has, the question and the quiet ways on at the
// leading half and the answer beside them, so what is there to press is on
// screen with what it answers.
//
// One layout for both, so a phone turned over keeps the card: what was typed on
// it, and where the keyboard was.

import SwiftUI

nonisolated struct CheckinCardLayout: Layout {
    /// What each view in it is, in the order they are read.
    enum Part: Sendable {
        /// Whose card it is, and the question.
        case words
        /// A chart or a note, in the middle of the free space.
        case context
        case input
        /// Back, a note, the no, Later.
        case foot
    }

    struct PartKey: LayoutValueKey {
        static let defaultValue = Part.words
    }

    /// The answer is beside the question.
    var isBeside = false
    /// Takes the height it is offered, the free space over the answer.
    var fills = true
    /// Between the two halves.
    var gap = Space.s8

    /// Whether a page of this size has the answer beside the question: too short
    /// for a card of one column, and wide enough for a phone's in each half.
    static func isBeside(in page: CGSize) -> Bool { page.width >= 600 && page.height < 480 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal(subviews)
        let least = least(heights(subviews, width))
        guard fills, let height = proposal.height, height.isFinite else { return CGSize(width: width, height: least) }
        return CGSize(width: width, height: max(height, least))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = heights(subviews, bounds.width), column = column(bounds.width)
        let free = max(0, bounds.height - (isBeside ? heights.beside : heights.under))
        var y = bounds.minY
        for view in subviews {
            let part = view[PartKey.self], height = heights[part]
            let offer = ProposedViewSize(width: column, height: height)
            switch part {
            case .words:
                view.place(at: CGPoint(x: bounds.minX, y: y), proposal: offer)
                y += height
            case .context:
                y += free / 2
                view.place(at: CGPoint(x: bounds.minX, y: y), proposal: offer)
                y += height
            case .input where isBeside:
                view.place(at: CGPoint(x: bounds.maxX - column, y: bounds.maxY - height), proposal: offer)
            case .input:
                view.place(at: CGPoint(x: bounds.minX, y: bounds.maxY - heights.foot - height), proposal: offer)
            case .foot:
                view.place(at: CGPoint(x: bounds.minX, y: bounds.maxY - height), proposal: offer)
            }
        }
    }

    // MARK: Measures

    private struct Heights {
        var words: CGFloat = 0, context: CGFloat = 0, input: CGFloat = 0, foot: CGFloat = 0
        /// All of them, one under another.
        var under: CGFloat { words + context + input + foot }
        /// The leading half, when the answer is beside it.
        var beside: CGFloat { words + context + foot }

        subscript(part: Part) -> CGFloat {
            get {
                switch part {
                case .words: words
                case .context: context
                case .input: input
                case .foot: foot
                }
            }
            set {
                switch part {
                case .words: words = newValue
                case .context: context = newValue
                case .input: input = newValue
                case .foot: foot = newValue
                }
            }
        }
    }

    private func column(_ width: CGFloat) -> CGFloat { isBeside ? max(0, (width - gap) / 2) : width }

    private func heights(_ subviews: Subviews, _ width: CGFloat) -> Heights {
        var heights = Heights()
        let offer = ProposedViewSize(width: column(width), height: nil)
        for view in subviews { heights[view[PartKey.self]] += view.sizeThatFits(offer).height }
        return heights
    }

    private func least(_ heights: Heights) -> CGFloat { isBeside ? max(heights.beside, heights.input) : heights.under }

    private func ideal(_ subviews: Subviews) -> CGFloat {
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return isBeside ? 2 * widest + gap : widest
    }
}

extension View {
    /// What this is in a `CheckinCardLayout`.
    func cardPart(_ part: CheckinCardLayout.Part) -> some View { layoutValue(key: CheckinCardLayout.PartKey.self, value: part) }
}
