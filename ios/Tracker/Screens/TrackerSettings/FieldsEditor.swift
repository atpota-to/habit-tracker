// A form's columns and totals (a workout: exercise, sets, reps, weight, and a
// "volume" total), and a game's score columns (docs/ios/port/
// 12-screens-trackers.md §10.5.3; the web's `FieldsEditor.jsx`). Each is a card
// of fields; a column that already holds data keeps its type and precision. A
// form's column says who can see its values, last in its card; a game's never
// does, and never measures.

import SwiftUI
import TrackerKit

// MARK: - A form's columns and totals

struct FieldsEditor: View {
    let form: DraftForm
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let system = store.unitsViewer.system, columns = form.draft.config.fields ?? []
        FormStack {
            ColumnList(
                noun: .column, rows: columns, lockedKeys: form.locks?.fieldKeys ?? [], storedKeys: form.standing?.storedKeys ?? [],
                onChange: { rows in form.edit { TrackerForm.setColumns($0, rows, system: system) } }
            ) { row, index, isLocked in
                ColumnFields(
                    form: form, row: row, index: index, isLocked: isLocked,
                    onChange: { change(row.id, to: $0, system: system) },
                    onMeasure: { dimension, unit in
                        form.edit { TrackerForm.setColumnMeasure($0, rowId: row.id, dimension, unit: unit, system: system) }
                    })
            }
            totals(columns, system: system)
        }
    }

    private func change(_ id: String, to row: FieldDraftRow, system: UnitSystem) {
        form.edit { draft in
            TrackerForm.setColumns(draft, (draft.config.fields ?? []).map { $0.id == id ? row : $0 }, system: system)
        }
    }

    // MARK: Totals

    @ViewBuilder private func totals(_ columns: [FieldDraftRow], system: UnitSystem) -> some View {
        let rows = form.draft.config.rollups ?? [], keys = DatasetSchema.numericFieldKeys(columns)
        let set = { (rows: [RollupDraftRow]) in form.edit { TrackerForm.setTotals($0, rows, system: system) } }
        FormTight {
            MiniLabel("Totals").padding(.horizontal, Space.s1)
            FormNote(ColumnEditor.totalsNote(columns))
            if !rows.isEmpty {
                VStack(spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        TotalCard(
                            row: row, name: ColumnEditor.totalName(row, index: index), keys: keys,
                            isStored: !row.key.isEmpty && form.standing?.storedTotals.contains(row.key) == true,
                            onChange: { next in set(rows.map { $0.id == row.id ? next : $0 }) },
                            onRemove: { set(rows.filter { $0.id != row.id }) })
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: "Totals"))
            }
            if ColumnEditor.offersTotal(form.draft) {
                AddRowButton(label: "Add a total") { set(rows + [ColumnEditor.newTotal(id: generateRkey())]) }
            }
        }
    }
}

/// A total: its name, and the arithmetic it is.
private struct TotalCard: View {
    let row: RollupDraftRow
    let name: String
    let keys: [String]
    /// A stored total keeps its key: a goal or a chart may name it.
    let isStored: Bool
    let onChange: (RollupDraftRow) -> Void
    let onRemove: () -> Void

    var body: some View {
        let error = ColumnEditor.totalError(row, keys: keys)
        ItemCard(title: name) {
            ConceptField(
                label: "Name", text: Binding { row.label } set: { onChange(ColumnEditor.rename(row, $0, stored: isStored)) },
                prompt: "Volume", maxLength: ColumnEditor.totalNameMax)
            ConceptField(
                label: "Worked out as", text: Binding { row.expr } set: { expr in
                    var next = row
                    next.expr = expr
                    onChange(next)
                },
                prompt: ColumnEditor.totalExample(keys: keys), error: error.isEmpty ? nil : error, maxLength: ColumnEditor.exprMax
            )
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .keyboardType(.asciiCapable)
        } actions: {
            RemoveButton(name: name, action: onRemove)
        }
    }
}

// MARK: - A list of columns

/// The cards in order, and Add: a form's columns, a game's scores.
struct ColumnList<Fields: View>: View {
    let noun: ColumnEditor.Noun
    let rows: [FieldDraftRow]
    /// The columns that hold data, by key.
    let lockedKeys: Set<String>
    /// The columns already stored, which keep their key when renamed.
    let storedKeys: Set<String>
    /// The column a game's matches are scored by, which stays.
    var keptKey: String?
    let onChange: ([FieldDraftRow]) -> Void
    @ViewBuilder let fields: (FieldDraftRow, Int, Bool) -> Fields

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                let name = ColumnEditor.name(row, index: index, noun: noun)
                ItemCard(title: name) {
                    ConceptField(
                        label: "Name", text: Binding { row.label } set: { label in
                            replace(row.id, with: ColumnEditor.rename(row, label, stored: ColumnEditor.holds(row, storedKeys)))
                        },
                        prompt: ColumnEditor.nameExample(index, noun: noun), maxLength: ColumnEditor.nameMax)
                    fields(row, index, ColumnEditor.holds(row, lockedKeys))
                } actions: {
                    if ColumnEditor.canRemove(row, of: rows.count, kept: keptKey) {
                        RemoveButton(name: name) { onChange(rows.filter { $0.id != row.id }) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: noun.plural))
        if rows.count < ColumnEditor.mostColumns {
            AddRowButton(label: noun.addLabel) { onChange(rows + [ColumnEditor.blank(id: generateRkey())]) }
        }
    }

    private func replace(_ id: String, with row: FieldDraftRow) { onChange(rows.map { $0.id == id ? row : $0 }) }
}

// MARK: - What a column holds

/// A form column's settings, under its name: its type, what it measures or its
/// unit and precision, its choices, whether a row needs it, and who can see it.
private struct ColumnFields: View {
    let form: DraftForm
    let row: FieldDraftRow
    let index: Int
    let isLocked: Bool
    let onChange: (FieldDraftRow) -> Void
    /// What it measures, and in which unit; `""` for something else.
    let onMeasure: (String, String?) -> Void
    @AccessibilityFocusState private var isAtMeasures: Bool
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let system = store.unitsViewer.system
        let measure = TrackerForm.columnMeasure(row, system: system)
        let isNumber = row.type.isEmpty || row.type == "number", canMeasure = isNumber && !isLocked
        ColumnType(row: row, noun: .column, isLocked: isLocked, measure: measure, onChange: onChange)
        if canMeasure {
            MeasuresSelect(dimension: measure?.dimension) { onMeasure($0, nil) }
                .accessibilityFocused($isAtMeasures)
        }
        if let measure {
            MeasuredUnit(dimension: measure.dimension, unit: measure.unit) { onMeasure(measure.dimension, $0) }
        } else if isNumber || row.type == "duration" {
            FormPair {
                if isNumber {
                    ConceptField(
                        label: "Unit", text: Binding { row.unit } set: { unit in onChange(row.with(\.unit, unit)) },
                        prompt: ColumnEditor.unitExample(row, index: index, noun: .column), maxLength: ColumnEditor.unitMax
                    )
                    .formShare(least: 96)
                } else if !isLocked {
                    UnitSelect(
                        unit: durationUnit, options: MeasureOptions.durationUnits(holding: durationUnit)
                    ) { unit in onChange(row.with(\.unit, unit)) }
                    .formShare(least: 96)
                }
                ColumnPrecision(row: row, isLocked: isLocked, onChange: onChange).formShare(least: 200, weight: 2)
            }
        }
        if canMeasure, measure == nil {
            MeasureOffer(unit: row.unit) { dimension, unit in
                onMeasure(dimension, unit)
                isAtMeasures = true
            }
        }
        ColumnAnswers(row: row, onChange: onChange)
        RequiredCheckbox(row: row, onChange: onChange)
        ColumnVisibility(form: form, row: row, isLocked: isLocked, onChange: onChange)
    }

    private var durationUnit: String { row.unit.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// A column's type, or what it is once it holds data, over one lock line.
struct ColumnType: View {
    let row: FieldDraftRow
    let noun: ColumnEditor.Noun
    let isLocked: Bool
    var measure: DraftMeasureState?
    let onChange: (FieldDraftRow) -> Void
    @Environment(TrackerStore.self) private var store

    var body: some View {
        if isLocked {
            let unit = noun == .column && row.type == "duration" ? row.unit.trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let measures = measure.flatMap { MeasureDimension(rawValue: $0.dimension)?.label }
            FormTight {
                ReadRow(title: "Type", value: ColumnEditor.typeWord(row))
                if let measures { ReadRow(title: "Measures", value: measures) }
                if !unit.isEmpty { ReadRow(title: "Unit", value: unit) }
                LockLine(ColumnEditor.lockNote(row, noun: noun, system: store.unitsViewer.system))
            }
        } else {
            SelectMenu(
                label: "Type", lead: "Type", look: .outline, options: ColumnEditor.types,
                selection: Binding { row.type.isEmpty ? "number" : row.type } set: { onChange(ColumnEditor.retype(row, $0, noun: noun)) })
        }
    }
}

struct ColumnPrecision: View {
    let row: FieldDraftRow
    let isLocked: Bool
    let onChange: (FieldDraftRow) -> Void

    var body: some View {
        // The lock line over it says so already.
        PrecisionField(
            scale: Int(jsNumber(row.scale).isFinite ? jsNumber(row.scale) : 0), isLocked: isLocked,
            note: isLocked ? nil : MeasureOptions.fixedNote, surface: .sunken
        ) { onChange(row.with(\.scale, .int($0))) }
    }
}

/// A rating column's ends, a choice column's words.
struct ColumnAnswers: View {
    let row: FieldDraftRow
    let onChange: (FieldDraftRow) -> Void

    var body: some View {
        if row.type == "rating" {
            let rating = ColumnEditor.rating(row)
            StepperPair {
                LabelledStepper(
                    title: "From", label: "Lowest", value: rating.min, range: 0 ... 9
                ) { onChange(ColumnEditor.setLowest(row, $0)) }
                LabelledStepper(
                    title: "To", label: "Highest", value: rating.max, range: min(rating.min + 1, 10) ... 10
                ) { onChange(ColumnEditor.setHighest(row, $0)) }
            }
        }
        if row.type == "choice" {
            WordsEditor(
                label: "Choices", addLabel: "Add a choice", examples: WordsEditorState.choiceExamples,
                words: Binding { row.vocabulary } set: { onChange(row.with(\.vocabulary, $0)) })
        }
    }
}

struct RequiredCheckbox: View {
    let row: FieldDraftRow
    let onChange: (FieldDraftRow) -> Void

    var body: some View {
        Toggle(isOn: Binding { row.required } set: { onChange(row.with(\.required, $0)) }) {
            CheckboxLabel("Required", description: ColumnEditor.requiredNote)
        }
        .toggleStyle(.conceptCheckbox)
    }
}

extension FieldDraftRow {
    /// The row with one value changed.
    func with<Value>(_ path: WritableKeyPath<FieldDraftRow, Value>, _ value: Value) -> FieldDraftRow {
        var row = self
        row[keyPath: path] = value
        return row
    }
}

// MARK: - What a number measures

/// Measures: something else (a unit typed freely), or a dimension. It stays in
/// one place whatever it measures, so choosing keeps its focus.
struct MeasuresSelect: View {
    /// The dimension chosen; `nil` for something else.
    let dimension: String?
    let onChange: (String) -> Void

    var body: some View {
        let note = dimension == nil ? nil : MeasureOptions.fixedNote
        FormGroup(label: "Measures", note: note) {
            SelectMenu(
                label: FieldLabel.name("Measures", note: note), look: .field, options: MeasureOptions.all,
                selection: Binding { dimension ?? "" } set: { onChange($0) })
        }
    }
}

/// A unit chosen, in the typed one's place.
struct UnitSelect: View {
    let unit: String
    let options: [SelectOption]
    let onChange: (String) -> Void

    var body: some View {
        FormGroup(label: "Unit") {
            SelectMenu(label: "Unit", look: .field, options: options, selection: Binding { unit } set: { onChange($0) })
        }
    }
}

/// The units of what it measures.
struct MeasuredUnit: View {
    let dimension: String
    let unit: String
    let onChange: (String) -> Void

    var body: some View { UnitSelect(unit: unit, options: MeasureOptions.units(dimension), onChange: onChange) }
}

/// "Measure as distance", for a typed unit the app knows; nothing without one.
/// It is only offered.
struct MeasureOffer: View {
    let unit: String?
    let onMeasure: (String, String) -> Void

    var body: some View {
        if let known = Units.recogniseUnit(unit) {
            Button(MeasureOptions.offerWords(known.dimension)) { onMeasure(known.dimension.rawValue, known.unit.rawValue) }
                .buttonStyle(.concept(.outline, size: .sm))
        }
    }
}

/// How precise a number is: 5, 5.2 or 5.25.
struct PrecisionField: View {
    let scale: Int
    var isLocked = false
    var note: String? = MeasureOptions.fixedNote
    var surface: SegmentedSurface = .page
    let onChange: (Int) -> Void

    var body: some View {
        FormGroup(label: "How precise", note: note) {
            Segmented(
                kind: .radio,
                items: TrackerForm.precisionOptions(current: scale).map {
                    SegmentItem(value: $0.value, title: $0.label, disabled: isLocked && $0.value != scale)
                },
                selection: scale, onChange: onChange, label: FieldLabel.name("How precise", note: note), surface: surface)
        }
    }
}

// MARK: - Two steppers side by side

/// Two steppers, each centred under its small label.
struct StepperPair<Steppers: View>: View {
    @ViewBuilder let steppers: Steppers

    var body: some View { FormPair { steppers } }
}

struct LabelledStepper: View {
    let title: String
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var surface: StepperSurface = .page
    let onChange: (Double) -> Void

    var body: some View {
        VStack(spacing: Space.s1) {
            MiniLabel(title).accessibilityHidden(!ProcessInfo.processInfo.arguments.contains("-readlabels"))
            ConceptStepper(value: Binding { value } set: { onChange($0) }, step: step, range: range, label: label, surface: surface)
        }
        .frame(maxWidth: .infinity)
        .formShare(least: 140)
    }
}
