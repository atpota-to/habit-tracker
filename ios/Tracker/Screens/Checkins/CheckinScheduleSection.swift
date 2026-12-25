// When a check-in asks (docs/ios/port/11-screens-home-checkin.md §7.1;
// `CheckinSetup.jsx#WhenSection`): the four kinds, each with its own fields once
// chosen, and the one line on what others can look up.

import SwiftUI
import TrackerKit

struct CheckinScheduleSection: View {
    let model: CheckinSetupViewModel
    let draft: CheckinDraft
    let stoppedAt: AccessibilityFocusState<String?>.Binding
    /// The time VoiceOver goes to: one just added, or the one before one taken
    /// out with its button.
    @AccessibilityFocusState private var atTime: Int?

    var body: some View {
        CheckinsPanel(title: "When it asks") {
            VStack(alignment: .leading, spacing: Space.s3) {
                ChoiceGroup(legend: "When it asks", hideLegend: true, selection: model.binding(\.kind, in: draft)) {
                    ForEach(CheckinSetup.setupKinds, id: \.value) { kind in
                        ChoiceCard(value: kind.value.rawValue, title: kind.title, description: kind.description) {
                            settings(kind.value)
                        }
                    }
                }
                PrivacyNote(kind: .public) { Text(verbatim: CheckinSetup.privacyLine) }
            }
        }
    }

    @ViewBuilder private func settings(_ kind: ScheduleKind) -> some View {
        switch kind {
        case .times: VStack(alignment: .leading, spacing: Space.s4) { times; days }
        case .random: VStack(alignment: .leading, spacing: Space.s4) { draws; window; days }
        case .count: count
        case .anytime: EmptyView()
        }
    }

    // MARK: Set times

    private var times: some View {
        let error = model.state.errors["times"], hint = error == nil ? CheckinSetup.timesNote(draft) : ""
        return group("Times on this device") {
            ForEach(draft.times.indices, id: \.self) { i in
                // A row on its way out is still read.
                let time = Binding { draft.times.indices.contains(i) ? draft.times[i] : "" } set: { clock in
                    model.edit { if $0.times.indices.contains(i) { $0.times[i] = clock } }
                }
                HStack(spacing: Space.s2) {
                    ClockPicker(label: "Time \(i + 1)", clock: time, suggested: CheckinSetup.freeTime(draft.times))
                        .accessibilityFocused($atTime, equals: i)
                        // Before Remove, whose target begins above it.
                        .accessibilitySortPriority(1)
                    if draft.times.count > 1 {
                        IconButton(
                            label: "Remove \(draft.times[i].isEmpty ? "time \(i + 1)" : draft.times[i])", icon: .close, variant: .bare,
                            iconSize: 18
                        ) {
                            model.removeTime(at: i)
                            atTime = max(0, i - 1)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
            }
            if !hint.isEmpty { FieldMessages(hint: hint) }
            CheckinErrorLine(field: "times", error: error, stoppedAt: stoppedAt)
            Button("Add a time") {
                let added = draft.times.count
                model.addTime()
                atTime = added
            }
            .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
            .disabled(draft.times.count >= CheckinSetup.maxTimes)
        }
    }

    // MARK: Random moments

    private var draws: some View {
        group("Times a day") {
            ConceptStepper(
                value: whole(\.draws), range: 1...Double(CheckinModel.maxCount), label: "Times a day",
                lessLabel: "One time fewer a day", moreLabel: "One more time a day")
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var window: some View {
        let error = model.state.errors["window"]
        return VStack(alignment: .leading, spacing: Space.s2) {
            FlowLayout(spacing: Space.s4) {
                edge("Between", draft.window.from) { $0.from = $1 }
                edge("And", draft.window.to) { $0.to = $1 }
            }
            if error == nil, CheckinSetup.windowCrossesMidnight(draft.window) {
                FieldMessages(hint: "This window runs past midnight.")
            }
            CheckinErrorLine(field: "window", error: error, stoppedAt: stoppedAt)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Window"))
    }

    private func edge(
        _ label: String, _ clock: String?, _ set: @escaping (inout CheckinWindow, String) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(label)
            ClockPicker(label: label, clock: Binding { clock ?? "" } set: { new in model.edit { set(&$0.window, new) } }, suggested: "10:00")
        }
    }

    // MARK: A number of times

    private var count: some View {
        let per = draft.period == "week" ? "week" : "day"
        // The stepper at its own width, Day and Week in what is left.
        return AdaptiveRow(spacing: Space.s3) {
            group("How many times") {
                ConceptStepper(
                    value: whole(\.perPeriod), range: 1...Double(CheckinModel.maxCount), label: "How many times",
                    lessLabel: "One time fewer a \(per)", moreLabel: "One more time a \(per)")
            }
            .fixedSize(horizontal: true, vertical: false)
            group("Per") {
                Segmented(
                    kind: .radio, items: [SegmentItem(value: "day", title: "Day"), SegmentItem(value: "week", title: "Week")],
                    selection: draft.period, onChange: { period in model.edit { $0.period = period } }, label: "Per", surface: .sunken)
            }
            .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Days

    private var days: some View {
        group("Days") {
            FlowLayout(spacing: Space.s2) {
                ForEach(CheckinSetup.weekdays, id: \.value) { day in
                    ChipToggle(
                        title: day.short, name: day.long, surface: .sunken,
                        isOn: Binding { draft.days.contains(day.value) } set: { on in
                            model.edit { draft in
                                draft.days = CheckinSetup.weekdays.map(\.value).filter { $0 == day.value ? on : draft.days.contains($0) }
                            }
                        })
                }
            }
            CheckinErrorLine(field: "days", error: model.state.errors["days"], stoppedAt: stoppedAt)
        }
    }

    // MARK: Parts

    private func group(_ label: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(label).accessibilityHidden(true)
            content()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
    }

    /// A stepper's hold on a whole number.
    private func whole(_ path: WritableKeyPath<CheckinDraft, Int> & Sendable) -> Binding<Double> {
        let number = model.binding(path, in: draft)
        return Binding { Double(number.wrappedValue) } set: { number.wrappedValue = Int($0) }
    }
}

/// Side by side, from the top; one over another at the largest text.
private struct AdaptiveRow<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let arrangement = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: .top, spacing: spacing))
        arrangement { content }
    }
}

/// A time of day, kept as "20:30". One left empty says so, since the system's
/// picker has no empty state: a stored check-in can ask more times a day than
/// this device has times for.
struct ClockPicker: View {
    let label: String
    @Binding var clock: String
    /// What a press sets an empty one to.
    var suggested = ""

    var body: some View {
        if let minutes = CheckinModel.parseClock(clock) {
            let time = Binding { Date(timeIntervalSinceReferenceDate: Double(minutes) * 60) } set: { time in
                clock = CheckinSetup.clockText(Int(time.timeIntervalSinceReferenceDate / 60) % 1440)
            }
            DatePicker(selection: time, displayedComponents: .hourAndMinute) { Text(verbatim: label) }
                .datePickerStyle(.compact)
                .labelsHidden()
                .frame(minHeight: Size.target)
                // A day with no change of clocks, so every time of day is on it.
                .environment(\.timeZone, .gmt)
        } else {
            Button("Pick a time") { clock = suggested }
                .buttonStyle(.concept(.outline, size: .sm))
                .accessibilityLabel(Text(verbatim: "\(label), not set. Pick a time"))
        }
    }
}
