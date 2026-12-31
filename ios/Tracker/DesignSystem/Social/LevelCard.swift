// Your level (docs/ios/port/10-design-system.md §9.10; the web's
// `LevelCard.jsx`; D16): its number, its title, and how far to the next. The bar
// is the only ink on it.

import SwiftUI
import TrackerKit

nonisolated enum LevelCardTone: Sendable, CaseIterable {
    case sunken
    /// On the iPad's canvas: the surface, with a quiet line round it.
    case surface
}

struct LevelCard: View {
    private let level: Int
    private let title: String?
    private let xpToNext: Int?
    private let nextLevel: Int?
    private let progress: Double
    private let note: String?
    private let tone: LevelCardTone
    private let target: ActionTarget?
    private let label: String?
    @Environment(\.locale) private var locale

    /// - Parameters:
    ///   - title: "Committed" (`Leveling`).
    ///   - nextLevel: The one after unless said.
    ///   - progress: How far through this level, 0 to 1.
    ///   - note: "23 days checked in".
    ///   - tone: What it stands on decides it: a page, a panel, or the canvas.
    ///   - target: Opens the achievements; `nil` for a card that only says.
    ///   - label: Another name for the card that opens something.
    init(
        level: Int, title: String? = nil, xpToNext: Int? = nil, nextLevel: Int? = nil, progress: Double, note: String? = nil,
        tone: LevelCardTone = .sunken, target: ActionTarget? = nil, label: String? = nil
    ) {
        self.level = level
        self.title = title.flatMap { $0.isEmpty ? nil : $0 }
        self.xpToNext = xpToNext
        self.nextLevel = nextLevel
        self.progress = progress
        self.note = note
        self.tone = tone
        self.target = target
        self.label = label
    }

    var body: some View {
        if let target {
            ActionLink(target: target) { card }
                .buttonStyle(LevelCardStyle(tone: tone))
                .accessibilityLabel(Text(verbatim: label ?? spoken))
        } else {
            card.modifier(LevelCardSurface(tone: tone)).accessibilityElement(children: .combine)
        }
    }

    private var spoken: String {
        A11yText.levelLinkName(
            summary: A11yText.levelSummary(level: level, title: title, xpToNext: xpToNext, nextLevel: nextLevel, locale: locale),
            note: note)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            // What is left goes under the level, at the end, where both don't fit.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    rank.fixedSize()
                    Spacer(minLength: 0)
                    next.fixedSize()
                }
                VStack(alignment: .leading, spacing: Space.s1) {
                    rank
                    next.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            ProgressBar(value: progress, tone: .ink, size: .sm)
            if let note { Text(verbatim: note).type(.caption, weight: .semibold).foregroundStyle(Palette.ink3) }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Palette.ink)
        .padding(.vertical, Space.s4)
        .padding(.horizontal, tone == .surface ? 18 : Space.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rank: some View {
        // The number never starts a line of its own.
        let words = Text(verbatim: A11yText.levelText(level).replacing(" ", with: "\u{A0}"))
        guard let title else { return words.type(.sheet) }
        let name = Text(verbatim: title).font(TypeRole.levelTitle.font()).foregroundStyle(Palette.ink3)
        return Text("\(words) \(name)").type(.sheet)
    }

    private var next: some View {
        HStack(spacing: 6) {
            if let xpToNext {
                Text(verbatim: A11yText.levelProgressText(level: level, xpToNext: xpToNext, nextLevel: nextLevel, locale: locale))
                    .type(.caption, weight: .bold)
                    .foregroundStyle(Palette.ink3)
            }
            if target != nil {
                ConceptIconView(.chevronRight, size: 16, relativeTo: .footnote)
                    .foregroundStyle(Palette.iconDim)
                    .padding(.trailing, -Space.s1)
            }
        }
    }
}

private struct LevelCardSurface: ViewModifier {
    let tone: LevelCardTone
    var isLit = false

    func body(content: Content) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.card)
        content
            .background(isLit ? Palette.fill : tone == .surface ? Palette.surface : Palette.sunken, in: shape)
            .innerRing(tone == .surface ? Palette.fill2 : .clear, in: shape)
    }
}

private struct LevelCardStyle: ButtonStyle {
    let tone: LevelCardTone
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isLit = configuration.isPressed || isHovered
        configuration.label
            .modifier(LevelCardSurface(tone: tone, isLit: isLit))
            .contentShape(.rounded(Radius.card))
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: isLit)
    }
}

#Preview("LevelCard") {
    VStack(spacing: Space.s4) {
        LevelCard(level: 9, title: "Committed", xpToNext: 340, nextLevel: 10, progress: 0.62, note: "23 days checked in")
        LevelCard(level: 14, title: "Dedicated", xpToNext: 1240, nextLevel: 15, progress: 0.18, note: "12 badges", target: .perform {})
    }
    .padding()
    .background(Palette.page)
}

#Preview("LevelCard, dark, large text") {
    LevelCard(level: 9, title: "Committed", xpToNext: 340, progress: 0.62, note: "23 days checked in", target: .perform {})
        .padding()
        .background(Palette.page)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility3)
}
