// A timer's foot (docs/ios/port/12-screens-trackers.md §8.1;
// `src/screens/tracker/time/TimeFoot.jsx`): the category, then Add past beside
// Start or Stop. Before a start the category is the next session's; while the
// clock runs it is the running one's, changed in place. One clock runs at a
// time, so Start stops one running elsewhere and says so.

import SwiftUI
import TrackerKit

struct TimeFootView: View {
    let tracker: TrackerRef
    var size: ButtonSize = .lg
    @TrackerPageModel private var page
    /// The category chosen for the next session; "" is none.
    @State private var picked: String?
    /// Starts and stops, as a count, for the haptic.
    @State private var presses = 0
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let foot = page.timeFoot(tracker, picked: picked)
        // On a phone on its side two rows would take half of the page.
        let isOneRow = height == .compact && !textSize.isAccessibilitySize
        (isOneRow ? AnyLayout(HStackLayout(spacing: Space.s4)) : AnyLayout(VStackLayout(spacing: 10))) {
            if !foot.choices.isEmpty {
                CategoryChoiceControl(label: foot.categoryLabel, choices: foot.choices, category: foot.category) { category in
                    if foot.isRunning { page.store.setClockCategory(category.isEmpty ? nil : category) } else { picked = category }
                }
            }
            ButtonRow(spacing: Space.s2) {
                Button("Add past") { page.router.openLogSheet(trackerUri: tracker.uri) }
                    .buttonStyle(.concept(.secondary, size: size))
                    .accessibilityLabel(Text(verbatim: foot.addPastLabel))
                Button(foot.isRunning ? "Stop" : "Start") {
                    page.press(foot, on: tracker)
                    presses += 1
                }
                .buttonStyle(.concept(.label, size: size, full: true, icon: foot.isRunning ? .stop : .play))
                .accessibilityLabel(Text(verbatim: foot.pressLabel))
                .haptic(.medium, trigger: presses)
                .footAction()
            }
        }
        .frame(maxWidth: .infinity)
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }
}

/// The categories, "No category" last: one row of segments while every word
/// fits its own on one line, up to four, else a menu, so the foot never grows.
private struct CategoryChoiceControl: View {
    let label: String
    let choices: [CategoryChoice]
    let category: String
    let onChange: (String) -> Void
    @Environment(\.layoutMode) private var layout
    /// The row's width, and each word's in the segments' own type.
    @State private var track: CGFloat = 0
    @State private var words: [String: CGFloat] = [:]

    var body: some View {
        Group {
            if isRow {
                Segmented(kind: .radio, items: choices.map { SegmentItem(value: $0.value, title: $0.label) }, selection: category,
                          onChange: onChange, label: label)
            } else {
                SelectMenu(label: label, lead: "Category", look: .outline,
                           options: choices.map { SelectItem(value: $0.value, title: $0.label) },
                           selection: Binding { category } set: { onChange($0) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { track = $0 }
        .background { rulers }
    }

    private var isRow: Bool {
        let widths = choices.compactMap { words[$0.label] }
        // By their count until they are measured, so the first drawing is right
        // for most.
        guard track > 0, widths.count == choices.count else { return choices.count <= 3 }
        return TimeTracking.segmentsFit(trackWidth: track, widths: widths.map(Double.init))
    }

    private var rulers: some View {
        ZStack {
            ForEach(choices, id: \.value) { choice in
                Text(verbatim: choice.label).type(layout == .desktop ? .rowSm : .row, weight: .bold, face: .display)
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { words[choice.label] = $0 }
            }
        }
        .frame(width: 0, height: 0)
        .hidden()
        .accessibilityHidden(true)
    }
}
