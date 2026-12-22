// The check-in flow (docs/ios/port/04-utils-core.md §2.2, §3.11; vectors
// §5.4; `src/utils/checkinFlow.js`): what one card and one summary row say
// and do. `CheckinModel` has the occurrences, the queue and the streak; this
// turns a tracker, its entries and an occurrence into a card's kind, its
// question, its real no, the entries it wrote and which occurrence opens.
// `CheckinFlowReadings` has the figures (picks, the header, the week, an
// answer read back) and `CheckinFlowSummary` the summary's own words.
//
// A REAL NO (D-2, D-21) is a skip that writes no entry, where "no" means
// something. A rating, a yes or no and a count have none: their no is a value.
//
// WHOSE ENTRY (D-19). A number's answer is its day's one entry. The kinds that
// append (`appendingKinds`) are matched by the rkeys the occurrence lists,
// never guessed, with two exceptions: a card answered with Start the clock
// lists nothing until its session exists, so its session is the first one
// begun after the occurrence was; and a workout imported from a file answers
// the day's card (`importedRowsOn`), one import for one check-in.
//
// DAYS. A card about another day (last night's catch-up) says that day in its
// question, its no and its hint: "yesterday", or a weekday as "on Thursday".
//
// RAW READS. An entry's day is its `date` when that is a string; text
// compares by code unit. `now` is always an argument (C-31).

import Foundation

// MARK: - Shapes

/// The card a tracker is asked with. Code words: they never reach the screen.
public enum CardKind: String, Sendable, CaseIterable {
    /// A number tracker's, by its input method.
    case rating, amount, count, yesno
    /// A list's; a choice only with words to pick from.
    case note, choice
    /// Any form's, a workout's (`Workout.isWorkout`) included.
    case workout
    case time, game, project
}

/// One answer of a rating, with its word.
public struct RatingOption: Sendable, Hashable {
    public var value: Int
    public var label: String

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }
}

/// How an answer stands, as its row reads it.
public enum AnswerStatus: String, Sendable {
    case answered, skipped, logged, later, ask
}

/// One tracker of an occurrence and where it stands.
public struct SequenceItem: Sendable, Hashable, Identifiable {
    /// The tracker's: a check-in asks about each once.
    public var id: String { uri }
    public var uri: String
    public var tracker: TrackerRef
    public var status: QueueStatus
    /// Put off with Later, and still to ask.
    public var later: Bool

    public init(uri: String, tracker: TrackerRef, status: QueueStatus, later: Bool = false) {
        self.uri = uri
        self.tracker = tracker
        self.status = status
        self.later = later
    }
}

/// What opening a check-in does.
public enum FlowAction: Sendable, Hashable {
    /// Carry on with an occurrence.
    case resume(rkey: String?, date: String, n: Int)
    /// Start this one first.
    case start(date: String, n: Int)
    /// Today's is done and nothing is left: show it.
    case summary(rkey: String?, date: String)
    /// Nothing to ask: `logged` when everything it asks is logged already,
    /// else until `next` (nil when nothing is planned, or it is paused).
    case none(next: Date?, logged: Bool)
}

/// What `resolveOccurrence` reads beside the check-in.
public struct FlowContext: Sendable {
    public var device: CheckinDevice?
    public var records: [OccurrenceRecord]
    /// Without the ones a Health link kept on this device fills in
    /// (`CheckinModel.askable`).
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The trackers put off with Later, by a check-in's id and a day.
    public var laterFor: @Sendable (String, String) -> [String]
    public var pausedUntil: String?
    public var pauses: [PauseStretch]?

    public init(device: CheckinDevice? = nil, records: [OccurrenceRecord] = [], trackers: [TrackerRef] = [],
                entriesByTracker: [String: [EntryRef]] = [:],
                laterFor: @escaping @Sendable (String, String) -> [String] = { _, _ in [] },
                pausedUntil: String? = nil, pauses: [PauseStretch]? = nil) {
        self.device = device
        self.records = records
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.laterFor = laterFor
        self.pausedUntil = pausedUntil
        self.pauses = pauses
    }
}

// MARK: - The flow

public struct CheckinFlow: Sendable {
    public let model: CheckinModel
    public let words: DateWords
    public let locale: Locale
    /// A measured amount is asked, typed and read in this viewer's units.
    public let viewer: UnitsViewer

    public init(model: CheckinModel, words: DateWords, locale: Locale, viewer: UnitsViewer) {
        self.model = model
        self.words = words
        self.locale = locale
        self.viewer = viewer
    }

    /// The kinds whose answer appends a fresh entry (D-19).
    public static let appendingKinds: [CardKind] = [.note, .choice, .workout, .time]

    // MARK: What kind of card (2.2.1)

    public static func cardKind(_ t: TrackerRef) -> CardKind {
        switch t.substrate {
        case .number?:
            switch t.inputMethod {
            case .rating?: .rating
            case .toggle?: .yesno
            case .counter?: .count
            default: .amount
            }
        case .time?: .time
        case .list?: t.inputMethod == .choice && !vocabulary(t).isEmpty ? .choice : .note
        case .dataset?: .workout
        case .game?: .game
        case .project?: .project
        case nil: .amount
        }
    }

    /// A list's words to pick from, trimmed, no blanks or repeats.
    public static func vocabulary(_ t: TrackerRef) -> [String] { ownWords(t.value["vocabulary"]) }

    /// A time tracker's categories, the same way.
    public static func categories(_ t: TrackerRef) -> [String] { ownWords(t.value["categories"]) }

    private static func ownWords(_ list: JSONValue?) -> [String] {
        CheckinModel.unique((list?.arrayValue ?? []).compactMap { word in
            let text = word.isNull ? "" : JSText.trim(jsString(word))
            return text.isEmpty ? nil : text
        })
    }

    /// A rating's answers, least to most, at most ten; 1 to 5 where the
    /// tracker doesn't say.
    public static func ratingOptions(_ t: TrackerRef) -> [RatingOption] {
        let r = t.value["rating"]?.objectValue ?? [:]
        func end(_ key: String, _ fallback: Int) -> Int { JSONValue.safeInt(jsNumber(r[key]).rounded(.towardZero)) ?? fallback }
        let min = end("min", 1)
        var max = end("max", 5)
        if max <= min { max = min + 4 }
        let labels = r["labels"]?.arrayValue ?? []
        return (min ... Swift.min(max, min + 9)).map { v in
            let label = labels.indices.contains(v - min) ? labels[v - min] : nil
            return RatingOption(value: v, label: Analytics.truthyString(label) ?? String(v))
        }
    }

    /// The word for a rating ("Good"), else its number.
    public func ratingWord(_ t: TrackerRef, _ value: Double) -> String {
        let whole = jsRound(value)
        return Self.ratingOptions(t).first { Double($0.value) == whole }?.label ?? JSFormat.formatNum(value, locale: locale)
    }

    /// A form of lifts (it counts sets or reps), which says "training". Never
    /// a workout.
    public static func isLiftForm(_ t: TrackerRef) -> Bool {
        guard !Workout.isWorkout(t) else { return false }
        return fields(t).contains { ["sets", "reps"].contains(Connections.text($0.raw["key"]).lowercased()) }
    }

    // MARK: A card's words (2.2.2)

    /// The card's question: the tracker's own `prompt` (D-1), else one worded
    /// from its name and kind, a workout's from its sport. `day` is
    /// `dayWord`'s for a card about another day.
    public func question(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String {
        Self.question(t, kind: kind, day: day, viewer: viewer)
    }

    /// The same without a flow, for a card's preview.
    public static func question(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil, viewer: UnitsViewer) -> String {
        let when = Self.when(day)
        let own = Self.trimmed(t.value["prompt"])
        if !own.isEmpty {
            guard when != "today" else { return own }
            return Self.today.replacing(in: own) { $0[0]?.hasPrefix("T") == true ? GoalPace.cap(when) : when }
        }
        let kind = kind ?? Self.cardKind(t)
        if kind == .workout, Workout.isWorkout(t) {
            // Every sport's question says "today" once.
            return Self.today.replacing(in: Workout.sportEntry(of: t).question) { _ in when }
        }
        let name = Self.nameOf(t), small = Self.lower(name)
        switch kind {
        case .rating:
            return "How was \(small) \(when)?"
        case .amount, .count:
            let holder = FigureHolder(t)
            let unit = Figures.isMeasured(holder) ? Figures.figureUnit(holder, viewer: viewer) : Self.unitOf(t)
            return unit.isEmpty ? "\(name) \(when)?" : "How many \(unit) \(when)?"
        case .time:
            return "How long for \(small) \(when)?"
        case .note, .choice:
            return "Anything for \(small) \(when)?"
        case .project:
            return "Any progress on \(small)?"
        case .yesno, .workout, .game:
            return "\(name) \(when)?"
        }
    }

    /// The real no ("No run today"), or nil for a kind whose every answer is
    /// a value. `day` as `question`'s.
    public static func noLabel(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String? {
        let when = when(day)
        var noun: String { lower(nameOf(t)) }
        switch kind ?? cardKind(t) {
        case .amount, .time:
            return "No \(noun) \(when)"
        case .workout:
            if Workout.isWorkout(t) { return "No \(Workout.sportEntry(of: t).noun) \(when)" }
            return "No \(isLiftForm(t) ? "training" : noun) \(when)"
        case .game:
            return "No game \(when)"
        case .note, .choice, .project:
            return "Nothing \(when)"
        case .rating, .count, .yesno:
            return nil
        }
    }

    /// Does its foot carry Add a note? A note card's input is the note; a step
    /// or a game has nowhere to keep one.
    public static func takesNote(_ k: CardKind) -> Bool {
        k != .note && k != .project && k != .game
    }

    /// The hint under the question. A phone says tap, a wide layout pick; a
    /// catch-up card says which day the answer is for.
    public static func hint(_ k: CardKind, desktop: Bool = false, dayLabel: String? = nil) -> String? {
        let hint: String? = switch k {
        case .rating: desktop ? "Pick one to log it and move on." : "Tap an answer to log it and move on."
        case .yesno: desktop ? "Pick one to log it." : "Tap to log it."
        case .choice: desktop ? "Pick one to log it." : "Tap one to log it."
        default: nil
        }
        guard let dayLabel, !dayLabel.isEmpty else { return hint }
        let day = "It’s logged for \(dayLabel)."
        return hint.map { "\($0) \(day)" } ?? day
    }

    /// The keys that do something on this card: `rating` answers for 1 to 9,
    /// N where it takes a `note`, and L, which on a card gone back to
    /// (`reviewing`) goes on to the next.
    public static func keysLine(rating: Int = 0, note: Bool = true, reviewing: Bool = false, later: Bool = true) -> String {
        var parts: [String] = []
        if rating > 0 { parts.append("1 to \(min(rating, 9)) answers") }
        parts.append("← goes back")
        if note { parts.append("N adds a note") }
        if later { parts.append(reviewing ? "L goes to the next" : "L saves it for later") }
        parts.append("Esc leaves")
        return "Keys: \(parts.joined(separator: ", ")). You can turn keys off in Settings."
    }

    /// The line under the card, or nil.
    public static func footHint(_ k: CardKind, _ t: TrackerRef, rows: Int = 0) -> String? {
        if k == .amount { return "Drag the number, or tap it to type" }
        guard k == .workout, rows > 1 else { return nil }
        if Workout.isWorkout(t) { return "Each \(Workout.sportEntry(of: t).noun) is saved on its own" }
        return isLiftForm(t) ? "Each lift is saved as its own row" : "Each row is saved on its own"
    }

    // MARK: Days in words (2.2.2)

    /// "Sunday"; "" for no day.
    public func weekdayName(_ day: String) -> String {
        model.parseDay(day).map { words.string($0, .weekdayLong) } ?? ""
    }

    /// "Sunday 18 October", the summary's date line.
    public func longDate(_ day: String) -> String {
        model.parseDay(day).map { words.string($0, .weekdayDayMonth) } ?? ""
    }

    /// A day as a card says it on `today`: "today", "yesterday", a weekday of
    /// the last six days ("Thursday"), else a date ("12 October"). "" unless
    /// both are days.
    public func dayWord(_ day: String?, today: String?) -> String {
        guard let d = CheckinModel.number(ofDay: day), let t = CheckinModel.number(ofDay: today) else { return "" }
        if d == t { return "today" }
        if d == t - 1 { return "yesterday" }
        return words.string(model.midnight(d), d < t && d >= t - 6 ? .weekdayLong : .dayMonthLong)
    }

    /// "Same as Thursday?", a workout card's repeat.
    public func sameAsTitle(_ day: String?, today: String?) -> String {
        switch dayWord(day, today: today) {
        case "": "Same as last time?"
        case "today": "Same as earlier today?"
        case let word: "Same as \(word)?"
        }
    }

    /// The queue's heading ("Tonight"), from the occurrence's day and the hour;
    /// the evening's when `now` isn't given.
    public func queueTitle(_ day: String?, today: String?, now: Date?) -> String {
        if let d = CheckinModel.number(ofDay: day), let t = CheckinModel.number(ofDay: today), d != t {
            return d == t - 1 ? "Last night" : "Then"
        }
        let hour = now.map { model.cal.parts(of: $0).hour } ?? 20
        if hour < 12 { return "This morning" }
        return hour < 17 ? "This afternoon" : "Tonight"
    }

    // MARK: The entries an answer wrote (2.2.3)

    /// A number tracker's entry on a day.
    public static func dayEntry(_ e: [EntryRef], date: String) -> EntryRef? {
        e.first { Units.isString($0.value["date"], date) }
    }

    /// The entries an occurrence wrote for a tracker, in the order given.
    public func occurrenceEntries(_ o: OccurrenceRecord?, tracker: TrackerRef?, entries: [EntryRef]) -> [EntryRef] {
        guard let occ = model.readOccurrence(o), let tracker else { return [] }
        if tracker.substrate?.usesDayRkey == true { return Self.dayEntry(entries, date: occ.date).map { [$0] } ?? [] }
        let rkeys = Self.listed(occ)
        let written = entries.filter { !$0.rkey.isEmpty && rkeys.contains(CodeUnits($0.rkey)) }
        guard written.isEmpty, tracker.substrate == .time,
              occ.answered.contains(where: { JSText.utf8Equal($0, tracker.uri) })
        else { return written }
        return clockSession(occ, entries: entries).map { [$0] } ?? []
    }

    /// A clock answer's session: the tracker's earliest that day which began
    /// after the occurrence did (a minute's grace) and isn't listed already.
    public func clockSession(_ o: ReadOccurrence, entries: [EntryRef]) -> EntryRef? {
        guard let from = JSDate.parseMs(o.startedAt, cal: model.cal) else { return nil }
        let rkeys = Self.listed(o)
        var best: (at: Double, entry: EntryRef)?
        for e in entries where !e.rkey.isEmpty && Units.isString(e.value["date"], o.date) && !rkeys.contains(CodeUnits(e.rkey)) {
            guard let at = JSDate.parseMs(e.value["startedAt"]?.stringValue, cal: model.cal), at >= from - 60_000 else { continue }
            if best.map({ at < $0.at }) ?? true { best = (at, e) }
        }
        return best?.entry
    }

    /// Is the running clock this card's: that tracker's, started on the
    /// card's day? A session belongs to the day it began, so a clock started
    /// this morning can't answer last night's catch-up.
    public func clockOnCard(_ running: RunningClock?, uri: String?, date: String?) -> Bool {
        guard let running, let uri, let date, !uri.isEmpty, JSText.utf8Equal(running.trackerUri, uri), model.isDay(date),
              let at = JSDate.parse(running.startedAt, cal: model.cal) else { return false }
        return model.dayKey(at) == date
    }

    /// The newest game played on a day. `exclude`: rkeys another occurrence
    /// lists already.
    public static func gameSessionOn(_ e: [EntryRef]?, date: String, exclude: [String] = []) -> EntryRef? {
        let skip = Set(exclude.map(CodeUnits.init))
        return e?.last { !$0.rkey.isEmpty && Units.isString($0.value["date"], date) && !skip.contains(CodeUnits($0.rkey)) }
    }

    /// The workouts imported from a file that day (P8.6), oldest first by
    /// their start: never an archive (`backfill`), and never a row logged by
    /// hand, which is left to the card. `exclude` as `gameSessionOn`'s.
    public static func importedRowsOn(_ e: [EntryRef]?, date: String, exclude: [String] = []) -> [EntryRef] {
        let skip = Set(exclude.map(CodeUnits.init))
        return (e ?? []).filter { row in
            !row.rkey.isEmpty && row.value["auto"] == .bool(true) && row.value["backfill"] != .bool(true)
                && Units.isString(row.value["date"], date) && !skip.contains(CodeUnits(row.rkey))
        }
        .stableSorted { jsLocaleCompare(Connections.text($0.value["startedAt"]), Connections.text($1.value["startedAt"])) < 0 }
    }

    /// The entry rkeys the check-in's other occurrences on a day list
    /// (`except`: the one asking).
    public func claimedOn(_ records: [OccurrenceRecord], checkinId: String, date: String, except: String? = nil) -> [String] {
        records.flatMap { record -> [String] in
            if let except, let rkey = record.rkey, JSText.utf8Equal(rkey, except) { return [] }
            guard let o = model.readOccurrence(record), JSText.utf8Equal(o.checkin, checkinId), JSText.utf8Equal(o.date, date)
            else { return [] }
            return o.entries.map(CheckinModel.lastSegment)
        }
    }

    /// When a duration typed on a card took place: ending now on today's card;
    /// on another day's, ending when that occurrence began if it began that
    /// day, else at 21:00. It always begins on `date`. nil for no time.
    public func sessionTimes(date: String, seconds: Double, now: Date,
                             startedAt: String? = nil) -> (startedAt: Date, endedAt: Date)? {
        let length = max(0, jsRound(Analytics.numberOr0(seconds))) * 1000
        guard length > 0, let day = model.parseDay(date) else { return nil }
        var anchor = now
        if model.dayKey(now) != date {
            let began = JSDate.parse(startedAt, cal: model.cal).flatMap { model.dayKey($0) == date ? $0 : nil }
            anchor = began ?? model.atClock(date, "21:00") ?? day
        }
        let start = max(Double(JSEpoch.ms(day)), Double(JSEpoch.ms(anchor)) - length)
        guard start + length <= JSEpoch.maxMs else { return nil }
        return (JSEpoch.date(ms: Int(start)), JSEpoch.date(ms: Int(start + length)))
    }

    /// A number entry's real value.
    public static func realValue(_ t: TrackerRef?, _ e: EntryRef?) -> Double? {
        guard let e else { return nil }
        let v = jsNumber(e.value["value"])
        return v.isFinite ? fromStored(v, scale: Scale.clamp(t?.value["scale"])) : nil
    }

    // MARK: The sequence (2.2.8)

    /// Every tracker the occurrence can ask: the ones done, in the check-in's
    /// order, then the ones still to ask with Later's at the end.
    /// `checkinOrder` keeps the check-in's own order throughout (the summary).
    /// `trackers` comes through `CheckinModel.askable`.
    public func sequenceFor(_ c: CheckinDef, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                            entriesByTracker: [String: [EntryRef]], later: [String], day: String?,
                            checkinOrder: Bool = false) -> [SequenceItem] {
        let standing = model.standing(c, occurrence, CheckinModel.byUri(trackers), entriesByTracker, day)
        let queue = CheckinModel.queue(standing, later)
        let ask = queue.map { SequenceItem(uri: $0.uri, tracker: $0.tracker, status: .ask, later: $0.later) }
        if checkinOrder {
            return standing.map { s in
                ask.first { s.status == .ask && JSText.utf8Equal($0.uri, s.uri) }
                    ?? SequenceItem(uri: s.uri, tracker: s.tracker, status: s.status)
            }
        }
        return standing.filter { $0.status != .ask }
            .map { SequenceItem(uri: $0.uri, tracker: $0.tracker, status: $0.status) } + ask
    }

    // MARK: Which occurrence opens (2.2.9)

    /// What opening a check-in does at `now`: the one in progress; one due,
    /// waiting, open or caught up; one finished with cards put off (today's,
    /// then last night's until its catch-up closes); an upcoming one started
    /// early, or one more of an anytime or a count; then today's finished one.
    /// An anytime or a count never starts one more with nothing to ask: every
    /// visit would add a finished record to its count and streak.
    public func resolveOccurrence(_ c: CheckinDef?, now: Date, ctx: FlowContext) -> FlowAction {
        guard let c, let id = c.id, !id.isEmpty else { return .none(next: nil, logged: false) }
        let today = model.dayKey(now)
        let opts = CheckinOptions(pausedUntil: ctx.pausedUntil, pauses: ctx.pauses)
        let next = model.nextOccurrence(c, device: ctx.device, records: ctx.records, now: now, opts: opts)
        let target = model.startTarget(c, device: ctx.device, records: ctx.records, now: now, opts: opts)
        if let target, target.resume { return .resume(rkey: target.rkey, date: target.date, n: target.n) }

        let byUri = CheckinModel.byUri(ctx.trackers)
        func queue(_ record: OccurrenceRecord?, _ date: String) -> [QueueItem] {
            model.queueFor(c, occurrence: record, trackers: byUri, entriesByTracker: ctx.entriesByTracker,
                           later: ctx.laterFor(id, date), day: date)
        }
        let kind = CheckinModel.normalizeSchedule(c.schedule).kind
        let unscheduled = kind == .anytime || kind == .count
        // A game played that day already counts as logged: its card would only
        // link that match.
        func asks(_ date: String) -> Bool {
            queue(nil, date).contains {
                Self.cardKind($0.tracker) != .game || Self.gameSessionOn(ctx.entriesByTracker[$0.uri], date: date) == nil
            }
        }
        let start = target.flatMap { !unscheduled || asks($0.date) ? FlowAction.start(date: $0.date, n: $0.n) : nil }
        if let start, let next, next.state != .upcoming { return start }

        /// Finished, but with cards put off: carry on with those.
        func leftover(_ s: SlotState?) -> FlowAction? {
            guard let s, let date = s.slot.date, let n = s.slot.n, !queue(s.record, date).isEmpty else { return nil }
            return .resume(rkey: s.slot.rkey, date: date, n: n)
        }
        let lastToday = model.occurrenceStates(c, device: ctx.device, records: ctx.records, day: today, now: now, opts: opts)
            .last { $0.record != nil && $0.finished }
        if let resume = leftover(lastToday) { return resume }
        if let yesterday = model.addDays(today, -1) {
            var late = opts
            late.later = ctx.laterFor(id, yesterday)
            let cu = model.catchUpFor(c, device: ctx.device, records: ctx.records, now: now, opts: late)
            if let cu, cu.reason == .later, let resume = leftover(cu.occurrence) { return resume }
        }

        if let start { return start }
        // Today's own: a weekly count's period holds the week's other days too.
        if let slot = lastToday?.slot, let date = slot.date, !unscheduled || date == today {
            return .summary(rkey: slot.rkey, date: date)
        }
        return target == nil ? .none(next: next?.slot.at, logged: false) : .none(next: nil, logged: true)
    }

    /// The occurrence a summary shows when its address names none: the newest
    /// started one dated today, else yesterday's (a catch-up).
    public func summaryOccurrence(checkinId: String, records: [OccurrenceRecord], today: String) -> OccurrenceRecord? {
        let yesterday = model.addDays(today, -1)
        return model.occurrences(in: records, of: checkinId)
            .last { $0.startedAt != nil && ($0.date == today || $0.date == yesterday) }?.record
    }
}

// MARK: - Reads the flow's files share

extension CheckinFlow {
    /// `today` as a word of its own, either case.
    private static let today = JSPattern(#"\btoday\b"#, ignoringCase: true)

    /// `String(x || '').trim()`.
    static func trimmed(_ v: JSONValue?) -> String { JSText.trim(Connections.text(v)) }

    /// Its name; "This tracker" without one.
    public static func nameOf(_ t: TrackerRef) -> String {
        let name = trimmed(t.value["name"])
        return name.isEmpty ? "This tracker" : name
    }

    /// What it counts, as its owner wrote it; `""` for nothing.
    public static func unitOf(_ t: TrackerRef) -> String { trimmed(t.value["unit"]) }

    static func fields(_ t: TrackerRef) -> [FieldDef] {
        (t.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map(FieldDef.init(raw:)) }
    }

    /// An entry's day; nil for none.
    static func dateOf(_ e: EntryRef) -> String? {
        guard case .string(let day)? = e.value["date"], !day.isEmpty else { return nil }
        return day
    }

    /// Its last entry before a day, in the order given.
    static func lastBefore(_ e: [EntryRef], _ date: String) -> EntryRef? {
        e.last { dateOf($0).map { Analytics.precedes($0, date) } ?? false }
    }

    /// "Kitchen reno" mid-sentence: "kitchen reno". A second capital keeps the
    /// word ("BJJ").
    static func lower(_ s: String) -> String {
        let head = Array(s.utf8.prefix(2))
        guard head.count == 2, (65 ... 90).contains(head[0]), (97 ... 122).contains(head[1]) else { return s }
        return String(UnicodeScalar(head[0] + 32)) + s.unicodeScalars.dropFirst().reduce(into: "") { $0.unicodeScalars.append($1) }
    }

    /// `day` inside a sentence: "today", "yesterday", "on Thursday".
    private static func when(_ day: String?) -> String {
        guard let day, let first = day.utf8.first else { return "today" }
        return (97 ... 122).contains(first) ? day : "on \(day)"
    }

    /// The rkeys of the entries an occurrence lists.
    private static func listed(_ o: ReadOccurrence) -> Set<CodeUnits> {
        Set(o.entries.map(CheckinModel.lastSegment).filter { !$0.isEmpty }.map(CodeUnits.init))
    }
}
