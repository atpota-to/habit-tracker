// The sheet of someone else's tracker's tile, on Discover and on a profile's
// Trackers (docs/ios/port/13-screens-social-you.md §2.10;
// `src/screens/friends/DiscoverSheet.jsx`; web spec §10.46): what Track this
// too would copy, said before you copy it. A tile says what kind of tracker it
// is, or its owner's figure; a press on it opens this, with the rest of the
// public record (`FriendsProfile.discoverDetails`): the tracker's emoji, name
// and description, its kind, its goal and how it is set up, whose it is (the
// way to their profile, left out on that profile), what a copy takes, and Track
// this too, or Tracking it once you have your copy. Nothing of its owner's
// entries. Signed out (a profile opened from a shared link) there is no account
// to copy it into: the sheet only reads.
//
// What a press in it leads to happens once the sheet has gone (`Then`): a
// copy's toast belongs on the page, the sheet that asks who can see a health
// tracker can't come up while this one is going, and a page can't be opened
// under a sheet. Until your trackers are read the action holds, as the tile's
// does, and the sheet stays and says why.
//
//     @State private var detail: DiscoverSheet.Open?
//     …
//     PublicTilesGrid(…)              // a tile’s target: detail = DiscoverSheet.Open(row: row)
//         .discoverSheet($detail)

import SwiftUI
import TrackerKit

extension View {
    /// The sheet of the tile that was pressed, over the page its tiles are on.
    /// - Parameter showsOwner: Whose it is; `false` on that person's profile.
    func discoverSheet(_ open: Binding<DiscoverSheet.Open?>, showsOwner: Bool = true) -> some View {
        modifier(PresentsDiscoverSheet(open: open, showsOwner: showsOwner))
    }
}

private struct PresentsDiscoverSheet: ViewModifier {
    @Binding var open: DiscoverSheet.Open?
    let showsOwner: Bool
    @Environment(\.trackThisToo) private var trackThisToo
    @Environment(AppRouter.self) private var router
    /// What a press in the sheet asked for, done once it has closed.
    @State private var after: (row: DiscoveryRow, then: DiscoverSheet.Then)?

    func body(content: Content) -> some View {
        content.sheet(item: $open, onDismiss: finish) { open in
            DiscoverSheet(row: open.row, showsOwner: showsOwner) { after = (open.row, $0) }
        }
    }

    /// The sheet has gone: now the copy, or the page it led to.
    private func finish() {
        guard let (row, then) = after else { return }
        after = nil
        switch then {
        case .track: trackThisToo?.copy(row)
        case .openCopy(let uri): _ = router.openTracker(uri)
        case .profile: _ = router.openProfile(row.did, hint: PersonRef(did: row.did, handle: row.handle))
        }
    }
}

struct DiscoverSheet: View {
    /// The tracker whose sheet is open.
    struct Open: Identifiable {
        let row: DiscoveryRow

        var id: String { row.uri }
    }

    /// What a press asked for, done once the sheet has closed.
    enum Then {
        /// Make your copy.
        case track
        /// Open the copy you have.
        case openCopy(String)
        /// Open its owner's profile.
        case profile
    }

    let row: DiscoveryRow
    var showsOwner = true
    let then: (Then) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let details = FriendsProfile.discoverDetails(
            row, now: clock.now(), cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
        let copy = store.copiesBySource[row.uri]
        let leading = RowIcon(emoji: details.tile.emoji, color: TrackerLabel(rawValue: details.tile.color))
        if let action = ProfilePage.tileAction(copied: copy != nil, own: store.ownRecords, signedOut: isSignedOut) {
            SheetScaffold(title: details.tile.title, leading: leading) {
                about(details, action: action)
            } footer: {
                foot(action, title: details.tile.title, copy: copy)
            }
        } else {
            // With no footer at all: the scaffold keeps room for an empty one.
            SheetScaffold(title: details.tile.title, leading: leading) { about(details, action: nil) }
        }
    }

    private func about(_ details: DiscoverDetails, action: ProfilePage.TrackAction?) -> some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            if !details.description.isEmpty {
                Text(verbatim: details.description).type(.body).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
            }
            ConceptList(label: DiscoverPage.about) {
                ForEach(details.rows) { row in
                    if row.isWide {
                        ListRow(title: row.label, subtitle: row.value)
                    } else {
                        ListRow(title: row.label, value: ListRowValue(row.value), size: .md)
                    }
                }
                if showsOwner {
                    ListRow(
                        title: DiscoverPage.whoseItIs, value: ListRowValue(DiscoverPage.byline(row) ?? RemoteTrackerWords.theirProfile),
                        target: .perform { close(.profile) }, size: .md)
                }
            }
            if case .waits(let wait, _)? = action {
                note(RemoteTrackerWords.copyNote(inSpace: false, waits: wait, own: store.ownRecords))
            } else if action == .track {
                note(RemoteTrackerWords.copyNote(inSpace: false, waits: nil, own: store.ownRecords))
            }
        }
    }

    @ViewBuilder private func foot(_ action: ProfilePage.TrackAction, title: String, copy: RepoRecord?) -> some View {
        switch action {
        case .open:
            Button(RemoteTrackerWords.trackingIt) { if let copy { close(.openCopy(copy.uri)) } }
                .buttonStyle(.concept(.secondary, full: true, icon: .check))
                .accessibilityLabel(Text(verbatim: RemoteTrackerWords.openYourCopy(title)))
        case .track:
            Button(RemoteTrackerWords.trackThisToo) { close(.track) }
                .buttonStyle(.concept(.primary, full: true, icon: .plus))
        case .waits(let wait, let busy):
            // It holds, and the sheet stays: a press says why, as the tile's does.
            Button(RemoteTrackerWords.trackThisToo) { toasts.push(wait.toast) }
                .buttonStyle(.concept(.primary, full: true, icon: .plus, busy: busy, busyLabel: RemoteTrackerWords.loadingYours, waits: true))
        }
    }

    private func note(_ words: String) -> some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 6)
    }

    private func close(_ next: Then) {
        then(next)
        dismiss()
    }
}
