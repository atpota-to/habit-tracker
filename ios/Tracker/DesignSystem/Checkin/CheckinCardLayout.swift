// Where the parts of a check-in's card go (docs/ios/port/10-design-system.md
// §9.11; D2, DD2): one under another, or, on a phone on its side, the question
// and the quiet ways on at the leading half and the answer beside them, so what
// there is to press is on screen with what it answers.
//
// One layout for both, so a phone turned over keeps the card: what was typed on
// it, and where the keyboard was.

import SwiftUI

/// The room a check-in's card has.
nonisolated enum CardRoom: Sendable {
    /// A phone upright, and an iPad: the answer is under the question.
    case whole
    /// A phone on its side: the answer is beside the question.
    case short
    /// The same with the keyboard up, which leaves about 140 points: the field
    /// and its Log, and nothing else.
    case typing
}

extension EnvironmentValues {
    /// The card's, for its inputs.
    @Entry var cardRoom: CardRoom = .whole
}

nonisolated struct CheckinCardLayout: Layout {
    /// What each view in it is, in the order they are read.
    enum Part: Sendable {
        /// Whose card it is, and the question.
        case words
        /// A chart, in the middle of the free space.
        case context
        case input
        /// Back, a note, the no, Later.
        case foot

        /// The greatest is read first.
        var readsFrom: Double {
            switch self {
            case .words: 3
            case .context: 2
            case .input: 1
            case .foot: 0
            }
        }
    }

    struct PartKey: LayoutValueKey {
        static let defaultValue = Part.words
    }

    /// The answer, and the chart over it, are beside the question.
    var isBeside = false
    /// Takes the height it is offered, the free space over the answer.
    var fills = true
    /// Between the two halves.
    var gap = Space.s8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal(subviews)
        let least = heights(subviews, width).least(isBeside: isBeside)
        guard fills, let height = proposal.height, height.isFinite else { return CGSize(width: width, height: least) }
        return CGSize(width: width, height: max(height, least))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let heights = heights(subviews, bounds.width), column = column(bounds.width)
        let answerX = isBeside ? bounds.maxX - column : bounds.minX
        let answerEnd = isBeside ? bounds.maxY : bounds.maxY - heights.foot
        // Over the answer, or over the chart over it and under that chart too.
        let answerTop = isBeside ? bounds.minY : bounds.minY + heights.words
        let free = max(0, answerEnd - heights.input - heights.context - answerTop)
        for view in subviews {
            let part = view[PartKey.self], height = heights[part]
            let origin = switch part {
            case .words: CGPoint(x: bounds.minX, y: bounds.minY)
            case .context: CGPoint(x: answerX, y: answerTop + free / 2)
            case .input: CGPoint(x: answerX, y: answerEnd - height)
            case .foot: CGPoint(x: bounds.minX, y: bounds.maxY - height)
            }
            // The height it was measured at is its own: offered that, a hair's
            // rounding cuts its last line.
            view.place(at: origin, proposal: ProposedViewSize(width: column, height: nil))
        }
    }

    // MARK: Measures

    struct Heights {
        var words: CGFloat = 0, context: CGFloat = 0, input: CGFloat = 0, foot: CGFloat = 0

        /// What they need, one under another or in two halves.
        func least(isBeside: Bool) -> CGFloat {
            isBeside ? max(words + foot, context + input) : words + context + input + foot
        }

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
        for view in subviews { heights[view[PartKey.self]] = view.sizeThatFits(offer).height }
        return heights
    }

    private func ideal(_ subviews: Subviews) -> CGFloat {
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return isBeside ? 2 * widest + gap : widest
    }
}

extension View {
    /// What this is in a `CheckinCardLayout`. Two halves are not read line by
    /// line across: the question, its answer, then the ways on.
    func cardPart(_ part: CheckinCardLayout.Part) -> some View {
        accessibilityElement(children: .contain)
            .accessibilitySortPriority(part.readsFrom)
            .layoutValue(key: CheckinCardLayout.PartKey.self, value: part)
    }
}
