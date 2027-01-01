// A form's row typed in one line, "reps=10, weight=60 kg", as the values an
// entry holds (docs/ios/port/21-appintents-siri.md §7.9; the MCP server's
// `mcp/src/atproto.js#logRow`), or why it can't be one, in words. A static
// intent can't ask for columns each tracker has of its own, so they are named
// in the line.

import Foundation

public extension IntentLogging {
    /// - Parameters:
    ///   - values: each column's name or key, "=", and what goes in it, with a
    ///     comma, a semicolon or a new line between them.
    ///   - locks: its private columns, where they can't be written.
    static func resolveRow(_ t: TrackerRef, values: String, locks: InputLocks, schema: DatasetSchema)
        -> Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal> {
        let name = t.tracker.name
        guard t.substrate == .dataset else { return .failure(.wrongKind(name: name, expected: "form")) }
        let columns = rowColumns(of: t), own = columns.map(DatasetSchema.nameText)
        do throws(IntentLogRefusal) {
            var said: [CodeUnits: String] = [:]
            for (word, value) in rowPairs(values) {
                guard let column = columns.first(where: { isNamed($0, word, schema.fieldHead($0, tracker: t)) }) else {
                    throw .noColumn(name: name, said: word, own: own)
                }
                if !value.isEmpty { said[CodeUnits(DatasetSchema.keyText(column))] = value }
            }
            guard !said.isEmpty else { throw .unreadRow(name: name, own: own) }
            var cells: [FieldValue] = []
            for column in columns {
                guard let value = said[CodeUnits(DatasetSchema.keyText(column))] else { continue }
                cells.append(try cell(t, column, said: value, locks: locks, schema: schema))
            }
            let empty = columns.filter { jsTruthy($0.raw["required"]) && !DatasetSchema.hasType($0, "toggle") }
                .filter { said[CodeUnits(DatasetSchema.keyText($0))] == nil && locks[DatasetSchema.keyText($0)] == nil }
            guard empty.isEmpty else { throw .unfilled(empty.map(DatasetSchema.nameText), noun: rowNoun(of: t)) }
            return .success((cells, LoggedRow(trackerName: name, noun: rowNoun(of: t), line: rowLine(t, cells, schema: schema))))
        } catch {
            return .failure(error)
        }
    }

    /// What is written beside a row, held to the lexicon's limits.
    static func rowNote(_ said: String?) -> Result<String?, IntentLogRefusal> {
        let said = JSText.trim(said ?? "")
        if said.count > Journal.limits.text || said.utf8.count > 30_000 { return .failure(.longNote) }
        return .success(said.isEmpty ? nil : said)
    }

    /// What one column of a row holds, from the words said for it: "60 kg",
    /// "52:10", "yes", one of a choice's own.
    static func cell(_ t: TrackerRef, _ column: FieldDef, said: String, locks: InputLocks, schema: DatasetSchema)
        throws(IntentLogRefusal) -> FieldValue {
        let key = DatasetSchema.keyText(column), label = DatasetSchema.nameText(column), said = JSText.trim(said)
        if let locked = locks[key] { throw .privateColumn(label: label, locked: locked) }
        func holds(_ member: String, _ value: JSONValue) -> FieldValue { FieldValue(raw: ["key": .string(key), member: value]) }

        if Workout.isMovingField(WorkoutSubject(t), column.raw) {
            guard let typed = schema.draftToFields([column], draft: [key: .text(said)], tracker: t).first else { throw .movingTime }
            return typed
        }
        if DatasetSchema.hasType(column, "text") {
            guard said.count <= Journal.limits.text, said.utf8.count <= 30_000 else { throw .longNote }
            return holds("text", .string(said))
        }
        if DatasetSchema.hasType(column, "choice") {
            switch pick(said, of: column.vocabulary ?? [], name: label) {
            case .success(let word): return holds("choice", .string(word ?? said))
            case .failure(let why): throw why
            }
        }
        if DatasetSchema.hasType(column, "toggle") {
            switch said.lowercased() {
            case "yes", "y", "true", "on", "done", "1": return holds("value", 1)
            case "no", "n", "false", "off", "0": return holds("value", 0)
            default: throw .yesOrNo(name: label)
            }
        }

        let (figure, unit) = figureAndUnit(TypedNumber.latinDigits(said, locale: schema.locale))
        var opts = FigureOpts(field: .column(key))
        let holder = FigureHolder(t)
        if let measure = Figures.measureFor(holder, opts), !unit.isEmpty {
            guard let given = Units.recogniseUnit(unit, hint: measure.dimension.rawValue)?.unit, measure.dimension.units.contains(given) else {
                throw .notItsUnit(name: label, units: measure.dimension.units.map(\.words))
            }
            opts.unit = given
        } else if !unit.isEmpty, let refusal = otherUnit(unit, own: column.unit, name: label) {
            throw refusal
        }
        // Read as the log sheet reads it typed, in the reader's own way of
        // writing a number.
        guard let value = schema.typedFigure(t, column, .string(figure)),
              let stored = held(Figures.displayToStoredNumber(holder, value, opts, viewer: schema.viewer)) else { throw .needsNumber(name: label) }
        if value < 0 { throw .belowZero(name: label) }
        if DatasetSchema.hasType(column, "rating") {
            let options = DatasetSchema.ratingOptions(column).compactMap { Int($0.id) }
            if let low = options.first, let high = options.last, !options.contains(where: { Double($0) == value }) {
                throw .outsideRating(name: label, low...high)
            }
        }
        return holds("value", .int(stored))
    }

    /// Its columns, as its log sheet orders them.
    static func rowColumns(of t: TrackerRef) -> [FieldDef] {
        let subject = WorkoutSubject(t)
        if Workout.isWorkout(subject) { return Workout.orderedColumns(subject).map(FieldDef.init(raw:)) }
        return (t.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map(FieldDef.init(raw:)) }
    }

    /// "run", "row".
    static func rowNoun(of t: TrackerRef) -> String {
        let subject = WorkoutSubject(t)
        return Workout.isWorkout(subject) ? Workout.sportEntry(of: subject).noun : "row"
    }

    /// The row in words: "Squat · 3 · 8 · 82.5 kg", "10.2 km · 52:10 · 5:07 /km".
    static func rowLine(_ t: TrackerRef, _ cells: [FieldValue], schema: DatasetSchema) -> String {
        let fields = cells.map { JSONValue.object($0.raw) }
        if let figure = Workout.rowFigure(WorkoutSubject(t), fields: fields, locale: schema.locale, viewer: schema.viewer), !figure.isEmpty {
            return figure
        }
        let row = EntryRef(uri: "", rkey: "", collection: TrackerCollection.entry.nsid, value: ["fields": .array(fields)])
        return schema.rowLine(rowColumns(of: t), row, tracker: t)
    }

    // MARK: The line

    /// "reps=10, notes=slow, and steady, weight=60 kg": a comma is between two
    /// columns only where the next one is named after it.
    internal static func rowPairs(_ text: String) -> [(name: String, value: String)] {
        let parts = text.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
        guard var name = parts.first, parts.count > 1 else { return [] }
        var out: [(name: String, value: String)] = [], held = ""
        for (i, part) in parts.enumerated().dropFirst() {
            if i == parts.count - 1 {
                out.append((JSText.trim(name), JSText.trim(held + part)))
            } else if let cut = part.lastIndex(where: { ",;\n".contains($0) }) {
                out.append((JSText.trim(name), JSText.trim(held + part[..<cut])))
                name = String(part[part.index(after: cut)...])
                held = ""
            } else {
                held += part + "="
            }
        }
        return out
    }

    private static func isNamed(_ column: FieldDef, _ word: String, _ head: String) -> Bool {
        func plain(_ s: String) -> String { JSText.collapseWS(JSText.trim(s)).lowercased() }
        return [DatasetSchema.keyText(column), DatasetSchema.nameText(column), head].contains { JSText.utf8Equal(plain($0), plain(word)) }
    }

    /// "60 kg" → "60", "kg"; "7.5" → "7.5", "". A figure is what comes up to
    /// its last digit.
    internal static func figureAndUnit(_ text: String) -> (figure: String, unit: String) {
        let text = JSText.trim(text)
        guard let word = text.firstIndex(where: { $0.isLetter || "°%/".contains($0) }), text[..<word].contains(where: \.isNumber) else {
            return (text, "")
        }
        return (JSText.trim(String(text[..<word])), JSText.trim(String(text[word...])))
    }
}
