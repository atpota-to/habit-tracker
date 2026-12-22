// A badge (docs/ios/port/13-screens-social-you.md §10.4;
// `src/screens/you/BadgeIcon.jsx`): a round icon on a label's tint, in the
// label's ink. One still to earn is the same circle in the avatar's grey. The
// words beside it say which it is, so VoiceOver skips it.

import SwiftUI
import TrackerKit

nonisolated enum BadgeSize: Sendable, CaseIterable {
    /// Beside your name, and in a choice card.
    case small
    /// Beside your name on iPad.
    case head
    /// In the stack on You.
    case medium
    /// A row of the ones still to earn.
    case large

    var diameter: CGFloat {
        switch self {
        case .small: 24
        case .head: 32
        case .medium: 34
        case .large: 44
        }
    }

    var glyph: CGFloat {
        switch self {
        case .small: 13
        case .head, .medium: 17
        case .large: 22
        }
    }
}

struct BadgeIcon: View {
    private let look: BadgeLook
    private let size: BadgeSize
    private let locked: Bool

    /// - Parameter id: `YouSettings.badgeLook(_:)`'s: one it doesn't know is a
    ///   grey star.
    init(_ id: String, size: BadgeSize = .medium, locked: Bool = false) {
        look = YouSettings.badgeLook(id)
        self.size = size
        self.locked = locked
    }

    var body: some View {
        ConceptIconView(icon, size: size.glyph, scales: false)
            .foregroundStyle(locked ? Palette.dim : look.color.palette.ink)
            .frame(width: size.diameter, height: size.diameter)
            .background(locked ? Palette.avatar : look.color.palette.tint, in: .circle)
            .accessibilityHidden(true)
    }

    private var icon: ConceptIcon { ConceptIcon(rawValue: look.icon) ?? .star }
}

/// Up to three badges, each over the one before.
struct BadgeStack: View {
    private let ids: [String]
    private let ring: Color

    /// - Parameter ring: What the stack stands on, which cuts each badge out of
    ///   the one under it.
    init(ids: [String], ring: Color = Palette.page) {
        self.ids = Array(ids.prefix(3))
        self.ring = ring
    }

    var body: some View {
        HStack(spacing: -Space.s2) {
            ForEach(ids, id: \.self) { BadgeIcon($0).outerRing(ring, width: 2, in: .circle) }
        }
        .accessibilityHidden(true)
    }
}

#Preview("BadgeIcon") {
    VStack(alignment: .leading, spacing: Space.s4) {
        ForEach(BadgeSize.allCases, id: \.self) { size in
            HStack {
                BadgeIcon("onFire", size: size)
                BadgeIcon("centurion", size: size)
                BadgeIcon("ambassador", size: size, locked: true)
            }
        }
        BadgeStack(ids: ["onFire", "firstSteps", "centurion"])
    }
    .padding()
    .background(Palette.page)
}

#Preview("BadgeIcon, dark") {
    HStack(spacing: Space.s4) {
        BadgeStack(ids: ["onFire", "firstSteps", "centurion"])
        BadgeIcon("firstSteps", locked: true)
    }
    .padding()
    .background(Palette.page)
    .preferredColorScheme(.dark)
}
