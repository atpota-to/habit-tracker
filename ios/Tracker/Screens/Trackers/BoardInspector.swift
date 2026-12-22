// The panel beside the board on iPad (docs/ios/port/12-screens-trackers.md
// §4.6; artboard DD3; `Board.jsx`'s Inspector): the tracker the board selected.
// Its body and its foot are A5.8's (`TrackerBodyView`, `TrackerFootView`), not
// built yet; the head, Edit, Close and the way to the page work.

import SwiftUI
import TrackerKit

struct BoardInspector: View {
    let tracker: TrackerRef
    let onClose: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        let name = tracker.nameWord(or: "Tracker")
        InspectorPanel(
            title: name, icon: { RowIcon(icon: ConceptIcon(TrackerGlyph.name(for: tracker)), color: TrackerLabels.colorIdOf(tracker)) },
            titleFocusable: true,
            actions: {
                Button("Edit") { router.openTrackerSettings(tracker.uri) }.buttonStyle(.concept(.secondary, size: .sm))
                    .accessibilityLabel(Text(verbatim: "Edit \(tracker.nameWord(or: "tracker"))"))
            },
            onClose: onClose
        ) {
            Button("Open \(tracker.nameWord(or: "the tracker"))’s page") { router.openTracker(tracker.uri) }
                .buttonStyle(.concept(.text, size: .sm))
        }
    }
}
