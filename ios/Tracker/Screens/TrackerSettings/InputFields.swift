// How a tracker is logged, its settings by kind (docs/ios/port/
// 12-screens-trackers.md §10.5; the web's `InputFields.jsx`): a count's unit
// and step, an amount's unit, precision and measures, a rating's range and its
// words, a timer's categories, how a journal is written, a form's columns and
// totals, a workout's columns, a project's steps and end date, a game's
// scorecard. New tracker's Details step draws the parts a kind needs; its one
// page and a tracker's settings draw them all.
//
// Once there are entries, the settings that would re-read them are locked, as a
// row that says so.

import SwiftUI
import TrackerKit

/// Every setting of how it is logged, in order.
struct InputFields: View {
    let form: DraftForm

    var body: some View {
        UnitPrecision(form: form)
        if form.kind == .amount || form.kind == .count { PicksEditor(form: form) }
        KindConfig(form: form)
    }
}

// MARK: - How it's logged

/// What the tracker is logged with. In settings, a number tracker that nothing
/// is logged on yet may still change it.
struct HowLogged: View {
    let form: DraftForm
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        let draft = form.draft
        let words = form.healthLocks.howLogged ? HealthWords.howLogged : TrackerForm.inputWords(draft)
        if canChange {
            SelectMenu(
                label: "Logged as", lead: "Logged as", look: .outline,
                options: TrackerForm.numberInputs.map { SelectOption($0.value.rawValue, $0.label) },
                selection: Binding { draft.inputMethod?.rawValue ?? InputMethod.toggle.rawValue } set: { raw in
                    if let input = InputMethod(rawValue: raw) { form.edit { InputEditor.logged($0, as: input) } }
                })
        } else {
            // While Apple Health fills it in, its measure is with its unit.
            let measures = form.locks?.dimension == true && !form.healthLocks.dimension
                ? TrackerForm.draftMeasure(draft, system: store.unitsViewer.system).flatMap { MeasureDimension(rawValue: $0.dimension)?.label } : nil
            FormTight {
                ReadRow(title: "How it's logged", value: words, isLast: measures == nil && why == nil)
                if let measures { ReadRow(title: "Measures", value: measures, isLast: why == nil) }
                if let why { LockLine(why) }
            }
        }
    }

    private var isLocked: Bool { form.healthLocks.howLogged || form.locks?.inputMethod == true }
    private var canChange: Bool {
        form.draft.substrate == .number && !isLocked && form.draft.connection == nil
    }

    private var why: String? {
        if form.healthLocks.howLogged { return HealthWords.howLoggedLock }
        if form.draft.connection != nil {
            return form.standing.map { Library.libraryOf($0.tracker) != nil } == true ? nil : InputEditor.connectedNote
        }
        guard let locks = form.locks, locks.inputMethod else { return nil }
        return TrackerSettings.lockNote(locks.count, locale: clock.locale)
    }
}

// MARK: - The unit, and how precise

struct UnitPrecision: View {
    let form: DraftForm
    @Environment(TrackerStore.self) private var store
    @AccessibilityFocusState private var isAtMeasures: Bool

    var body: some View {
        let kind = form.kind
        if kind == .amount || kind == .count || kind == .auto {
            let system = store.unitsViewer.system
            let measure = kind == .amount ? TrackerForm.draftMeasure(form.draft, system: system) : nil
            let canMeasure = kind == .amount && form.locks?.dimension != true && !form.healthLocks.dimension
            FormTight {
                if canMeasure {
                    MeasuresSelect(dimension: measure?.dimension) { measures($0, unit: nil, system: system) }
                        .accessibilityFocused($isAtMeasures)
                }
                if let measure {
                    if form.healthLocks.dimension, let measures = MeasureDimension(rawValue: measure.dimension)?.label {
                        ReadRow(title: "Measures", value: measures)
                        LockLine(HealthWords.filledInLock)
                    }
                    // Only how it reads, so a link leaves it open.
                    MeasuredUnit(dimension: measure.dimension, unit: measure.unit) { unit in
                        form.edit { TrackerForm.setMeasureUnit($0, unit, system: system) }
                    }
                } else {
                    unitAndStep(kind)
                    if form.healthLocks.unit { LockLine(HealthWords.filledInLock) }
                    if canMeasure {
                        MeasureOffer(unit: form.draft.config.unit) { dimension, unit in
                            measures(dimension, unit: unit, system: system)
                            isAtMeasures = true
                        }
                    }
                }
            }
        }
    }

    private func measures(_ dimension: String, unit: String?, system: UnitSystem) {
        form.edit { TrackerForm.setMeasure($0, dimension, unit: unit, system: system) }
    }

    @ViewBuilder private func unitAndStep(_ kind: KindID?) -> some View {
        if form.healthLocks.unit {
            // Read, not typed, so a row of its own as the form's others are.
            ReadRow(title: "Unit", value: form.draft.config.unit ?? "")
            step(kind)
        } else {
            FormPair {
                ConceptField(
                    label: "Unit", text: form.binding(\.config.unit, or: ""), prompt: InputEditor.unitExample(form.draft), maxLength: ColumnEditor.unitMax
                )
                .formShare(least: 96)
                .accessibilitySortPriority(1)
                step(kind)
            }
        }
    }

    @ViewBuilder private func step(_ kind: KindID?) -> some View {
        if kind == .count {
            FormGroup(label: "Each tap adds") {
                ConceptStepper(
                    value: Binding { form.draft.config.step ?? 1 } set: { step in form.edit { $0.with(\.config.step, step) } },
                    range: 1 ... 100, label: "Each tap adds", surface: .page)
            }
            .formShare(least: 200, weight: 2)
        } else if kind == .amount || form.draft.connection?.metric == .sum {
            PrecisionField(scale: form.draft.config.scale ?? 0, isLocked: form.locks?.scale == true || form.healthLocks.unit) { scale in
                form.edit { TrackerForm.setPrecision($0, scale, viewer: store.unitsViewer) }
            }
            .formShare(least: 200, weight: 2)
        }
    }
}

// MARK: - By kind

struct KindConfig: View {
    let form: DraftForm

    var body: some View {
        switch form.kind {
        case .yesno: if !form.isSettings { PolarityConfig(form: form) }
        case .rating: RatingEditor(form: form)
        case .time:
            CategoryEditor(
                hint: form.categoryNote ?? InputEditor.categoryNote, sessions: form.locks?.count ?? 0,
                words: form.binding(\.config.categories, or: []))
        case .notes: NotesConfig(form: form)
        case .form: FieldsEditor(form: form)
        case .workout: WorkoutEditor(form: form)
        case .project: ProjectConfig(form: form)
        case .game: GameFields(form: form)
        // A connected tracker's is a section of its own.
        case .auto: if !form.isSettings { ConnectionDraftFields(draft: form.$draft, tries: form.tries, onPreview: form.onPreview) }
        default: EmptyView()
        }
    }
}

/// A yes or no's direction, asked in New tracker.
private struct PolarityConfig: View {
    let form: DraftForm

    var body: some View {
        FormGroup(label: InputEditor.polarityTitle) {
            Segmented(
                kind: .radio, items: InputEditor.polarities.map { SegmentItem(value: $0.value, title: $0.label) },
                selection: (form.draft.config.polarity ?? .good).rawValue,
                onChange: { raw in
                    if let polarity = Polarity(rawValue: raw) { form.edit { TrackerForm.setPolarity($0, polarity) } }
                },
                label: InputEditor.polarityTitle)
        }
    }
}

/// A rating's range and the word for each answer.
private struct RatingEditor: View {
    let form: DraftForm
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let rating = InputEditor.Rating(form.draft.config.rating)
        FormTight {
            if form.locks?.ratingRange == true {
                ReadRow(title: rating.lockedTitle, value: InputEditor.Rating.lockedValue)
            } else {
                FormPair {
                    LabelledStepper(title: "Lowest", label: "Lowest rating", value: rating.min, range: rating.lowest) { low in
                        change { $0.setLowest(low) }
                    }
                    LabelledStepper(title: "Highest", label: "Highest rating", value: rating.max, range: rating.highest) { high in
                        change { $0.setHighest(high) }
                    }
                }
            }
            FormTight {
                MiniLabel(InputEditor.Rating.wordsTitle).accessibilityHidden(true)
                FormNote(InputEditor.Rating.wordsNote)
                ForEach(Array(rating.answers.enumerated()), id: \.offset) { index, answer in
                    ConceptField(
                        label: InputEditor.Rating.answerLabel(answer),
                        text: Binding { InputEditor.Rating(form.draft.config.rating).word(index) } set: { word in change { $0.setWord(index, word) } }, maxLength: 20)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: InputEditor.Rating.wordsTitle))
        }
    }

    private func change(_ edit: (inout InputEditor.Rating) -> Void) {
        var rating = InputEditor.Rating(form.draft.config.rating)
        edit(&rating)
        form.edit { $0.with(\.config.rating, rating.draft) }
    }
}

/// How a journal is written, and the words of a choice.
private struct NotesConfig: View {
    let form: DraftForm

    var body: some View {
        FormTight {
            if form.locks?.inputMethod != true {
                FormGroup(label: "How you write it") {
                    Segmented(
                        kind: .radio, items: NoteStyle.allCases.map { SegmentItem(value: $0.rawValue, title: $0.label) },
                        selection: (form.draft.inputMethod ?? .note).rawValue,
                        onChange: { raw in
                            if let style = InputMethod(rawValue: raw) { form.edit { TrackerForm.setNoteStyle($0, style) } }
                        },
                        label: "How you write it")
                }
            }
            if form.draft.inputMethod == .choice {
                WordsEditor(
                    label: "The words to pick from", addLabel: "Add a word", examples: WordsEditorState.wordExamples,
                    words: Binding { form.draft.config.vocabulary ?? [] } set: { words in
                        form.edit { $0.with(\.config.vocabulary, Drafts.cleanCategories(words)) }
                    })
            }
        }
    }
}

/// A project's steps, and the day it should be done by.
private struct ProjectConfig: View {
    let form: DraftForm
    @Environment(\.storeClock) private var clock

    var body: some View {
        StepsEditor(steps: form.binding(\.config.milestones, or: []), space: form.standing.map { $0.tracker.space } ?? form.draft.space)
        OptionalDateField(
            label: "Finish by", note: "optional", day: form.binding(\.config.targetDate, or: ""), start: clock.now())
    }
}
