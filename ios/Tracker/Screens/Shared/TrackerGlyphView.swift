// A tracker's line glyph (docs/ios/port/11-screens-home-checkin.md §1.1;
// `src/screens/shared/TrackerGlyph.jsx`): the one every screen leads a tracker
// with, so Run wears the same run glyph on Home, a check-in's card, the board
// and its own page. `TrackerGlyph.name(for:kind:)` picks it.
//
//     TrackerGlyphView(tracker: tracker)
//     TrackerGlyphView(tracker: tracker, kind: "rating", size: 22)   a check-in card passes its kind
//     TrackerGlyphView(tracker: GlyphSubject(draft))                 a draft, as it would save
//     TrackerGlyphView(name: .book)                                  one already worked out
//
// Decorative: the row or the heading beside it says the tracker's name.

import SwiftUI
import TrackerKit

struct TrackerGlyphView: View {
    private let name: GlyphName
    private let size: CGFloat
    private let style: Font.TextStyle

    /// - Parameters:
    ///   - kind: A check-in card's, for a tracker that doesn't say how it is
    ///     logged.
    ///   - name: The glyph, when a model has worked it out.
    ///   - style: The text it grows with: that of the words beside it.
    init(
        tracker: GlyphSubject?, kind: String? = nil, name: GlyphName? = nil, size: CGFloat = Size.icon,
        relativeTo style: Font.TextStyle = .body
    ) {
        self.init(name: name ?? TrackerGlyph.name(for: tracker, kind: kind), size: size, relativeTo: style)
    }

    init(
        tracker: TrackerRef?, kind: String? = nil, name: GlyphName? = nil, size: CGFloat = Size.icon,
        relativeTo style: Font.TextStyle = .body
    ) {
        self.init(name: name ?? TrackerGlyph.name(for: tracker, kind: kind), size: size, relativeTo: style)
    }

    init(name: GlyphName, size: CGFloat = Size.icon, relativeTo style: Font.TextStyle = .body) {
        self.name = name
        self.size = size
        self.style = style
    }

    var body: some View { ConceptIconView(ConceptIcon(name), size: size, relativeTo: style) }
}
