// "What else it does", the landing's section under its board (docs/ios/port/
// 11-screens-home-checkin.md §10.1b; `src/screens/landing/Features.jsx`):
// three cards, each with a sample of three rows drawn as the app draws a row,
// then four shorter items in words. The words and the samples are
// `LandingFeatures`; nothing here is a control.

import SwiftUI
import TrackerKit

struct FeaturesView: View {
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: layout == .phone ? Space.s2 : Space.s8) {
            if layout == .phone || textSize.isAccessibilitySize {
                VStack(spacing: layout == .phone ? 10 : 14) { cards }
            } else {
                // The board's own columns, the wide card on two of them.
                LandingBoardLayout(columns: 4, leastColumn: 250, gap: 14) { cards }
            }
            LandingWordList(words: LandingNote.words, isColumns: true) { $0.icon }
                .padding(.top, layout == .phone ? Space.s2 : 0)
                .landingInset()
        }
    }

    private var cards: some View {
        ForEach(LandingFeatures.cards) { card in
            FeatureCard(card: card).landingSpan(columns: card.id == LandingFeatures.cards.first?.id ? 2 : 1)
        }
    }
}

private struct FeatureCard: View {
    let card: LandingFeatures.Card
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            VStack(alignment: .leading, spacing: 6) {
                FlowLayout(spacing: Space.s2) {
                    Text(verbatim: card.title).type(.section).foregroundStyle(Palette.ink).heading(3)
                    if let tag = card.tag { LandingTag(tag) }
                }
                Text(verbatim: card.text).type(.secondary, weight: .medium).foregroundStyle(Palette.ink2)
                    .frame(maxWidth: 480, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
            // At the card's foot, so the three samples line up.
            if layout != .phone { Spacer(minLength: 0) }
            VStack(spacing: 0) {
                ForEach(card.rows) { row in
                    SampleRow(row: row).hairline(.top)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Sample: \(card.sample)"))
        }
        .frame(maxWidth: .infinity, maxHeight: layout == .phone ? nil : .infinity, alignment: .topLeading)
        .conceptCard(pad: .list)
        .accessibilityElement(children: .contain)
    }
}

private struct SampleRow: View {
    let row: LandingFeatures.Row
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(spacing: Space.s3) {
            mark
            // Where it counts from stands at the row's end on iPad, and under
            // the words on a phone, where an address is as long as the row.
            if layout == .phone || textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 6) {
                    words
                    source
                }
                Spacer(minLength: 0)
            } else {
                words
                Spacer(minLength: 0)
                source
            }
        }
        .padding(.vertical, 7)
        .frame(minHeight: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [row.name, row.reading, row.from.map { "from \($0)" }].compactMap(\.self).joined(separator: ", ")))
    }

    @ViewBuilder private var mark: some View {
        switch row.mark {
        case .tracker(let emoji, let color): RowIcon(emoji: emoji, color: color, size: .s36)
        case .face(let initials): Avatar(name: row.name, initials: initials, size: .s36)
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: row.name).type(.rowSm, weight: .bold).foregroundStyle(Palette.ink)
            Text(verbatim: row.reading).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
        }
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    @ViewBuilder private var source: some View {
        if let from = row.from { Chip(from, tone: .neutral, size: .sm, icon: .plug) }
    }
}

/// "Sample" under the board, "Beta" beside Groups.
struct LandingTag: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.micro, weight: .heavy).foregroundStyle(Palette.ink2)
            .padding(.vertical, 2).padding(.horizontal, Space.s2)
            .background(Palette.fillOn, in: .capsule)
    }
}

private extension LandingNote {
    var icon: ConceptIcon {
        switch self {
        case .checkins: .check
        case .library: .book
        case .workouts: .run
        case .agent: .bubble
        }
    }
}

#Preview("FeaturesView") {
    ScrollView { FeaturesView().padding() }.background(Palette.page)
}

#Preview("FeaturesView, iPad") {
    ScrollView { FeaturesView().padding() }.background(Palette.canvas).environment(\.layoutMode, .desktop)
}
