// How far back Apple Health fills a tracker in, and which past workouts come
// in (docs/ios/port/26-health-history.md §1.2, §1.3): the link sheet's step
// between Apple's sheet and what is written. A later change opens on it too.
//
// The cards, the notes, the box, then the list, so that thousands of workouts
// hide none of the rest. What each card starts on, what is ticked and what the
// button says are `HealthPastStep`'s and `HealthWords`'.

import SwiftUI
import TrackerKit

struct HealthHistoryStep: View {
    let model: HealthLinkModel

    var body: some View {
        if let at = model.history, let preset = model.preset {
            if at.step.first == nil {
                SheetScaffold(title: model.title, onClose: { model.send(.cancel) }) {
                    HealthLines(lines: [HealthWords.pastNothing(at.step, preset, model.tools.words)])
                } footer: {
                    Button(HealthWords.done) { model.send(.cancel) }.buttonStyle(.concept(.primary, full: true))
                }
            } else {
                HealthPastQuestion(model: model, at: at, preset: preset)
            }
        }
    }
}

private struct HealthPastQuestion: View {
    let model: HealthLinkModel
    let at: HealthLinkModel.History
    let preset: HealthPreset
    /// The blocker's place.
    private static let blocker = "blocker"
    /// Since when it has been up. Where Apple has nothing left to ask it comes
    /// up under the press on Continue, and the end of a double one there
    /// answers nothing (`AskedAgain.reading`).
    @State private var cameUp: ContinuousClock.Instant?

    var body: some View {
        let words = model.tools.words
        ScrollViewReader { page in
            SheetScaffold(title: model.title, onClose: { model.send(.cancel) }) {
                VStack(alignment: .leading, spacing: Space.s4) {
                    cards(words)
                    ForEach(HealthWords.pastNotes(at.step, preset, tracker: model.facts.name, words), id: \.self) { FormNote($0).sheetRows() }
                    if let box = at.box { copying(box, words) }
                    // Over the list, or it would be said at the foot of it.
                    HealthBlocker(text: model.flow.blocker).id(Self.blocker)
                    if at.hasList { HealthPastList(model: model, at: at, preset: preset) }
                }
            } footer: {
                Button(HealthWords.cancel) { if wasRead { model.send(.cancel) } }.buttonStyle(.concept(.secondary))
                Button(HealthWords.pastPrimary(at.step, box: at.boxCount, preset, words)) { if wasRead { model.choosePast() } }
                    .buttonStyle(.concept(.primary, full: true, busy: at.waitsForList))
                    .disabled(at.hasList && at.step.hasFailed)
            }
            .onChange(of: model.stopped) { withAnimation { page.scrollTo(Self.blocker) } }
            .onAppear { cameUp = .now }
        }
    }

    private var wasRead: Bool { cameUp.map { AskedAgain.wasRead(since: $0, at: .now) } ?? false }

    private func cards(_ words: HealthWords.Context) -> some View {
        ChoiceGroup(legend: HealthWords.pastLegend(preset), selection: Binding { at.step.range } set: { model.send(.setRange($0)) }) {
            ForEach(at.cards, id: \.range) { card in
                let said = HealthWords.pastCard(card, preset, words)
                ChoiceCard(value: card.range, title: said.title, description: said.description.isEmpty ? nil : said.description,
                           badge: card.isDefault ? HealthWords.defaultBadge : nil, align: said.description.isEmpty ? .center : .start) {
                    if card.range == .day, let first = at.step.first {
                        HealthPastDay(first: first, start: at.step.start, day: Binding { at.step.day } set: { model.send(.setDay($0)) })
                    }
                }
            }
        }
    }

    private func copying(_ box: (from: String, count: Int), _ words: HealthWords.Context) -> some View {
        let said = HealthWords.pastBox(from: box.from, count: box.count, preset, words), privacy = model.pastPrivacy
        return VStack(alignment: .leading, spacing: Space.s2) {
            Toggle(isOn: Binding { at.step.copyPast } set: { model.send(.setCopyPast($0)) }) {
                CheckboxLabel(said.title, description: said.description)
            }
            .toggleStyle(.conceptCheckbox(top: true))
            if let words = privacy.publicly { PrivacyNote(kind: .offProfile) { Text(verbatim: words) }.sheetText() }
            if let words = privacy.inSpace {
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: words) }.sheetText()
            }
        }
    }
}

/// The day to go back to: any with something shared, before the start.
private struct HealthPastDay: View {
    let first: String
    let start: String
    @Binding var day: String
    @Environment(\.storeClock) private var clock

    var body: some View {
        let cal = clock.cal, dates = Dates(cal: cal, words: DateWords(locale: clock.locale, cal: cal))
        if let from = dates.parseDayKey(first), let start = dates.parseDayKey(start), let picked = dates.parseDayKey(day) {
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(HealthWords.pastFirstDay).accessibilityHidden(true)
                DatePicker(
                    selection: Binding { picked } set: { day = cal.dayKey($0) }, in: from ... max(from, cal.addingDays(-1, to: start)),
                    displayedComponents: .date
                ) { Text(verbatim: HealthWords.pastFirstDay) }
                    .datePickerStyle(.compact)
                    .labelsHidden()
                    // The system's picker never wraps its day: any larger is
                    // wider than a card on a phone.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility3)
                    .frame(minHeight: Size.target)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.calendar, cal.gregorian)
            .environment(\.timeZone, cal.timeZone)
        }
    }
}

// MARK: - The workouts

private struct HealthPastList: View {
    let model: HealthLinkModel
    let at: HealthLinkModel.History
    let preset: HealthPreset
    @Environment(\.storeClock) private var clock

    var body: some View {
        if at.step.hasFailed {
            VStack(alignment: .leading, spacing: Space.s3) {
                HealthLines(lines: [HealthWords.pastUnread(preset)])
                Button(HealthWords.tryAgain) { model.send(.retry) }.buttonStyle(.concept(.secondary, size: .sm)).sheetText()
            }
        } else if at.step.found == nil {
            LoadingRegion(label: "Reading Apple Health") { SkeletonText(lines: 3) }.sheetText()
        } else if at.listed.isEmpty {
            HealthLines(lines: [HealthWords.pastFound(0, preset, locale: clock.locale)])
        } else {
            let legend = HealthWords.pastFound(at.listed.count, preset, locale: clock.locale), picksAll = at.canTick > 1
            VStack(alignment: .leading, spacing: 0) {
                if picksAll { head(legend) }
                CheckboxList(legend: legend, hideLegend: picksAll) {
                    ForEach(at.listed) { HealthPastRow(workout: $0, isOn: at.step.isTicked($0), model: model) }
                }
            }
        }
    }

    /// The legend, as a list draws its own, with the way to tick them all.
    private func head(_ legend: String) -> some View {
        HealthPastHead {
            Text(verbatim: legend).type(.secondary, weight: .heavy).padding(.horizontal, Space.s1).accessibilityHidden(true)
        } action: {
            let areTicked = at.ticked == at.canTick
            Button(HealthWords.pastTickAll(areTicked)) { model.send(.tickAll(!areTicked)) }
                .buttonStyle(.concept(.text, size: .sm))
                .modifier(SectionActionInset())
        }
    }
}

/// Two things on a line, or one under the other at the largest text.
private struct HealthPastHead<Legend: View, Action: View>: View {
    @ViewBuilder let legend: Legend
    @ViewBuilder let action: Action
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s3))
        layout {
            legend.frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .frame(minHeight: Size.target)
    }
}

/// A workout from before the start. It holds what it draws, so a tick among
/// thousands draws one row again.
private struct HealthPastRow: View {
    let workout: HealthPastWorkout
    let isOn: Bool
    let model: HealthLinkModel

    var body: some View {
        let note = HealthWords.pastRow(workout.standing)
        CheckboxRow(
            workout.label, description: workout.figure.isEmpty ? nil : workout.figure, note: note,
            isOn: Binding { isOn } set: { model.send(.tick(workout.rkey, $0)) }, air: Space.s2
        ) {}
            .disabled(!workout.canTick)
            .accessibilityLabel(Text(verbatim: [workout.label, Self.spoken(workout.figure), note].compactMap { $0 }.joined(separator: ", ")))
    }

    /// "9.9 km · 36:20 · 3:40 /km" as it is said: "9.9 km, 36:20, 3:40 per
    /// kilometre". nil for none.
    private static func spoken(_ figure: String) -> String? {
        guard !figure.isEmpty else { return nil }
        return figure.components(separatedBy: " · ").map { part in
            guard let slash = part.firstIndex(of: "/"), let per = paces[String(part[slash...])] else { return part }
            return part[..<slash] + per
        }.joined(separator: ", ")
    }

    private static let paces = [
        "/km": "per kilometre", "/mi": "per mile", "/100 m": "per 100 metres", "/100 yd": "per 100 yards", "/500 m": "per 500 metres",
    ]
}
