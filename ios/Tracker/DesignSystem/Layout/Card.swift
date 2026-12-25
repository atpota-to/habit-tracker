// A panel (docs/ios/port/10-design-system.md §9.2; the web's `Card.jsx`): "This
// week", "Friends today", a promo on a tint.

import SwiftUI
import TrackerKit

nonisolated enum CardTone: Equatable, Sendable {
    /// The surface with a quiet line round it.
    case surface
    case sunken
    /// A tracker's tint. Everything inside takes its colour.
    case tint(TrackerLabel)
}

nonisolated enum CardPadding: Sendable, CaseIterable {
    case md
    case lg
    /// For rows that run to the card's foot.
    case list

    var insets: EdgeInsets {
        switch self {
        case .md: EdgeInsets(top: 20, leading: 20, bottom: 20, trailing: 20)
        case .lg: EdgeInsets(top: 22, leading: 24, bottom: 16, trailing: 24)
        case .list: EdgeInsets(top: 20, leading: 20, bottom: 8, trailing: 20)
        }
    }
}

struct ConceptCard<Content: View>: View {
    private let title: String?
    private let headingLevel: Int
    private let meta: String?
    private let action: SectionAction?
    private let tone: CardTone
    private let pad: CardPadding
    private let content: Content

    /// - Parameter title: Its heading, which also names it to VoiceOver. `meta`
    ///   and `action` are the heading's, as a `SectionBlock`'s, and need one.
    init(
        title: String? = nil, headingLevel: Int = 2, meta: String? = nil, action: SectionAction? = nil,
        tone: CardTone = .surface, pad: CardPadding = .md, @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.meta = meta
        self.action = action
        self.tone = tone
        self.pad = pad
        self.content = content()
    }

    var body: some View {
        if let title {
            card.accessibilityElement(children: .contain).accessibilityLabel(Text(verbatim: title))
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { ConceptCardHead(title: title, headingLevel: headingLevel, meta: meta, action: action) }
            content
        }
        .conceptCard(tone: tone, pad: pad)
    }
}

/// A panel's heading.
struct ConceptCardHead: View {
    let title: String
    var headingLevel = 2
    var meta: String?
    var action: SectionAction?

    var body: some View {
        // The head is 44 high for its action: pulled up, its words sit where
        // the card's padding ends.
        SectionHead(title: title, headingLevel: headingLevel, meta: meta, action: action)
            .padding(.top, -10)
            .padding(.bottom, Space.s1)
    }
}

extension View {
    /// The panel itself, for what is a card on iPad and lies on a phone's page:
    /// one view with the panel (`isShown`) and without keeps what is in it.
    func conceptCard(isShown: Bool = true, tone: CardTone = .surface, pad: CardPadding = .md) -> some View {
        modifier(CardFacePanel(isShown: isShown, tone: tone, pad: pad))
    }
}

private struct CardFacePanel: ViewModifier {
    let isShown: Bool
    let tone: CardTone
    let pad: CardPadding

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(isShown ? pad.insets : EdgeInsets())
            .foregroundStyle(Palette.ink)
            .background(isShown ? fill : .clear, in: .rounded(Radius.cardLarge))
            .innerRing(isShown && tone == .surface ? Palette.fill2 : .clear, in: .rounded(Radius.cardLarge))
            .trackerLabel(label)
    }

    private var fill: Color {
        switch tone {
        case .surface: Palette.surface
        case .sunken: Palette.sunken
        case .tint(let label): label.palette.tint
        }
    }

    private var label: TrackerLabel? {
        if case .tint(let label) = tone { label } else { nil }
    }
}

#Preview("ConceptCard") {
    ScrollView {
        VStack(spacing: Space.s4) {
            ConceptCard(title: "This week", action: SectionAction(label: "All trackers", target: .perform {}), pad: .lg) {
                Text(verbatim: "Its rows").type(.body)
            }
            ConceptCard(title: "Friends today", meta: "3 of 5", pad: .list) { Text(verbatim: "Its rows").type(.body) }
            ConceptCard(tone: .sunken) { Text(verbatim: "Sunken").type(.body) }
            ConceptCard(tone: .tint(.brick)) { Text(verbatim: "Autumn kilometres").type(.section) }
        }
        .padding()
    }
    .background(Palette.canvas)
}

#Preview("ConceptCard, dark, large text") {
    ConceptCard(title: "This week", action: SectionAction(label: "All trackers", target: .perform {})) {
        Text(verbatim: "Its rows").type(.body)
    }
    .padding()
    .background(Palette.canvas)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
