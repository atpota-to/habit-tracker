// One tracker in the list (docs/ios/port/12-screens-trackers.md §2.5;
// `TrackerListRow.jsx`): its colour and icon, its name, the reading under it,
// its metrics as read-only lines, and its one-tap action. The row opens the
// tracker's page. Its swipe repeats the tap, and holding it shows its tile.

import SwiftUI
import TrackerKit

struct TrackerListRow: View {
    let tracker: TrackerRef
    let now: Date
    let isLast: Bool
    let kept: KeptWords<TrackersViewModel.RowWords>
    @TrackersModel private var model
    @OneTapModel private var oneTap
    @Environment(AppRouter.self) private var router

    var body: some View {
        ClockReader(of: tracker.uri) { clock in
            let words = kept.words(for: model.facts(tracker, now: now, clock: clock)) { model.words($0, now: now) }
            TrackerRow(
                color: TrackerLabels.colorIdOf(tracker), icon: ConceptIcon(TrackerGlyph.name(for: tracker)), name: name, subtitle: words.reading,
                target: .navigate(route), action: words.tap.map(button), details: words.details
            )
            .hairline(.bottom, isLast ? .clear : Palette.line)
            .swipeActions(edge: .trailing) { swipes(words.tap) }
        }
        .opens(route)
        .contextMenu {
            TrackerMenu(tracker: tracker)
        } preview: {
            BoardTilePreview(tracker: tracker, model: model.tile(model.facts(tracker, now: now), now: now))
        }
    }

    private var name: String { tracker.nameWord(or: "Untitled") }
    private var route: AppRoute { .tracker(uri: tracker.uri, suffix: nil) }

    /// What the button says and does.
    private func button(_ tap: OneTapAction) -> TrackerRowAction {
        let target = ActionTarget.perform { oneTap.press(tap, on: tracker) }
        return switch tap.kind {
        case .toggle: TrackerRowAction(label: tap.ariaLabel, icon: .check, kind: .toggle, pressed: tap.pressed, target: target)
        case .step: TrackerRowAction(label: tap.ariaLabel, icon: .plus, target: target)
        case .start: TrackerRowAction(label: tap.ariaLabel, text: tap.label, icon: .play, wide: true, target: target)
        case .stop: TrackerRowAction(label: tap.ariaLabel, text: tap.label, icon: .stop, kind: .solid, wide: true, target: target)
        // The row's own page again: a second way in for a pointer.
        case .open: TrackerRowAction(label: tap.ariaLabel, text: tap.label, target: .navigate(route), sameAsRow: true)
        case .library: TrackerRowAction(label: tap.ariaLabel, text: tap.label, target: target)
        case .sheet:
            TrackerRowAction(label: OneTap.sheetWord(for: tracker).ariaLabel, text: OneTap.sheetWord(for: tracker).text, target: target)
        }
    }

    @ViewBuilder private func swipes(_ tap: OneTapAction?) -> some View {
        if let tap, tap.kind != .open {
            let word = tap.kind == .sheet ? OneTap.sheetWord(for: tracker).ariaLabel : tap.ariaLabel
            Button { oneTap.press(tap, on: tracker) } label: {
                Label { Text(verbatim: word) } icon: { ConceptIconView(TrackerListRow.icon(tap.kind)) }
            }
            .tint(TrackerLabels.colorIdOf(tracker).palette.solid)
            if tap.kind == .toggle || tap.kind == .step {
                // An exact amount, or another day.
                Button { oneTap.openLog(tracker) } label: { Label { Text(verbatim: "Log \(name)") } icon: { ConceptIconView(.pencil) } }
                    .tint(Palette.ink3)
            }
        }
    }

    private static func icon(_ kind: OneTapKind) -> ConceptIcon {
        switch kind {
        case .toggle: .check
        case .start: .play
        case .stop: .stop
        case .step, .sheet, .library, .open: .plus
        }
    }
}

/// What holding a tracker offers, in the list and on the board.
struct TrackerMenu: View {
    let tracker: TrackerRef
    @OneTapModel private var oneTap
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    var body: some View {
        Button("Open \(tracker.nameWord(or: "Untitled"))", systemImage: "arrow.up.right") { router.openTracker(tracker.uri) }
        // None on one that is archived or fills itself in; a game and a
        // project are logged on their own page.
        if let tap = oneTap.action(for: tracker, now: clock.now()), tap.kind != .open {
            let log = Library.libraryOf(tracker).map { Library.info($0).words.add } ?? "Log"
            Button(log, systemImage: "plus") { tap.kind == .library ? oneTap.press(tap, on: tracker) : oneTap.openLog(tracker) }
        }
        Button("Edit", systemImage: "slider.horizontal.3") { router.openTrackerSettings(tracker.uri) }
    }
}
