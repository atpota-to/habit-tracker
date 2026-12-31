// A tracker's main action and its quick pick (docs/ios/port/
// 12-screens-trackers.md §7.4, artboards D6 and DD3; `src/screens/tracker/
// TrackerFoot.jsx`): "5 km · Log Run". One that takes nothing by hand says why
// instead. The page, the board's inspector and the iPad's page under the head
// each place it.

import SwiftUI
import TrackerKit

struct TrackerFootView: View {
    let tracker: TrackerRef
    var size: ButtonSize = .lg
    @TrackerPageModel private var page
    @Environment(MatchActions.self) private var matches

    var body: some View {
        // Archived, a timer and a game fall through to Unarchive, and past the
        // free limit (D-43) to Support the app, but for a match in play, which
        // can still be ended.
        let isEnding = tracker.substrate == .game && !page.isArchived(tracker) && matches.live(tracker) != nil
        if tracker.substrate == .time, !tracker.isReadOnly {
            TimeFootView(tracker: tracker, size: size)
        } else if tracker.substrate == .game, !tracker.isReadOnly || isEnding {
            GameFootView(tracker: tracker, size: size)
        } else {
            MinuteClock { now in PageFootRow(tracker: tracker, foot: page.foot(tracker, now: now), size: size) }
        }
    }
}

private struct PageFootRow: View {
    let tracker: TrackerRef
    let foot: PageFoot
    let size: ButtonSize
    @TrackerPageModel private var page
    /// Quick picks that logged, as a count, for the haptic.
    @State private var logged = 0

    var body: some View {
        if foot.main?.kind == .support {
            // Past the free limit (D-43): why it isn't logging, over the way on.
            VStack(spacing: Space.s3) {
                reason
                SupportButton(size: size, full: true)
            }
        } else if foot.main == nil, foot.quick == nil {
            if !foot.reason.isEmpty { reason }
        } else {
            ButtonRow(spacing: Space.s2) {
                if let quick = foot.quick { quickPick(quick) }
                if let main = foot.main {
                    Button(main.label) { page.act(main, on: tracker) }
                        .buttonStyle(.concept(.label, size: size, full: true))
                }
            }
            // The main button fills what the foot is given, in a panel's row too.
            .frame(maxWidth: .infinity)
            .trackerLabel(TrackerLabels.colorIdOf(tracker))
        }
    }

    private var reason: some View {
        Text(verbatim: foot.reason).type(.secondary)
            .foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func quickPick(_ quick: FootAction) -> some View {
        let name = quick.ariaLabel ?? quick.label
        if quick.kind == .sheet {
            Button(quick.label) { page.pick(quick, of: tracker) }
                .buttonStyle(.concept(.secondary, size: size))
                .accessibilityLabel(Text(verbatim: name))
        } else {
            // Its word changes ("Mark done", then "Done"), so it is no toggle:
            // its name says what a press does, and done keeps the chosen ring.
            Pick(quick.label, size: size == .lg ? .lg : .md, name: name) { if page.pick(quick, of: tracker) { logged += 1 } }
                .haptic(.light, trigger: logged)
                .modifier(DoneRing(isDone: quick.kind == .toggle && quick.pressed == true, size: size))
        }
    }
}

/// The ring a chosen `Pick` has, for one that isn't a choice.
private struct DoneRing: ViewModifier {
    let isDone: Bool
    let size: ButtonSize
    @Environment(\.trackerLabel) private var label

    func body(content: Content) -> some View {
        content.innerRing(isDone ? label.palette.ink : .clear, width: 2, in: .rounded(size == .lg ? Radius.button : Radius.field))
    }
}
