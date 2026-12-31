// Where a tracker is asked, its goal, where it comes from and who can see it
// (docs/ios/port/12-screens-trackers.md §7.3.2, artboards D6 and DD3;
// `src/screens/tracker/TrackerBody.jsx#AboutRows`). Each row opens where it is
// changed.

import SwiftUI
import TrackerKit

struct AboutRows: View {
    let tracker: TrackerRef
    let now: Date
    /// False on someone else's, whose rows only say it.
    var editable = true
    @TrackerPageModel private var page
    @Environment(AppRouter.self) private var router

    var body: some View {
        ConceptList(label: "About this tracker") {
            ForEach(page.about(tracker, now: now, editable: editable)) { row in
                if let visibility = row.visibility {
                    ListRow(
                        title: row.title, a11yValue: row.value, target: target(row), size: .md, leading: { EmptyView() },
                        subtitle: { EmptyView() },
                        value: {
                            HStack(spacing: 6) {
                                ConceptIconView(Self.icon(visibility), size: 16, relativeTo: .subheadline)
                                Text(verbatim: row.value)
                            }
                        }
                    )
                    .opens(route(row))
                } else {
                    ListRow(title: row.title, value: ListRowValue(row.value), target: target(row), size: .md).opens(route(row))
                }
            }
        }
        if TrackerPage.visibilityOf(tracker).kind == .space {
            // "A private space" always comes with the sentence about encryption.
            PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), size: .md) {
                Text(verbatim: "Only the space's members can ask for \(page.name(of: tracker, or: "this tracker")).")
            }
            .padding(.horizontal, 6)
        }
        if let note = TrackerPageLog.columnPrivacyNote(tracker) {
            PrivacyNote(kind: note.kind == .space ? .space(notEncrypted: SpaceCopy.notEncrypted) : .offProfile, size: .md) {
                Text(verbatim: note.text)
            }
            .padding(.horizontal, 6)
        }
    }

    static func icon(_ visibility: VisibilityKind) -> ConceptIcon {
        switch visibility {
        case .public: .globe
        case .offProfile: .eyeOff
        case .space: .lock
        }
    }

    private func route(_ row: TrackerAboutRow) -> AppRoute {
        switch row.target {
        case .checkins: .checkins
        case .checkin(let id): .checkinSetup(id: id)
        case .settings(let section): .trackerSettings(uri: tracker.uri, section: section)
        }
    }

    private func target(_ row: TrackerAboutRow) -> ActionTarget? {
        guard editable else { return nil }
        return .perform {
            switch row.target {
            case .checkins: router.openCheckins()
            case .checkin(let id): router.openCheckinSetup(id)
            case .settings(let section): router.openTrackerSettings(tracker.uri, section: section)
            }
        }
    }
}
