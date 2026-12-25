// Pause check-ins (docs/ios/port/13-screens-social-you.md §12.2; D-1;
// `src/screens/settings/PauseSheet.jsx`): until when, each choice saying the
// day they come back; while they are paused, until when, and Resume now. The
// store keeps the stretch, so the paused days never break a streak.

import SwiftUI
import TrackerKit

struct PauseCheckinsSheet: View {
    /// How things stood when the sheet opened: a resume that has landed
    /// doesn't turn it into the other question on its way out.
    let pause: PauseState
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.storeClock) private var clock
    @Environment(\.locale) private var locale
    @State private var choice = PauseChoice.Length.tomorrow
    /// The day picked; nil until one is, for a week ahead.
    @State private var picked: Date?
    @State private var problem: String?
    @State private var isBusy = false

    var body: some View {
        MinuteClock { now in
            if pause.paused { resuming(now) } else { pausing(now) }
        }
    }

    // MARK: Paused

    private func resuming(_ now: Date) -> some View {
        SheetScaffold(
            title: "Check-ins are paused",
            description: "Until \(YouSettings.longDay(pause.until, now: now, cal: clock.cal, locale: locale)). They come back that day, "
                + "and the paused days don’t break a streak.", closeDisabled: isBusy
        ) {
            EmptyView()
        } footer: {
            Button("Keep them paused") { dismiss() }.buttonStyle(.concept(.secondary)).disabled(isBusy)
            Button("Resume now") { Task { await resume() } }
                .buttonStyle(.concept(.primary, full: true, busy: isBusy, busyLabel: "Resuming"))
        }
    }

    private func resume() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        let did = store.did
        await store.resumeCheckins()
        // Another account came in meanwhile: this one's news isn't theirs.
        guard store.did == did else { return }
        // It does nothing while the setup can't be read, and then they are
        // still paused.
        guard !YouSettings.pauseOf(store.checkins?.checkins, now: clock.now(), cal: clock.cal).paused else {
            toasts.push("Couldn’t resume your check-ins. Try again.", .error)
            return
        }
        toasts.push("Check-ins are back on.")
        dismiss()
    }

    // MARK: Pausing

    private func pausing(_ now: Date) -> some View {
        SheetScaffold(
            title: "Pause check-ins",
            description: "None of them asks while they’re paused, and the paused days don’t break a streak. Your check-in setup is public, "
                + "so the pause and the day it ends are too.", closeDisabled: isBusy
        ) {
            VStack(alignment: .leading, spacing: Space.s3) {
                ChoiceGroup(legend: "Until", selection: $choice) {
                    ForEach(YouSettings.pauseChoices(now: now, cal: clock.cal, locale: locale)) { option in
                        ChoiceCard(value: option.value, title: option.title, description: option.description) {
                            if option.value == .pick { day(now) }
                        }
                    }
                }
                if let problem, choice != .pick { SheetNote(problem).saysOnAppear(problem) }
            }
            .onChange(of: choice) { problem = nil }
        } footer: {
            Button("Cancel") { dismiss() }.buttonStyle(.concept(.secondary)).disabled(isBusy)
            Button("Pause check-ins") { Task { await start() } }
                .buttonStyle(.concept(.primary, full: true, busy: isBusy, busyLabel: "Pausing"))
        }
    }

    private func day(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel("Back on").accessibilityHidden(true)
            DatePicker(
                selection: Binding { picked ?? ahead(7, now) } set: { day in
                    picked = day
                    problem = nil
                }, in: ahead(1, now)...ahead(366, now), displayedComponents: .date
            ) {
                Text(verbatim: "Back on")
            }
            .datePickerStyle(.compact)
            .labelsHidden()
            .frame(minHeight: Size.target)
            FieldMessages(error: problem).saysOnAppear(problem)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The first moment of the day `n` days on.
    private func ahead(_ n: Int, _ now: Date) -> Date { clock.cal.addingDays(n, to: clock.cal.startOfDay(now)) }

    private func start() async {
        guard !isBusy else { return }
        let now = clock.now(), day = clock.cal.dayKey(picked ?? ahead(7, now))
        switch YouSettings.pauseEnd(choice, pickedDay: day, now: now, cal: clock.cal, locale: locale) {
        case .problem(let words): problem = words
        case .until(let end, let words):
            isBusy = true
            defer { isBusy = false }
            let did = store.did, isPaused = await store.pauseCheckins(until: end).ok
            guard store.did == did else { return }
            guard isPaused else {
                toasts.push("Couldn’t pause your check-ins. Try again.", .error)
                return
            }
            toasts.push("Check-ins are paused until \(words).")
            dismiss()
        }
    }
}
