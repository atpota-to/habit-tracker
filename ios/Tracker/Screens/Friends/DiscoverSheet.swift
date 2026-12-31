// A Discover tile's sheet (docs/ios/port/13-screens-social-you.md §2.10;
// `src/screens/friends/DiscoverSheet.jsx`; web spec §10.41): what Track this
// too would copy, said before you copy it. A Discover tile says only what kind
// of tracker it is; a press on it opens this, with the rest of the public
// record (`FriendsProfile.discoverDetails`): the tracker's emoji, name and
// description, its kind, its goal and how it is set up, whose it is (the way
// to their profile), what a copy takes, and Track this too, or Tracking it
// once you have your copy. Nothing of its owner's entries.
//
// What a press in it leads to happens once the sheet has gone (`Then`): a
// copy's toast belongs on the page, the sheet that asks who can see a health
// tracker can't come up while this one is going, and a page can't be opened
// under a sheet. Until your trackers are read the action holds, as the tile's
// does, and the sheet stays and says why.

import SwiftUI
import TrackerKit

struct DiscoverSheet: View {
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
    let then: (Then) -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let details = FriendsProfile.discoverDetails(
            row, now: clock.now(), cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
        let copy = store.copiesBySource[row.uri]
        let action = ProfilePage.tileAction(copied: copy != nil, own: store.ownRecords, signedOut: false)
        SheetScaffold(
            title: details.tile.title,
            leading: RowIcon(emoji: details.tile.emoji, color: TrackerLabel(rawValue: details.tile.color))
        ) {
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
                    ListRow(
                        title: DiscoverPage.whoseItIs, value: ListRowValue(DiscoverPage.byline(row) ?? RemoteTrackerWords.theirProfile),
                        target: .perform { close(.profile) }, size: .md)
                }
                if case .waits(let wait, _)? = action {
                    note(RemoteTrackerWords.copyNote(inSpace: false, waits: wait, own: store.ownRecords))
                } else if action == .track {
                    note(RemoteTrackerWords.copyNote(inSpace: false, waits: nil, own: store.ownRecords))
                }
            }
        } footer: {
            switch action {
            case .open:
                Button(RemoteTrackerWords.trackingIt) { if let copy { close(.openCopy(copy.uri)) } }
                    .buttonStyle(.concept(.secondary, full: true, icon: .check))
                    .accessibilityLabel(Text(verbatim: RemoteTrackerWords.openYourCopy(details.tile.title)))
            case .track:
                Button(RemoteTrackerWords.trackThisToo) { close(.track) }
                    .buttonStyle(.concept(.primary, full: true, icon: .plus))
            case .waits(let wait, let busy):
                // It holds, and the sheet stays: a press says why, as the tile's does.
                Button(RemoteTrackerWords.trackThisToo) { toasts.push(wait.toast) }
                    .buttonStyle(.concept(.primary, full: true, icon: .plus, busy: busy, busyLabel: RemoteTrackerWords.loadingYours, waits: true))
            case nil: EmptyView()
            }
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
