// Logging outside a check-in (docs/ios/port/05-utils-trackers.md §2.6;
// `src/utils/trackerPageLog.js`): what the log sheet asks for, the day it
// writes, the amount picker's plan, the store call a save makes, its words and
// its one privacy sentence.
//
// The sum-goal rule: for a tracker whose goal sums (20 km a week) the amount
// is ADDED to the day ("Log 5.9 km" on a day with 3 km makes 8.9); every other
// number SETS the day, and a day already logged says "Saving changes it". A
// check-in's amount card writes the day's total instead. Editing a past day
// from History always sets it.
//
// Units: a measured amount plans in the person's DISPLAY numbers (km or
// miles), and every figure the plan offers carries the stored integer it came
// from, so a figure saved as shown writes that integer back unchanged (5230 m
// read as 3.25 mi stays 5230 m) and the pick that reaches the goal writes
// exactly what is left of it. A free-text amount has none of those.

import Foundation

/// The input a tracker's log sheet shows.
public enum LogKind: String, Sendable, Hashable, CaseIterable {
    case yesno, count, amount, rating, note, composer, choice, form, session, match
    /// A project's: ticked on its page, never logged.
    case steps
}

public enum DayChoice: String, Sendable, Hashable, CaseIterable { case today, yesterday, pick }

/// Whether an amount is added to the day or becomes it.
public enum AmountMode: String, Sendable, Hashable, CaseIterable { case add, set }

/// One of the picker's quick amounts.
public struct AmountPick: Sendable, Hashable {
    /// A real number; a measured amount's in the person's unit.
    public var value: Double
    public var label: String
    /// "reaches 20", under the one that meets the goal.
    public var sub: String?
    /// A measured amount's: the stored integer it writes.
    public var stored: Int?

    public init(value: Double, label: String, sub: String? = nil, stored: Int? = nil) {
        self.value = value
        self.label = label
        self.sub = sub
        self.stored = stored
    }
}

/// The amount (or count) picker for one day. Real numbers throughout; a
/// measured amount's are in the person's unit.
public struct AmountPlan: Sendable, Hashable {
    public var mode: AmountMode
    /// What the day holds; nil for nothing logged.
    public var existing: Double?
    public var existingNote: String
    /// Where the picker starts.
    public var initial: Double
    /// One nudge of it.
    public var step: Double
    public var min: Double
    public var max: Double?
    public var unit: String
    /// The places the field shows.
    public var scale: Int
    /// By value; at most three of the tracker's own and the one that reaches
    /// the goal.
    public var picks: [AmountPick]
    /// "Yesterday has 6.1 km already. This adds to it."; "" for none.
    public var hint: String
    /// The goal this amount works toward and what is left of it, for today
    /// under a summing goal.
    public var target: Double?
    public var left: Double?
    /// A measured amount's, nil on every other plan: its unit's places, and
    /// the stored integers `existing` and `initial` came from (nil for a start
    /// that came from none).
    public var decimals: Int?
    public var existingStored: Int?
    public var initialStored: Int?

    public init(mode: AmountMode, existing: Double? = nil, existingNote: String = "", initial: Double = 0, step: Double = 1,
                min: Double = 0, max: Double? = nil, unit: String = "", scale: Int = 0, picks: [AmountPick] = [],
                hint: String = "", target: Double? = nil, left: Double? = nil, decimals: Int? = nil,
                existingStored: Int? = nil, initialStored: Int? = nil) {
        self.mode = mode
        self.existing = existing
        self.existingNote = existingNote
        self.initial = initial
        self.step = step
        self.min = min
        self.max = max
        self.unit = unit
        self.scale = scale
        self.picks = picks
        self.hint = hint
        self.target = target
        self.left = left
        self.decimals = decimals
        self.existingStored = existingStored
        self.initialStored = initialStored
    }
}

/// What the sheet's primary button names.
public struct LogLabelArgs: Sendable, Hashable {
    /// An amount or a count, as the field shows it.
    public var value: Double?
    /// A free-text amount's unit and places.
    public var unit: String
    public var scale: Int
    public var plan: AmountPlan?
    /// The rating's own word.
    public var word: String
    /// A yes/no's answer.
    public var yes: Bool?
    /// A session's length.
    public var seconds: Int?
    /// Opened from History's Edit.
    public var edit: Bool
    /// The tracker, for a measured amount's unit and a workout's noun.
    public var tracker: TrackerRef?

    public init(value: Double? = nil, unit: String = "", scale: Int = 0, plan: AmountPlan? = nil, word: String = "",
                yes: Bool? = nil, seconds: Int? = nil, edit: Bool = false, tracker: TrackerRef? = nil) {
        self.value = value
        self.unit = unit
        self.scale = scale
        self.plan = plan
        self.word = word
        self.yes = yes
        self.seconds = seconds
        self.edit = edit
        self.tracker = tracker
    }
}

/// Who sees a form's own columns: kept in your private space, or off your
/// profile.
public enum ColumnPrivacyKind: String, Sendable, Hashable, CaseIterable { case space, offProfile = "off-profile" }

/// The line under a page's Who can see it. A screen draws
/// `SpaceCopy.notEncrypted` beside a `.space` one.
public struct ColumnPrivacyNote: Sendable, Hashable {
    public var kind: ColumnPrivacyKind
    public var text: String

    public init(kind: ColumnPrivacyKind, text: String) {
        self.kind = kind
        self.text = text
    }
}

public enum TrackerPageLog {
    /// The store call that saves an amount, a count, a rating or a yes/no.
    public struct Write: Sendable, Hashable {
        public enum Call: String, Sendable, Hashable, CaseIterable { case logNumber, editDay }

        public var call: Call
        /// The stored integer.
        public var value: Int
        /// `editDay`'s day.
        public var date: String?
        /// `logNumber`'s day and op.
        public var optsDate: String?
        public var op: AmountMode?
        /// nil keeps the day's note, `.some("")` clears it, `.some(text)` sets
        /// it.
        public var note: String??

        public init(call: Call, value: Int, date: String? = nil, optsDate: String? = nil, op: AmountMode? = nil,
                    note: String?? = nil) {
            self.call = call
            self.value = value
            self.date = date
            self.optsDate = optsDate
            self.op = op
            self.note = note
        }
    }

    // MARK: What it asks for

    /// `logKindOf(tracker)`: nil for a record that is no tracker's.
    public static func logKind(of t: TrackerRef) -> LogKind? {
        switch t.substrate {
        case .time?: .session
        case .dataset?: .form
        case .game?: .match
        case .project?: .steps
        case .list?:
            switch t.inputWord(or: "note") {
            case "choice": .choice
            case "composer": .composer
            default: .note
            }
        case .number?:
            switch t.inputWord() {
            case "toggle": .yesno
            case "counter": .count
            case "rating": .rating
            default: .amount
            }
        case nil: nil
        }
    }

    /// `refusalFor(tracker)`: why a tracker takes no entry logged by hand, ""
    /// when it does. `device` is its entry in this device's Health links (nil
    /// for none): one Apple Health fills in refuses as a connected one does.
    public static func refusal(for t: TrackerRef?, device: HealthDeviceEntry?) -> String {
        guard let t else { return "This tracker is gone." }
        let name = t.nameWord(or: "This tracker")
        if jsTruthy(t.value["archivedAt"]) { return "\(name) is archived. Unarchive it to log again." }
        if let limit = t.overLimit { return LimitsWords.readOnly(limit) }
        if let library = Library.libraryOf(t).map(Library.info) {
            return "\(name) is kept in \(library.app). \(library.words.add) on its page."
        }
        switch TrackerPage.filledBy(t, device: device) {
        case .records?:
            let source = TrackerPage.sourceName(Connections.text(t.value["connection"]?.objectValue?["collection"]))
            return "\(name) logs itself from \(source), so there’s nothing to log by hand."
        case .health?: return HealthWords.logsItself(name)
        case nil: break
        }
        return t.substrate == .project ? "\(name) is a project. Tick its steps on its page." : ""
    }

    /// `loggableTrackers(trackers)`: the ones the sheet's picker offers: live,
    /// logged by hand, not projects. `device` looks a tracker's URI up in this
    /// device's Health links.
    public static func loggableTrackers(_ ts: [TrackerRef], device: (String) -> HealthDeviceEntry?) -> [TrackerRef] {
        ts.filter { !$0.uri.isEmpty && refusal(for: $0, device: device($0.uri)).isEmpty }
    }

    // MARK: The day

    /// `logDateFor(day, picked, now)`: the day an entry is for; nil when a
    /// picked one is missing, no day, or in the future.
    public static func logDate(for day: DayChoice, picked: String?, now: Date, cal: JSCalendar) -> String? {
        let today = cal.dayKey(now)
        switch day {
        case .today: return today
        case .yesterday: return cal.dayKey(cal.addingDays(-1, to: now))
        case .pick:
            guard let picked, LocalDay.isValid(picked), !Analytics.precedes(today, picked) else { return nil }
            return picked
        }
    }

    /// `dayChoiceFor(date, now)`: the day picker's choice for a date; today for
    /// none.
    public static func dayChoice(for date: String?, now: Date, cal: JSCalendar) -> DayChoice {
        guard let date, !date.isEmpty, !JSText.utf8Equal(date, cal.dayKey(now)) else { return .today }
        return JSText.utf8Equal(date, cal.dayKey(cal.addingDays(-1, to: now))) ? .yesterday : .pick
    }

    /// `longDay(date, locale)`: "Saturday, October 17", "Saturday 17 October"
    /// for a picked day's line; "" for none.
    public static func longDay(_ date: String?, cal: JSCalendar, locale: Locale) -> String {
        guard let date, !date.isEmpty else { return "" }
        let words = DateWords(locale: locale, cal: cal)
        return Dates(cal: cal, words: words).parseDayKey(date).map { words.string($0, .weekdayDayMonth) } ?? ""
    }

    // MARK: The words

    /// `logLabel(kind, args)`: the sheet's primary button: "Log 5.9 km", "Set
    /// to 6 glasses", "Log Good", "Log 45m", "Log the run". A measured amount's
    /// `value` reads at its unit's places ("Log 5.23 km").
    public static func logLabel(_ kind: LogKind, _ args: LogLabelArgs, locale: Locale, viewer: UnitsViewer) -> String {
        let verb = args.edit ? "Save" : "Log"
        switch kind {
        case .amount, .count:
            guard let value = args.value, value.isFinite else { return verb }
            let holder = kind == .amount ? args.tracker.map(FigureHolder.init) : nil
            let figure: String
            if let holder, Figures.isMeasured(holder) {
                figure = "\(Figures.displayNumberText(holder, .double(value), viewer: viewer)) \(Figures.figureUnit(holder, viewer: viewer))"
            } else {
                let n = kind == .count ? JSFormat.formatNum(value, locale: locale)
                    : Readings.fmtReal(value, scale: Double(args.scale), locale: locale, viewer: viewer)
                figure = args.unit.isEmpty ? n : "\(n) \(args.unit)"
            }
            if !args.edit, let plan = args.plan, plan.mode == .set, plan.existing != nil { return "Set to \(figure)" }
            return "\(verb) \(figure)"
        case .rating: return args.word.isEmpty ? verb : "\(verb) \(args.word)"
        case .yesno: return args.yes.map { "\(verb) \($0 ? "done" : "not done")" } ?? verb
        case .session:
            guard let seconds = args.seconds, seconds != 0 else { return verb }
            return "\(verb) \(DurationText.formatDurationPadded(Double(seconds)))"
        case .match: return args.edit ? "Save" : "Log the match"
        case .form: return "\(verb) the \(Workout.sportOf(args.tracker)?.noun ?? "row")"
        case .note, .composer, .choice, .steps: return args.edit ? "Save" : "Log it"
        }
    }

    /// The title in the words of the control that opened it: "Log Run", "Rate
    /// Mood", "Add a note to Garden log", "Log a run".
    private static func title(for t: TrackerRef, _ name: String) -> String {
        switch logKind(of: t) {
        case .form?: Workout.sportOf(t).map { "Log a \($0.noun)" } ?? "Log \(name)"
        case .rating?: "Rate \(name)"
        case .note?: "Add a note to \(name)"
        case .composer?: "Write in \(name)"
        case .choice?: "Pick one for \(name)"
        case .session?: "Add a session to \(name)"
        default: "Log \(name)"
        }
    }

    /// `sheetHeading(tracker, entries, { now, edit, ctx })`: "Log Run" over
    /// "This week: 14.1 of 20 km".
    public static func sheetHeading(_ t: TrackerRef, _ entries: [EntryRef], now: Date, edit: Bool = false, cal: JSCalendar,
                                    locale: Locale, context: ProjectContext? = nil,
                                    viewer: UnitsViewer) -> (title: String, description: String) {
        let name = t.nameWord(or: "Tracker")
        let h = TrackerPage.heroModel(t, entries, now: now, cal: cal, locale: locale, context: context, viewer: viewer)
        let figure = h.value.flatMap { $0.isEmpty ? nil : "\(h.label): \($0)\(h.unit.isEmpty ? "" : " \(h.unit)")" }
        return (edit ? "Edit \(name)" : title(for: t, name), figure ?? "")
    }

    // MARK: Who sees it

    /// `privacyFor(tracker, what)`: the sheet's one privacy sentence. `what`
    /// names what is written. A form whose columns have a visibility of their
    /// own names them first, and says a space isn't encrypted when one is kept
    /// there.
    public static func privacy(for t: TrackerRef, what: String = "entry and its note") -> PrivacySentence {
        let name = t.nameWord(or: "This tracker")
        let kind = TrackerPage.visibilityOf(t).kind
        let noun = what.split(separator: " ", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        func sentence(_ text: String) -> PrivacySentence { PrivacySentence(kind: kind.rawValue, text: text) }
        if kind == .space { return sentence("\(name) is in a private space, so only its members can ask for this \(noun).") }
        guard let columns = columnPrivacy(t) else {
            return sentence(kind == .public ? "\(name) is public, so this \(what) will be too."
                : "\(name) is off your profile, so this \(noun) is too. It can still be looked up.")
        }
        let rest = kind == .public ? "The rest of this \(what) will be public."
            : "The rest of this \(noun) is off your profile and can still be looked up."
        return sentence([columns.said, rest, columns.kept ? SpaceCopy.notEncrypted : ""]
            .filter { !$0.isEmpty }.joined(separator: " "))
    }

    /// `columnPrivacyNote(tracker)`: a form's own column visibility, said once
    /// on its page; nil in a space, and for a form whose columns all read as
    /// the tracker does.
    public static func columnPrivacyNote(_ t: TrackerRef) -> ColumnPrivacyNote? {
        if TrackerPage.inSpace(t) { return nil }
        return columnPrivacy(t).map { ColumnPrivacyNote(kind: $0.kept ? .space : .offProfile, text: $0.said) }
    }

    /// The columns off your profile (on a public tracker), then the ones kept
    /// in your private space, as one sentence, and whether any is kept; nil
    /// when none differs from the tracker.
    private static func columnPrivacy(_ t: TrackerRef) -> (said: String, kept: Bool)? {
        guard FieldPrivacy.hasFieldVisibility(t) else { return nil }
        let whole = FieldPrivacy.trackerVisibility(t)
        var kept: [String] = [], off: [String] = []
        for f in (t.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:)) {
            let own = JSText.trim(Connections.text(jsTruthy(f.raw["label"]) ? f.raw["label"] : f.raw["key"]))
            let name = own.isEmpty ? "A column" : own
            switch FieldPrivacy.fieldVisibility(t, .column(f)) {
            case .private: kept.append(name)
            case .unlisted where whole == .public: off.append(name)
            default: break
            }
        }
        // Up to three columns by name, else counted ("four columns").
        func who(_ names: [String]) -> String {
            let words = names.count <= 3 ? TrackerPage.andList(names) : "\(CheckinFlow.numberWord(Double(names.count))) columns"
            return "\(words) \(names.count == 1 ? "is" : "are")"
        }
        var parts: [String] = []
        if !off.isEmpty { parts.append("\(who(off)) off your profile but can still be looked up") }
        if !kept.isEmpty { parts.append("\(who(kept)) kept in your private space") }
        guard !parts.isEmpty else { return nil }
        return ("\(GoalPace.cap(parts.joined(separator: ", and "))).", !kept.isEmpty)
    }
}

// MARK: - The amount

extension TrackerPageLog {
    /// `amountPlan(tracker, entries, date, { now, edit })`: the picker for one
    /// day (today for none). `edit` (from History) always sets the day.
    public static func amountPlan(_ t: TrackerRef, _ entries: [EntryRef], date: String?, now: Date, edit: Bool = false,
                                  cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> AmountPlan {
        let amount = PageAmount(t, PageReader(now: now, cal: cal, locale: locale, viewer: viewer))
        let day = AmountDay(t, entries, date: date, edit: edit, amount.reader)
        return day.kind == .amount && Figures.isMeasured(amount.holder) ? measuredPlan(day, amount) : plainPlan(day, amount)
    }

    /// What both plans read of the day.
    private struct AmountDay {
        let kind: LogKind?
        let mode: AmountMode
        let edit: Bool
        /// The day's stored figure (its last entry's); nil for none.
        let stored: Double?
        let note: String
        /// The last figure logged, in the store's order.
        let lastStored: Double?
        /// The goal's target and what its period holds, stored figures, for
        /// today under a summing goal.
        let goal: (target: Double, held: Double)?
        /// The day's word in a hint.
        let word: String
        let limits: (min: Double?, max: Double?)
        /// The tracker's first three picks.
        let presets: [(raw: JSONObject, stored: Double)]

        init(_ t: TrackerRef, _ entries: [EntryRef], date: String?, edit: Bool, _ page: PageReader) {
            let g = t.goal
            let day = date.flatMap { $0.isEmpty ? nil : $0 } ?? page.today
            let sums = Units.isString(g?.raw["type"], "reach") && Units.isString(g?.raw["aggregation"], "sum")
            kind = TrackerPageLog.logKind(of: t)
            mode = !edit && kind == .amount && sums ? .add : .set
            self.edit = edit
            stored = entries.stored(on: day)
            note = Connections.text(entries.first { Units.isString($0.value["date"], day) }?.value["note"])
            lastStored = entries.last { $0.pageDay != nil && !Units.isNullish($0.value["value"]) }?.pageNumber
            let target = g?.raw["targetValue"]
            goal = sums && !Units.isNullish(target) && JSText.utf8Equal(day, page.today)
                ? (Analytics.numberOr0(target), TrackerPageLog.held(t, entries, page)) : nil
            word = switch TrackerPageLog.dayChoice(for: day, now: page.now, cal: page.cal) {
            case .today: "Today"
            case .yesterday: "Yesterday"
            case .pick: "That day"
            }
            let own = t.value["entry"]?.objectValue
            limits = (own?["min"].flatMap(TrackerPageLog.number), own?["max"].flatMap(TrackerPageLog.number))
            presets = (t.value["presets"]?.arrayValue ?? []).lazy.compactMap(\.objectValue)
                .filter { !Units.isNullish($0["value"]) }.prefix(3)
                .map { ($0, Analytics.numberOr0($0["value"])) }
        }

        func hint(_ figure: String) -> String {
            if mode == .add { return "\(word) has \(figure) already. This adds to it." }
            return edit ? "" : "\(word) has \(figure) already. Saving changes it."
        }
    }

    /// `Number.isFinite(x)`'s reading: a number, never a string holding one.
    private static func number(_ x: JSONValue) -> Double? {
        switch x {
        case .int(let i): Double(i)
        case .double(let d) where d.isFinite: d
        default: nil
        }
    }

    /// What a summing goal's period holds now, a stored figure: its Monday
    /// week, its month, its day, or everything from the day it counts from.
    private static func held(_ t: TrackerRef, _ entries: [EntryRef], _ page: PageReader) -> Double {
        let g = t.goal
        let from: String = switch TrackerPage.goalScopeOf(g) {
        case .week?: page.week().from
        case .month?: "\(JSText.utf16Prefix(page.today, 7))-01"
        case .day?: page.today
        default: page.goals.countFromDay(g, agg: "sum", tracker: t)
        }
        return entries.reduce(0) { sum, e in
            guard case .string(let day)? = e.value["date"], !Analytics.precedes(page.today, day),
                  from.isEmpty || !Analytics.precedes(day, from) else { return sum }
            return sum + e.pageNumber
        }
    }

    private static func plainPlan(_ day: AmountDay, _ amount: PageAmount) -> AmountPlan {
        let t = amount.tracker
        let real = { (stored: Double) in fromStored(stored, scale: amount.scale) }
        let own = jsNumber(t.value["entry"]?.objectValue?["step"])
        let counterStep = own > 0 ? own : 1
        let step = day.kind == .count ? counterStep : 1 / pow(10, min(6, amount.places))
        let least = day.limits.min.map(real) ?? 0, most = day.limits.max.map(real)
        let existing = day.stored.map(real)
        let target = day.goal.map { real($0.target) }
        let left = day.goal.map { rounded(real($0.target) - real($0.held), places: 6) }

        var picks = day.presets.map { p in
            let label = Connections.text(p.raw["label"])
            return AmountPick(value: real(p.stored), label: label.isEmpty ? amount.withUnit(amount.short(real(p.stored)), of: real(p.stored)) : label)
        }
        let reaching = day.mode == .add ? left.flatMap { $0 > 0 ? $0 : nil } : nil
        if let reaching, let target, !picks.contains(where: { abs($0.value - reaching) < step / 2 }) {
            picks.append(AmountPick(value: reaching, label: amount.withUnit(amount.full(reaching), of: reaching),
                                    sub: "reaches \(amount.short(target))"))
        }
        picks = picks.stableSorted { $0.value < $1.value }

        var initial: Double
        if day.kind == .count {
            initial = existing.map { day.edit ? $0 : rounded($0 + counterStep, places: 6) } ?? counterStep
        } else {
            let seed = day.mode == .add ? reaching : existing
            initial = seed ?? day.lastStored.map(real) ?? picks.first?.value ?? 0
        }
        initial = max(least, min(most ?? initial, initial))
        return AmountPlan(
            mode: day.mode, existing: existing, existingNote: day.note, initial: rounded(initial, places: places(of: step)),
            step: step, min: least, max: most, unit: amount.unit, scale: Int(exactly: amount.places) ?? amount.scale, picks: picks,
            hint: existing.map { day.hint(amount.withUnit(amount.full($0), of: $0)) } ?? "", target: target, left: left)
    }

    /// `round(n, d)`.
    private static func rounded(_ n: Double, places d: Int) -> Double {
        let k = pow(10, Double(d))
        return jsRound(n * k) / k
    }

    /// `decimalsOf(step)`: the places a step is written with (0.5 → 1).
    private static func places(of step: Double) -> Int {
        let text = Array(jsNumberString(step).utf8)
        if let e = text.firstRange(of: Array("e-".utf8)) { return Int(String(decoding: text[e.upperBound...], as: UTF8.self)) ?? 0 }
        return text.firstIndex(of: UInt8(ascii: ".")).map { text.count - $0 - 1 } ?? 0
    }

    /// The same plan for a measured amount, in the person's display numbers at
    /// their unit's places (km keeps two, so 5.23 stays 5.23 though the picker
    /// steps by 0.1). Whether any of the goal is left is decided on the
    /// record's numbers.
    private static func measuredPlan(_ day: AmountDay, _ amount: PageAmount) -> AmountPlan {
        let t = amount.holder, viewer = amount.reader.viewer
        let decimals = Figures.figureDecimals(t, viewer: viewer)
        let unit = Figures.figureUnit(t, viewer: viewer)
        let record = { (stored: Double) in fromStored(stored, scale: Figures.recordScale(t)) }
        let display = { (stored: Double) in Figures.storedToDisplayNumber(t, stored, viewer: viewer) ?? 0 }
        let shown = { (n: Double) in jsNumber(string: jsToFixed(n, max(0, min(6, decimals)))) }
        let least = day.limits.min.map(display) ?? 0, most = day.limits.max.map(display)
        let existing = day.stored.map(display)
        // A reading as this sheet writes it: added to the day it is a difference.
        let zero = FigureHelpers.storedZero(t, viewer: viewer)
        let writes = { (reading: Double) in day.mode == .add ? reading - zero : reading }

        // The figure left to the goal, and the stored one that meets it exactly.
        var target: Double?, left: Double?
        var reaching: (value: Double, stored: Double)?
        if let goal = day.goal {
            let whole = Figures.recordToDisplay(t, record(goal.target), viewer: viewer) ?? 0
            let toGo = shown(whole - (Figures.recordToDisplay(t, record(goal.held), viewer: viewer) ?? 0))
            (target, left) = (whole, toGo)
            if day.mode == .add, rounded(record(goal.target) - record(goal.held), places: 6) > 0, toGo > 0 {
                reaching = (toGo, goal.target - goal.held)
            }
        }

        var picks = day.presets.map { p in
            let reading = FigureHelpers.pickReading(t, p.raw, viewer: viewer)
            return (value: shown(display(reading)), stored: writes(reading), sub: String?.none,
                    label: Figures.pickName(t, label: p.raw["label"])
                        ?? Figures.measuredFigureStored(t, reading, FigureOpts(trim: true), viewer: viewer) ?? "")
        }
        if let reaching, let goal = day.goal {
            let same = { (n: Double) in FigureHelpers.inputText(t, n, viewer: viewer) }
            // A pick that reads the same as what is left writes exactly what is left.
            if let i = picks.firstIndex(where: { $0.stored == reaching.stored || same($0.value) == same(reaching.value) }) {
                picks[i].stored = reaching.stored
            } else {
                let whole = Figures.measuredFigure(t, record(goal.target), FigureOpts(trim: true, bare: true), viewer: viewer) ?? ""
                picks.append((reaching.value, reaching.stored, "reaches \(whole)",
                              "\(Figures.displayNumberText(t, .double(reaching.value), FigureOpts(trim: true), viewer: viewer)) \(unit)"))
            }
        }
        picks = picks.stableSorted { $0.value < $1.value }

        var initial: (value: Double, stored: Double?) = if let reaching { (reaching.value, reaching.stored) }
            else if day.mode == .set, let existing { (existing, day.stored) }
            else if let last = day.lastStored { (display(last), writes(last)) }
            else if let first = picks.first { (first.value, first.stored) }
            else { (0, nil) }
        if initial.value < least { initial = (least, day.limits.min.map(writes)) }
        if let most, initial.value > most { initial = (most, day.limits.max.map(writes)) }
        return AmountPlan(
            mode: day.mode, existing: existing, existingNote: day.note, initial: shown(initial.value),
            step: Figures.figureStep(t, viewer: viewer), min: least, max: most, unit: unit, scale: decimals,
            picks: picks.map { AmountPick(value: $0.value, label: $0.label, sub: $0.sub, stored: Int(exactly: $0.stored)) },
            hint: day.stored.map { day.hint(Figures.measuredFigure(t, record($0), viewer: viewer) ?? "") } ?? "",
            target: target, left: left, decimals: decimals, existingStored: day.stored.flatMap { Int(exactly: $0) },
            initialStored: initial.stored.flatMap { Int(exactly: $0) })
    }

    // MARK: Saving it

    /// `numberWrite(tracker, plan, date, real, note, { seededNote })`: the
    /// store call that saves the picked amount. A note typed here replaces the
    /// day's; none keeps it (an added amount carries the day's over), unless
    /// the field showed the day's note to begin with (`seededNote`, History's
    /// Edit): then an emptied field clears it. A yes/no or a rating saves
    /// through a bare plan, `AmountPlan(mode: .set, existing:)`. nil for an
    /// amount no record can hold.
    public static func numberWrite(_ t: TrackerRef, _ plan: AmountPlan, date: String, real: Double, note: String = "",
                                   seededNote: Bool = false, viewer: UnitsViewer) -> Write? {
        let typed = JSText.trim(note)
        let kept: String?? = typed.isEmpty ? nil : .some(typed)
        let holder = FigureHolder(t)
        guard let value = logKind(of: t) == .amount && Figures.isMeasured(holder)
            ? measuredStored(holder, plan, real, viewer: viewer) : toStored(real, scale: Scale.clamp(t.value["scale"]))
        else { return nil }
        if plan.mode == .add {
            let carried: String?? = plan.existingNote.isEmpty ? nil : .some(plan.existingNote)
            return Write(call: .logNumber, value: value, optsDate: date, op: .add, note: kept ?? carried)
        }
        if plan.existing != nil {
            return Write(call: .editDay, value: value, date: date, note: seededNote ? .some(typed) : kept)
        }
        return Write(call: .logNumber, value: value, optsDate: date, op: .set, note: kept)
    }

    /// The stored figure of a measured amount: the one it was seeded from (the
    /// start, a pick, the day's own when setting it) while it still reads the
    /// same, so a figure saved as shown writes its integer back unchanged; else
    /// the typed figure in the base unit, as a difference when it is added.
    private static func measuredStored(_ t: FigureHolder, _ plan: AmountPlan, _ real: Double, viewer: UnitsViewer) -> Int? {
        var seeds = [(plan.initial, plan.initialStored)] + plan.picks.map { ($0.value, $0.stored) }
        if plan.mode == .set {
            if let existing = plan.existing { seeds.append((existing, plan.existingStored)) }
            return FigureHelpers.typedToStored(t, real, seeds: seeds.compactMap { shown, stored in
                stored.map { FigureSeed(stored: .int($0), display: .double(shown)) }
            }, viewer: viewer)
        }
        let typed = FigureHelpers.inputText(t, real, viewer: viewer)
        return seeds.first { $0.1 != nil && FigureHelpers.inputText(t, $0.0, viewer: viewer) == typed }?.1
            ?? FigureHelpers.storedDelta(t, real, viewer: viewer)
    }

    /// `presetWrite(tracker, preset)`: a quick pick's write (the foot's "5 km",
    /// the inspector's): added to the day under a summing goal, as the sheet
    /// does, else by the pick's own op. `presetNote` is for a day with none. A
    /// pick that sets, added by such a goal, adds the figure it reads as, from
    /// the reader's 0.
    public static func presetWrite(_ t: TrackerRef, _ p: Preset, viewer: UnitsViewer) -> (value: Int, op: AmountMode, presetNote: String?) {
        let g = t.goal?.raw
        let sums = Units.isString(g?["type"], "reach") && Units.isString(g?["aggregation"], "sum")
        let own = Units.isString(p.raw["op"], "add"), stored = Analytics.numberOr0(p.raw["value"])
        let value = sums && !own ? stored - FigureHelpers.storedZero(FigureHolder(t), viewer: viewer) : stored
        return (toStored(value) ?? 0, sums || own ? .add : .set, Analytics.truthyString(p.raw["note"]))
    }
}
