// What the log sheet asks, one body per kind of tracker (docs/ios/port/
// 11-screens-home-checkin.md §8.2; D4b; `src/screens/log/LogSheet.jsx`,
// `LogBodies.jsx`): the day, the input, a note, who sees it, then Cancel and
// Log. A workout's columns are `WorkoutLogBody`, a journal's words
// `JournalBody`.

import SwiftUI
import TrackerKit

/// The field that takes focus: where a save that can't go yet says why, and
/// what a sheet opened to write in starts on.
nonisolated enum LogField: Hashable {
    case movingTime, words
}

struct LogInput: View {
    @Bindable var model: LogSheetViewModel
    let close: () -> Void
    @FocusState private var focus: LogField?

    var body: some View {
        let state = model.state
        SheetScaffold(
            title: state.title, description: state.detail.isEmpty ? nil : state.detail, leading: LogGlyph(model: model),
            escapeCloses: false, onClose: close
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                day
                input
                VStack(alignment: .leading, spacing: 0) {
                    if let prompt = state.notePlaceholder {
                        ConceptField(
                            label: "Note", text: $model.state.note, prompt: prompt, maxLength: Journal.limits.text)
                    }
                    // Its own 8 over it, with or without a note.
                    if let privacy = state.privacy { LogPrivacy(sentence: privacy).padding(.top, Space.s2) }
                }
                LogProblem(words: state.error)
            }
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button(model.label) { focus = model.save().map(LogField.init) ?? focus }
                .buttonStyle(.concept(.label, full: true, busy: state.busy, busyLabel: "Saving"))
                .disabled(!model.canSave && !state.busy)
                .trackerLabel(model.color)
        }
        .onAppear {
            // Opened to write in: the press that opened it asked for the keyboard.
            if state.kind == .note || state.kind == .composer { focus = .words }
        }
    }

    @ViewBuilder private var day: some View {
        // An edit keeps its day: another day would be another entry.
        if let fixed = model.state.fixedDay {
            LogLine(fixed)
        } else {
            DayPicker(day: $model.day, date: $model.pickedDate, range: ...model.today, dateHint: model.state.dateHint)
        }
    }

    @ViewBuilder private var input: some View {
        switch model.state.kind {
        case .amount?: AmountLogBody(model: model)
        case .count?: CountLogBody(model: model)
        case .rating?: RatingLogBody(model: model)
        case .yesno?: YesNoLogBody(model: model)
        case .form?:
            if model.state.sport == nil {
                FormLogBody(model: model)
            } else {
                WorkoutLogBody(model: model, focus: $focus)
            }
        case .session?: SessionLogBody(model: model)
        case .match?: MatchLogBody(model: model)
        case .note?, .composer?, .choice?: JournalBody(model: model, focus: $focus)
        case .steps?, nil: EmptyView()
        }
    }
}

private extension LogField {
    init(_ field: LogSheetState.Focus) {
        self = switch field {
        case .movingTime: .movingTime
        case .words: .words
        }
    }
}

/// Who will see it, in one sentence.
struct LogPrivacy: View {
    let sentence: PrivacySentence

    var body: some View {
        PrivacyNote(kind: kind) { Text(verbatim: sentence.text) }.padding(.horizontal, 2)
    }

    private var kind: PrivacyKind {
        switch sentence.kind {
        case "public": .public
        case "space": .space(notEncrypted: SpaceCopy.notEncrypted)
        case "device": .device(DeviceTraits.isPhone ? .iPhone : .iPad)
        default: .offProfile
        }
    }
}

// MARK: - One figure a day

private struct AmountLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        if let plan = model.state.plan {
            VStack(alignment: .leading, spacing: Space.s2) {
                AmountInput(
                    value: $model.state.amount, step: plan.step, decimals: plan.decimals, range: plan.range,
                    unit: plan.unit.isEmpty ? nil : plan.unit, label: model.state.inputLabel, picks: plan.options, showLog: false,
                    surface: .page, color: model.color, onTyping: { model.typed = $0 })
                LogHint(model.state.hint)
            }
        }
    }
}

private struct CountLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        if let plan = model.state.plan {
            VStack(alignment: .leading, spacing: Space.s2) {
                CountInput(
                    value: $model.state.amount, range: plan.range, step: plan.step, target: model.state.countTarget,
                    label: model.state.inputLabel, picks: plan.options, surface: .page, color: model.color,
                    onTyping: { model.typed = $0 })
                LogHint(model.state.hint)
            }
        }
    }
}

private extension AmountPlan {
    var range: ClosedRange<Double> { min ... Swift.max(min, max ?? .infinity) }
    var options: [PickOption<Double>] { picks.map { PickOption(value: $0.value, title: $0.label, sub: $0.sub) } }
}

private struct RatingLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        let choices = model.state.ratingChoices, faces = choices.compactMap(\.face)
        VStack(alignment: .leading, spacing: Space.s2) {
            if choices.count <= 7, faces.count == choices.count {
                RatingInput(
                    options: faces, value: model.state.rating.flatMap(Int.init(exactly:)), label: model.state.inputLabel,
                    surface: .page, layout: .phone, onChange: { model.state.rating = Double($0) })
            } else {
                PickGroup(
                    label: model.state.inputLabel, options: choices.map { PickOption(value: $0.value, title: $0.label) },
                    selection: model.state.rating, onChange: { model.state.rating = $0 }, columns: min(choices.count, 6))
            }
            LogHint(model.state.hint)
        }
    }
}

private extension LogSheetState.Choice {
    /// A whole answer, as the row of five takes it.
    var face: RatingOption? { Int(exactly: value).map { RatingOption(value: $0, label: label) } }
}

private struct YesNoLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            YesNoInput(
                value: model.state.yes.map { $0 ? .yes : .no }, yesLabel: "Done", noLabel: "Not done", label: model.state.inputLabel,
                surface: .page, layout: .phone, onYes: { model.state.yes = true }, onNo: { model.state.yes = false })
            LogHint(model.state.hint)
        }
    }
}

// MARK: - A form's row

private struct FormLogBody: View {
    let model: LogSheetViewModel

    var body: some View {
        LogRow(model: model) {
            ForEach(model.state.columns, id: \.raw) { LogColumn(model: model, column: $0) }
        }
    }
}

/// What a form and a workout have round their columns: Same as Thursday, what
/// is missing, and a new row's photos.
struct LogRow<Columns: View>: View {
    let model: LogSheetViewModel
    @ViewBuilder let columns: Columns

    var body: some View {
        let state = model.state
        if let words = state.repeatLabel {
            Button(words) { model.state.repeatLast() }.buttonStyle(.concept(.secondary, size: .sm))
        }
        columns
        LogProblem(words: state.missingWords)
        if state.entry == nil {
            if state.inSpace { LogLine(state.photosLine) } else { FormPhotos(model: model) }
        }
    }
}

/// One column's own input.
struct LogColumn: View {
    @Bindable var model: LogSheetViewModel
    let column: FieldDef

    var body: some View {
        let key = DatasetSchema.keyText(column), name = DatasetSchema.nameText(column)
        let note = column.required == true ? "required" : nil
        if let lock = model.state.locks[key] {
            ConceptField(
                label: name, text: .constant(model.state.heldText(column)), hint: lock, unit: isFigure ? model.unit(of: column) : nil,
                readOnly: true)
        } else {
            switch column.effectiveType {
            case .toggle:
                Toggle(isOn: flag(key)) { CheckboxLabel(name) }.toggleStyle(.conceptCheckbox)
            case .text:
                ConceptField(label: name, note: note, text: text(key))
            case .choice, .rating:
                pick(key, name, note)
            case .number, .duration:
                ConceptField(label: name, note: note, text: text(key), unit: model.unit(of: column), kind: .number)
            }
        }
    }

    private var isFigure: Bool { [.number, .duration].contains(column.effectiveType) }

    private func text(_ key: String) -> Binding<String> {
        Binding { model.text(key) } set: { model.state.draft[key] = .text($0) }
    }

    private func flag(_ key: String) -> Binding<Bool> {
        Binding { model.isOn(key) } set: { model.state.draft[key] = .flag($0) }
    }

    @ViewBuilder private func pick(_ key: String, _ name: String, _ note: String?) -> some View {
        let options = column.effectiveType == .rating
            ? DatasetSchema.ratingOptions(column).map { (value: $0.id, title: $0.label) }
            : (column.vocabulary ?? []).map { (value: $0, title: $0) }
        if options.count > 6 {
            SelectMenu(
                label: name, lead: name,
                options: [SelectItem(value: "", title: "Not set")] + options.map { SelectItem(value: $0.value, title: $0.title) },
                selection: text(key))
        } else {
            VStack(alignment: .leading, spacing: Space.s2) {
                FieldLabel(name, note: note).accessibilityHidden(true)
                PickGroup(
                    label: FieldLabel.name(name, note: note), options: options.map { PickOption(value: $0.value, title: $0.title) },
                    selection: model.text(key), onChange: { model.state.draft[key] = .text($0) }, columns: min(options.count, 5))
            }
        }
    }
}

// MARK: - A session

private struct SessionLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        HStack(alignment: .top, spacing: Space.s3) {
            LogTime(label: "Start", time: $model.start)
            LogTime(label: "End", time: $model.end)
        }
        length
        if !model.state.categories.isEmpty {
            // A press on the one chosen lets it go: a session needs no category.
            PickGroup(
                label: "Category", options: model.state.categories.map { PickOption(value: $0, title: $0) },
                selection: model.state.session.category, onChange: { model.state.tapCategory($0) },
                onClear: { model.state.tapCategory(model.state.session.category) }, columns: min(model.state.categories.count, 3))
        }
    }

    /// "1h 06m", large, then why one past midnight counts where it does.
    private var length: some View {
        let words = model.state.sessionWords, figure = model.state.sessionLength
        let figureText = Text(verbatim: figure).font(TypeRole.sheet.font(weight: .heavy, face: .display))
        return Text("\(figureText)\(Text(verbatim: String(words.dropFirst(figure.count))))")
            .type(.secondary, weight: .semibold, line: TypeRole.sheet.spec.line)
            .foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .onChange(of: words) { AccessibilityNotification.Announcement(words).post() }
    }
}

/// A time of day in a field's own shape.
private struct LogTime: View {
    let label: String
    @Binding var time: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FieldLabel(label).accessibilityHidden(true)
            DatePicker(label, selection: $time, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .datePickerStyle(.compact)
                .tint(Palette.ink)
                .frame(minHeight: Size.target)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - A match

private struct MatchLogBody: View {
    @Bindable var model: LogSheetViewModel

    var body: some View {
        let asks = model.state.matchAsks
        if asks.result {
            PickGroup(
                label: "Result",
                options: [
                    PickOption(value: GameResult.win, title: "Won"), PickOption(value: .loss, title: "Lost"),
                    PickOption(value: .draw, title: "Drew"),
                ],
                selection: model.state.match.result, onChange: { model.state.match.result = $0 }, columns: 3)
        }
        if asks.opponent { ConceptField(label: "Against", note: "optional", text: $model.state.match.opponent) }
        if asks.scores {
            HStack(alignment: .top, spacing: Space.s3) {
                let errors = model.state.scoreErrors
                ConceptField(label: "Your score", text: $model.state.match.mine, error: errors.mine, kind: .number)
                if asks.opponent {
                    ConceptField(label: "Their score", text: $model.state.match.theirs, error: errors.theirs, kind: .number)
                }
            }
        }
    }
}
