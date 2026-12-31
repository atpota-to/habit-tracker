// A card's and a summary row's figures (docs/ios/port/04-utils-core.md
// §2.2.4 to §2.2.7, §3.11; vectors §5.4; `src/utils/checkinFlow.js`): the
// quick picks and where an amount starts, a workout's rows and what changed
// in them, the words at the right of a card's header, the week's bars, the
// last note, and an answer read back (the undo strip, the queue, the summary).
//
// UNITS (D-24). Every sum, target and comparison is on record numbers. A
// measured amount's picks and start are DISPLAY numbers at the reader's
// places, each carrying the stored integer it came from, so a figure logged
// as shown writes that integer and the pick that reaches the goal meets it
// exactly (3.67 mi writes the 5.9 km left, not 5906 m). A free-text amount
// has no `stored` and prints as it is.
//
// PACE (D-30). A goal with a date or checkpoints says where it stands and its
// pace in a card's header, as of the day before the card's so answering
// doesn't move it, and in a summary row's `extra` when the row asks. An
// answer's `value` never carries it, so a post never says it.
//
// THE NEWEST ENTRY is the last in the order given, as the JS has it; only a
// workout's last session is sorted.

import Foundation

// MARK: - Shapes

/// A one-tap amount.
public struct QuickPick: Sendable, Hashable {
    /// A real number; a measured amount's display number.
    public var value: Double
    public var label: String
    /// "reaches 20", "your goal".
    public var sub: String?
    /// The stored integer a measured amount's pick writes.
    public var stored: Int?

    public init(value: Double, label: String, sub: String? = nil, stored: Int? = nil) {
        self.value = value
        self.label = label
        self.sub = sub
        self.stored = stored
    }
}

/// Where a measured amount's card starts, with the stored integer it is.
public struct AmountSeed: Sendable, Hashable {
    public var display: Double
    public var stored: Int

    public init(display: Double, stored: Int) {
        self.display = display
        self.stored = stored
    }
}

/// The Monday-start week up to a card's day, as a chart's columns.
public struct WeekSeries: Sendable, Hashable {
    /// "M" … "Today".
    public var labels: [String]
    /// "Monday" … "Today".
    public var longLabels: [String]
    /// Real numbers, a time tracker's in minutes; nil for a day with none.
    public var values: [Double?]
    /// The card's own day, the last column.
    public var todayIndex: Int
    public var todayEmpty: Bool
    /// The day before the card's: "Yesterday", or its weekday on another
    /// day's card.
    public var beforeWord: String

    public init(labels: [String] = [], longLabels: [String] = [], values: [Double?] = [], todayIndex: Int = 0,
                todayEmpty: Bool = true, beforeWord: String = "Yesterday") {
        self.labels = labels
        self.longLabels = longLabels
        self.values = values
        self.todayIndex = todayIndex
        self.todayEmpty = todayEmpty
        self.beforeWord = beforeWord
    }
}

/// What an answer reads as.
public struct AnswerReading: Sendable, Hashable {
    /// After its name on the undo strip ("Mood: Good").
    public var strip: String
    /// On a summary row or in the queue.
    public var value: String
    /// The summary's dim words ("goal reached", "20.0 of 20 this week").
    public var extra: String?

    public init(strip: String, value: String, extra: String? = nil) {
        self.strip = strip
        self.value = value
        self.extra = extra
    }

    /// Answered, with nothing left to read.
    static let done = AnswerReading(strip: "done", value: "Done")
}

/// What `answerReading` reads.
public struct AnswerInput: Sendable {
    public var status: AnswerStatus
    /// What this occurrence wrote (or the day's entry), oldest first.
    public var entries: [EntryRef]
    /// All of the tracker's, for a week's total and a pace.
    public var allEntries: [EntryRef]
    /// The session before, for a workout.
    public var previous: (date: String, rows: [EntryRef])?
    /// A clock is running on it.
    public var running: Bool
    /// The occurrence's day, and the day it is read on.
    public var date: String?
    public var today: String?
    /// Say the goal's pace where `extra` would be empty (the summary's rows).
    public var pace: Bool
    /// The pace's moment; nil is noon of `today`, else of `date`.
    public var now: Date?
    /// Whether the private parts have been read, for a goal over a private
    /// column.
    public var partsState: PartsState

    public init(status: AnswerStatus = .answered, entries: [EntryRef] = [], allEntries: [EntryRef] = [],
                previous: (date: String, rows: [EntryRef])? = nil, running: Bool = false, date: String? = nil,
                today: String? = nil, pace: Bool = false, now: Date? = nil, partsState: PartsState = PartsState()) {
        self.status = status
        self.entries = entries
        self.allEntries = allEntries
        self.previous = previous
        self.running = running
        self.date = date
        self.today = today
        self.pace = pace
        self.now = now
        self.partsState = partsState
    }
}

/// What changing a workout's answer writes.
public struct RowChanges: Sendable {
    /// Entries as they were.
    public var keep: [EntryRef]
    /// Entries whose fields changed, keeping their rkeys (the first keeps the
    /// answer's note).
    public var edit: [(entry: EntryRef, fields: [FieldValue])]
    /// Rows past the old ones.
    public var add: [[FieldValue]]
    /// Entries past the new rows.
    public var remove: [EntryRef]

    public init(keep: [EntryRef] = [], edit: [(entry: EntryRef, fields: [FieldValue])] = [], add: [[FieldValue]] = [],
                remove: [EntryRef] = []) {
        self.keep = keep
        self.edit = edit
        self.add = add
        self.remove = remove
    }
}

public extension CheckinFlow {
    // MARK: Amounts and counts (2.2.4)

    /// The step an amount moves by: one unit at the tracker's precision; a
    /// measured amount's is its display unit's.
    func step(_ t: TrackerRef) -> Double {
        let holder = FigureHolder(t)
        if Figures.isMeasured(holder) { return Figures.figureStep(holder, viewer: viewer) }
        let scale = Self.places(t).digits
        return Self.round(1 / pow(10, scale), scale)
    }

    /// The target of a sum over the week, a real number; nil for any other
    /// goal.
    static func weeklySumGoal(_ t: TrackerRef) -> Double? {
        guard let g = reach(t), Units.isString(g["aggregation"], "sum"), isWeekly(g) else { return nil }
        return places(t).real(g["targetValue"])
    }

    /// A day's own target (a counter's "8 a day"), a real number. nil for a
    /// total over anything longer than a day, which builds over time (D-30),
    /// and for an average.
    static func dailyTarget(_ t: TrackerRef) -> Double? {
        guard let g = reach(t), !Units.isString(g["aggregation"], "mean") else { return nil }
        if Units.isString(g["aggregation"], "sum") {
            let cadence = g["cadence"]?.objectValue?["frequency"]
            if Units.isString(g["period"], "week") || Units.isString(cadence, "weekly") { return nil }
            guard Units.isString(g["period"], "day") || Units.isString(cadence, "daily") else { return nil }
        }
        return places(t).real(g["targetValue"])
    }

    /// The Monday-start week's real sum up to `date`, leaving out
    /// `excludeDate`.
    func weekSum(_ t: TrackerRef, _ e: [EntryRef], date: String, excludeDate: String? = nil) -> Double {
        let scale = Scale.clamp(t.value["scale"])
        return weekTotal(e, date, excludeDate) { fromStored($0, scale: scale) }
    }

    /// An amount card's quick picks, at most three in order of value: the
    /// presets that set one, and the pick that reaches a weekly goal from what
    /// the week holds without this day.
    func amountPicks(_ t: TrackerRef, _ e: [EntryRef], date: String) -> [QuickPick] {
        let holder = FigureHolder(t)
        if Figures.isMeasured(holder) { return measuredPicks(t, holder, e, date) }
        let scale = Self.places(t), unit = Self.unitOf(t)
        var picks: [QuickPick] = []
        for (value, label) in Self.presets(t) {
            let real = fromStored(value, scale: scale.stored)
            let shown = Self.round(real, scale.digits)
            guard shown > 0, !picks.contains(where: { $0.value == shown }) else { continue }
            picks.append(QuickPick(value: shown, label: label ?? Self.withUnit(long(real, scale), unit)))
        }
        if let goal = Self.weeklySumGoal(t) {
            let left = Self.round(goal - weekSum(t, e, date: date, excludeDate: date), scale.digits)
            if left > 0 {
                let sub = "reaches \(short(goal, scale))"
                if let same = picks.firstIndex(where: { $0.value == left }) {
                    picks[same].sub = sub
                } else {
                    picks.append(QuickPick(value: left, label: Self.withUnit(long(left, scale), unit), sub: sub))
                }
            }
        }
        return Self.threePicks(picks)
    }

    /// A count card's: its set presets and the day's target; with no presets,
    /// a step either side of the target too, so a short or a big day is one
    /// tap as well.
    func countPicks(_ t: TrackerRef) -> [QuickPick] {
        let scale = Self.places(t)
        var picks = Self.presets(t).map { value, label in
            let real = fromStored(value, scale: scale.stored)
            return QuickPick(value: Self.round(real, scale.digits), label: label ?? long(real, scale))
        }
        if let target = Self.dailyTarget(t), target > 0 {
            if let same = picks.firstIndex(where: { $0.value == target }) {
                picks[same].sub = "your goal"
            } else {
                picks.append(QuickPick(value: target, label: short(target, scale), sub: "your goal"))
            }
            if picks.count == 1 {
                let own = jsNumber(t.value["entry"]?.objectValue?["step"])
                let step = own > 0 ? own : 1
                let gap = max(step, jsRound(target / 4 / step) * step)
                for value in [target - gap, target + gap] where value > 0 {
                    picks.append(QuickPick(value: Self.round(value, scale.digits), label: short(value, scale)))
                }
            }
        }
        return Array(picks.stableSorted { $0.value < $1.value }.prefix(3))
    }

    /// Where an amount card starts: the answer being changed; else the pick
    /// that reaches a weekly goal; else the last value logged before the day;
    /// else its first pick (an empty day never opens on "Log 0 km"); else 0.
    /// A measured amount's is `amountSeed`'s display number.
    func amountStart(_ t: TrackerRef, _ e: [EntryRef], date: String) -> Double {
        if Figures.isMeasured(FigureHolder(t)) { return amountSeed(t, e, date: date)?.display ?? 0 }
        if let answer = Self.realValue(t, Self.dayEntry(e, date: date)) { return answer }
        let picks = amountPicks(t, e, date: date)
        if let reach = picks.first(where: { $0.sub != nil }) { return reach.value }
        if let last = Self.realValue(t, Self.lastBefore(e, date)), last > 0 { return Self.round(last, Self.places(t).digits) }
        return picks.first?.value ?? 0
    }

    /// The same for a measured amount, with the stored integer it is; nil for
    /// a free-text one, or with nothing to start on.
    func amountSeed(_ t: TrackerRef, _ e: [EntryRef], date: String) -> AmountSeed? {
        let holder = FigureHolder(t)
        guard Figures.isMeasured(holder) else { return nil }
        func stored(_ entry: EntryRef?) -> Int? { entry.flatMap { JSONValue.safeInt(jsNumber($0.value["value"])) } }
        func seed(_ stored: Int) -> AmountSeed { AmountSeed(display: shown(holder, Double(stored)), stored: stored) }
        if let answer = stored(Self.dayEntry(e, date: date)) { return seed(answer) }
        let picks = amountPicks(t, e, date: date)
        func start(_ pick: QuickPick) -> AmountSeed? { pick.stored.map { AmountSeed(display: pick.value, stored: $0) } }
        if let reach = picks.first(where: { $0.sub != nil }) { return start(reach) }
        if let last = stored(Self.lastBefore(e, date)), last > 0 { return seed(last) }
        return picks.first.flatMap(start)
    }

    // MARK: Workouts (2.2.5)

    /// One row's detail: its words, then its unitless figures joined with ×,
    /// then the rest ("Squat · 5 × 5 · 80 kg"). `skipKey` leaves out the
    /// column that names it; with the `tracker`, a measured column reads in
    /// the reader's units.
    func rowDetail(_ fields: [FieldDef], _ e: EntryRef?, skipKey: String? = nil, tracker: TrackerRef? = nil) -> String {
        let schema = schema, byKey = DatasetSchema.valuesByKey(e)
        var words: [String] = [], plain: [String] = [], rest: [String] = []
        for f in fields where !(skipKey.map { Units.isString(f.raw["key"], $0) } ?? false) {
            let text = schema.fieldDisplay(f, byKey[CodeUnits(DatasetSchema.keyText(f))], tracker: tracker)
            if text.isEmpty { continue }
            if DatasetSchema.hasType(f, in: ["text", "choice"]) {
                words.append(text)
            } else if DatasetSchema.hasType(f, "number"), !jsTruthy(f.raw["unit"]) {
                plain.append(text)
            } else {
                rest.append(text)
            }
        }
        return (words + [plain.joined(separator: " × ")] + rest).filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// A session's rows, in the order given: a form's named by its first text
    /// column, a workout's by its sport ("Run", "Run 2") and read as their one
    /// line ("10.2 km · 52:10 · 5:07 /km").
    func sessionRows(_ t: TrackerRef, _ e: [EntryRef]) -> [(id: String, name: String, detail: String, entry: EntryRef)] {
        func id(_ entry: EntryRef, _ i: Int) -> String { entry.rkey.isEmpty ? "row-\(i)" : entry.rkey }
        if Workout.isWorkout(t) {
            let label = Workout.sportEntry(of: t).label
            return e.enumerated().map { i, entry in
                (id(entry, i), i == 0 ? label : "\(label) \(i + 1)", Workout.rowFigure(t, entry, locale: locale, viewer: viewer) ?? "", entry)
            }
        }
        let fields = Self.fields(t), key = DatasetSchema.namingField(fields)?.key
        return e.enumerated().map { i, entry in
            let named = key.flatMap { key in
                entry.value["fields"]?.arrayValue?.first { Units.isString($0.objectValue?["key"], key) }?.objectValue
            }
            let name = Self.trimmed(jsTruthy(named?["text"]) ? named?["text"] : named?["choice"])
            return (id(entry, i), name.isEmpty ? "Row \(i + 1)" : name,
                    rowDetail(fields, entry, skipKey: key, tracker: t), entry)
        }
    }

    /// The last session up to and on `date`: the newest day with rows, oldest
    /// first, leaving out `exclude` (the rkeys this occurrence wrote).
    static func lastSessionBefore(_ e: [EntryRef], date: String,
                                  exclude: [String] = []) -> (date: String, rows: [EntryRef])? {
        let skip = Set(exclude.map(CodeUnits.init))
        // Only the newest day's rows are sorted, not every row.
        var newest: String?, pool: [EntryRef] = []
        for entry in e {
            guard let day = dateOf(entry), !Analytics.precedes(date, day), !skip.contains(CodeUnits(entry.rkey)) else { continue }
            let order = newest.map { Analytics.keyOrder(day, $0) } ?? 1
            if order < 0 { continue }
            if order > 0 {
                newest = day
                pool.removeAll(keepingCapacity: true)
            }
            pool.append(entry)
        }
        let sorted = DatasetSchema.newestFirst(pool)
        guard let day = sorted.first.flatMap(dateOf) else { return nil }
        return (day, sorted.filter { Units.isString($0.value["date"], day) }.reversed())
    }

    /// Do two sets of rows hold the same fields, in the same order? Nothing is
    /// never the same as nothing.
    static func sameRows(_ a: [EntryRef], _ b: [EntryRef]) -> Bool {
        !a.isEmpty && a.count == b.count && zip(a, b).allSatisfy { fieldsKey($0) == fieldsKey($1) }
    }

    /// Changing a workout's answer in place: the new rows' fields against the
    /// entries it wrote, one by one.
    static func rowChanges(_ e: [EntryRef], rows: [[FieldValue]]) -> RowChanges {
        var out = RowChanges(add: Array(rows.dropFirst(e.count)), remove: Array(e.dropFirst(rows.count)))
        for (entry, fields) in zip(e, rows) {
            if fieldsKey(fields.map { .object($0.raw) }) == fieldsKey(entry) {
                out.keep.append(entry)
            } else {
                out.edit.append((entry, fields))
            }
        }
        return out
    }

    // MARK: The card's header (2.2.6)

    /// The words at the right of a card's header ("This week: 14.1 of 20 km",
    /// "23 of 24 books, on pace"), or nil. A tracker off your profile shows its
    /// pill instead: the card decides.
    func cardMeta(_ t: TrackerRef, kind: CardKind, entries: [EntryRef], date: String,
                  partsState: PartsState = PartsState()) -> String? {
        if kind != .project, let noon = noon(date), GoalPace.hasPlan(t, cal: model.cal) {
            let before = entries.filter { Self.dateOf($0).map { Analytics.precedes($0, date) } ?? false }
            let r = TrackerPage.paceReading(t, before, now: noon, cal: model.cal, locale: locale, partsState: partsState,
                                            carriesFigure: true, viewer: viewer)
            if let r, !r.figure.isEmpty { return r.pace.isEmpty ? r.figure : "\(r.figure), \(r.pace)" }
        }
        let scale = Self.places(t)
        switch kind {
        case .amount:
            let holder = FigureHolder(t), measured = Figures.isMeasured(holder)
            if let goal = Self.weeklySumGoal(t) {
                let sum = weekSum(t, entries, date: date, excludeDate: date)
                let week = measured
                    ? FigureHelpers.measuredOf(holder, sum, goal, viewer: viewer) ?? ""
                    : Self.withUnit("\(long(sum, scale)) of \(short(goal, scale))", Self.unitOf(t))
                return "This week: \(week)"
            }
            return Self.dailyTarget(t).map { target in
                let figure = measured
                    ? Figures.measuredFigure(holder, target, FigureOpts(trim: true), viewer: viewer) ?? ""
                    : Self.withUnit(short(target, scale), Self.unitOf(t))
                return "Goal \(figure)"
            }
        case .count:
            return Self.dailyTarget(t).map { "Goal \(short($0, scale)) a day" }
        case .yesno:
            let n = runOfDays(entries, date: date)
            return n > 1 ? "\(n)-day streak" : nil
        case .workout:
            if let distance = workoutWeekDistance(t, entries, date) { return "This week: \(distance)" }
            guard let g = t.goal?.raw, Units.isString(g["type"], "streak"), let cadence = g["cadence"]?.objectValue,
                  Units.isString(cadence["frequency"], "weekly") else { return nil }
            let per = jsNumber(cadence["timesPerPeriod"])
            guard per > 0 else { return nil }
            var days: Set<String> = []
            if let from = model.weekStart(date) {
                for case let day? in entries.lazy.map(Self.dateOf)
                where !Analytics.precedes(day, from) && Analytics.precedes(day, date) { days.insert(day) }
            }
            return "\(days.count) of \(jsNumberString(per)) this week"
        case .note, .choice:
            let word = dayWord(Self.lastBefore(entries, date).flatMap(Self.dateOf), today: date)
            return word.isEmpty ? nil : "Last note \(word)"
        case .project:
            let steps = t.value["milestones"]?.arrayValue ?? []
            return steps.isEmpty ? nil : "\(steps.count { jsTruthy($0.objectValue?["done"]) }) of \(steps.count) steps"
        case .rating, .time, .game:
            // A clock's face prints today's total itself.
            return nil
        }
    }

    /// Days in a row kept (a value above 0) up to the day before `date`, and
    /// `date` when it is kept.
    func runOfDays(_ e: [EntryRef], date: String) -> Int {
        var kept: Set<String> = []
        for entry in e where Analytics.numberOr0(entry.value["value"]) > 0 {
            if let day = Self.dateOf(entry) { kept.insert(day) }
        }
        var n = 0
        var day = kept.contains(date) ? date : model.addDays(date, -1)
        while let d = day, kept.contains(d) {
            n += 1
            day = model.addDays(d, -1)
        }
        return n
    }

    // MARK: Context: this week, the last note (2.2.6)

    /// The Monday-start week up to `date`. On another day's card (`today`
    /// given and not `date`) the last column is that day by name, not Today.
    func weekSeries(_ t: TrackerRef, _ e: [EntryRef], date: String, today: String? = nil) -> WeekSeries {
        guard let first = model.weekStart(date).flatMap(CheckinModel.number), let last = CheckinModel.number(ofDay: date)
        else { return WeekSeries() }
        let days = (first ... last).map(CheckinModel.text)
        let place = Dictionary(uniqueKeysWithValues: zip(days, days.indices))
        let time = t.substrate == .time
        // One pass: a time tracker's seconds add up, any other keeps the day's last.
        var values = [Double?](repeating: nil, count: days.count)
        for entry in e {
            guard let i = Self.dateOf(entry).flatMap({ place[$0] }) else { continue }
            values[i] = time ? (values[i] ?? 0) + Analytics.numberOr0(entry.value["value"]) : Self.realValue(t, entry)
        }
        if time { values = values.map { $0.map { jsRound($0 / 60) } } }

        let other = model.isDay(today) && today != date
        func label(_ i: Int, _ name: String) -> String { i == days.count - 1 && !other ? "Today" : name }
        return WeekSeries(labels: days.indices.map { label($0, Self.weekdayLetters[$0]) },
                          longLabels: days.indices.map { label($0, weekdayName(days[$0])) },
                          values: values, todayIndex: days.count - 1, todayEmpty: values.last == .some(nil),
                          beforeWord: other ? model.addDays(date, -1).map(weekdayName) ?? "" : "Yesterday")
    }

    /// The newest note logged before `date`, trimmed.
    static func lastNoteBefore(_ e: [EntryRef], date: String) -> (text: String, date: String)? {
        for entry in e.reversed() {
            guard let day = dateOf(entry), Analytics.precedes(day, date) else { continue }
            let note = trimmed(entry.value["note"])
            if !note.isEmpty { return (note, day) }
        }
        return nil
    }

    /// "Your note yesterday", "Your note on Thursday", "Your last note".
    func noteTitle(_ noteDate: String?, date: String) -> String {
        let word = dayWord(noteDate, today: date)
        if word == "yesterday" { return "Your note yesterday" }
        // A word with a digit in it is a date, more than a week back.
        let dated = word.utf8.contains { (48 ... 57).contains($0) }
        return word.isEmpty || word == "today" || dated ? "Your last note" : "Your note on \(word)"
    }

    /// "Average 3.3. Yesterday: Good.", from a rating's week; nil before its
    /// second day.
    func ratingWeekNote(_ t: TrackerRef, _ s: WeekSeries) -> String? {
        let before = s.values.prefix(max(0, s.todayIndex))
        let past = before.compactMap(\.self)
        guard !past.isEmpty else { return nil }
        let average = jsRound(past.reduce(0, +) / Double(past.count) * 10) / 10
        let words = "Average \(JSFormat.formatNum(average, locale: locale))."
        guard before.count == s.todayIndex, let y = before.last ?? nil else { return words }
        return "\(words) \(s.beforeWord.isEmpty ? "Yesterday" : s.beforeWord): \(ratingWord(t, y))."
    }

    // MARK: An answer read back (2.2.7)

    func answerReading(_ t: TrackerRef, kind: CardKind, answer: AnswerInput) -> AnswerReading {
        var r = baseReading(t, kind, answer)
        guard answer.pace, r.extra?.isEmpty ?? true, answer.status == .answered, kind != .project, !answer.allEntries.isEmpty,
              let now = answer.now ?? noon(model.isDay(answer.today) ? answer.today : answer.date) else { return r }
        let words = TrackerPage.paceClause(t, answer.allEntries, now: now, cal: model.cal, locale: locale,
                                           partsState: answer.partsState, viewer: viewer)
        if !words.isEmpty { r.extra = words }
        return r
    }
}

// MARK: - The parts

extension CheckinFlow {
    private static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    private var schema: DatasetSchema { DatasetSchema(cal: model.cal, locale: locale, words: words, viewer: viewer) }

    /// The tracker's own scale, as printed and as computed with.
    private static func places(_ t: TrackerRef) -> Readings.Places { Readings.Places(t.value["scale"]) }

    /// `fmtReal` ("14.1") and `fmtShort` ("20") at the tracker's places.
    private func long(_ n: Double, _ p: Readings.Places) -> String {
        Readings.fmtReal(n, scale: p.raw, locale: locale, viewer: viewer)
    }
    private func short(_ n: Double, _ p: Readings.Places) -> String {
        Readings.fmtShort(n, scale: p.raw, locale: locale, viewer: viewer)
    }

    private static func withUnit(_ s: String, _ unit: String) -> String { unit.isEmpty ? s : "\(s) \(unit)" }

    /// `Number(n.toFixed(digits))`.
    private static func round(_ n: Double, _ digits: Double) -> Double { jsNumber(string: jsToFixed(n, Int(digits))) }

    /// Noon on a day: "now" for a card's day. nil for no day.
    private func noon(_ day: String?) -> Date? { day.flatMap { model.atClock($0, "12:00") } }

    /// A reach goal with a target.
    private static func reach(_ t: TrackerRef) -> JSONObject? {
        guard let g = t.goal?.raw, Units.isString(g["type"], "reach"), !Units.isNullish(g["targetValue"]) else { return nil }
        return g
    }

    /// A goal over the week: its `period`, else its cadence.
    private static func isWeekly(_ g: JSONObject) -> Bool {
        Units.isString(g["period"], "week")
            || (!jsTruthy(g["period"]) && Units.isString(g["cadence"]?.objectValue?["frequency"], "weekly"))
    }

    /// The week's numbers up to `date`, added in the order given.
    private func weekTotal(_ e: [EntryRef], _ date: String, _ excluding: String?, _ read: (Double) -> Double) -> Double {
        guard let from = model.weekStart(date) else { return 0 }
        return e.reduce(0) { total, entry in
            guard let day = Self.dateOf(entry), !Analytics.precedes(day, from), !Analytics.precedes(date, day),
                  !(excluding.map { JSText.utf8Equal($0, day) } ?? false) else { return total }
            let v = jsNumber(entry.value["value"])
            return v.isFinite ? total + read(v) : total
        }
    }

    // MARK: Picks

    /// The presets that set a value: its number as stored, and its own label.
    private static func presets(_ t: TrackerRef) -> [(value: Double, label: String?)] {
        presetValues(t).map { ($0.value, Analytics.truthyString($0.raw["label"])) }
    }

    private static func presetValues(_ t: TrackerRef) -> [(value: Double, raw: JSONObject)] {
        (t.value["presets"]?.arrayValue ?? []).compactMap { preset in
            guard let raw = preset.objectValue, !Units.isString(raw["op"], "add") else { return nil }
            let value = jsNumber(raw["value"])
            return value.isFinite ? (value, raw) : nil
        }
    }

    /// At most three, in order of value, keeping the one that reaches the goal
    /// and those nearest it.
    private static func threePicks(_ picks: [QuickPick]) -> [QuickPick] {
        let sorted = picks.stableSorted { $0.value < $1.value }
        guard sorted.count > 3 else { return sorted }
        let reach = sorted.firstIndex { $0.sub != nil } ?? 0
        return Array(sorted[max(0, min(sorted.count - 3, reach - 1))...].prefix(3))
    }

    /// A stored figure in the reader's unit, at its places.
    private func shown(_ holder: FigureHolder, _ stored: Double) -> Double {
        Self.round(Figures.storedToDisplayNumber(holder, stored, viewer: viewer) ?? 0,
                   Double(Figures.figureDecimals(holder, viewer: viewer)))
    }

    /// `amountPicks` for a measured amount. A preset that reads the same as
    /// what is left of the goal takes its words and writes exactly what is
    /// left.
    private func measuredPicks(_ t: TrackerRef, _ holder: FigureHolder, _ e: [EntryRef], _ date: String) -> [QuickPick] {
        let trimmed = FigureOpts(trim: true)
        var picks: [QuickPick] = []
        for (value, raw) in Self.presetValues(t) {
            // A record holds whole numbers only, so a preset that isn't one
            // could never be written.
            guard let stored = JSONValue.safeInt(value) else { continue }
            let display = shown(holder, value)
            guard display > 0, !picks.contains(where: { $0.stored == stored || $0.value == display }) else { continue }
            let label = Figures.pickName(holder, label: raw["label"])
                ?? Figures.measuredFigureStored(holder, value, trimmed, viewer: viewer) ?? ""
            picks.append(QuickPick(value: display, label: label, stored: stored))
        }
        if let goal = Self.weeklySumGoal(t) {
            func display(_ record: Double) -> Double { Figures.recordToDisplay(holder, record, viewer: viewer) ?? 0 }
            let sum = weekSum(t, e, date: date, excludeDate: date)
            let left = Self.round(display(goal) - display(sum), Double(Figures.figureDecimals(holder, viewer: viewer)))
            // Whether anything is left is decided on record numbers.
            if Self.round(goal - sum, 6) > 0, left > 0 {
                let target = Analytics.numberOr0(t.goal?.raw["targetValue"])
                let stored = JSONValue.safeInt(target - weekTotal(e, date, date) { $0 })
                let bare = FigureOpts(trim: true, bare: true)
                let sub = "reaches \(Figures.measuredFigure(holder, goal, bare, viewer: viewer) ?? "")"
                if let same = picks.firstIndex(where: { $0.stored == stored || $0.value == left }) {
                    picks[same].sub = sub
                    picks[same].stored = stored
                } else {
                    let figure = Figures.displayNumberText(holder, left, trimmed, viewer: viewer)
                    picks.append(QuickPick(value: left, label: "\(figure) \(Figures.figureUnit(holder, viewer: viewer))",
                                           sub: sub, stored: stored))
                }
            }
        }
        return Self.threePicks(picks)
    }

    // MARK: Rows

    /// One field as a row's contents compare by it.
    private struct FieldKey: Equatable {
        let key, value, text, choice: JSONValue?

        init(_ field: JSONValue) {
            let raw = field.objectValue ?? [:]
            (key, value, text, choice) = (raw["key"], raw["value"], raw["text"], raw["choice"])
        }

        static func == (a: FieldKey, b: FieldKey) -> Bool {
            same(a.key, b.key) && same(a.value, b.value) && same(a.text, b.text) && same(a.choice, b.choice)
        }

        /// Text by code unit, an absent one as null.
        private static func same(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
            if Units.isNullish(a) || Units.isNullish(b) { return Units.isNullish(a) && Units.isNullish(b) }
            if case .string? = a { return Units.jsSame(a, b) }
            return a == b
        }
    }

    /// A row's fields by key, so the order they were written in doesn't matter.
    private static func fieldsKey(_ fields: [JSONValue]) -> [FieldKey] {
        fields.map(FieldKey.init).stableSorted { jsLocaleCompare(jsString($0.key), jsString($1.key)) < 0 }
    }

    private static func fieldsKey(_ e: EntryRef) -> [FieldKey] { fieldsKey(e.value["fields"]?.arrayValue ?? []) }

    /// A workout's weekly distance goal as its card's header reads it, the
    /// week before the card's day: "17.3 of 40 km". nil for anything else, and
    /// while the distance column is private (its values may sit in parts this
    /// device hasn't read).
    private func workoutWeekDistance(_ t: TrackerRef, _ entries: [EntryRef], _ date: String) -> String? {
        let distance = FigureOpts(field: .column("distance")), holder = FigureHolder(t)
        guard Workout.isWorkout(t), let g = Self.reach(t), Units.isString(g["aggregation"], "sum"),
              !jsTruthy(g["basis"]) || Units.isString(g["basis"], "field"), Units.isString(g["key"], "distance"),
              Self.isWeekly(g), let from = model.weekStart(date),
              let column = Self.fields(t).first(where: { Units.isString($0.raw["key"], "distance") }),
              Figures.isMeasured(holder, distance), FieldPrivacy.fieldVisibility(t, .column(column)) != .private
        else { return nil }
        var sum = 0.0
        for entry in entries {
            guard let day = Self.dateOf(entry), !Analytics.precedes(day, from), Analytics.precedes(day, date) else { continue }
            let field = entry.value["fields"]?.arrayValue?.first { Units.isString($0.objectValue?["key"], "distance") }
            let n = jsNumber(field?.objectValue?["value"])
            if n.isFinite { sum += n }
        }
        let places = Readings.Places(column.raw["scale"])
        return FigureHelpers.measuredOf(holder, places.real(sum), places.real(g["targetValue"]), distance, viewer: viewer)
    }

    // MARK: Readings

    /// `answerReading` without the pace.
    private func baseReading(_ t: TrackerRef, _ kind: CardKind, _ answer: AnswerInput) -> AnswerReading {
        func both(_ text: String, _ extra: String? = nil) -> AnswerReading {
            AnswerReading(strip: text, value: text, extra: extra)
        }
        let (date, today, entries) = (answer.date, answer.today, answer.entries)
        switch answer.status {
        case .skipped:
            let another = model.isDay(date) && model.isDay(today) && date != today
            let no = Self.noLabel(t, kind: kind, day: another ? dayWord(date, today: today) : nil) ?? "Not today"
            return AnswerReading(strip: Self.lower(no), value: no)
        case .later: return AnswerReading(strip: "saved for later", value: "Later")
        case .ask: return AnswerReading(strip: "not asked yet", value: "Not asked yet")
        case .answered, .logged: break
        }
        let last = entries.last, scale = Self.places(t)

        switch kind {
        case .rating:
            return Self.realValue(t, last).map { both(ratingWord(t, $0)) } ?? .done
        case .yesno:
            guard let v = Self.realValue(t, last) else { return .done }
            return v > 0 ? .done : AnswerReading(strip: "not today", value: "Not today")
        case .count:
            guard let v = Self.realValue(t, last) else { return .done }
            guard let target = Self.dailyTarget(t), target > 0 else { return both(Self.withUnit(long(v, scale), Self.unitOf(t))) }
            return both("\(long(v, scale)) of \(short(target, scale))", v >= target ? "goal reached" : nil)
        case .amount:
            guard let v = Self.realValue(t, last) else { return .done }
            let holder = FigureHolder(t), measured = Figures.isMeasured(holder)
            var extra: String?
            if let goal = Self.weeklySumGoal(t), let date, !date.isEmpty {
                let sum = weekSum(t, answer.allEntries, date: date)
                extra = measured
                    ? "\(FigureHelpers.measuredOf(holder, sum, goal, FigureOpts(bare: true), viewer: viewer) ?? "") this week"
                    : "\(long(sum, scale)) of \(short(goal, scale)) this week"
            }
            return both(measured ? Figures.measuredFigure(holder, v, viewer: viewer) ?? ""
                : Self.withUnit(long(v, scale), Self.unitOf(t)), extra)
        case .workout:
            guard let only = entries.first else { return .done }
            if let previous = answer.previous, Self.sameRows(entries, previous.rows) {
                let word = dayWord(previous.date, today: today?.isEmpty == false ? today : date)
                let text = word.isEmpty ? "same as last time" : "same as \(word)"
                return AnswerReading(strip: text, value: GoalPace.cap(text))
            }
            if Workout.isWorkout(t) {
                let sport = Workout.sportEntry(of: t)
                if entries.count > 1 { return both(Workout.countWords(Double(entries.count), sport, locale: locale)) }
                let figure = Workout.rowFigure(t, only, locale: locale, viewer: viewer) ?? ""
                return both(figure.isEmpty ? sport.label : figure)
            }
            return both(entries.count == 1 ? sessionRows(t, entries)[0].name : "\(entries.count) rows")
        case .note:
            let title = last?.value["title"]
            let text = Self.firstWords(Connections.text(jsTruthy(title) ? title : last?.value["note"]), 28)
            return text.isEmpty ? .done : AnswerReading(strip: "noted", value: text)
        case .choice:
            let text = Self.trimmed(last?.value["choice"])
            return text.isEmpty ? .done : both(text)
        case .time:
            let running = AnswerReading(strip: "clock started", value: "Clock running")
            guard let last else {
                // Answered with the clock, which was then put away with no session.
                return answer.running ? running : AnswerReading(strip: "clock stopped", value: "Clock stopped")
            }
            let seconds = entries.reduce(0) { $0 + Analytics.numberOr0($1.value["value"]) }
            guard seconds != 0, !seconds.isNaN else { return answer.running ? running : .done }
            let text = DurationText.formatDurationPadded(seconds), category = Self.trimmed(last.value["choice"])
            return AnswerReading(strip: text, value: category.isEmpty ? text : "\(text) · \(category)")
        case .project: return AnswerReading(strip: "a step done", value: "A step done")
        case .game: return AnswerReading(strip: "played", value: "Played")
        }
    }

    /// The first words of a note, at most `most` UTF-16 units with the "…".
    private static func firstWords(_ text: String, _ most: Int) -> String {
        let s = JSText.trim(JSText.collapseWS(text))
        guard JSText.utf16Count(s) > most else { return s }
        return JSText.trimEnd(JSText.utf16Prefix(s, most - 1)) + "…"
    }
}

extension Readings.Places {
    /// The places a pick is rounded to: the scale as stored, held to 0…6.
    var digits: Double { raw.isNaN ? 0 : max(0, min(6, raw)) }
}
