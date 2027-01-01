// The rounded square a row leads with: a tracker's emoji on its colour's
// tint (D-37; a solid tile hid an emoji of its own hue), or a lock on the
// quiet fill (docs/ios/port/10-design-system.md §9.6; the web's
// `ListRow.jsx#RowIcon`).

import SwiftUI
import TrackerKit

nonisolated enum RowIconSize: Sendable, CaseIterable {
    case s32
    /// `TrackerRow`'s own.
    case s36
    case s40

    var side: CGFloat {
        switch self {
        case .s32: 32
        case .s36: 36
        case .s40: 40
        }
    }

    var radius: CGFloat {
        switch self {
        case .s32: Radius.cell
        case .s36: Radius.trackerRowIcon
        case .s40: Radius.segment
        }
    }
}

nonisolated enum RowIconTone: Sendable, CaseIterable {
    /// The tracker's colour: its tint, under its emoji or a line icon in its ink.
    case tint
    /// For what isn't a tracker: a group.
    case neutral
    /// A word's, quieter than the word: the landing's lists.
    case quiet
}

struct RowIcon: View {
    private let mark: LeadMark
    private let color: TrackerLabel?
    private let size: RowIconSize
    private let tone: RowIconTone

    init(icon: ConceptIcon, color: TrackerLabel? = nil, size: RowIconSize = .s40, tone: RowIconTone = .tint) {
        self.init(mark: .icon(icon), color: color, size: size, tone: tone)
    }

    /// A tracker's or a challenge's: `TrackerGlyph.emoji(for:)`.
    init(emoji: String, color: TrackerLabel? = nil, size: RowIconSize = .s40, tone: RowIconTone = .tint) {
        self.init(mark: .emoji(emoji), color: color, size: size, tone: tone)
    }

    init(mark: LeadMark, color: TrackerLabel? = nil, size: RowIconSize = .s40, tone: RowIconTone = .tint) {
        self.mark = mark
        self.color = color
        self.size = size
        self.tone = tone
    }

    var body: some View {
        Drawing(mark: mark, size: size, tone: tone).trackerLabel(color).accessibilityHidden(true)
    }

    private struct Drawing: View {
        let mark: LeadMark
        let size: RowIconSize
        let tone: RowIconTone
        @Environment(\.trackerLabel) private var label

        var body: some View {
            let shape: RoundedRectangle = .rounded(size.radius)
            let glyph = LeadMarkView(mark, size: size == .s32 || tone == .neutral ? 18 : Size.icon, scales: false)
                .frame(width: size.side, height: size.side)
            switch tone {
            case .tint:
                glyph.foregroundStyle(label.palette.ink).background(label.palette.tint, in: shape)
            case .neutral:
                glyph.foregroundStyle(Palette.ink).background(Palette.avatar, in: shape)
            case .quiet:
                glyph.foregroundStyle(Palette.ink3).background(Palette.sunken, in: shape)
            }
        }
    }
}

#Preview("RowIcon") {
    HStack {
        RowIcon(emoji: "🏆", color: .brick)
        RowIcon(emoji: "📖", color: .mustard, size: .s36)
        RowIcon(emoji: "🧘", color: .moss, size: .s32)
        RowIcon(emoji: "🎸", color: .ownSample)
        RowIcon(icon: .lock, tone: .neutral)
        RowIcon(icon: .globe, size: .s36, tone: .quiet)
    }
    .padding()
    .background(Palette.page)
}

#Preview("RowIcon, dark") {
    HStack {
        RowIcon(emoji: "🏆", color: .brick)
        RowIcon(emoji: "📖", color: .mustard, size: .s36)
        RowIcon(emoji: "🎸", color: .ownSample)
        RowIcon(icon: .lock, tone: .neutral)
    }
    .padding()
    .background(Palette.page)
    .preferredColorScheme(.dark)
}
