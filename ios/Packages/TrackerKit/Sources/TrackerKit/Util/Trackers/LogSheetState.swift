// The log sheet's state (docs/ios/port/11-screens-home-checkin.md §8;
// `src/screens/log/LogSheet.jsx`, `LogBodies.jsx`, `JournalBody.jsx`): the
// tracker picked, the day, what is typed for its kind, whether that can be
// saved, the write a save makes and the words it says. A value: the sheet
// gives it the store and the clock (`update`) and what is typed, draws what
// it says, and makes the writes it hands back.
//
// It opens on a tracker, on none (the picker asks which, `LogPicker`) or on
// one entry (History's Edit). The inputs fill when the tracker, the day or
// the entry changes, never when the store does: what is typed stays. Nor when
// the day turns under it: a sheet with something typed keeps its date, so
// Today's becomes Yesterday's (the web fills it anew, and what was typed is
// gone), one with nothing typed moves to the new day, and an edit is its own
// day's for good. Two things move the inputs meanwhile:
//
//   - the reader's units (the account's setting, changed on another device):
//     a measured figure moves to the new unit through its stored integer, so
//     it is never saved as if it had been typed there;
//   - a private column's lock (D-26): a locked input shows what the row
//     holds, and one that unlocks takes the row's value, so an edit never
//     saves it blank.
//
// A save has three steps, as photos upload in the middle: `save()` says what
// to write, the sheet writes it, `saved(_:)` says what to toast (or
// `failed(_:)` keeps the sheet with its reason).

import Foundation

public struct LogSheetState: Sendable {
    /// What opened the sheet.
    public struct Opening: Sendable, Hashable {
        /// nil asks which tracker.
        public var tracker: String?
        /// The day to log; nil is today.
        public var date: String?
        /// The entry to edit; a number's is its day, so it has none.
        public var rkey: String?
        /// Opened from History's Edit.
        public var edit: Bool

        public init(tracker: String? = nil, date: String? = nil, rkey: String? = nil, edit: Bool = false) {
            self.tracker = tracker
            self.date = date
            self.rkey = rkey
            self.edit = edit
        }
    }

    /// The store, this device and the clock, as they are now.
    public struct Reading: Sendable {
        /// The trackers, their entries and whether the private parts were read.
        public var context: ProjectContext
        public var load: LoadFacts
        /// This device has read the account's check-ins, now or before.
        public var checkinsKnown: Bool
        public var online: Bool
        /// A private column's value can be written here (`privatePartSpace()`).
        public var writable: Bool
        /// This device's Apple Health entries, by tracker.
        public var health: [String: HealthDeviceEntry]
        public var word: DeviceWord
        public var now: Date
        public var cal: JSCalendar
        public var locale: Locale
        public var viewer: UnitsViewer

        public init(context: ProjectContext, load: LoadFacts, checkinsKnown: Bool, online: Bool, writable: Bool,
                    health: [String: HealthDeviceEntry] = [:], word: DeviceWord = .iPhone, now: Date, cal: JSCalendar,
                    locale: Locale, viewer: UnitsViewer) {
            self.context = context
            self.load = load
            self.checkinsKnown = checkinsKnown
            self.online = online
            self.writable = writable
            self.health = health
            self.word = word
            self.now = now
            self.cal = cal
            self.locale = locale
            self.viewer = viewer
        }
    }

    /// What the sheet's body is.
    public enum Face: Sendable, Hashable {
        /// Which tracker? (`picker`)
        case picker
        /// The tracker isn't in the store: `goneWords`.
        case gone
        /// It takes nothing by hand: `refusal`.
        case refused
        case input
    }

    public struct Session: Sendable, Hashable {
        /// Minutes since midnight.
        public var start: Int
        public var end: Int
        public var category: String
        /// A time was changed, so an edit writes new ones.
        public var touched: Bool

        public init(start: Int = 0, end: Int = 30, category: String = "", touched: Bool = false) {
            self.start = start
            self.end = end
            self.category = category
            self.touched = touched
        }
    }

    public struct Match: Sendable, Hashable {
        public var result: GameResult?
        public var opponent = ""
        /// Scores as typed.
        public var mine = ""
        public var theirs = ""

        public init() {}
    }

    /// One of a rating's answers.
    public struct Choice: Sendable, Hashable {
        public let value: Double
        public let label: String
    }

    /// The store call a save makes. A new entry's or row's photos upload
    /// first; an edited entry's are `EntryPhotos.images(for:)`'s.
    public enum Write: Sendable, Hashable {
        case number(TrackerPageLog.Write)
        /// `choice` is nil for a journal that asks for none.
        case addEntry(text: String, title: String, choice: String?, date: String)
        case editEntry(EntryRef, text: String, title: String, choice: String?)
        case addRow([FieldValue], date: String, note: String)
        case editRow(EntryRef, [FieldValue], note: String)
        case addSession(TypedSessionTimes, category: String?, note: String?)
        /// `times` nil keeps the stored ones.
        case editSession(EntryRef, times: TypedSessionTimes?, category: String, note: String)
        case addMatch([GameRound], opponent: String, result: GameResult?, date: String)
    }

    public enum Focus: Sendable, Hashable { case movingTime, words }

    public enum Start: Sendable, Hashable {
        /// It can't be saved; what is missing is shown.
        case refused
        /// The same, and the field that says why takes focus.
        case focus(Focus)
        case write(Write)
    }

    public let opening: Opening
    /// The tracker picked, by URI.
    public private(set) var uri: String?
    public private(set) var picker = LogPicker()
    /// The tracker as the store holds it, and its entry being edited.
    public private(set) var tracker: TrackerRef?
    public private(set) var entry: EntryRef?
    public private(set) var kind: LogKind?
    /// A workout's sport, whose words its sheet uses.
    public private(set) var sport: Workout.Sport?
    public private(set) var refusal = ""
    /// A form's private columns that can't be written here, with why.
    public private(set) var locks = InputLocks.empty
    /// "Log Run" over "This week: 14.1 of 20 km".
    public private(set) var title = "Log something"
    public private(set) var detail = ""
    /// The amount or count picker's plan.
    public private(set) var plan: AmountPlan?

    /// The day picker's choice, and the day under Pick a day.
    public private(set) var day: DayChoice
    public private(set) var picked: String?
    /// The day an entry is for; nil while the picked one is none.
    public private(set) var date: String?

    // What is typed; each kind reads its own.
    public var amount = 0.0
    public var rating: Double?
    public var yes: Bool?
    public var note = ""
    public var text = ""
    public var entryTitle = ""
    /// A pick-a-word journal's; "" is None.
    public var choice = ""
    /// A form's row, by column.
    public var draft: RowDraft = [:]
    public var session = Session()
    public var match = Match()
    public var photos = EntryPhotos()
    /// The Moving time field has been left, so its error can show.
    public var movingLeft = false

    public private(set) var busy = false
    /// Why the last save failed.
    public private(set) var error = ""
    /// A save was pressed, so what is missing shows.
    public private(set) var tried = false

    private var reading: Reading
    private var entries: [EntryRef] = []
    private var last = LastSession(date: nil, rows: [])
    /// What the day holds, a real number.
    private var existing: Double?
    /// The row a form was filled from: a measured cell left as it read keeps
    /// its stored figure.
    private var draftSeed: EntryRef?
    /// The tracker, day and entry the inputs were filled for.
    private var filled: [String?]?
    /// The inputs with nothing typed.
    private var untyped = Typed()
    /// The system and plan the typed figures read in.
    private var held: (system: UnitSystem, plan: AmountPlan?)
    /// What a save on its way says when it lands.
    private var saying = ""

    public init(_ opening: Opening = Opening(), _ r: Reading) {
        self.opening = opening
        uri = opening.tracker
        reading = r
        held = (r.viewer.system, nil)
        day = TrackerPageLog.dayChoice(for: opening.date, now: r.now, cal: r.cal)
        picked = day == .pick ? opening.date
            : TrackerPageLog.logDate(for: .yesterday, picked: nil, now: r.now, cal: r.cal)
        settle()
    }

    // MARK: - What changes it

    /// The store, the device or the minute moved on.
    ///
    /// - Parameter typing: something is being typed that isn't in the state yet.
    public mutating func update(_ r: Reading, typing: Bool = false) {
        reading = r
        if typing || isTyped { keepDay() }
        settle()
    }

    /// The day may have turned: what is typed is still for the date it was
    /// typed for, under the choice that now names it. No entry is for a day to
    /// come, so where the clock went back (a flight west) it is today's.
    private mutating func keepDay() {
        guard entry == nil, !opening.edit, let date,
              TrackerPageLog.logDate(for: day, picked: picked, now: reading.now, cal: reading.cal) != date else { return }
        if Analytics.precedes(today, date) {
            day = .today
            filled = [uri, today, opening.rkey]
        } else {
            day = TrackerPageLog.dayChoice(for: date, now: reading.now, cal: reading.cal)
            if day == .pick { picked = date }
        }
    }

    public mutating func pick(_ uri: String) {
        self.uri = uri
        settle()
    }

    public mutating func choose(_ day: DayChoice) {
        self.day = day
        settle()
    }

    /// The date under Pick a day.
    public mutating func choose(date: String?) {
        picked = date
        settle()
    }

    public mutating func setStart(_ minute: Int) {
        session.start = minute
        session.touched = true
    }

    public mutating func setEnd(_ minute: Int) {
        session.end = minute
        session.touched = true
    }

    /// The category picked lets go when it is tapped again.
    public mutating func tapCategory(_ c: String) {
        session.category = JSText.utf8Equal(c, session.category) ? "" : c
    }

    /// Same as Thursday: the form filled from the last session's first row. A
    /// locked column stays empty, as the new row logs nothing of it.
    public mutating func repeatLast() {
        guard repeatLabel != nil, let row = last.rows.first else { return }
        draftSeed = row
        draft = RowLocks.heldDraft(schema.rowToDraft(fields, entry: row, tracker: tracker),
                                   from: DatasetSchema.blankDraft(fields), locks)
    }

    // MARK: - What it says

    public var face: Face {
        if (uri ?? "").isEmpty { return .picker }
        if tracker == nil { return .gone }
        return refusal.isEmpty ? .input : .refused
    }

    public var goneWords: String {
        reading.load.status == .ready ? "This tracker is gone." : "Loading the tracker…"
    }

    /// The day an edit keeps: "Saturday 17 October". nil when the day can be
    /// picked.
    public var fixedDay: String? {
        guard entry != nil || opening.edit else { return nil }
        return TrackerPageLog.longDay(date, cal: reading.cal, locale: reading.locale)
    }

    public var dateHint: String? { day == .pick && date == nil ? "Pick a day up to today." : nil }

    public var isJournal: Bool { Self.journals.contains(kind) }
    public var inSpace: Bool { tracker?.spaceURI != nil }

    /// The name and unit an amount's or a count's figure is read with, or the
    /// question a rating or a yes/no answers.
    public var inputLabel: String {
        let name = tracker?.nameWord(or: "") ?? "", unit = plan?.unit ?? ""
        switch kind {
        case .amount: return "\(name.isEmpty ? "Amount" : name)\(unit.isEmpty ? "" : " in \(unit)")"
        case .count: return "\(name.isEmpty ? "Count" : name)\(unit.isEmpty ? "" : ", \(unit)") for the day"
        case .rating: return "How was \(name.isEmpty ? "it" : name)?"
        case .yesno: return "Did you do \(name.isEmpty ? "it" : name)?"
        default: return ""
        }
    }

    /// Under a count: "of 8 glasses", or its unit alone.
    public var countTarget: String? {
        guard kind == .count, let tracker, let plan else { return nil }
        guard let pace = Kept.paceFor(tracker), pace != 0 else { return plan.unit.isEmpty ? nil : plan.unit }
        let figure = Readings.fmtShort(pace, scale: Double(plan.scale), locale: reading.locale, viewer: reading.viewer)
        return "of \(figure)\(plan.unit.isEmpty ? "" : " \(plan.unit)")"
    }

    /// The line under the input: what the day already has.
    public var hint: String {
        switch kind {
        case .amount, .count: return plan?.hint ?? ""
        case .rating, .yesno:
            guard existing != nil, !opening.edit else { return "" }
            let when = TrackerPageLog.dayChoice(for: date, now: reading.now, cal: reading.cal) == .today ? "Today" : "That day"
            return "\(when) is \(kind == .rating ? "rated" : "logged") already. Saving changes it."
        default: return ""
        }
    }

    /// `ratingChoices(tracker)`: a rating's answers, at most eleven, each its
    /// word or its number.
    public var ratingChoices: [Choice] { Self.ratingChoices(tracker) }

    static func ratingChoices(_ t: TrackerRef?) -> [Choice] {
        let r = t?.value["rating"]?.objectValue ?? [:]
        func end(_ key: String, _ fallback: Double) -> Double { jsNumber(r[key]).isFinite ? jsNumber(r[key]) : fallback }
        let min = end("min", 1), max = end("max", 5)
        let labels = r["labels"]?.arrayValue ?? []
        return (0 ..< 11).prefix { min + Double($0) <= max }.map { i in
            let label = labels.indices.contains(i) && jsTruthy(labels[i]) ? jsString(labels[i]) : jsNumberString(min + Double(i))
            return Choice(value: min + Double(i), label: label)
        }
    }

    /// A form's columns as the sheet asks for them; a workout's in its own
    /// order.
    public var columns: [FieldDef] {
        sport == nil ? fields : Workout.orderedColumns(tracker).map(FieldDef.init(raw:))
    }

    /// What a locked column shows: the edited row's value in words, nothing on
    /// a new row.
    public func heldText(_ f: FieldDef) -> String {
        guard entry != nil else { return "" }
        let value = draft[DatasetSchema.keyText(f)]
        if Units.isString(f.raw["type"], "toggle") { return value == .flag(true) ? "Yes" : "No" }
        guard case .text(let text)? = value else { return "" }
        guard Units.isString(f.raw["type"], "rating") else { return text }
        return DatasetSchema.ratingOptions(f).first { JSText.utf8Equal($0.id, text) }?.label ?? text
    }

    /// The button that fills a form from the last session: "Same as Thursday",
    /// "Same as Thursday’s Squat". nil with nothing to repeat.
    public var repeatLabel: String? {
        guard kind == .form, entry == nil, !last.rows.isEmpty else { return nil }
        return Self.repeatWords(fields, last, today: today, sport: sport, cal: reading.cal, locale: reading.locale)
    }

    /// Why the moving time doesn't read, once it was left or a save tried.
    public var movingError: String { movingLeft || tried ? movingProblem : "" }

    /// "Fill in Reps and Weight to log this row.", or what is wrong with a
    /// figure that is there, once a save was tried.
    public var missingWords: String {
        tried ? schema.rowNeeds(missing, unheld: unheld, noun: sport?.noun ?? "row") : ""
    }

    /// What is wrong with a past match's two scores, once a save was tried.
    public var scoreErrors: (mine: String?, theirs: String?) {
        guard tried, kind == .match else { return (nil, nil) }
        func error(_ typed: String) -> String? { isUnread(typed) ? RoundFormState.notANumber(reading.locale) : nil }
        return (isTheirsAlone ? Self.yourScoreToo : error(match.mine), error(match.theirs))
    }

    /// Under Your score, when only theirs is typed.
    static let yourScoreToo = "Fill in your score too"

    /// Why a journal can't be saved yet, once a save was tried.
    public var wordsError: String { tried ? blocker : "" }

    /// "1h 06m", which the sheet prints large.
    public var sessionLength: String {
        let minutes = TimeEntryForm.spanMinutes(session.start, session.end)
        return minutes == 0 ? "0m" : DurationText.formatDurationPadded(Double(minutes * 60))
    }

    /// The same, with why a session past midnight counts where it does.
    public var sessionWords: String {
        sessionLength + (TimeEntryForm.crossesMidnight(session.start, session.end)
            ? " · past midnight, so it counts on the day it started" : "")
    }

    public var categories: [String] {
        TimeEntryForm.categoryOptions(words("categories"), current: session.category)
    }

    /// A pick-a-word journal's words, without its None.
    public var vocabulary: [String] { Journal.choiceOptions(words("vocabulary"), current: choice) }

    /// Which of a match's three questions this game asks. One with no result
    /// asks for it only when it keeps no score either.
    public var matchAsks: (result: Bool, opponent: Bool, scores: Bool) {
        guard let tracker else { return (false, false, false) }
        let scored = scoringKey != nil && !Units.isString(tracker.value["entryMode"], "cricket")
        return (GameModel.resultModeOf(tracker) != "none" || !scored, !Units.isString(tracker.value["format"], "solo"), scored)
    }

    /// The link a day's figure goes into Apple Health by: this device fills the
    /// tracker in and saves what is logged, so nothing typed is an entry of its
    /// own. nil for any other, and for a day already logged by hand.
    private var typedThrough: HealthLink? {
        guard let tracker, tracker.substrate == .number, refusal.isEmpty else { return nil }
        let device = reading.health[tracker.uri]
        guard HealthGate.takesInput(tracker, device: device) else { return nil }
        let isOwn = entries.contains { Units.isString($0.value["date"], date ?? "") && !jsTruthy($0.value["auto"]) }
        return isOwn ? nil : HealthGate.effectiveLink(record: tracker.tracker.health, device: device)?.link
    }

    /// The Note field's prompt; nil for a journal or a match, which have none,
    /// and for a figure that goes into Apple Health, which keeps none.
    public var notePlaceholder: String? {
        if typedThrough != nil { return nil }
        return switch kind {
        case .match, .note, .composer, .choice: nil
        case .session: "What was it?"
        case .amount, .form: "How did it go?"
        default: "Anything to add?"
        }
    }

    /// Who will see it, in one sentence; a `.space` one is drawn with
    /// `SpaceCopy.notEncrypted`. A figure that goes into Apple Health says so,
    /// and where the day's total is: "device" when it is only here.
    public var privacy: PrivacySentence? {
        if let link = typedThrough, let tracker {
            let copies = link.publish == true
            return PrivacySentence(kind: copies ? "off-profile" : "device", text: HealthWords.bothNote(
                HealthPresets.preset(of: link, trackerURI: tracker.uri, sport: nil), copies: copies, reading.word))
        }
        return tracker.map {
            TrackerPageLog.privacy(for: $0, what: kind == .match ? "match" : !isJournal ? "entry and its note"
                : photos.total > 0 ? "entry and its photos" : "entry")
        }
    }

    /// The photos' own line, for a journal; a new form row has one only
    /// offline or in a space, "" otherwise.
    public var photosLine: String {
        if isJournal { return photos.line(locked: inSpace, online: reading.online) }
        guard kind == .form, entry == nil else { return "" }
        if inSpace { return Journal.spacePhotos }
        return reading.online ? "" : "Photos need a connection. You can save this \(sport?.noun ?? "row") without them."
    }

    /// The toast for more photos than fit: "Up to 4 images a row."
    public var tooManyPhotos: String {
        "Up to \(Journal.limits.photos) images \(kind == .form ? "a \(sport?.noun ?? "row")" : "an entry")."
    }

    /// The primary: "Log 5.9 km", "Set to 6 glasses", "Log Good", "Save".
    public var label: String {
        guard let kind else { return "Log it" }
        let word = kind == .rating ? ratingChoices.first { $0.value == rating }?.label ?? "" : ""
        return TrackerPageLog.logLabel(kind, LogLabelArgs(
            value: amount, unit: plan?.unit ?? "", scale: plan?.scale ?? 0, plan: plan, word: word, yes: yes,
            seconds: sessionSeconds, edit: opening.edit || entry != nil, tracker: tracker
        ), locale: reading.locale, viewer: reading.viewer)
    }

    /// The primary is live: what is typed can be saved, or pressing it says
    /// why not.
    public var canSave: Bool {
        guard let kind, tracker != nil, refusal.isEmpty, date?.isEmpty == false, !busy else { return false }
        switch kind {
        case .rating: return rating != nil
        case .yesno: return yes != nil
        case .amount, .count: return amount.isFinite && (plan?.mode == .add ? amount > 0 : amount >= 0)
        case .note, .composer, .choice: return photos.total <= Journal.limits.photos
        case .form: return !movingProblem.isEmpty || !rowFields(openFields).isEmpty || !unheld.isEmpty
        case .match: return match.result != nil || !JSText.trim(match.mine).isEmpty || !JSText.trim(match.theirs).isEmpty
        case .session: return TimeEntryForm.timeLocked(editing: entry != nil, touched: session.touched) || sessionSeconds > 0
        case .steps: return true
        }
    }

    // MARK: - Saving

    /// The primary was pressed. What it gives back to write goes to the store
    /// (after its photos), then `saved` or `failed` hears how that went.
    public mutating func save() -> Start {
        tried = true
        guard canSave, let tracker, let kind, let date else { return .refused }
        if kind == .form {
            if !movingProblem.isEmpty { return .focus(.movingTime) }
            if !missing.isEmpty { return .refused }
        }
        if kind == .match, isUnread(match.mine) || isUnread(match.theirs) || isTheirsAlone { return .refused }
        if !blocker.isEmpty { return .focus(.words) }
        error = ""
        guard let write = write(tracker, kind, date) else {
            error = Self.notSaved
            return .refused
        }
        busy = true
        saying = said(tracker, kind, date)
        return .write(write)
    }

    /// The store answered: what to toast as the sheet closes; nil when it
    /// refused (it says why itself), so the sheet stays.
    public mutating func saved(_ ok: Bool) -> String? {
        busy = false
        // An edited session closes whatever the store said, as the web does.
        guard ok || (kind == .session && entry != nil) else { return nil }
        photos.clear()
        return saying
    }

    /// The write threw (photos with no connection): its reason stays on the
    /// sheet.
    public mutating func failed(_ message: String? = nil) {
        busy = false
        error = (message ?? "").isEmpty ? Self.notSaved : message!
    }

    private static let notSaved = "That did not save. Try again."

    private func write(_ t: TrackerRef, _ kind: LogKind, _ date: String) -> Write? {
        switch kind {
        case .amount, .count: return plan.flatMap { number(t, $0, date, amount) }
        case .rating: return rating.flatMap { number(t, AmountPlan(mode: .set, existing: existing), date, $0) }
        case .yesno: return yes.flatMap { number(t, AmountPlan(mode: .set, existing: existing), date, $0 ? 1 : 0) }
        case .note, .composer, .choice:
            let word = kind == .choice ? choice : nil
            return entry.map { .editEntry($0, text: text, title: entryTitle, choice: word) }
                ?? .addEntry(text: text, title: entryTitle, choice: word, date: date)
        case .form:
            let row = rowFields(fields)
            if let entry { return .editRow(entry, row, note: note) }
            return .addRow(RowLocks.withoutLocked(row.map { .object($0.raw) }, locks).compactMap(FieldValue.init(json:)),
                           date: date, note: note)
        case .session:
            let times = TimeEntryForm(cal: reading.cal).sessionTimes(date: date, startMin: session.start, endMin: session.end)
            if let entry {
                if TimeEntryForm.timeLocked(editing: true, touched: session.touched) {
                    return .editSession(entry, times: nil, category: session.category, note: note)
                }
                return times.map { .editSession(entry, times: $0, category: session.category, note: note) }
            }
            return times.map {
                .addSession($0, category: session.category.isEmpty ? nil : session.category, note: note.isEmpty ? nil : note)
            }
        case .match: return matchWrite(t, date)
        case .steps: return nil
        }
    }

    /// An emptied note clears the day's only when the field showed it
    /// (History's Edit).
    private func number(_ t: TrackerRef, _ plan: AmountPlan, _ date: String, _ real: Double) -> Write? {
        TrackerPageLog.numberWrite(t, plan, date: date, real: real, note: note, seededNote: opening.edit,
                                   viewer: reading.viewer).map(Write.number)
    }

    /// A past match: its result, and the two totals as one round. nil for a
    /// score no record can hold.
    private func matchWrite(_ t: TrackerRef, _ date: String) -> Write? {
        var rounds: [GameRound] = []
        if let key = scoringKey, !JSText.trim(match.mine).isEmpty {
            func score(_ typed: String) -> [FieldValue]? {
                storedScore(typed).map { [FieldValue(raw: ["key": .string(key), "value": .int($0)])] }
            }
            guard let mine = score(match.mine) else { return nil }
            var round = GameRound()
            round.fields = mine
            if !JSText.trim(match.theirs).isEmpty {
                guard let theirs = score(match.theirs) else { return nil }
                round.oppFields = theirs
            }
            rounds.append(round)
        }
        return .addMatch(rounds, opponent: match.opponent, result: match.result, date: date)
    }

    /// A typed score as its column stores it; nil for one that isn't a number,
    /// or that no record can hold.
    private func storedScore(_ typed: String) -> Int? {
        let column = (tracker?.value["roundFields"]?.arrayValue ?? []).compactMap(\.objectValue)
            .first { Units.isString($0["key"], scoringKey ?? "") }
        let scale = column.map { Scale.clamp($0["scale"]) } ?? 0
        let n = typedNumber(typed, locale: reading.locale, places: scale)
        guard !n.isNaN, let stored = toStored(n, scale: scale), stored.magnitude < 1 << 53 else { return nil }
        return stored
    }

    private func isUnread(_ typed: String) -> Bool {
        scoringKey != nil && !JSText.trim(typed).isEmpty && storedScore(typed) == nil
    }

    /// Their score with none of yours, which is no round: it was left out
    /// without a word.
    private var isTheirsAlone: Bool {
        scoringKey != nil && JSText.trim(match.mine).isEmpty && !JSText.trim(match.theirs).isEmpty
    }

    /// The toast once it is saved: "Logged 5.9 km of Run".
    private func said(_ t: TrackerRef, _ kind: LogKind, _ date: String) -> String {
        let name = t.nameWord(or: "Tracker")
        func figure(_ verbs: String...) -> String {
            verbs.first { label == $0 || label.hasPrefix("\($0) ") }.map { String(label.dropFirst($0.count + 1)) } ?? label
        }
        /// "Logged 5.9 km of Run"; "Logged Mood" for a rating kept from
        /// outside the tracker's range, which has no word.
        func number(_ figure: String, _ joint: String) -> String {
            figure.isEmpty ? "\(verb) \(name)" : "\(verb) \(figure) \(joint) \(name)"
        }
        let verb = opening.edit ? "Saved" : "Logged"
        let when = JSText.utf8Equal(date, today) ? "" : ", \(TrackerPageLog.longDay(date, cal: reading.cal, locale: reading.locale))"
        return switch kind {
        case .amount, .count: "\(number(figure("Log", "Save", "Set to"), "of"))\(when)"
        case .rating: "\(number(figure("Log", "Save"), "for"))\(when)"
        case .yesno: "\(name) \(yes == true ? "done" : "logged as not done")\(when)"
        case .note, .composer, .choice, .steps: Journal.savedWords(name, edit: entry != nil)
        case .form:
            entry != nil ? "Saved the \(sport?.noun ?? "row")" : "Logged \(sport.map { "a \($0.noun)" } ?? name)"
        case .session: entry != nil ? "Saved the session" : "Logged \(figure("Log")) of \(name)"
        case .match: "Logged a match of \(name)"
        }
    }

    // MARK: - Keeping up

    private mutating func settle() {
        let r = reading
        picker = LogPicker(r)
        tracker = uri.flatMap { u in r.context.trackers.first { JSText.utf8Equal($0.uri, u) } }
        entries = tracker.flatMap { r.context.entriesByTracker[$0.uri] } ?? []
        entry = opening.rkey.flatMap { k in k.isEmpty ? nil : entries.first { JSText.utf8Equal($0.rkey, k) } }
        kind = tracker.flatMap(TrackerPageLog.logKind(of:))
        sport = kind == .form ? Workout.sportOf(tracker) : nil
        refusal = tracker.map { TrackerPageLog.refusal(for: $0, device: r.health[$0.uri]) } ?? ""
        last = kind == .form ? DatasetSchema.lastSession(entries) : LastSession(date: nil, rows: [])
        date = entry.map { Analytics.truthyString($0.value["date"]) } ?? editedDay
            ?? TrackerPageLog.logDate(for: day, picked: picked, now: r.now, cal: r.cal)
        photos.show(isJournal ? entry : nil)
        settleWords()
        settlePlan()
        let wasLocked = RowLocks.lockedKeys(locks)
        locks = kind != .form ? .empty : FieldPrivacy.privateInputLocks(
            tracker, writable: r.writable, loaded: r.context.partsState.read || entry?.part != nil, row: entry)

        let seed = tracker == nil ? nil : [uri, date, opening.rkey]
        if seed != filled {
            filled = seed
            if seed != nil {
                fill()
                noteUntyped()
            }
        }
        let hasTyped = isTyped
        let was = held
        held = (r.viewer.system, plan)
        if tracker != nil, was.system != held.system { moveUnits(from: was) }
        if kind == .form, !wasLocked.isEmpty || !RowLocks.lockedKeys(locks).isEmpty { settleLocks(wasLocked) }
        if !hasTyped { noteUntyped() }
    }

    /// The day History's Edit was opened for.
    private var editedDay: String? {
        opening.edit ? opening.date.flatMap { LocalDay.isValid($0) ? $0 : nil } : nil
    }

    // MARK: - What is typed

    private struct Typed: Sendable, Equatable {
        var amount = 0.0
        var rating: Double?
        var yes: Bool?
        var note = "", text = "", title = "", choice = ""
        var draft: RowDraft = [:]
        var session = Session()
        var match = Match()
        var hasPhotos = false
    }

    private var typed: Typed {
        Typed(amount: amount, rating: rating, yes: yes, note: note, text: text, title: entryTitle, choice: choice,
              draft: draft, session: session, match: match, hasPhotos: !photos.drafts.isEmpty)
    }

    /// Something in the sheet is the person's own.
    private var isTyped: Bool { typed != untyped }

    /// The inputs as they are have nothing typed in them. `fill` leaves a new
    /// journal entry, a match and the photos as they were, from one day picked
    /// to the next, so those start empty whatever is in them.
    private mutating func noteUntyped() {
        untyped = typed
        if entry == nil { (untyped.text, untyped.title, untyped.choice) = ("", "", "") }
        untyped.match = Match()
        untyped.hasPhotos = false
    }

    private mutating func settleWords() {
        guard let tracker else {
            title = "Log something"
            detail = face == .picker ? picker.detail : ""
            return
        }
        let head = TrackerPageLog.sheetHeading(tracker, entries, now: reading.now, edit: opening.edit || entry != nil,
                                               cal: reading.cal, locale: reading.locale, context: reading.context,
                                               viewer: reading.viewer)
        (title, detail) = (head.title, head.description)
    }

    private mutating func settlePlan() {
        plan = nil
        existing = nil
        guard let tracker else { return }
        if kind == .amount || kind == .count {
            plan = TrackerPageLog.amountPlan(tracker, entries, date: date ?? today, now: reading.now, edit: opening.edit,
                                             cal: reading.cal, locale: reading.locale, viewer: reading.viewer)
        }
        guard kind == .rating || kind == .yesno, let date,
              let stored = entries.last(where: { Units.isString($0.value["date"], date) })?.value["value"],
              !Units.isNullish(stored) else { return }
        existing = fromStored(Analytics.numberOr0(stored), scale: Scale.clamp(tracker.value["scale"]))
    }

    /// The inputs for this tracker, day and entry: what the day or the entry
    /// holds, else where the kind starts.
    private mutating func fill() {
        guard let tracker, let kind else { return }
        held = (reading.viewer.system, plan)
        error = ""
        tried = false
        if let plan { amount = plan.initial }
        switch kind {
        case .amount, .count, .rating, .yesno:
            if kind == .rating { rating = existing }
            if kind == .yesno { yes = existing.map { $0 >= 1 } }
            let noted = opening.edit ? date.flatMap { d in entries.first { Units.isString($0.value["date"], d) } } : nil
            note = noted.map { Connections.text($0.value["note"]) } ?? ""
        case .note, .composer, .choice:
            guard let entry else { return }
            text = Connections.text(entry.value["note"])
            entryTitle = Connections.text(entry.value["title"])
            choice = Connections.text(entry.value["choice"])
        case .form:
            draft = storedDraft
            draftSeed = entry
            note = Connections.text(entry?.value["note"])
        case .session:
            let seed = TimeEntryForm(cal: reading.cal).seed(entry: entry, today: date ?? today, now: reading.now)
            let first = entry == nil ? Connections.text(tracker.value["categories"]?.arrayValue?.first) : ""
            session = Session(start: seed.startMin, end: seed.endMin, category: seed.category.isEmpty ? first : seed.category)
            note = seed.note
        case .match, .steps: break
        }
    }

    /// The reader's units changed under the sheet.
    private mutating func moveUnits(from was: (system: UnitSystem, plan: AmountPlan?)) {
        guard let tracker else { return }
        if kind == .amount {
            amount = Self.amountInSystem(tracker, amount, was.plan, from: was.system, to: reading.viewer)
        } else if kind == .form {
            draft = Self.draftInSystem(tracker, fields, draft, seed: draftSeed, from: was.system, reading: schema)
        }
    }

    /// The locks, or the row they hold, changed.
    private mutating func settleLocks(_ was: [String]) {
        draft = RowLocks.heldDraft(draft, from: storedDraft, locks, keys: was)
        let opened = was.filter { locks[$0] == nil }
        if entry != nil, !opened.isEmpty { draftSeed = RowLocks.seedWith(draftSeed, row: entry, keys: opened) }
    }

    // MARK: - Reading what is typed

    private static let journals: Set<LogKind?> = [.note, .composer, .choice]

    private var today: String { reading.cal.dayKey(reading.now) }
    private var fields: [FieldDef] { (tracker?.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:)) }
    private var openFields: [FieldDef] { RowLocks.unlockedDefs(fields, locks) }

    private var schema: DatasetSchema {
        DatasetSchema(cal: reading.cal, locale: reading.locale,
                      words: DateWords(locale: reading.locale, cal: reading.cal), viewer: reading.viewer)
    }

    /// The row being edited as it is typed; an empty one for a new row.
    private var storedDraft: RowDraft {
        entry == nil ? DatasetSchema.blankDraft(fields) : schema.rowToDraft(fields, entry: entry, tracker: tracker)
    }

    private func rowFields(_ defs: [FieldDef]) -> [FieldValue] {
        schema.draftToFields(defs, draft: draft, tracker: tracker, seed: draftSeed)
    }

    private var missing: [MissingField] {
        kind == .form ? schema.missingRequired(openFields, draft: draft, tracker: tracker, seed: draftSeed) : []
    }

    /// Figures that don't read, or are too large to keep: pressing the primary
    /// names them.
    private var unheld: [MissingField] {
        kind == .form ? schema.unheldFigures(openFields, draft: draft, tracker: tracker, seed: draftSeed) : []
    }

    private var movingProblem: String {
        sport == nil ? "" : DatasetSchema.movingError(openFields, draft: draft, tracker: tracker, locale: reading.locale)
    }

    private var blocker: String {
        isJournal ? Journal.composerBlocker(kind: kind?.rawValue ?? "", text: text, choice: choice) : ""
    }

    private var sessionSeconds: Int { TimeEntryForm.spanMinutes(session.start, session.end) * 60 }

    private var scoringKey: String? { Analytics.truthyString(tracker?.value["scoring"]?.objectValue?["key"]) }

    private func words(_ key: String) -> [String] { (tracker?.value[key]?.arrayValue ?? []).compactMap(\.stringValue) }
}

// MARK: - The sheet's private helpers

extension LogSheetState {
    /// `repeatWords(defs, last, today, sport)`: the form is filled from the
    /// last session's first row, so a session of several rows names it: by its
    /// first text column, else as the first of them.
    static func repeatWords(_ defs: [FieldDef], _ last: LastSession, today: String, sport: Workout.Sport? = nil,
                            cal: JSCalendar, locale: Locale) -> String {
        let day = Dates(cal: cal, words: DateWords(locale: locale, cal: cal)).weekdayName(last.date ?? today)
        guard last.rows.count > 1 else { return "Same as \(day)" }
        let namer = DatasetSchema.namingField(defs)?.raw["key"]
        let cell = namer.flatMap { key in
            (last.rows[0].value["fields"]?.arrayValue ?? []).compactMap(\.objectValue).first { $0["key"] == key }
        }
        let name = JSText.trim(Connections.text(jsTruthy(cell?["text"]) ? cell?["text"] : cell?["choice"]))
        return "Same as \(day)’s \(name.isEmpty ? "first \(sport?.noun ?? "row")" : name)"
    }

    /// `seedsOf(plan)`: the figures a plan offered, each with its stored
    /// integer. Under a goal that sums, the day's own figure isn't one.
    private static func seeds(_ plan: AmountPlan?) -> [FigureSeed] {
        guard let plan else { return [] }
        var offered = [(plan.initial, plan.initialStored)] + plan.picks.map { ($0.value, $0.stored) }
        if plan.mode == .set, let existing = plan.existing { offered.append((existing, plan.existingStored)) }
        return offered.compactMap { shown, stored in
            stored.map { FigureSeed(stored: .int($0), display: .double(shown)) }
        }
    }

    /// `amountInSystem(tracker, amount, oldPlan, from, to)`: a held measured
    /// amount in the reader's new units. A figure still as it was offered goes
    /// through its exact stored integer; one being added is a difference from
    /// zero, so an affine unit (°F) moves a true step.
    static func amountInSystem(_ t: TrackerRef, _ amount: Double, _ was: AmountPlan?, from: UnitSystem,
                               to viewer: UnitsViewer) -> Double {
        let holder = FigureHolder(t), old = FigureOpts(system: from)
        guard Figures.isMeasured(holder), amount.isFinite else { return amount }
        func shown(_ stored: Int) -> Double { Figures.storedToDisplayNumber(holder, Double(stored), viewer: viewer) ?? 0 }
        func read(_ display: Double) -> Double { jsNumber(string: FigureHelpers.inputText(holder, display, viewer: viewer)) }
        let offered = seeds(was)
        if was?.mode == .add {
            let typed = FigureHelpers.inputText(holder, amount, old, viewer: viewer)
            let hit = offered.first { FigureHelpers.inputText(holder, $0.display, old, viewer: viewer) == typed }
            guard let stored = hit?.stored.flatMap({ JSONValue.safeInt(jsNumber($0)) })
                ?? FigureHelpers.storedDelta(holder, amount, old, viewer: viewer) else { return amount }
            return read(shown(stored) - shown(0))
        }
        guard let stored = FigureHelpers.typedToStored(holder, amount, seeds: offered, old, viewer: viewer) else { return amount }
        return read(shown(stored))
    }

    /// `draftInSystem(tracker, defs, draft, seed, from, to)`: a form's measured
    /// cells in the reader's new units, each left as it was filled going
    /// through the stored figure it came from.
    static func draftInSystem(_ t: TrackerRef, _ defs: [FieldDef], _ draft: RowDraft, seed: EntryRef?, from: UnitSystem,
                              reading schema: DatasetSchema) -> RowDraft {
        let holder = FigureHolder(t), viewer = schema.viewer
        let cells = (seed?.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        var next = draft
        for f in defs {
            let key = DatasetSchema.keyText(f)
            let opts = FigureOpts(field: .column(key)), old = FigureOpts(field: .column(key), system: from)
            guard Figures.isMeasured(holder, opts), case .text(let typed)? = draft[key],
                  let n = schema.typedFigure(t, f, .string(typed), system: from) else { continue }
            let filledFrom = cells.first { Units.isString($0["key"], key) }?["value"].flatMap { Units.isNullish($0) ? nil : $0 }
            guard let stored = FigureHelpers.typedToStored(holder, n,
                                                           seeds: [filledFrom.map { FigureSeed(stored: .double(jsNumber($0))) }],
                                                           old, viewer: viewer) else { continue }
            let shown = Figures.storedToDisplayNumber(holder, Double(stored), opts, viewer: viewer)
            next[key] = .text(FigureHelpers.inputText(holder, shown.map(JSONValue.double), opts, viewer: viewer))
        }
        return next
    }
}
