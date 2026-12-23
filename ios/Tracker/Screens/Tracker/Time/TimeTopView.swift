// What a timer is doing now (docs/ios/port/12-screens-trackers.md §8.1;
// `src/screens/tracker/time/TimeParts.jsx#TimeTop`): a double stop to resolve,
// the clock running here with its time ticking, or a line about one running on
// another tracker. The foot holds Start and Stop.

import SwiftUI
import TrackerKit

struct TimeTopView: View {
    let tracker: TrackerRef
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    /// False where the page draws `TimeConflicts` itself, over its foot.
    var conflicts = true
    @TrackerPageModel private var page

    var body: some View {
        let hasConflicts = conflicts && !page.conflicts(of: tracker).isEmpty
        // Nothing at all with neither, or the page keeps a gap for it.
        if hasConflicts || shows(ClockReading(running: page.store.runningTimer, liveSeconds: 0)) {
            // Whichever clock runs: one elsewhere has its time here too.
            ClockReader { reading in
                VStack(alignment: .leading, spacing: Space.s6) {
                    if hasConflicts { TimeConflicts(tracker: tracker, headingLevel: headingLevel, compact: compact) }
                    if shows(reading), let running = reading.running, let clock = page.clockModel(reading, on: tracker) {
                        if clock.mine {
                            RunningHere(tracker: tracker, clock: clock, running: running, headingLevel: headingLevel, compact: compact)
                        } else {
                            RunningElsewhere(tracker: tracker, clock: clock)
                        }
                    }
                }
            }
        }
    }

    /// Its own clock, or one elsewhere that a Start here would stop.
    private func shows(_ reading: ClockReading) -> Bool {
        guard let clock = page.clockModel(reading, on: tracker) else { return false }
        return clock.mine || clock.known && !page.isArchived(tracker)
    }
}

// MARK: - The clock here

private struct RunningHere: View {
    let tracker: TrackerRef
    let clock: ClockModel
    let running: RunningClock
    let headingLevel: Int
    let compact: Bool
    @TrackerPageModel private var page
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        SectionBlock(title: "Running now", headingLevel: headingLevel, meta: compact || clock.since.isEmpty ? nil : "Since \(clock.since)") {
            // Discard goes under the time at the largest text sizes.
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2)) : AnyLayout(HStackLayout(spacing: Space.s3))
            layout {
                HStack(spacing: Space.s3) {
                    PulsingDot(size: 12)
                    time
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !compact {
                    Button("Discard") { page.discardClock(running, seconds: clock.seconds) }
                        .buttonStyle(.concept(.text, size: .sm, icon: .close))
                        .fixedSize()
                        .accessibilityLabel(Text(verbatim: "Discard the running \(clock.name) session"))
                }
            }
            .padding(compact
                ? EdgeInsets(top: Space.s3, leading: Space.s4, bottom: Space.s3, trailing: Space.s4)
                : EdgeInsets(top: Space.s4, leading: Space.s5, bottom: Space.s4, trailing: Space.s4))
            .foregroundStyle(label.palette.inkDeep)
            .background(label.palette.tint, in: .rounded(Radius.card))
        }
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 0) {
            PartFigure(A11yText.formatElapsed(seconds: Double(clock.seconds)), compact: compact)
                .monospacedDigit()
                .accessibilityLabel(Text(verbatim: ClockWords.running(clock.name, seconds: clock.seconds)))
                .accessibilityAddTraits(.updatesFrequently)
            Text(verbatim: ClockWords.line(clock, saysSince: compact, isLocal: page.store.isLocalClock(running)))
                .type(.secondary, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - The clock elsewhere

/// "Piano is running (42m). Starting Reading stops it and logs it." The name
/// opens that tracker.
private struct RunningElsewhere: View {
    let tracker: TrackerRef
    let clock: ClockModel
    @TrackerPageModel private var page

    var body: some View {
        let rest = ClockWords.elsewhere(clock, starting: tracker.tracker.name)
        Button {
            page.router.openTracker(clock.uri)
        } label: {
            Text("\(Text(verbatim: clock.name).font(TypeRole.secondary.font(weight: .heavy)).foregroundStyle(Palette.ink).underline())\(Text(verbatim: rest))")
                .type(.secondary)
                .foregroundStyle(Palette.dim)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .opens(.tracker(uri: clock.uri, suffix: nil))
        .accessibilityHint(Text(verbatim: "Opens \(clock.name)"))
        .padding(.horizontal, 6)
        // A line's own height in the page, 44 points to press.
        .padding(.vertical, (TypeRole.secondary.spec.line - Size.target) / 2)
    }
}
