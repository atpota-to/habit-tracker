// Pause check-ins (docs/ios/port/11-screens-home-checkin.md §6;
// `Checkins.jsx#PauseAll`): the day they come back, or until when they are
// paused and the way back.

import SwiftUI
import TrackerKit

struct PauseAllSection: View {
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock

    var body: some View { PauseAllPanel(model: PauseCheckinsViewModel(store: store, toasts: toasts, clock: clock)) }
}

private struct PauseAllPanel: View {
    @State private var model: PauseCheckinsViewModel
    @Environment(\.layoutMode) private var layout

    init(model: PauseCheckinsViewModel) { _model = State(initialValue: model) }

    var body: some View {
        CheckinsPanel(title: "Pause check-ins") {
            // The day turns, and a pause ends, while the page is open.
            MinuteClock { now in
                if let line = model.pausedLine(at: now) { paused(line) } else { offer(from: model.firstDay(at: now)) }
            }
        }
    }

    private func paused(_ line: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text(verbatim: line).type(.body, weight: .semibold).padding(.horizontal, 6)
            Button("Resume now") { Task { await model.resume() } }
                .buttonStyle(.concept(.secondary, size: .sm, full: layout == .phone, busy: model.isBusy, busyLabel: "Resuming"))
        }
    }

    private func offer(from first: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel("Until")
            ButtonRow(spacing: Space.s3) {
                DatePicker(selection: $model.day, in: first..., displayedComponents: .date) { Text(verbatim: "Until") }
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    .frame(minHeight: Size.target)
                    // Before Pause all, which begins above it.
                    .accessibilitySortPriority(1)
                Button("Pause all") { Task { await model.pause() } }
                    .buttonStyle(.concept(.secondary, busy: model.isBusy, busyLabel: "Pausing"))
            }
            .accessibilityElement(children: .contain)
            FieldMessages(hint: "They come back that day. Paused days don’t count against a streak.", error: model.error)
        }
    }
}
