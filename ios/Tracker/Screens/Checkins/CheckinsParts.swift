// What the check-ins' two pages share (docs/ios/port/11-screens-home-checkin.md
// §6, §7; `Checkins.module.css`): a section's panel, the card that says they
// haven't loaded, and a row's two move buttons.

import SwiftUI
import TrackerKit

/// The column both pages stand in on iPad.
let checkinsMeasure: CGFloat = 680

/// A section: a panel on the canvas on iPad, the page itself on a phone.
struct CheckinsPanel<Content: View>: View {
    private let title: String?
    private let isList: Bool
    private let content: Content
    @Environment(\.layoutMode) private var layout

    /// - Parameter isList: Rows, which bring most of their own room.
    init(title: String? = nil, isList: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.isList = isList
        self.content = content()
    }

    var body: some View {
        let isPanel = layout == .desktop
        Group {
            if let title { SectionBlock(title: title) { content } } else { content }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, isPanel ? Space.s5 : 0)
        .padding(.vertical, isPanel ? (isList ? Space.s3 : Space.s5) : 0)
        .background(isPanel ? Palette.surface : .clear, in: .rounded(Radius.cardLarge))
        .innerRing(isPanel ? Palette.fill2 : .clear, in: .rounded(Radius.cardLarge))
    }
}

/// The check-ins record couldn't be read, which is never told as none.
struct CheckinsUnloadedCard: View {
    /// The page's, which outlives the card.
    let retry: LoadRetry

    var body: some View {
        LoadFailedCard(
            title: "Your check-ins haven’t loaded yet", message: "This device couldn’t read them just now.",
            offlineMessage: "You’re offline, so this device can’t read them yet.", size: .sm, retry: retry)
    }
}

/// Move up and Move down, for a finger, a keyboard and VoiceOver alike.
struct MoveButtons: View {
    /// The row's: "Move Evening up".
    let name: String
    let isFirst: Bool
    let isLast: Bool
    /// The row's, "1 of 3". With it a button stays in reach at its end and says
    /// this, so focus isn't lost there.
    var place: String?
    /// -1 is up, 1 down.
    let move: (Int) -> Void

    var body: some View {
        HStack(spacing: Space.s1) {
            // Its circle is the same either way up.
            button("up", by: -1, isAtEnd: isFirst).rotationEffect(.degrees(180))
            button("down", by: 1, isAtEnd: isLast)
        }
    }

    private func button(_ way: String, by delta: Int, isAtEnd: Bool) -> some View {
        IconButton(label: "Move \(name) \(way)", icon: .chevronDown, iconSize: 20, waits: isAtEnd) { move(delta) }
            .accessibilityHint(Text(verbatim: isAtEnd ? place ?? "" : ""))
            .disabled(isAtEnd && place == nil)
    }
}

extension ReorderDifference.Destination.Position {
    /// What it was dropped before; nil for the end.
    var next: ItemID? {
        switch self {
        case .before(let next): next
        case .end: nil
        @unknown default: nil
        }
    }
}
