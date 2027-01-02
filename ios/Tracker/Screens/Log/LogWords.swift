// Log in your own words (docs/ios/port/22-foundation-models.md §11.1, §12):
// a note about the day, read into a line for each tracker it is about, which
// the person goes over before any of it is logged. `LogWordsState` (TrackerKit)
// holds what each line comes to and what it writes; this asks the on-device
// model where there is one, and goes by the rules (`QuickParse`) where there is
// none or it has nothing to say.

import Observation
import SwiftUI
import TrackerIntelligence
import TrackerKit

@MainActor @Observable final class LogWordsModel {
    private(set) var state: LogWordsState
    private(set) var isReading = false
    /// Why the model's answer isn't here, beside what the rules made of it.
    private(set) var failure: String?
    /// The line whose answers are open to be typed over.
    var changing: Int?
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let intelligence: IntelligenceService?
    @ObservationIgnored private let done: () -> Void
    @ObservationIgnored private var task: Task<Void, Never>?

    init(_ reading: LogSheetState.Reading, store: TrackerStore, toasts: ToastCenter, intelligence: IntelligenceService?, done: @escaping () -> Void) {
        state = LogWordsState(reading)
        self.store = store
        self.toasts = toasts
        self.intelligence = intelligence
        self.done = done
    }

    var text: String {
        get { state.text }
        set { state.text = newValue }
    }

    static var longest: Int { IntelligenceService.longest }

    /// What would read longer notes than these, where the person can do
    /// something about it or wait.
    var without: String? {
        guard let intelligence else { return nil }
        let locale = Locale.current
        let language = locale.language.languageCode.flatMap { locale.localizedString(forLanguageCode: $0.identifier) } ?? ""
        return IntelligenceWords.withoutTheModel(intelligence.state, language: language, DeviceTraits.word)
    }

    func prepare() { intelligence?.prepare(for: .log) }
    func update(_ reading: LogSheetState.Reading) { state.update(reading) }

    /// Finds the trackers it is about.
    func read() {
        let note = JSText.trim(state.text)
        guard !isReading, !note.isEmpty else { return }
        failure = nil
        let catalog = state.catalog, rules = QuickParse.plan(note, catalog)
        guard let intelligence, intelligence.isReady else { return show(rules, suggested: false) }
        isReading = true
        task = Task { [weak self] in
            var plan: LogPlan?, failed: IntelligenceFailure?
            do throws(IntelligenceFailure) {
                plan = try await intelligence.logs(for: note, in: catalog, first: rules.logs.map(\.uri))
            } catch {
                failed = error
            }
            guard let self, !Task.isCancelled else { return }
            isReading = false
            switch failed {
            case nil: break
            case .cancelled?: return
            case .cantRead?: failure = IntelligenceWords.noteCantBeRead
            case let failed?: failure = failed.words
            }
            // Nothing from the model is no better than what the rules found.
            if let plan, !plan.logs.isEmpty { show(plan, suggested: true) } else { show(rules, suggested: false) }
        }
    }

    private func show(_ plan: LogPlan, suggested: Bool) {
        // With nothing to go over, why is said under the words themselves.
        if plan.logs.isEmpty, let failure { return AccessibilityNotification.Announcement(failure).post() }
        state.propose(plan, suggested: suggested)
        // One thing that can't be logged as it is opens where it is put right.
        changing = state.lines.first { !$0.problem.isEmpty }?.id
    }

    func reword() {
        stop()
        state.reword()
        (failure, changing) = (nil, nil)
    }

    func stop() {
        task?.cancel()
        task = nil
        isReading = false
    }

    // MARK: Going over them

    func setOn(_ line: TrackerKit.LogLine, _ on: Bool) { state.setOn(line.id, on) }
    func setDay(_ line: TrackerKit.LogLine, _ day: ProposedLog.Day) { state.setDay(line.id, day) }
    func setAnswer(_ line: TrackerKit.LogLine, _ column: String, _ text: String) { state.setAnswer(line.id, column, text) }

    func log() {
        let writes = state.writes, taken = writes.filter { store.take($0.write, on: $0.tracker) }.map(\.line)
        guard !taken.isEmpty else { return }
        toasts.push(IntelligenceWords.logged(taken.count), .success, ttl: .milliseconds(2500))
        // One the store refused said why, and stays to be seen to.
        guard taken.count < writes.count else { return done() }
        state.logged(taken)
    }
}

// MARK: - The sheet

struct LogWordsView: View {
    let model: LogWordsModel
    /// To the trackers.
    let back: () -> Void
    let close: () -> Void

    var body: some View {
        if model.state.isRead { LogWordsLines(model: model, close: close) } else { LogWordsField(model: model, back: back, close: close) }
    }
}

/// What was done today, as it is typed or dictated.
private struct LogWordsField: View {
    @Bindable var model: LogWordsModel
    let back: () -> Void
    let close: () -> Void

    var body: some View {
        SheetScaffold(title: IntelligenceWords.logWords, escapeCloses: false, onClose: close) {
            ConceptTextArea(
                label: IntelligenceWords.logWordsField, text: $model.text, prompt: IntelligenceWords.logWordsExample, hint: model.without,
                error: model.failure, maxLength: LogWordsModel.longest, readOnly: model.isReading, startsTyping: true)
        } footer: {
            Button("Back", action: back).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button(IntelligenceWords.findTrackers, action: model.read)
                .buttonStyle(.concept(.primary, full: true, busy: model.isReading, busyLabel: IntelligenceWords.reading))
                .disabled(JSText.trim(model.text).isEmpty)
        }
        .onAppear { model.prepare() }
    }
}

/// A line for each tracker it is about, to go over before Log.
private struct LogWordsLines: View {
    let model: LogWordsModel
    let close: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        let state = model.state, hasLines = !state.lines.isEmpty
        SheetScaffold(title: hasLines ? IntelligenceWords.logThese : IntelligenceWords.logWords, escapeCloses: false, onClose: close) {
            VStack(alignment: .leading, spacing: Space.s4) {
                if let failure = model.failure { FieldMessages(hint: failure) }
                if hasLines {
                    if state.isSuggested { SuggestedNote(device: DeviceTraits.word) }
                    CheckboxList(legend: IntelligenceWords.logThese, hideLegend: true) {
                        ForEach(state.lines) { line in row(line) }
                    }
                } else {
                    LogLine(IntelligenceWords.nothingFound)
                }
                ForEach(Array(state.left.enumerated()), id: \.offset) { _, left in
                    VStack(alignment: .leading, spacing: Space.s2) {
                        LogHint(state.words(left))
                        if left.uri == nil {
                            Button("New tracker") {
                                close()
                                router.openCreate(idea: left.words)
                            }
                            .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                        }
                    }
                }
                if hasLines, !state.canLog { LogHint(IntelligenceWords.tickOne) }
            }
        } footer: {
            Button(IntelligenceWords.changeWords, action: model.reword)
                .buttonStyle(.concept(.secondary, full: !hasLines)).keyboardShortcut(.cancelAction)
            if hasLines {
                Button(state.logLabel, action: model.log)
                    .buttonStyle(.concept(.primary, full: true))
                    .disabled(!state.canLog)
            }
        }
    }

    private func row(_ line: TrackerKit.LogLine) -> some View {
        let isChanging = model.changing == line.id
        return VStack(alignment: .leading, spacing: 0) {
            CheckboxRow(
                line.name, description: line.detail.isEmpty ? nil : line.detail,
                note: line.problem.isEmpty ? (line.hint.isEmpty ? nil : line.hint) : line.problem,
                isOn: Binding { line.isOn } set: { model.setOn(line, $0) }
            ) {
                Button(isChanging ? "Done" : "Change") { model.changing = isChanging ? nil : line.id }
                    .buttonStyle(.concept(.text, size: .sm))
                    .accessibilityLabel(Text(verbatim: isChanging ? "Done" : IntelligenceWords.change(line.name)))
            }
            if isChanging {
                VStack(alignment: .leading, spacing: Space.s3) {
                    ForEach(Array(line.log.answers.enumerated()), id: \.offset) { _, answer in
                        ConceptField(
                            label: model.state.label(line, answer),
                            text: Binding { answer.text } set: { model.setAnswer(line, answer.column, $0) })
                    }
                    Segmented(
                        kind: .radio, items: [.init(value: .today, title: "Today"), .init(value: .yesterday, title: "Yesterday")],
                        selection: line.log.day, onChange: { model.setDay(line, $0) }, label: "Day")
                }
                .padding(.horizontal, Space.s4)
                .padding(.bottom, Space.s4)
            }
        }
    }
}

#if DEBUG
#Preview("Log in your own words") {
    @Previewable @State var container = AppContainer.preview()
    LogSheet(trackerUri: nil, date: nil, rkey: nil, edit: false) {}.appEnvironment(container)
}
#endif
