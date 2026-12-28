// What a row, a tile, a card or a hero leads with (docs/ios/port/
// 10-design-system.md §7.1; D-37): a tracker's emoji, or a line icon for what
// is not a tracker (a group, a lock, Apple Health). The web's primitives take
// any node there; this is the two it passes.
//
//     LeadMarkView(.emoji("🎸"), size: 20)      a tracker: `TrackerGlyph.emoji(for:)`
//     LeadMarkView(.icon(.lock), size: 18)      what is not one
//     EmojiView("🎸", size: 22)                 the emoji alone, at a font size
//
// Decorative: the row, the heading or the button around it says the words.
// `EmojiView` lives in ConceptIcon.swift, the one icon file the widget
// extension compiles too.

import SwiftUI
import TrackerKit

nonisolated enum LeadMark: Sendable, Hashable {
    case icon(ConceptIcon)
    case emoji(String)

    /// An emoji when there is one, else the icon, else nothing: what a
    /// primitive that takes both draws.
    init?(emoji: String?, icon: ConceptIcon?) {
        if let emoji, !emoji.isEmpty {
            self = .emoji(emoji)
        } else if let icon {
            self = .icon(icon)
        } else {
            return nil
        }
    }

    var isEmoji: Bool {
        if case .emoji = self { true } else { false }
    }
}

/// A mark at the size a line icon has there. An emoji is drawn a touch larger,
/// as a picture needs (`src/screens/shared/TrackerGlyph.jsx`: 1.1 times,
/// rounded).
struct LeadMarkView: View {
    private let mark: LeadMark
    private let size: CGFloat
    private let style: Font.TextStyle
    private let scales: Bool
    private let fits: Bool

    /// The emoji's font size where a line icon is `size`.
    nonisolated static func emojiSize(_ size: CGFloat) -> CGFloat { (size * 1.1).rounded() }

    /// - Parameter fits: The emoji's box is the icon's own, `size` square,
    ///   where the layout is measured from it (a choice tile); the emoji is
    ///   then drawn smaller, not larger.
    init(
        _ mark: LeadMark, size: CGFloat = Size.icon, relativeTo style: Font.TextStyle = .body, scales: Bool = true,
        fits: Bool = false
    ) {
        self.mark = mark
        self.size = size
        self.style = style
        self.scales = scales
        self.fits = fits
    }

    var body: some View {
        switch mark {
        case .icon(let icon):
            ConceptIconView(icon, size: size, relativeTo: style, scales: scales)
        case .emoji(let emoji):
            EmojiView(emoji, size: fits ? size / 1.2 : Self.emojiSize(size), relativeTo: style, scales: scales)
        }
    }
}

#Preview("Marks") {
    HStack(spacing: Space.s4) {
        LeadMarkView(.emoji("🎸"))
        LeadMarkView(.emoji("🏃🏽‍♀️"), size: 24)
        LeadMarkView(.emoji("🇯🇵"), size: 16)
        LeadMarkView(.icon(.lock))
    }
    .padding()
    .foregroundStyle(Palette.ink)
    .background(Palette.page)
}
