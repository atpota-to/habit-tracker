// A check-in's rows as they are typed (docs/ios/port/
// 11-screens-home-checkin.md §4.5 "WorkoutFormView"; `src/screens/checkin/
// WorkoutForm.jsx`): "Change it first", the last session's rows open to
// change, or one blank row. Each filled row is an entry of its own.
//
// A row keeps the entry it was filled from (`seed`), so a measured cell or a
// moving time left as it reads keeps its exact stored figure. A private column
// that can't be written here (D-26) is locked on every row: it shows nothing,
// writes nothing, and is never asked for.
//
// A workout (D-28) is the same form in its sport's words: "Log 2 runs", its
// columns in the workout's order, its moving time a clock that has to read.

import Foundation

public struct WorkoutForm: Sendable {
    public struct Row: Sendable, Identifiable {
        public let id: Int
        public fileprivate(set) var draft: RowDraft
        /// The entry it was filled from; nil for a new row.
        public fileprivate(set) var seed: EntryRef?
    }

    /// One input of a row.
    public struct Cell: Sendable, Hashable, Identifiable {
        public enum Input: Sendable, Hashable {
            case text, number
            /// "h:mm:ss".
            case movingTime
            case toggle
            /// "Not set" first, then these.
            case options([Option])
            /// Read only and empty, with why.
            case locked(String)
        }

        public struct Option: Sendable, Hashable {
            public var id: String
            public var label: String
        }

        /// The column's key.
        public var id: String
        /// "Weight (lb)", "Moving time".
        public var label: String
        public var input: Input
        /// Words, which take a line of their own.
        public var isWide: Bool
        public var isRequired: Bool
    }

    public enum Focus: Sendable, Hashable {
        case cell(row: Int, key: String)
        case addRow
    }

    public enum Submit: Sendable, Equatable {
        case log(CheckinFlowEngine.Answer)
        /// Nothing is written: `error` says why, and this cell is where.
        case fix(Focus?)
    }

    public private(set) var rows: [Row] = []
    /// Why nothing was logged, "" for none; any change clears it.
    public private(set) var error = ""
    /// The row whose moving time didn't read.
    public private(set) var badMoving: Int?
    public private(set) var cells: [Cell] = []

    private var tracker: TrackerRef
    private var fields: [FieldDef]
    private var sport: Workout.Sport?
    private var locks: InputLocks
    private var schema: DatasetSchema
    /// Changing an answer this check-in gave.
    private let changes: Bool
    private var nextID = 0

    // MARK: - Opening

    /// - Parameters:
    ///   - seeds: the rows it starts from, none for one blank row.
    ///   - changes: they are this check-in's own answer, saved in place.
    ///   - locks: `store.privateInputLocks(for:row:)` with `lockedRow`.
    public init(_ flow: CheckinFlow, _ t: TrackerRef, seeds: [EntryRef], changes: Bool, locks: InputLocks) {
        (tracker, fields, sport) = (t, CheckinFlow.fields(t), Workout.sportOf(t))
        (self.changes, self.locks, schema) = (changes, locks, Self.schema(flow))
        let blank = DatasetSchema.blankDraft(fields)
        for seed in seeds {
            add(RowLocks.heldDraft(schema.rowToDraft(fields, entry: seed, tracker: t), from: blank, locks), seed)
        }
        if seeds.isEmpty { add(blank, nil) }
        cells = makeCells()
    }

    /// The row whose private values decide the locks: a new answer has none; a
    /// stored one is locked until its part has been read.
    public static func lockedRow(_ seeds: [EntryRef], changes: Bool) -> EntryRef? {
        changes ? seeds.first { $0.part == nil } ?? seeds.first : nil
    }

    /// What the store has now: the reader's units, what is locked, and the
    /// rows it started from (whole once their parts are read).
    public mutating func update(_ flow: CheckinFlow, _ t: TrackerRef, seeds: [EntryRef], locks now: InputLocks) {
        let old = schema.viewer.system, was = RowLocks.lockedKeys(locks), locked = RowLocks.lockedKeys(now)
        (tracker, fields, sport) = (t, CheckinFlow.fields(t), Workout.sportOf(t))
        (locks, schema) = (now, Self.schema(flow))
        if old != schema.viewer.system {
            for i in rows.indices {
                rows[i].draft = LogSheetState.draftInSystem(t, fields, rows[i].draft, seed: rows[i].seed, from: old, reading: schema)
            }
        }
        if !was.isEmpty || !locked.isEmpty, was != locked {
            let blank = DatasetSchema.blankDraft(fields), opened = was.filter { !locked.contains($0) }
            for i in rows.indices {
                let seed = rows[i].seed.map { own in seeds.first { !$0.rkey.isEmpty && JSText.utf8Equal($0.rkey, own.rkey) } ?? own }
                if !opened.isEmpty, let seed {
                    rows[i].draft = RowLocks.heldDraft(rows[i].draft, from: schema.rowToDraft(fields, entry: seed, tracker: t), nil, keys: opened)
                    rows[i].seed = seed
                }
                rows[i].draft = RowLocks.heldDraft(rows[i].draft, from: blank, locks)
            }
        }
        cells = makeCells()
    }

    // MARK: - Typing

    public func text(_ key: String, in row: Int) -> String {
        guard case .text(let s)? = rows.first(where: { $0.id == row })?.draft[key] else { return "" }
        return s
    }

    public func isOn(_ key: String, in row: Int) -> Bool {
        rows.first { $0.id == row }?.draft[key] == .flag(true)
    }

    public mutating func set(_ key: String, in row: Int, to value: RowDraftValue) {
        guard let i = rows.firstIndex(where: { $0.id == row }), rows[i].draft[key] != value else { return }
        (error, badMoving) = ("", nil)
        rows[i].draft[key] = value
    }

    /// Adds a blank row, and says where typing goes on.
    public mutating func addRow() -> Focus? {
        add(DatasetSchema.blankDraft(fields), nil)
        return rows.last.flatMap(first)
    }

    /// Removes a row, and says where focus goes: the row now in its place.
    public mutating func removeRow(_ row: Int) -> Focus? {
        guard rows.count > 1, let i = rows.firstIndex(where: { $0.id == row }) else { return nil }
        rows.remove(at: i)
        return first(rows[min(i, rows.count - 1)]) ?? .addRow
    }

    /// The first thing to type into, for a form opened with a keyboard up.
    public var firstFocus: Focus? { rows.first.flatMap(first) }

    // MARK: - Words

    /// "Squat", "Run 2", "Row 3".
    public func name(of row: Row) -> String {
        let i = rows.firstIndex { $0.id == row.id } ?? 0
        if let key = namer?.key, case .text(let s)? = row.draft[key] {
            let name = JSText.trim(s)
            if !name.isEmpty { return name }
        }
        guard let sport else { return "Row \(i + 1)" }
        return i == 0 ? sport.label : "\(sport.label) \(i + 1)"
    }

    /// A row's name is drawn over it only where nothing in the row, or the
    /// card's question, already says it.
    public var showsRowNames: Bool { namer == nil && (sport == nil || rows.count > 1) }
    public var canRemove: Bool { rows.count > 1 }
    public var isWorkout: Bool { sport != nil }

    /// "Change the runs".
    public var label: String { "Change the \(sport?.plural ?? "rows")" }
    public var addLabel: String { sport.map { "Add another \($0.noun)" } ?? "Add a row" }

    /// "Log the run", "Log 2 runs", "Save 3 rows".
    public func submitLabel(locale: Locale) -> String {
        let verb = changes ? "Save" : "Log", n = filled.count
        if let sport { return n <= 1 ? "\(verb) the \(sport.noun)" : "\(verb) \(Workout.countWords(Double(n), sport, locale: locale))" }
        return n == 0 ? verb : "\(verb) \(n) \(n == 1 ? "row" : "rows")"
    }

    // MARK: - Logging

    /// The primary was pressed: the rows to log, or what to fix first. A
    /// moving time that doesn't read stops it, then a row missing something it
    /// must have, then a form with nothing in it.
    public mutating func submit() -> Submit {
        let open = openFields
        if sport != nil {
            for row in rows {
                let bad = DatasetSchema.movingError(open, draft: row.draft, tracker: tracker, locale: schema.locale)
                if bad.isEmpty { continue }
                error = rows.count > 1 ? "\(name(of: row)): \(bad)" : bad
                badMoving = row.id
                return .fix(.cell(row: row.id, key: WorkoutKey.moving.rawValue))
            }
        }
        for row in rows {
            let unheld = schema.unheldFigures(open, draft: row.draft, tracker: tracker, seed: row.seed)
            // A row typed with what can't be kept is no blank one, even with
            // nothing else in it.
            if written(row).isEmpty, unheld.isEmpty { continue }
            // What is empty first, then what is there and can't be read.
            let empty = schema.missingRequired(open, draft: row.draft, tracker: tracker, seed: row.seed).filter { !unheld.contains($0) }
            guard let first = empty.first ?? unheld.first else { continue }
            error = empty.isEmpty ? "\(name(of: row)): \(schema.unheldWords(unheld))"
                : "\(name(of: row)) needs \(empty.map { $0.label.lowercased() }.joined(separator: " and "))."
            return .fix(.cell(row: row.id, key: first.key))
        }
        let filled = filled
        guard !filled.isEmpty else {
            error = "Fill in at least one row."
            return .fix(nil)
        }
        return .log(.rows(filled.map { $0.map(\.raw) }))
    }

    // MARK: - The parts

    private var namer: FieldDef? { DatasetSchema.namingField(fields) }
    private var openFields: [FieldDef] { RowLocks.unlockedDefs(fields, locks) }
    private var filled: [[FieldValue]] { rows.map(written).filter { !$0.isEmpty } }

    private func written(_ row: Row) -> [FieldValue] {
        schema.draftToFields(openFields, draft: row.draft, tracker: tracker, seed: row.seed)
    }

    private mutating func add(_ draft: RowDraft, _ seed: EntryRef?) {
        nextID += 1
        rows.append(Row(id: nextID, draft: draft, seed: seed))
    }

    /// A row's first cell, a locked one too: it takes focus to say why.
    private func first(_ row: Row) -> Focus? { cells.first.map { .cell(row: row.id, key: $0.id) } }

    private func makeCells() -> [Cell] {
        let columns = sport == nil ? fields : Workout.orderedColumns(tracker).map(FieldDef.init(raw:))
        let holder = FigureHolder(tracker)
        return columns.map { f in
            let key = DatasetSchema.keyText(f), type = f.raw["type"]
            let moving = Workout.isMovingField(tracker, f.raw)
            let unit = moving ? "" : Figures.figureUnit(holder, FigureOpts(field: .column(key)), viewer: schema.viewer)
            let name = Analytics.truthyString(f.raw["label"]) ?? key
            let words = Units.isString(type, "text") || Units.isString(type, "choice")
            let input: Cell.Input = if let why = locks[key], !why.isEmpty { .locked(why) }
                else if Units.isString(type, "toggle") { .toggle }
                else if Units.isString(type, "choice") {
                    .options((f.raw["vocabulary"]?.arrayValue ?? []).compactMap(\.stringValue).map { Cell.Option(id: $0, label: $0) })
                } else if Units.isString(type, "rating") {
                    .options(DatasetSchema.ratingOptions(f).map { Cell.Option(id: $0.id, label: $0.label) })
                } else if moving { .movingTime } else if words { .text } else { .number }
            var wide = words
            if case .locked = input { wide = true }
            return Cell(id: key, label: moving ? "Moving time" : unit.isEmpty ? name : "\(name) (\(unit))", input: input, isWide: wide,
                        isRequired: jsTruthy(f.raw["required"]))
        }
    }

    private static func schema(_ flow: CheckinFlow) -> DatasetSchema {
        DatasetSchema(cal: flow.model.cal, locale: flow.locale, words: flow.words, viewer: flow.viewer)
    }
}
