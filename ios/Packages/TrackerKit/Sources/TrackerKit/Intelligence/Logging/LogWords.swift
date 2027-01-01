// What a note about the day would log, one line a log
// (docs/ios/port/22-foundation-models.md §11.1): each answer read as the log
// sheet reads it typed, the write it makes, or why it can't be logged as it
// is. The model and `QuickParse` only propose: a figure is turned into what an
// entry holds here, and a unit converts through `Units` and nothing else.
//
// Nothing is written until the person presses Log, and then by the log sheet's
// own store calls.

import Foundation

public struct LogLine: Sendable, Hashable, Identifiable {
    public let id: Int
    public let tracker: TrackerRef
    public let name: String
    public fileprivate(set) var log: ProposedLog
    /// "5 km", "2 of 5", "45m · Book", a journal's own words.
    public fileprivate(set) var figure = ""
    /// "Today", or the day before's name: a session that began before
    /// midnight is that day's.
    public fileprivate(set) var when = ""
    /// What the day has already: "Today has 3 km already. This adds to it."
    public fileprivate(set) var hint = ""
    /// Why it can't be logged as it is; "" when it can.
    public fileprivate(set) var problem = ""
    public fileprivate(set) var write: LogSheetState.Write?
    /// The person's tick. One that can't be logged has none whatever it says.
    fileprivate var wanted = true

    public var isOn: Bool { wanted && write != nil }
    /// "5 km · today".
    public var detail: String { [figure, when.prefix(1).lowercased() + when.dropFirst()].filter { !$0.isEmpty }.joined(separator: " · ") }
}

/// The sheet: what was typed, what it comes to, and what Log writes.
public struct LogWordsState: Sendable {
    public var text = ""
    public private(set) var lines: [LogLine] = []
    public private(set) var left: [LogPlan.Left] = []
    /// The on-device model proposed these, so the screen says so.
    public private(set) var isSuggested = false
    /// What was typed has been read: the lines are up, or there is nothing.
    public private(set) var isRead = false
    private var reading: LogSheetState.Reading

    public init(_ r: LogSheetState.Reading) { reading = r }

    /// The trackers it can log to.
    public var catalog: LogCatalog {
        LogCatalog(TrackerPageLog.loggableTrackers(reading.context.trackers, device: { [health = reading.health] in health[$0] }),
                   locks: { [reader] in reader.locks($0) }, viewer: reading.viewer)
    }

    private var reader: LogReader { LogReader(r: reading) }

    // MARK: What changes it

    /// The store or the clock moved on: each line is read again, so a day that
    /// turned, a unit changed or a tracker archived meanwhile is never logged
    /// as it stood.
    public mutating func update(_ r: LogSheetState.Reading) {
        reading = r
        let trackers = Dictionary(r.context.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        lines = lines.compactMap { line in trackers[line.tracker.uri].map { reader.line(line.id, $0, line.log, wanted: line.wanted) } }
    }

    /// - Parameter suggested: By the model, not by the rules alone.
    public mutating func propose(_ plan: LogPlan, suggested: Bool) {
        let trackers = Dictionary(reading.context.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        lines = plan.logs.enumerated().compactMap { i, log in trackers[log.uri].map { reader.line(i, $0, reader.whole(log, of: $0), wanted: true) } }
        left = plan.left
        isSuggested = suggested && !lines.isEmpty
        isRead = true
    }

    /// Back to the words.
    public mutating func reword() {
        (lines, left, isSuggested, isRead) = ([], [], false, false)
    }

    public mutating func setOn(_ id: Int, _ on: Bool) {
        change(id) { $0.wanted = on }
    }

    public mutating func setDay(_ id: Int, _ day: ProposedLog.Day) {
        change(id) { $0.log.day = day }
    }

    /// One answer typed over.
    public mutating func setAnswer(_ id: Int, _ column: String, _ text: String) {
        change(id) { line in
            if let i = line.log.answers.firstIndex(where: { $0.column == column }) { line.log.answers[i].text = text }
        }
    }

    private mutating func change(_ id: Int, _ edit: (inout LogLine) -> Void) {
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        var line = lines[i]
        edit(&line)
        lines[i] = reader.line(id, line.tracker, line.log, wanted: line.wanted)
    }

    // MARK: What it says

    /// An answer's label where it can be typed over: a form's column, the
    /// tracker's name for its one answer.
    public func label(_ line: LogLine, _ answer: ProposedLog.Answer) -> String {
        guard !answer.column.isEmpty else { return line.name }
        return IntentLogging.rowColumns(of: line.tracker).first { DatasetSchema.keyText($0) == answer.column }.map(DatasetSchema.nameText)
            ?? answer.column
    }

    public func words(_ left: LogPlan.Left) -> String {
        let name = left.uri.flatMap { uri in reading.context.trackers.first { $0.uri == uri } }?.nameWord(or: "Tracker")
        return IntelligenceWords.notLogged(left.words, tracker: name)
    }

    public var canLog: Bool { lines.contains(where: \.isOn) }
    /// "Log 3".
    public var logLabel: String { IntelligenceWords.log(lines.count(where: \.isOn)) }
    /// What Log writes, in the order it is listed.
    public var writes: [(line: Int, tracker: TrackerRef, write: LogSheetState.Write)] {
        lines.filter(\.isOn).compactMap { line in line.write.map { (line.id, line.tracker, $0) } }
    }

    /// Those are logged, and no longer listed: a second press never logs one
    /// again.
    public mutating func logged(_ ids: [Int]) {
        lines.removeAll { ids.contains($0.id) }
    }
}

/// Reads one proposal by its tracker, the day and who is asking.
private struct LogReader {
    let r: LogSheetState.Reading

    private struct Wrong: Error {
        var words: String
    }

    func locks(_ t: TrackerRef) -> InputLocks {
        t.substrate == .dataset ? FieldPrivacy.privateInputLocks(t, writable: r.writable, loaded: true) : .empty
    }

    /// A row with each of its columns, so that one the note left out can be
    /// filled in.
    func whole(_ log: ProposedLog, of t: TrackerRef) -> ProposedLog {
        guard TrackerPageLog.logKind(of: t) == .form else { return log }
        let locks = locks(t), said = Set(log.answers.map(\.column))
        let keys = IntentLogging.rowColumns(of: t).map(DatasetSchema.keyText).filter { locks[$0] == nil || said.contains($0) }
        var log = log
        log.answers = keys.map { key in log.answers.first { $0.column == key } ?? .init("", column: key) }
        return log
    }

    func line(_ id: Int, _ t: TrackerRef, _ log: ProposedLog, wanted: Bool) -> LogLine {
        var line = LogLine(id: id, tracker: t, name: t.nameWord(or: "Tracker"), log: log)
        line.wanted = wanted
        line.when = word(log.day)
        // Archived, connected or past a limit since it was proposed.
        let refusal = TrackerPageLog.refusal(for: t, device: r.health[t.uri])
        do throws(Wrong) {
            guard refusal.isEmpty else { throw Wrong(words: refusal) }
            try read(t, log, into: &line)
        } catch {
            line.problem = error.words
            line.write = nil
        }
        return line
    }

    private func read(_ t: TrackerRef, _ log: ProposedLog, into line: inout LogLine) throws(Wrong) {
        let said = JSText.trim(log.answers.first?.text ?? ""), name = line.name, date = date(log.day)
        switch TrackerPageLog.logKind(of: t) {
        case .amount, .count: try amount(t, said, log, date, into: &line)
        case .rating:
            let choices = LogSheetState.ratingChoices(t)
            let number = typedNumber(said, locale: r.locale, places: 0)
            guard let choice = choices.first(where: { $0.value == number }) ?? choices.first(where: { same($0.label, said) }) else {
                throw Wrong(words: IntentLogRefusal.outsideRating(name: name, Int(choices.first?.value ?? 1)...Int(choices.last?.value ?? 5)).message)
            }
            line.figure = choice.label == jsNumberString(choice.value)
                ? "\(choice.label) of \(choices.last?.label ?? choice.label)" : choice.label
            try dayAnswer(t, choice.value, date, already: "rated", into: &line)
        case .yesno:
            guard let yes = Self.yes(said) else { throw Wrong(words: IntentLogRefusal.yesOrNo(name: name).message) }
            line.figure = yes ? "Yes" : "No"
            try dayAnswer(t, yes ? 1 : 0, date, already: "logged", into: &line)
        case .session: try session(t, said, log, into: &line)
        case .note, .composer, .choice:
            let asksWord = TrackerPageLog.logKind(of: t) == .choice
            let own = asksWord ? strings(t, "vocabulary") : []
            if own.isEmpty {
                guard case .success(let text?) = IntentLogging.rowNote(said) else {
                    throw Wrong(words: (said.isEmpty ? IntentLogRefusal.blankNote : .longNote).message)
                }
                line.figure = text
                line.write = .addEntry(text: text, title: "", choice: asksWord ? "" : nil, date: date)
            } else {
                switch IntentLogging.pick(said, of: own, name: name) {
                case .success(let word?):
                    line.figure = word
                    line.write = .addEntry(text: "", title: "", choice: word, date: date)
                case .success(nil): throw Wrong(words: IntentLogRefusal.notItsOwn(name: name, own: own).message)
                case .failure(let why): throw Wrong(words: why.message)
                }
            }
        case .form: try row(t, log, date, into: &line)
        case .match, .steps, nil: throw Wrong(words: IntentLogRefusal.unreadable(name: name).message)
        }
    }

    // MARK: A figure

    private func amount(_ t: TrackerRef, _ said: String, _ log: ProposedLog, _ date: String, into line: inout LogLine) throws(Wrong) {
        let holder = FigureHolder(t), isCount = TrackerPageLog.logKind(of: t) == .count
        var (figure, unit) = IntentLogging.figureAndUnit(TypedNumber.latinDigits(said, locale: r.locale))
        let measure = Figures.measureFor(holder)
        var times = 1.0
        // "5k" is a distance's kilometres, and a thousand of anything else.
        if unit.lowercased() == "k" { (unit, times) = measure?.dimension == .distance ? ("km", 1) : ("", 1000) }
        var opts = FigureOpts(owner: true)
        if let measure, !unit.isEmpty {
            guard let given = Units.recogniseUnit(unit, hint: measure.dimension.rawValue)?.unit, measure.dimension.units.contains(given) else {
                throw Wrong(words: IntelligenceWords.checkUnit(said: unit, line.name, takes: measure.dimension.units.map(\.words)))
            }
            opts.unit = given
        }
        let own = JSText.trim(t.value["unit"]?.stringValue ?? "")
        if measure == nil, !unit.isEmpty, !isOwn(unit, own) {
            throw Wrong(words: IntelligenceWords.checkUnit(said: unit, line.name, counts: own))
        }
        let typed = typedNumber(figure, locale: r.locale)
        guard typed.isFinite, !JSText.trim(figure).isEmpty else { throw Wrong(words: IntentLogRefusal.needsNumber(name: line.name).message) }
        let value = typed * times, scale = Scale.clamp(t.value["scale"])
        guard value >= 0 else { throw Wrong(words: IntentLogRefusal.belowZero(name: line.name).message) }
        guard let stored = IntentLogging.held(measure == nil ? toStored(value, scale: scale)
            : Figures.displayToStoredNumber(holder, value, opts, viewer: r.viewer)) else {
            throw Wrong(words: IntentLogRefusal.unreadable(name: line.name).message)
        }
        opts.trim = true
        line.figure = Figures.measuredFigureStored(holder, Double(stored), opts, viewer: r.viewer)
            ?? JSFormat.formatReading(fromStored(stored, scale: scale), unit: own, locale: r.locale)

        // A count said is more of it; an amount goes as the log sheet's would.
        let entries = r.context.entriesByTracker[t.uri] ?? []
        let plan = TrackerPageLog.amountPlan(t, entries, date: date, now: r.now, cal: r.cal, locale: r.locale, viewer: r.viewer)
        let adds = log.adds ?? (isCount || plan.mode == .add), held = entries.stored(on: date)
        if let refusal = EntryGuardrails.check(t.tracker.entryConfig, finalScaled: (adds ? held ?? 0 : 0) + Double(stored), scale: scale, unit: own,
                                               tracker: t, viewer: r.viewer, locale: r.locale).message {
            throw Wrong(words: refusal)
        }
        line.hint = plan.hint.replacingOccurrences(of: adds ? Self.changes : Self.addsTo, with: adds ? Self.addsTo : Self.changes)
        line.write = .number(held != nil && !adds
            ? .init(call: .editDay, value: stored, date: date)
            : .init(call: .logNumber, value: stored, optsDate: date, op: adds ? .add : .set,
                    note: adds && !plan.existingNote.isEmpty ? .some(plan.existingNote) : nil))
    }

    /// The two ends of `amountPlan`'s hint.
    private static let changes = "Saving changes it.", addsTo = "This adds to it."

    /// A rating, or a yes or no: the day's one answer.
    private func dayAnswer(_ t: TrackerRef, _ value: Double, _ date: String, already: String, into line: inout LogLine) throws(Wrong) {
        let held = (r.context.entriesByTracker[t.uri] ?? []).stored(on: date)
        guard let write = TrackerPageLog.numberWrite(t, AmountPlan(mode: .set, existing: held), date: date, real: value, viewer: r.viewer) else {
            throw Wrong(words: IntentLogRefusal.unreadable(name: line.name).message)
        }
        if held != nil { line.hint = "\(line.when) is \(already) already. \(Self.changes)" }
        line.write = .number(write)
    }

    private func isOwn(_ said: String, _ own: String) -> Bool {
        if own.isEmpty { return false }
        if let mine = Units.recogniseUnit(own)?.unit, Units.recogniseUnit(said)?.unit == mine { return true }
        func one(_ s: String) -> String {
            let s = JSText.collapseWS(s).lowercased()
            return s.count > 2 && s.hasSuffix("s") ? String(s.dropLast()) : s
        }
        // "1 glass" of a tracker that counts glasses.
        return one(said) == one(own) || one(said) + "e" == one(own) || one(said) == one(own) + "e" || same(said + "es", own)
    }

    static func yes(_ said: String) -> Bool? {
        switch said.lowercased() {
        case "yes", "y", "true", "done", "1": true
        case "no", "n", "false", "0": false
        default: nil
        }
    }

    // MARK: A session, a row

    /// It ends now, or at this time yesterday.
    private func session(_ t: TrackerRef, _ said: String, _ log: ProposedLog, into line: inout LogLine) throws(Wrong) {
        guard let seconds = Workout.parseMoving(said) else { throw Wrong(words: IntelligenceWords.sayHowLong) }
        guard seconds < 86400 else { throw Wrong(words: IntelligenceWords.longerThanADay) }
        let category: String?
        switch IntentLogging.pick(log.category, of: strings(t, "categories"), name: line.name) {
        case .success(let word): category = word
        case .failure(let why): throw Wrong(words: why.message)
        }
        let end = log.day == .today ? r.now : r.cal.addingDays(-1, to: r.now)
        let endMs = Double(JSEpoch.ms(end)), startMs = endMs - Double(seconds) * 1000
        guard let startedAt = ISOTime.string(ms: startMs), let endedAt = ISOTime.string(ms: endMs) else {
            throw Wrong(words: IntelligenceWords.sayHowLong)
        }
        let began = r.cal.dayKey(Date(timeIntervalSince1970: startMs / 1000))
        if began != date(log.day) { line.when = TrackerPageLog.longDay(began, cal: r.cal, locale: r.locale) }
        line.figure = [DurationText.formatDurationPadded(Double(seconds)), category ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        line.write = .addSession(TypedSessionTimes(startedAt: startedAt, endedAt: endedAt, durationSeconds: seconds), category: category, note: nil)
    }

    private func row(_ t: TrackerRef, _ log: ProposedLog, _ date: String, into line: inout LogLine) throws(Wrong) {
        let schema = DatasetSchema(cal: r.cal, locale: r.locale, words: DateWords(locale: r.locale, cal: r.cal), viewer: r.viewer)
        let columns = IntentLogging.rowColumns(of: t), locks = locks(t)
        func said(_ f: FieldDef) -> String {
            JSText.trim(log.answers.first { $0.column == DatasetSchema.keyText(f) }?.text ?? "")
        }
        var cells: [FieldValue] = []
        for column in columns where !said(column).isEmpty {
            do throws(IntentLogRefusal) {
                cells.append(try IntentLogging.cell(t, column, said: length(t, column, said(column)), locks: locks, schema: schema))
            } catch {
                throw Wrong(words: error.message)
            }
        }
        let noun = IntentLogging.rowNoun(of: t)
        let empty = columns.filter {
            jsTruthy($0.raw["required"]) && !DatasetSchema.hasType($0, "toggle") && said($0).isEmpty && locks[DatasetSchema.keyText($0)] == nil
        }
        line.figure = cells.isEmpty ? "" : IntentLogging.rowLine(t, cells, schema: schema)
        guard !cells.isEmpty else { throw Wrong(words: IntelligenceWords.fillIn(noun)) }
        guard empty.isEmpty else { throw Wrong(words: IntentLogRefusal.unfilled(empty.map(DatasetSchema.nameText), noun: noun).message) }
        line.write = .addRow(cells, date: date, note: "")
    }

    /// "45 min" in a column that keeps hours: 0.75.
    private func length(_ t: TrackerRef, _ column: FieldDef, _ said: String) -> String {
        guard DatasetSchema.hasType(column, "duration"), !Workout.isMovingField(WorkoutSubject(t), column.raw),
              let per = Workout.timeUnitSeconds(column.unit), said.contains(where: \.isLetter) || said.contains(":"),
              let seconds = Workout.parseMoving(said) else { return said }
        return jsNumberString(Double(seconds) / Double(per))
    }

    // MARK: The day

    private func date(_ day: ProposedLog.Day) -> String {
        r.cal.dayKey(day == .today ? r.now : r.cal.addingDays(-1, to: r.now))
    }

    private func word(_ day: ProposedLog.Day) -> String { day == .today ? "Today" : "Yesterday" }

    private func strings(_ t: TrackerRef, _ key: String) -> [String] {
        (t.value[key]?.arrayValue ?? []).compactMap(\.stringValue).filter { !JSText.trim($0).isEmpty }
    }

    private func same(_ a: String, _ b: String) -> Bool { JSText.utf8Equal(JSText.trim(a).lowercased(), JSText.trim(b).lowercased()) }
}
