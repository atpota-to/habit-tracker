// A project's card: its next step, ticked off at a tap (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `CardInput.jsx#ProjectCard`).

import SwiftUI
import TrackerKit

struct ProjectCardInput: View {
    let ask: CheckinCardAsk
    @Environment(TrackerStore.self) private var store

    var body: some View {
        CheckinLineInput(
            card: CheckinFlow.projectCard(ask.tracker, steps: store.projectMilestoneStatus(ask.tracker), reviewing: ask.reviewing),
            ask: ask)
    }
}

/// A line and one white button, on a card with nothing to type.
struct CheckinLineInput: View {
    let card: LineCard
    let ask: CheckinCardAsk
    @Environment(AppRouter.self) private var router
    @Environment(\.trackerLabel) private var label

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(verbatim: card.text).type(.body, weight: .semibold).foregroundStyle(label.palette.onSolidDim)
                .fixedSize(horizontal: false, vertical: true)
            Button(card.button, action: press).buttonStyle(.concept(.onSolid, full: true))
        }
    }

    private func press() {
        switch card.press {
        case .keep: ask.keep()
        // What is answered so far is kept, and the check-in carries on from here.
        case .open: router.openTracker(ask.item.uri)
        case .step(let id): ask.answer(.step(id))
        }
    }
}
