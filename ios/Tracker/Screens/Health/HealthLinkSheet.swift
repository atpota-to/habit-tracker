// Using Apple Health with a tracker, changing that and stopping it
// (docs/ios/port/25-health-opt-in.md §4): one sheet whose steps replace each
// other, from the choices to what came of them. `HealthLinkModel` has every
// word and does everything a step asks for.
//
//     .sheet(item: $linking) { HealthLinkSheet(model: $0) }

import HealthKitUI
import SwiftUI
import TrackerKit

struct HealthLinkSheet: View {
    let model: HealthLinkModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        step
            .asksAppleHealth(model)
            .haptic(.success, trigger: model.successes)
            .onChange(of: model.isClosed) { if model.isClosed { dismiss() } }
            // Swiped away: nothing chosen is kept, and what was written stays.
            .onDisappear { model.send(.cancel) }
    }

    /// Each step is a sheet of its own, so its title is read first.
    @ViewBuilder private var step: some View {
        switch model.page {
        case .choose: HealthChooseStep(model: model)
        case .confirmStop: HealthStopStep(model: model)
        case .confirmCopy: HealthCopyStep(model: model)
        case .explain, .waiting: HealthExplainStep(model: model)
        // No flow comes to it: `HealthLinkFlow.wantsPast` is false.
        case .history: EmptyView()
        case .outcome, .closed: HealthOutcomeStep(model: model)
        }
    }
}

extension View {
    /// Apple's own sheet, over the one it is asked from (§4.6).
    func asksAppleHealth(_ model: HealthLinkModel) -> some View { modifier(AppleHealthRequest(model: model)) }
}

private struct AppleHealthRequest: ViewModifier {
    let model: HealthLinkModel

    func body(content: Content) -> some View {
        if let system = model.tools.engine?.system {
            content.healthDataAccessRequest(store: system, shareTypes: model.ask.share, readTypes: model.ask.read, trigger: model.ask.number) { result in
                // It answers on a queue of its own.
                Task { @MainActor in await model.answered(result) }
            }
        } else {
            content
        }
    }
}

// MARK: - Choose

private struct HealthChooseStep: View {
    let model: HealthLinkModel
    @AccessibilityFocusState private var isAtFirst: Bool

    var body: some View {
        let isTakeOver = model.flow.origin == .takeOver
        SheetScaffold(title: model.title, onClose: { model.send(.cancel) }) {
            VStack(alignment: .leading, spacing: Space.s5) {
                if isTakeOver {
                    HealthRows(rows: model.recordRows).sheetRows().accessibilityFocused($isAtFirst)
                } else if let preset = model.preset {
                    uses(preset)
                    VStack(alignment: .leading, spacing: Space.s4) {
                        read(preset)
                        save(preset)
                    }
                    if model.flow.choice.read { destination(preset) }
                }
                if let preset = model.preset, model.flow.choice.read, model.flow.choice.save {
                    FormNote(HealthWords.bothNote(preset, copies: model.flow.choice.copies, model.tools.store.healthDeviceWord)).sheetRows()
                }
                HealthBlocker(text: model.flow.blocker)
            }
        } footer: {
            Button(HealthWords.cancel) { model.send(.cancel) }.buttonStyle(.concept(.secondary))
            Button(HealthWords.next) { model.next() }.buttonStyle(.concept(.primary, full: true, busy: model.isBusy))
        }
        .onChange(of: model.stopped) { isAtFirst = true }
    }

    @ViewBuilder private func uses(_ preset: HealthPreset) -> some View {
        if model.isPresetFixed {
            HealthRows(rows: [HealthRowWords(HealthWords.usesLegend, HealthWords.title(preset), lock: HealthWords.usesLock)]).sheetRows()
        } else if !model.candidates.isEmpty {
            ChoiceGroup(legend: HealthWords.usesLegend, selection: Binding { model.flow.choice.preset } set: { model.send(.setPreset($0)) }) {
                ForEach(model.candidates) { ChoiceCard(value: $0.id, title: HealthWords.title($0), description: HealthWords.description($0)) }
            }
        }
    }

    private func read(_ preset: HealthPreset) -> some View {
        let lock = model.readLock(preset)
        return Toggle(isOn: Binding { model.flow.choice.read } set: { model.send(.setRead($0)) }) {
            CheckboxLabel(HealthWords.readTitle, description: lock ?? model.readLine(preset))
        }
        .toggleStyle(.conceptCheckbox(top: true))
        .disabled(lock != nil)
        .accessibilityFocused($isAtFirst)
    }

    /// Absent where the app only reads the type; a row with its reason for one
    /// it never writes about you.
    @ViewBuilder private func save(_ preset: HealthPreset) -> some View {
        if preset.isSensitive {
            HealthRows(rows: [HealthRowWords(HealthWords.savesRow, HealthWords.savingValue(.off), lock: HealthWords.saveLock(preset))]).sheetRows()
        } else if let line = HealthWords.saveLine(preset) {
            Toggle(isOn: Binding { model.flow.choice.save } set: { model.send(.setSave($0)) }) {
                CheckboxLabel(HealthWords.saveTitle, description: line)
            }
            .toggleStyle(.conceptCheckbox(top: true))
        }
    }

    @ViewBuilder private func destination(_ preset: HealthPreset) -> some View {
        HealthDestination(
            preset: preset, repo: model.facts.repo, device: model.tools.store.healthDeviceWord, mayCopy: model.offersCopy,
            choice: Binding { model.flow.choice.destination } set: { model.send(.setDestination($0)) })
            .padding(.horizontal, model.offersCopy ? 0 : 6 - Space.s1)
    }
}

/// Where its figures go (§2.2): on this device unless told otherwise. New
/// tracker asks the same.
struct HealthDestination: View {
    let preset: HealthPreset
    let repo: HealthRepo
    let device: DeviceWord
    let mayCopy: Bool
    @Binding var choice: HealthWhere

    var body: some View {
        let here = HealthWords.deviceCard(device)
        if mayCopy {
            VStack(alignment: .leading, spacing: Space.s2) {
                ChoiceGroup(legend: HealthWords.destinationLegend, selection: $choice) {
                    ChoiceCard(value: HealthWhere.device, title: here.title, description: here.description, badge: HealthWords.defaultBadge)
                    ChoiceCard(value: HealthWhere.tracker, title: HealthWords.copyCardTitle, description: copying)
                }
            }
        } else {
            HealthRows(rows: [HealthRowWords(HealthWords.destinationLegend, here.title, lock: HealthWords.destinationLock(preset))])
        }
    }

    private var copying: String {
        let line = HealthWords.copyCard(preset, repo: repo)
        return repo.isSpace ? "\(line) \(SpaceCopy.notEncrypted)" : line
    }
}

// MARK: - Stop

private struct HealthStopStep: View {
    let model: HealthLinkModel
    @State private var isShown = false

    var body: some View {
        let stop = model.stop
        ConfirmSheet(
            title: stop.title, message: stop.message, keep: ConfirmAnswer(HealthWords.keepUsing) { model.send(.cancelStop) },
            confirm: ConfirmAnswer(HealthWords.stopAction(model.flow.stops)) {
                model.send(.confirmStop(keepCopied: model.keepsCopied, removeSaved: model.removesSaved))
            }, onClose: { model.send(.cancel) }
        ) {
            HealthStopChoices(
                copied: model.stopsCopied, saved: model.stopsSaved, keepsCopied: Binding { model.keepsCopied } set: { model.keepsCopied = $0 },
                removesSaved: Binding { model.removesSaved } set: { model.removesSaved = $0 })
        }
        .haptic(.warning, trigger: isShown)
        .onAppear { isShown = true }
    }
}

/// What becomes of what was copied and saved, each only when there is some.
struct HealthStopChoices: View {
    var copied: (legend: String, delete: HealthCardWords)?
    var saved: (words: HealthCardWords, canRemove: Bool)?
    @Binding var keepsCopied: Bool
    @Binding var removesSaved: Bool

    var body: some View {
        if copied != nil || saved != nil {
            VStack(alignment: .leading, spacing: Space.s5) {
                if let copied {
                    ChoiceGroup(legend: copied.legend, selection: $keepsCopied) {
                        ChoiceCard(value: true, title: HealthWords.keepCopied.title, description: HealthWords.keepCopied.description)
                        ChoiceCard(value: false, title: copied.delete.title, description: copied.delete.description)
                    }
                }
                if let saved { HealthSavedCheckbox(words: saved.words, canRemove: saved.canRemove, isOn: $removesSaved) }
            }
        }
    }
}

/// "Also remove the 58 entries this app saved to Apple Health".
struct HealthSavedCheckbox: View {
    let words: HealthCardWords
    let canRemove: Bool
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { CheckboxLabel(words.title, description: words.description) }
            .toggleStyle(.conceptCheckbox(top: true))
            .disabled(!canRemove)
    }
}

// MARK: - Copy

private struct HealthCopyStep: View {
    let model: HealthLinkModel

    var body: some View {
        let copy = model.copy, isMore = model.flow.origin == .scope
        SheetScaffold(title: copy.title, onClose: { model.send(.cancel) }) {
            HealthCopyBody(copy: copy, copiesPast: Binding { model.flow.choice.copyPast } set: { model.send(.setCopyPast($0)) }, blocker: model.flow.blocker)
        } footer: {
            Button(isMore ? HealthWords.notNow : HealthWords.keepOnDevice(model.tools.store.healthDeviceWord)) {
                model.send(isMore ? .notNow : .keepOnDevice)
            }
            .buttonStyle(.concept(.secondary))
            Button(HealthWords.copyThem) { model.send(.confirmCopy) }.buttonStyle(.concept(.primary, full: true))
        }
    }
}

/// What is copied and who can read it, before anything is.
private struct HealthCopyBody: View {
    let copy: HealthLinkModel.Copy
    @Binding var copiesPast: Bool
    let blocker: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            HealthLines(lines: copy.lines)
            if let note = copy.note {
                PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), size: .md) { Text(verbatim: note) }.sheetText()
            }
            if let past = copy.past {
                Toggle(isOn: $copiesPast) { CheckboxLabel(past.title, description: past.description) }
                    .toggleStyle(.conceptCheckbox(top: true))
            }
            HealthBlocker(text: blocker)
        }
    }
}

// MARK: - Before Apple's sheet

/// One button, and no way past it: Apple's sheet has the way to say no.
private struct HealthExplainStep: View {
    let model: HealthLinkModel

    var body: some View {
        SheetScaffold(title: model.title, showClose: false, closeDisabled: true, escapeCloses: false) {
            VStack(alignment: .leading, spacing: Space.s3) {
                ForEach(model.explainer, id: \.self) { sentence in
                    HealthLines(lines: [sentence.namesSpace ? "\(sentence.text) \(SpaceCopy.notEncrypted)" : sentence.text])
                }
            }
        } footer: {
            Button(HealthWords.continueLabel) { model.send(.continueToSystem) }
                .buttonStyle(.concept(.primary, full: true, busy: model.page == .waiting))
                .accessibilityHint(Text(verbatim: HealthWords.continueHint))
        }
        .interactiveDismissDisabled(true)
        .accessibilityAction(.escape) {}
    }
}

// MARK: - What came of it

private struct HealthOutcomeStep: View {
    let model: HealthLinkModel

    var body: some View {
        MinuteClock { _ in
            let outcome = model.outcome
            SheetScaffold(title: model.title, description: outcome.message, onClose: { model.send(.done) }) {
                if outcome.isReading || outcome.figures != nil || !outcome.rows.isEmpty || !outcome.notes.isEmpty {
                    VStack(alignment: .leading, spacing: Space.s4) {
                        if outcome.isReading {
                            LoadingRegion(label: "Reading Apple Health") { SkeletonText(lines: 2) }.sheetText()
                        } else if let figures = outcome.figures {
                            drawing(figures, outcome.figureTitle)
                        }
                        if !outcome.rows.isEmpty { HealthRows(rows: outcome.rows).sheetRows() }
                        ForEach(outcome.notes, id: \.self) { FormNote($0).sheetRows() }
                    }
                }
            } footer: {
                if model.flow.outcome == .failed {
                    Button(HealthWords.tryAgain) { model.send(.retry) }.buttonStyle(.concept(.secondary))
                }
                Button(HealthWords.done) { model.send(.done) }.buttonStyle(.concept(.primary, full: true))
            }
        }
    }

    @ViewBuilder private func drawing(_ figures: HealthFirstFigures, _ title: String) -> some View {
        if let figure = figures.figure { HealthRows(rows: [HealthRowWords(title, figure)]).sheetRows() }
        if let week = figures.week, let tracker = model.standing?.tracker {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: HealthWords.lastDays).type(.caption, weight: .bold).foregroundStyle(Palette.dim).accessibilityHidden(true)
                MiniBars(values: week.values, labels: week.letters, todayIndex: week.values.count - 1, height: 48, tone: .tint, label: week.label)
            }
            .sheetText()
            .trackerLabel(TrackerLabels.colorIdOf(tracker))
        }
    }
}

// MARK: - What the steps share

private extension View {
    /// Words with no card round them start under the sheet's title (the web's
    /// 6 in every sheet).
    func sheetText() -> some View { padding(.horizontal, 6) }
    /// The same for a form's row or note, which stands 4 in.
    func sheetRows() -> some View { padding(.horizontal, 6 - Space.s1) }
}

/// Read rows, each with why it can't change under it.
struct HealthRows: View {
    let rows: [HealthRowWords]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.self) { row in
                ReadRow(
                    title: row.title, value: row.value, isLast: row == rows.last || row.lock != nil,
                    isRefused: row.value == HealthWords.savingValue(.notAllowed))
                if let lock = row.lock {
                    LockLine(lock).padding(.bottom, Space.s2).hairline(.bottom, row == rows.last ? .clear : Palette.rule)
                }
            }
        }
    }
}

/// The sentences of a question, one under the other.
private struct HealthLines: View {
    let lines: [String]

    var body: some View {
        ForEach(lines, id: \.self) {
            Text(verbatim: $0).type(.body).foregroundStyle(Palette.ink2).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sheetText()
        }
    }
}

/// Why Next stayed; it was said aloud when it did.
private struct HealthBlocker: View {
    let text: String?

    var body: some View {
        if let text { FieldMessages(error: text).accessibilityElement(children: .combine) }
    }
}
