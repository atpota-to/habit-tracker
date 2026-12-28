// A tracker's mark: its emoji (docs/ios/port/11-screens-home-checkin.md §1.1;
// `src/screens/shared/TrackerGlyph.jsx`; D-36), the one every screen leads a
// tracker with, so Guitar wears 🎸 on Home, a check-in's card, the board and
// its own page. `TrackerGlyph.emoji(for:kind:)` picks it: the tracker's own,
// else the one its kind stands in as (a word in its name, a workout's sport,
// how it is logged, what it is).
//
//     TrackerGlyphView(tracker: tracker)
//     TrackerGlyphView(tracker: tracker, kind: "rating", size: 22)   a check-in card passes its kind
//     TrackerGlyphView(tracker: GlyphSubject(draft))                 a draft, as it would save
//     TrackerGlyphView(emoji: "📚")                                  one already worked out
//
// Decorative: the row or the heading beside it says the tracker's name.
// `size` is the size a line icon had there; the emoji is drawn a touch
// larger, as a picture needs (`LeadMarkView`).

import SwiftUI
import TrackerKit

struct TrackerGlyphView: View {
    private let emoji: String
    private let size: CGFloat
    private let style: Font.TextStyle

    /// - Parameters:
    ///   - kind: A check-in card's. It never changes a tracker's emoji; it is
    ///     passed as the web passes it.
    ///   - emoji: The emoji, when a model has worked it out.
    ///   - style: The text it grows with: that of the words beside it.
    init(
        tracker: GlyphSubject?, kind: String? = nil, emoji: String? = nil, size: CGFloat = Size.icon,
        relativeTo style: Font.TextStyle = .body
    ) {
        self.init(emoji: emoji ?? TrackerGlyph.emoji(for: tracker, kind: kind), size: size, relativeTo: style)
    }

    init(
        tracker: TrackerRef?, kind: String? = nil, emoji: String? = nil, size: CGFloat = Size.icon,
        relativeTo style: Font.TextStyle = .body
    ) {
        self.init(emoji: emoji ?? TrackerGlyph.emoji(for: tracker, kind: kind), size: size, relativeTo: style)
    }

    init(emoji: String, size: CGFloat = Size.icon, relativeTo style: Font.TextStyle = .body) {
        self.emoji = emoji
        self.size = size
        self.style = style
    }

    var body: some View { LeadMarkView(.emoji(emoji), size: size, relativeTo: style) }
}
