// The rounded square a row leads with: a tracker's glyph on its colour, or a
// lock on the quiet fill (docs/ios/port/10-design-system.md §9.6; the web's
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
    /// The tracker's colour.
    case solid
    /// For what isn't a tracker: a group.
    case neutral
}

struct RowIcon: View {
    private let icon: ConceptIcon
    private let color: TrackerLabel?
    private let size: RowIconSize
    private let tone: RowIconTone

    init(icon: ConceptIcon, color: TrackerLabel? = nil, size: RowIconSize = .s40, tone: RowIconTone = .solid) {
        self.icon = icon
        self.color = color
        self.size = size
        self.tone = tone
    }

    var body: some View {
        Drawing(icon: icon, size: size, tone: tone).trackerLabel(color).accessibilityHidden(true)
    }

    private struct Drawing: View {
        let icon: ConceptIcon
        let size: RowIconSize
        let tone: RowIconTone
        @Environment(\.trackerLabel) private var label

        var body: some View {
            let shape: RoundedRectangle = .rounded(size.radius)
            let glyph = ConceptIconView(icon, size: size == .s32 || tone == .neutral ? 18 : Size.icon, scales: false)
                .frame(width: size.side, height: size.side)
            switch tone {
            case .solid:
                glyph.foregroundStyle(label.palette.onSolid)
                    .background(label.palette.solid, in: shape)
                    .solidRing(in: shape)
            case .neutral:
                glyph.foregroundStyle(Palette.ink).background(Palette.avatar, in: shape)
            }
        }
    }
}

#Preview("RowIcon") {
    HStack {
        RowIcon(icon: .trophy, color: .brick)
        RowIcon(icon: .book, color: .mustard, size: .s36)
        RowIcon(icon: .meditate, color: .moss, size: .s32)
        RowIcon(icon: .lock, tone: .neutral)
    }
    .padding()
    .background(Palette.page)
}

#Preview("RowIcon, dark") {
    HStack {
        RowIcon(icon: .trophy, color: .brick)
        RowIcon(icon: .book, color: .mustard, size: .s36)
        RowIcon(icon: .lock, tone: .neutral)
    }
    .padding()
    .background(Palette.page)
    .preferredColorScheme(.dark)
}
