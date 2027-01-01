// The landing's lists of words (docs/ios/port/11-screens-home-checkin.md
// §10.1b, §10.2; `src/screens/landing/WordRows.jsx`): a word with its icon and
// a sentence or two, one under another with a line between. On iPad a list may
// stand side by side instead, its icons on the words' own line.

import SwiftUI
import TrackerKit

struct LandingWordList<ID: Hashable & Sendable>: View {
    let words: [LandingWord<ID>]
    var isColumns = false
    let icon: (ID) -> ConceptIcon
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if isColumns, layout == .desktop, !textSize.isAccessibilitySize {
            LandingBoardLayout(columns: 4, leastColumn: 250, gap: 14) {
                ForEach(words) { word in
                    VStack(alignment: .leading, spacing: Space.s1) {
                        HStack(spacing: Space.s2) {
                            ConceptIconView(icon(word.id), size: 20, relativeTo: .callout).foregroundStyle(Palette.ink3)
                            name(word)
                        }
                        text(word)
                    }
                    .padding(.horizontal, Space.s5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            VStack(spacing: 0) {
                ForEach(words) { word in
                    HStack(alignment: .top, spacing: Space.s3) {
                        RowIcon(icon: icon(word.id), size: .s36, tone: .quiet)
                        VStack(alignment: .leading, spacing: 2) {
                            name(word)
                            text(word)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, Space.s4)
                    .hairline(.bottom, word.id == words.last?.id ? .clear : Palette.rule)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func name(_ word: LandingWord<ID>) -> some View {
        Text(verbatim: word.word).type(.row, weight: .heavy, face: .display).foregroundStyle(Palette.ink)
    }

    private func text(_ word: LandingWord<ID>) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: word.text).foregroundStyle(Palette.ink2)
            if let more = word.more { Text(verbatim: more).foregroundStyle(Palette.dim) }
        }
        .type(.secondary, weight: .medium)
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// Words on the page stand 22 in on a phone, as every screen's headings do.
    func landingInset() -> some View { modifier(LandingInset()) }
}

private struct LandingInset: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        content.padding(.horizontal, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
    }
}
