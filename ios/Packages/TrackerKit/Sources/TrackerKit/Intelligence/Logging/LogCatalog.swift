// The trackers a note about the day can be logged to
// (docs/ios/port/22-foundation-models.md §11.1): each under a short name the
// model answers with, the shape of what it takes, and one line that says so.
// The line comes of how the tracker is set up and never of its description,
// and nothing it holds is in it.
//
// It lists what the log sheet's picker lists, less the games, so a tracker in
// a space is here too: the store writes each entry where its tracker is.

import Foundation

public struct LogCatalog: Sendable, Hashable {
    /// What one entry takes.
    public enum Shape: Sendable, Hashable {
        case toggle
        /// Whole things counted.
        case count
        case amount(MeasureDimension?)
        case rating(ClosedRange<Int>)
        case time(categories: [String])
        case note
        case choice([String])
        case form([Column])
    }

    public struct Column: Sendable, Hashable {
        public enum Kind: Sendable, Hashable {
            case number(MeasureDimension?)
            /// A workout's moving time, and any other length of time.
            case moving, minutes
            case text
            case choice([String])
            case rating(ClosedRange<Int>)
            case toggle
        }

        public var key: String
        public var label: String
        public var kind: Kind
    }

    public struct Item: Sendable, Hashable {
        /// "t1": what the model calls it.
        public var alias: String
        public var uri: String
        public var name: String
        public var shape: Shape
        /// "t1 Run: distance in km".
        public var line: String
        /// A free-text figure's own unit, as its tracker has it.
        public var unit = ""
        /// Another word it goes by: a workout's "run".
        public var noun = ""
    }

    public let items: [Item]

    /// - Parameter locks: A form's private columns that can't be written here:
    ///   they are left out, so nothing is ever proposed for them.
    public init(_ trackers: [TrackerRef], locks: (TrackerRef) -> InputLocks = { _ in .empty }, viewer: UnitsViewer) {
        items = trackers.compactMap { t in Self.shape(t, locks(t)).map { (t, $0) } }.enumerated().map { i, pair in
            let (t, shape) = pair, name = Self.oneLine(t.tracker.name)
            return Item(alias: "t\(i + 1)", uri: t.uri, name: name, shape: shape,
                        line: "t\(i + 1) \(name.isEmpty ? "Tracker" : name): \(Self.words(t, shape, viewer))",
                        unit: Self.oneLine(t.value["unit"]?.stringValue ?? ""),
                        noun: Workout.isWorkout(WorkoutSubject(t)) ? IntentLogging.rowNoun(of: t) : "")
        }
    }

    private init(items: [Item]) { self.items = items }

    /// By alias.
    public subscript(alias: String) -> Item? { items.first { $0.alias == alias } }

    /// As many as the model can be told of at once: the ones `first` names,
    /// then the rest in their own order.
    public func cut(to most: Int, first: [String]) -> LogCatalog {
        guard items.count > most else { return self }
        let named = Set(first)
        return LogCatalog(items: Array((items.filter { named.contains($0.uri) } + items.filter { !named.contains($0.uri) }).prefix(most)))
    }

    // MARK: What it takes

    private static func shape(_ t: TrackerRef, _ locks: InputLocks) -> Shape? {
        switch TrackerPageLog.logKind(of: t) {
        case .yesno: return .toggle
        case .count: return .count
        case .amount: return .amount(Figures.measureFor(FigureHolder(t))?.dimension)
        case .rating:
            let values = LogSheetState.ratingChoices(t).map(\.value)
            guard let low = values.first, let high = values.last else { return nil }
            return .rating(Int(low)...Int(high))
        case .session: return .time(categories: strings(t, "categories"))
        case .note, .composer: return .note
        case .choice:
            let own = strings(t, "vocabulary")
            return own.isEmpty ? .note : .choice(own)
        case .form:
            let columns = IntentLogging.rowColumns(of: t).filter { locks[DatasetSchema.keyText($0)] == nil }.map { column(t, $0) }
            return columns.isEmpty ? nil : .form(columns)
        case .match, .steps, nil: return nil
        }
    }

    private static func column(_ t: TrackerRef, _ f: FieldDef) -> Column {
        let key = DatasetSchema.keyText(f)
        func kind() -> Column.Kind {
            if Workout.isMovingField(WorkoutSubject(t), f.raw) { return .moving }
            if DatasetSchema.hasType(f, "duration") { return .minutes }
            if DatasetSchema.hasType(f, "text") { return .text }
            if DatasetSchema.hasType(f, "toggle") { return .toggle }
            if DatasetSchema.hasType(f, "choice") {
                let own = (f.vocabulary ?? []).filter { !JSText.trim($0).isEmpty }
                return own.isEmpty ? .text : .choice(own)
            }
            if DatasetSchema.hasType(f, "rating") {
                let values = DatasetSchema.ratingOptions(f).compactMap { Int($0.id) }
                if let low = values.first, let high = values.last, low <= high { return .rating(low...high) }
            }
            return .number(Figures.measureFor(FigureHolder(t), FigureOpts(field: .column(key)))?.dimension)
        }
        return Column(key: key, label: oneLine(DatasetSchema.nameText(f)), kind: kind())
    }

    private static func strings(_ t: TrackerRef, _ key: String) -> [String] {
        (t.value[key]?.arrayValue ?? []).compactMap(\.stringValue).filter { !JSText.trim($0).isEmpty }
    }

    // MARK: In words

    private static func words(_ t: TrackerRef, _ shape: Shape, _ viewer: UnitsViewer) -> String {
        let holder = FigureHolder(t)
        func own(_ raw: JSONValue?) -> String { oneLine(raw?.stringValue ?? "") }
        switch shape {
        case .toggle: return "done or not done"
        case .count: return own(t.value["unit"]).isEmpty ? "count" : "count of \(own(t.value["unit"]))"
        case .amount:
            if let measure = Figures.measureFor(holder) {
                return "\(measure.dimension.label.lowercased()) in \(Figures.figureUnit(holder, FigureOpts(owner: true), viewer: viewer))"
            }
            return own(t.value["unit"]).isEmpty ? "amount" : "amount in \(own(t.value["unit"]))"
        case .rating(let range): return "rating \(range.lowerBound) to \(range.upperBound)"
        case .time(let categories): return categories.isEmpty ? "time spent" : "time spent, categories \(few(categories))"
        case .note: return "notes"
        case .choice(let own): return "one of \(few(own))"
        case .form(let columns):
            let asked = columns.map { c -> String in
                let opts = FigureOpts(field: .column(c.key), owner: true)
                let unit = Figures.figureUnit(holder, opts, viewer: viewer)
                // "Elevation gain" and "Squat" alike read as a word of the line.
                let label = c.label.lowercased()
                switch c.kind {
                case .moving: return "\(label) h:mm:ss"
                case .minutes: return "\(label) in minutes"
                case .choice(let own): return "\(label) (\(few(own)))"
                case .rating(let range): return "\(label) \(range.lowerBound) to \(range.upperBound)"
                case .toggle: return "\(label) yes or no"
                case .text: return label
                case .number: return unit.isEmpty ? label : "\(label) \(unit)"
                }
            }
            let noun = IntentLogging.rowNoun(of: t)
            return "\(noun == "row" ? "form" : "a \(noun)") with \(asked.joined(separator: ", "))"
        }
    }

    /// A long list of words says what it is about in its first few. The model
    /// is held to all of them by the schema.
    private static func few(_ own: [String]) -> String { own.prefix(12).map(oneLine).joined(separator: ", ") }
    private static func oneLine(_ s: String) -> String { JSText.trim(JSText.collapseWS(s)) }
}
