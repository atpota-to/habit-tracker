// The one running clock, on every page but its own tracker's
// (docs/ios/port/11-screens-home-checkin.md §2.7; `src/app/RunningClock.jsx`):
//
//     ● Reading · Fiction ⌄                    42:00   ■ Stop
//
// Above the tab bar on a phone, at the top of the page where a page hides that
// bar, and at the top of the detail column on iPad. A clock on a tracker in a
// space never syncs, and says so.

import SwiftUI
import TrackerKit

struct RunningClockStrip: View {
    let running: RunningClock
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(ClockActions.self) private var clocks
    @Environment(\.storeClock) private var clock
    @State private var stopping = false

    /// The clock to draw over the page at `path`: none on its own tracker's
    /// page, which draws it with its own Stop. Its history and its settings
    /// aren't that page.
    static func shown(_ running: RunningClock?, at path: String) -> RunningClock? {
        func trimmed(_ path: String) -> Substring { path[..<(path.lastIndex { $0 != "/" }.map(path.index(after:)) ?? path.startIndex)] }
        guard let running, trimmed(path) != trimmed(Paths.trackerPath(running.trackerUri)) else { return nil }
        return running
    }

    var body: some View {
        let tracker = store.tracker(byUri: running.trackerUri)
        let isLocal = store.isLocalClock(running)
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            if let model = TimeTracking(cal: clock.cal, dates: Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)))
                .clockModel(running, trackers: store.trackers, trackerUri: nil, now: clock.now()) {
                row(model, isLocal: isLocal)
            }
        }
        .padding(EdgeInsets(top: Space.s1, leading: Space.s4, bottom: Space.s1, trailing: Space.s3))
        .frame(minHeight: 56)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Running clock"))
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }

    private func row(_ model: ClockModel, isLocal: Bool) -> some View {
        ClockRow(model: model, isLocal: isLocal, stopping: stopping,
                 pick: { store.setClockCategory($0) }, open: { router.openTracker(running.trackerUri) }, stop: stop)
    }

    private func stop() {
        guard !stopping else { return }
        stopping = true
        // The strip goes with the clock, so VoiceOver goes to the page; the
        // toast says what was logged.
        if clocks.stop()?.ok == true { router.focus.focusTitle() }
        stopping = false
    }
}

private struct ClockRow: View {
    let model: ClockModel
    let isLocal: Bool
    let stopping: Bool
    let pick: (String?) -> Void
    let open: () -> Void
    let stop: () -> Void
    @Environment(\.trackerLabel) private var label
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // What is running, then the time and Stop under it.
                VStack(alignment: .leading, spacing: 0) {
                    what
                    HStack(spacing: Space.s2) {
                        elapsed.accessibilitySortPriority(1).frame(maxWidth: .infinity, alignment: .leading)
                        stopButton
                    }
                }
                .padding(.bottom, Space.s1)
            } else {
                HStack(spacing: Space.s2) {
                    what
                    elapsed.accessibilitySortPriority(1)
                    stopButton
                }
            }
        }
        .foregroundStyle(label.palette.inkDeep)
    }

    private var what: some View {
        HStack(spacing: Space.s2) {
            PulsingDot()
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    // What runs, its category, how long, Stop: VoiceOver would
                    // start with the tallest.
                    Button(action: open) {
                        Text(verbatim: model.name).type(.rowSm, weight: .heavy).lineLimit(1)
                            .frame(minHeight: Size.target).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    // The strip's words stay a bar's size on a phone, so a long
                    // press shows them large.
                    .accessibilityShowsLargeContentViewer { Text(verbatim: model.name) }
                    .accessibilitySortPriority(3)
                    category
                }
                if isLocal {
                    Text(verbatim: "Only on this device").type(.caption, weight: .bold).lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var elapsed: some View {
        Text(verbatim: A11yText.formatElapsed(seconds: Double(model.seconds)))
            .type(.row, weight: .heavy, face: .display).monospacedDigit().fixedSize()
            .accessibilityLabel(Text(verbatim: "\(model.name), running for \(DurationText.formatDuration(Double(model.seconds)))"))
    }

    private var stopButton: some View {
        Button("Stop", action: stop)
            .buttonStyle(.concept(.label, size: .sm, icon: .stop, busy: stopping, busyLabel: "Stopping"))
            .fixedSize()
            .accessibilityLabel(Text(verbatim: "Stop \(model.name)"))
            .accessibilityShowsLargeContentViewer {
                ConceptIconView(.stop)
                Text(verbatim: "Stop")
            }
    }

    @ViewBuilder private var category: some View {
        if !model.categories.isEmpty {
            Text(verbatim: " · ").type(.rowSm, weight: .heavy).accessibilityHidden(true)
            let choices = TimeTracking.categoryChoices(model.categories, current: model.category)
            Menu {
                Picker("Category", selection: Binding(get: { model.category ?? "" }, set: { pick($0.isEmpty ? nil : $0) })) {
                    ForEach(choices, id: \.value) { Text(verbatim: $0.label).tag($0.value) }
                }
            } label: {
                HStack(spacing: Space.s1) {
                    Text(verbatim: choices.first { $0.value == model.category ?? "" }?.label ?? "").type(.rowSm, weight: .bold).lineLimit(1)
                    ConceptIconView(.chevronDown, size: 14)
                }
                .hitTarget()
            }
            .accessibilityLabel(Text(verbatim: "Category of the running \(model.name) session"))
            .accessibilitySortPriority(2)
        } else if let category = model.category {
            Text(verbatim: " · \(category)").type(.rowSm, weight: .bold).lineLimit(1).accessibilitySortPriority(2)
        }
    }
}

/// The clock's dot, breathing while it runs.
struct PulsingDot: View {
    var size: CGFloat = 10
    @Environment(\.trackerLabel) private var label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dot = Circle().fill(label.palette.solid).solidRing(in: Circle()).frame(width: size, height: size)
        Group {
            if reduceMotion {
                dot
            } else {
                dot.phaseAnimator([1, 0.35]) { $0.opacity($1) } animation: { _ in .easeInOut(duration: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The strip as a band across the page, in the tracker's tint: where there is
/// no tab bar to sit above.
struct RunningClockBand: View {
    let running: RunningClock
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let label = TrackerLabels.colorIdOf(store.tracker(byUri: running.trackerUri))
        Group {
            if layout == .phone {
                RunningClockStrip(running: running)
            } else {
                PageBody(wide: true) { RunningClockStrip(running: running).padding(.horizontal, -Space.s4) }
            }
        }
        .background { label.palette.tint.ignoresSafeArea(edges: [.top, .horizontal]) }
        .hairline()
    }
}
