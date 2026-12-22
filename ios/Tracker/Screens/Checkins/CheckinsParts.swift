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

/// The check-ins record couldn't be read, which is never told as none. Offline
/// there is no Try again: they load by themselves when the device is back.
struct CheckinsUnloadedCard: View {
    /// The page's, which outlives the card.
    let retry: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        // A read that fails again puts up a new card, which is announced again.
        card.id(retry.attempt).saysLoadError(true)
    }

    @ViewBuilder private var card: some View {
        let title = "Your check-ins haven’t loaded yet"
        if sync.online {
            EmptyState(title: title, message: "This device couldn’t read them just now.", icon: .alert, live: true) {
                Button("Try again") { retry.press() }
                    .buttonStyle(.concept(
                        .secondary, size: .sm, busy: retry.isBusy(storeRetrying: store.retrying), busyLabel: "Loading"))
            }
        } else {
            EmptyState(title: title, message: "You’re offline, so this device can’t read them yet.", icon: .alert, live: true)
        }
    }
}

/// Move up and Move down, for a finger, a keyboard and VoiceOver alike.
struct MoveButtons: View {
    /// The row's: "Move Evening up".
    let name: String
    let isFirst: Bool
    let isLast: Bool
    /// -1 is up, 1 down.
    let move: (Int) -> Void

    var body: some View {
        HStack(spacing: Space.s1) {
            IconButton(label: "Move \(name) up", icon: .chevronDown, iconSize: 20) { move(-1) }
                // Its circle is the same either way up.
                .rotationEffect(.degrees(180))
                .disabled(isFirst)
            IconButton(label: "Move \(name) down", icon: .chevronDown, iconSize: 20) { move(1) }
                .disabled(isLast)
        }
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
