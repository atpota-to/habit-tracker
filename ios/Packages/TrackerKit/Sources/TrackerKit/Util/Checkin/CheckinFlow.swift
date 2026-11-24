import Foundation

// utils/checkinFlow.js (04 §1.2, §2.2, §3.11): the check-in flow and its
// summary. `CheckinModel` owns the model (occurrences, the queue, Later, the
// catch-up, streaks); this turns a tracker, its entries and an occurrence
// into what one card and one summary row say and do: which card a tracker
// gets, its question and its real no, its quick picks and where an amount
// starts, the week beside it, an answer in words, every card of an
// occurrence in order, and which occurrence opening a check-in goes to.
//
// Pure: every moment is an argument. The words that name a day are in
// `locale` and in the model's zone; the rest are English, as the web's are.
//
// How a record is read, as the JS reads it:
// - a tracker's scale is `TrackerValue.effectiveScale` (00 C-52): the JS
//   hands the raw `scale` to `fromStored`, `toFixed` and `Math.min`, which
//   agree on every whole number;
// - a goal, a preset and a rating are read off the raw record (`type`,
//   `aggregation`, `period` compared as strings, numbers through
//   `Number(x)`), so a value this app's lenses do not know is read as the
//   JS reads it;
// - a string the JS compares with `===` (a day, a URI, an rkey) is told
//   apart by its code units.
// Narrower than the JS, on purpose, and met in no record this app writes:
// - an entry's `date`, `startedAt`, `choice`, `note` and `title` are read
//   where they are strings (`note` and `title` also where they are truthy
//   values the JS would print); a `date` that is a number is no date here,
//   where some JS comparisons would let it through;
// - a dataset row's cells are read as `DatasetSchema` reads them: a field
//   or a cell whose `key` is not a string has none, so a field with no key
//   names no row (the JS matches a keyless cell to it);
// - a list the JS walks (`fields`, `presets`, `milestones`, `vocabulary`)
//   that is no list is an empty one, where the JS throws or reads its
//   `length`; a JS `fieldsKey` that walks an object among a row's values
//   in the record's key order is written here with its keys sorted;
// - `clockSession` takes a read occurrence: the JS falls back to the
//   fields of one it cannot read, which its one caller never hands it.
//
// A tracker that fills itself in (00 C-8: a connection, or an Apple Health
// link that reads) is never a card: `sequenceFor` and `resolveOccurrence`
// take this device's Health state for it, since a sensitive type's link is
// in no record.

/// The card a tracker is asked with (`CARD_KINDS`), in code words that
/// never reach the screen.
public enum CardKind: String, Sendable, CaseIterable {
    case rating, amount, count, yesno, note, choice, workout, time, game, project
}

/// One answer of a rating card: its value and its word (`Good`), or the
/// number when the tracker has no word for it.
public struct RatingOption: Sendable, Hashable {
    public var value: Int
    public var label: String

    public init(value: Int, label: String) {
        self.value = value
        self.label = label
    }
}

/// A quick pick under an amount or a count (`5 km`, `5.9 km` "reaches 20",
/// `8` "your goal").
public struct QuickPick: Sendable, Hashable {
    public var value: Double
    public var label: String
    public var sub: String?

    public init(value: Double, label: String, sub: String? = nil) {
        self.value = value
        self.label = label
        self.sub = sub
    }
}

/// The Monday-start week up to a card's day, as a chart's columns.
public struct WeekSeries: Sendable, Hashable {
    /// `M`, `T`, ..., the last `Today` (or its weekday's letter on another
    /// day's card).
    public var labels: [String]
    /// `Monday`, ..., `Today`, in the locale.
    public var longLabels: [String]
    /// Real numbers, nil for a day with nothing; a time tracker's in
    /// minutes.
    public var values: [Double?]
    public var todayIndex: Int
    public var todayEmpty: Bool
    /// The day before the card's day in words: `Yesterday`, or its weekday.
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

/// An answer in words: `strip` after "Mood: " on the undo strip, `value` on
/// a summary row or in the queue, `extra` the summary's dim words.
public struct AnswerReading: Sendable, Hashable {
    public var strip: String
    public var value: String
    public var extra: String?

    public init(strip: String, value: String, extra: String? = nil) {
        self.strip = strip
        self.value = value
        self.extra = extra
    }
}

/// Where a card stands, as `answerReading` reads it.
public enum AnswerStatus: String, Sendable {
    case answered, skipped, logged, later, ask
}

/// What `answerReading` reads an answer from.
public struct AnswerInput: Sendable {
    public var status: AnswerStatus
    /// What this occurrence wrote for the tracker (`occurrenceEntries`), or
    /// the day's entry.
    public var entries: [EntryRef]
    /// All of the tracker's entries: an amount's week is summed over them.
    public var allEntries: [EntryRef]
    /// The session before, for a workout (`lastSessionBefore`).
    public var previous: (date: String, rows: [EntryRef])?
    /// A clock is running on the card.
    public var running: Bool
    public var date: String?
    public var today: String?

    public init(status: AnswerStatus = .answered, entries: [EntryRef] = [], allEntries: [EntryRef] = [],
                previous: (date: String, rows: [EntryRef])? = nil, running: Bool = false, date: String? = nil,
                today: String? = nil) {
        self.status = status
        self.entries = entries
        self.allEntries = allEntries
        self.previous = previous
        self.running = running
        self.date = date
        self.today = today
    }
}

/// One card of an occurrence (`sequenceFor`).
public struct SequenceItem: Sendable, Hashable {
    public var uri: String
    public var tracker: TrackerRef
    public var status: QueueStatus
    /// Put off with Later.
    public var later: Bool

    public init(uri: String, tracker: TrackerRef, status: QueueStatus, later: Bool = false) {
        self.uri = uri
        self.tracker = tracker
        self.status = status
        self.later = later
    }
}

/// What opening a check-in does (`resolveOccurrence`).
public enum FlowAction: Sendable, Hashable {
    /// Carry on with this occurrence.
    case resume(rkey: String?, date: String, n: Int)
    /// Start occurrence `n` of `date` first.
    case start(date: String, n: Int)
    /// Today's is done and nothing is left: show it.
    case summary(rkey: String?, date: String)
    /// Nothing to ask. `next` is when the next occurrence is about; `logged`
    /// is true only where there is a slot to start and its trackers were
    /// all logged that day ("nothing to ask today").
    case none(next: Date?, logged: Bool)
}

/// The one privacy sentence of a summary. `kind` is `public` or
/// `off-profile`.
public struct PrivacySentence: Sendable, Hashable {
    public var kind: String
    public var text: String

    public init(kind: String, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// A streak with its rule printed (`24 days`, "Days you checked in. One rest
/// day a week is fine.").
public struct StreakWordsResult: Sendable, Hashable {
    public var value: String
    public var rule: String

    public init(value: String, rule: String) {
        self.value = value
        self.rule = rule
    }
}

/// A workout row as RepeatForm lists it.
public struct SessionRow: Sendable, Hashable, Identifiable {
    /// The entry's rkey, or `row-<i>`.
    public var id: String
    /// The naming field's text, or `Row <i + 1>`.
    public var name: String
    /// `5 × 5 · 80 kg`.
    public var detail: String
    public var entry: EntryRef

    public init(id: String, name: String, detail: String, entry: EntryRef) {
        self.id = id
        self.name = name
        self.detail = detail
        self.entry = entry
    }
}

/// One row of a workout answer changed in place: its entry and the new
/// cells.
public struct RowEdit: Sendable, Hashable {
    public var entry: EntryRef
    public var fields: [FieldValue]

    public init(entry: EntryRef, fields: [FieldValue]) {
        self.entry = entry
        self.fields = fields
    }
}

/// Changing a workout answer in place (`rowChanges`).
public struct RowChanges: Sendable, Hashable {
    /// Entries left as they are.
    public var keep: [EntryRef]
    public var edit: [RowEdit]
    /// New rows past the old ones.
    public var add: [[FieldValue]]
    /// Old entries past the new rows.
    public var remove: [EntryRef]

    public init(keep: [EntryRef] = [], edit: [RowEdit] = [], add: [[FieldValue]] = [], remove: [EntryRef] = []) {
        self.keep = keep
        self.edit = edit
        self.add = add
        self.remove = remove
    }
}

/// What `resolveOccurrence` reads besides the check-in and the moment: JS
/// `ctx = { device, records, trackers, entriesByTracker, laterFor,
/// pausedUntil, pauses }`.
public struct FlowContext: Sendable {
    /// This device's settings for the check-in.
    public var device: CheckinDevice?
    public var records: [OccurrenceRecord]
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The Later list of a check-in id on a day.
    public var laterFor: @Sendable (String, String) -> [String]
    /// The account-wide pause (the singleton's).
    public var pausedUntil: String?
    public var pauses: [PauseStretch]?

    public init(device: CheckinDevice? = nil, records: [OccurrenceRecord] = [], trackers: [TrackerRef] = [],
                entriesByTracker: [String: [EntryRef]] = [:], laterFor: @escaping @Sendable (String, String) -> [String] = { _, _ in [] },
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

/// checkinFlow.js in one time zone and locale.
public struct CheckinFlow: Sendable {
    public let model: CheckinModel
    /// Date words in the model's zone and `locale`.
    public let words: DateWords
    public let locale: Locale
    private let readings: Readings
    private let dataset: DatasetSchema

    public init(cal: JSCalendar, locale: Locale) {
        model = CheckinModel(cal: cal)
        words = DateWords(locale: locale, cal: cal)
        self.locale = locale
        readings = Readings(cal: cal, locale: locale, words: words)
        dataset = DatasetSchema(cal: cal, locale: locale)
    }

    /// APPENDING_KINDS: the kinds whose answer appends a fresh entry (D-19:
    /// the occurrence lists its URIs).
    public static let appendingKinds: [CardKind] = [.note, .choice, .workout, .time]

    // MARK: - What kind of card a tracker gets

    /// cardKindFor: a number by its input method (rating, toggle as yes/no,
    /// counter as a count, anything else an amount), a list as a choice
    /// only with words to pick from, a dataset as a workout, and the other
    /// substrates by name. An unknown substrate is an amount.
    public static func cardKind(_ t: TrackerRef) -> CardKind {
        switch t.substrate {
        case .number?:
            switch t.inputMethod {
            case .rating?: return .rating
            case .toggle?: return .yesno
            case .counter?: return .count
            default: return .amount
            }
        case .time?: return .time
        case .list?: return t.inputMethod == .choice && !vocabulary(t).isEmpty ? .choice : .note
        case .dataset?: return .workout
        case .game?: return .game
        case .project?: return .project
        case nil: return .amount
        }
    }

    /// vocabularyOf: a list tracker's words to pick from, trimmed, with no
    /// blanks or repeats, in their order.
    public static func vocabulary(_ t: TrackerRef) -> [String] {
        trimmedUnique(t.value["vocabulary"])
    }

    /// categoriesOf: a time tracker's categories, trimmed, with no blanks or
    /// repeats.
    public static func categories(_ t: TrackerRef) -> [String] {
        trimmedUnique(t.value["categories"])
    }

    /// `[...new Set(list.map((w) => String(w ?? '').trim()).filter(Boolean))]`.
    private static func trimmedUnique(_ value: JSONValue?) -> [String] {
        let words = (value?.arrayValue ?? []).map { item in
            item.isNull ? "" : JSText.trim(jsString(item))
        }
        return CheckinText.uniqueStrings(words)
    }

    /// ratingOptions: min to max, at most ten, each with its word or its
    /// number. `min` defaults to 1 and `max` to 5 (cut to whole numbers);
    /// a `max` not above `min` is `min + 4`.
    public static func ratingOptions(_ t: TrackerRef) -> [RatingOption] {
        ratingSteps(t).map { RatingOption(value: jsInt(saturating: $0.value), label: $0.label) }
    }

    /// The options with their values as the JS's doubles, which `ratingWord`
    /// compares.
    private static func ratingSteps(_ t: TrackerRef) -> [(value: Double, label: String)] {
        let r = t.value["rating"]?.objectValue ?? [:]
        let lo = jsNumber(r["min"])
        let hi = jsNumber(r["max"])
        let min = lo.isFinite ? lo.rounded(.towardZero) : 1
        var max = hi.isFinite ? hi.rounded(.towardZero) : 5
        if max <= min { max = min + 4 }
        let labels = r["labels"]?.arrayValue ?? []
        var out: [(value: Double, label: String)] = []
        var v = min
        while v <= max, out.count < 10 {
            let index = v - min
            let word = index >= 0 && index < Double(labels.count) ? jsTruthyText(labels[Int(index)]) : nil
            out.append((v, word ?? jsNumberString(v)))
            v += 1
        }
        return out
    }

    /// ratingWord: the word for a rating value (`Good`), or the number.
    public func ratingWord(_ t: TrackerRef, _ value: Double) -> String {
        let rounded = jsRound(value)
        if let option = Self.ratingSteps(t).first(where: { $0.value == rounded }) { return option.label }
        return JSFormat.formatNum(value, locale: locale)
    }

    /// isWorkout: a dataset that counts sets or reps (a field key that is
    /// `sets` or `reps`, any case).
    public static func isWorkout(_ t: TrackerRef) -> Bool {
        let keys = (t.value["fields"]?.arrayValue ?? []).map { field in
            JSText.lowercased(jsTruthyText(field.objectValue?["key"]) ?? "")
        }
        return keys.contains { JSText.utf8Equal($0, "sets") || JSText.utf8Equal($0, "reps") }
    }

    // MARK: - Words

    /// `String(t?.value?.name || '').trim() || 'This tracker'`.
    private static func nameOf(_ t: TrackerRef) -> String {
        let name = JSText.trim(jsTruthyText(t.value["name"]) ?? "")
        return name.isEmpty ? "This tracker" : name
    }

    /// `String(t?.value?.unit || '').trim()`.
    private static func unitOf(_ t: TrackerRef) -> String {
        JSText.trim(jsTruthyText(t.value["unit"]) ?? "")
    }

    /// checkinFlow.js#lower: a word that starts with a capital and then a
    /// small letter (ASCII) starts small; one with a second capital (`BJJ`)
    /// is kept. (`Garmin` becomes `garmin`.)
    static func lower(_ s: String) -> String {
        let units = Array(s.utf16)
        guard units.count >= 2, (0x41...0x5A).contains(units[0]), (0x61...0x7A).contains(units[1]) else { return s }
        return String(UnicodeScalar(UInt8(units[0] + 0x20))) + String(s.unicodeScalars.dropFirst())
    }

    /// `!day || day === 'today' ? 'today' : /^[a-z]/.test(day) ? day : `on ${day}``.
    private static func when(_ day: String?) -> String {
        guard let day, !day.isEmpty, !JSText.utf8Equal(day, "today") else { return "today" }
        if let first = day.utf16.first, (0x61...0x7A).contains(first) { return day }
        return "on \(day)"
    }

    /// questionFor: the card's question. The tracker's own `prompt` (D-1),
    /// with each word `today` in it (any case, a whole word) said as the
    /// card's day; else one worded from its name and kind. `day` is
    /// `dayWord(date, today)` for a card about another day.
    public static func question(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String {
        let kind = kind ?? cardKind(t)
        let when = when(day)
        let own = JSText.trim(jsTruthyText(t.value["prompt"]) ?? "")
        if !own.isEmpty { return JSText.utf8Equal(when, "today") ? own : replacingToday(own, with: when) }
        let name = nameOf(t)
        let unit = unitOf(t)
        switch kind {
        case .rating: return "How was \(lower(name)) \(when)?"
        case .amount, .count: return unit.isEmpty ? "\(name) \(when)?" : "How many \(unit) \(when)?"
        case .time: return "How long for \(lower(name)) \(when)?"
        case .note, .choice: return "Anything for \(lower(name)) \(when)?"
        case .project: return "Any progress on \(lower(name))?"
        default: return "\(name) \(when)?"
        }
    }

    /// `own.replace(/\btoday\b/gi, (w) => (w[0] === 'T' ? cap(when) : when))`:
    /// the regex is not Unicode-aware, so `\b` is an ASCII word edge and
    /// `i` folds ASCII letters only.
    private static func replacingToday(_ s: String, with when: String) -> String {
        let units = Array(s.utf16)
        let word: [UInt16] = Array("today".utf16)
        func isWordUnit(_ u: UInt16) -> Bool {
            (0x30...0x39).contains(u) || (0x41...0x5A).contains(u) || (0x61...0x7A).contains(u) || u == 0x5F
        }
        func lowered(_ u: UInt16) -> UInt16 { (0x41...0x5A).contains(u) ? u + 0x20 : u }
        var out: [UInt16] = []
        var i = 0
        while i < units.count {
            let end = i + word.count
            if end <= units.count, (0..<word.count).allSatisfy({ lowered(units[i + $0]) == word[$0] }),
               i == 0 || !isWordUnit(units[i - 1]), end == units.count || !isWordUnit(units[end]) {
                out.append(contentsOf: (units[i] == 0x54 ? TrackerPage.cap(when) : when).utf16)
                i = end
            } else {
                out.append(units[i])
                i += 1
            }
        }
        // Only ASCII units were replaced, so every surrogate pair is whole.
        return String(decoding: out, as: UTF16.self)
    }

    /// noLabelFor: the real no (spec §2.2, D-2, D-21), a skip that writes
    /// no entry: `No run today`, `No training today` for a workout,
    /// `No game today`, `Nothing today` for a note, a choice or a project.
    /// nil for a rating, a yes/no and a count, whose every answer is a
    /// value. The name is small for every kind (04 correction 4).
    public static func noLabel(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String? {
        let kind = kind ?? cardKind(t)
        let name = lower(nameOf(t))
        let when = when(day)
        switch kind {
        case .amount, .time: return "No \(name) \(when)"
        case .workout: return isWorkout(t) ? "No training \(when)" : "No \(name) \(when)"
        case .game: return "No game \(when)"
        case .note, .choice, .project: return "Nothing \(when)"
        case .rating, .yesno, .count: return nil
        }
    }

    /// takesNote: whether a card's foot offers Add a note (a note card's
    /// input is the note; a step or a game has nowhere to keep one).
    public static func takesNote(_ k: CardKind) -> Bool {
        k != .note && k != .project && k != .game
    }

    /// hintFor: the hint under the question. A phone says tap and a desktop
    /// pick (D2, DD2); a card about another day says which day it is logged
    /// for. An empty `dayLabel` is none.
    public static func hint(_ k: CardKind, desktop: Bool = false, dayLabel: String? = nil) -> String? {
        var hint: String?
        switch k {
        case .rating: hint = desktop ? "Pick one to log it and move on." : "Tap an answer to log it and move on."
        case .yesno: hint = desktop ? "Pick one to log it." : "Tap to log it."
        case .choice: hint = desktop ? "Pick one to log it." : "Tap one to log it."
        default: hint = nil
        }
        if let dayLabel, !dayLabel.isEmpty {
            return hint.map { "\($0) It\u{2019}s logged for \(dayLabel)." } ?? "It\u{2019}s logged for \(dayLabel)."
        }
        return hint
    }

    /// keysLine: the desktop keys line (DD2), only the keys that do
    /// something on this card.
    public static func keysLine(rating: Int = 0, note: Bool = true, reviewing: Bool = false, later: Bool = true) -> String {
        var parts: [String] = []
        if rating > 0 { parts.append("1 to \(Swift.min(rating, 9)) answers") }
        parts.append("\u{2190} goes back")
        if note { parts.append("N adds a note") }
        if later { parts.append(reviewing ? "L goes to the next" : "L saves it for later") }
        parts.append("Esc leaves")
        return "Keys: \(parts.joined(separator: ", ")). You can turn keys off in Settings."
    }

    /// footHintFor: the line under the card on a phone (D2b, D2c), or nil.
    public static func footHint(_ k: CardKind, _ t: TrackerRef, rows: Int = 0) -> String? {
        if k == .amount { return "Drag the number, or tap it to type" }
        if k == .workout, rows > 1 { return isWorkout(t) ? "Each lift is saved as its own row" : "Each row is saved on its own" }
        return nil
    }

    // MARK: - Days in words

    /// WEEKDAY_LETTERS, Monday first.
    static let weekdayLetters = ["M", "T", "W", "T", "F", "S", "S"]

    /// weekdayName: `Sunday` for a day key, in the locale; `""` for what is
    /// no day.
    public func weekdayName(_ day: String) -> String {
        model.parseDay(day).map { words.string($0, .weekdayLong) } ?? ""
    }

    /// longDate: `Sunday 18 October` (en-GB), the summary's date line.
    public func longDate(_ day: String) -> String {
        model.parseDay(day).map { words.string($0, .weekdayDayMonth) } ?? ""
    }

    /// dayWord: a day as a card says it beside `today`: `today`,
    /// `yesterday`, a weekday within the six days before, else a date
    /// (`12 October`, days ahead too). `""` unless both are days.
    public func dayWord(_ day: String?, today: String?) -> String {
        guard let day, let today, model.isDay(day), model.isDay(today), let start = model.parseDay(day) else { return "" }
        if JSText.utf8Equal(day, today) { return "today" }
        if let yesterday = model.addDays(today, -1), JSText.utf8Equal(day, yesterday) { return "yesterday" }
        if jsTextAfter(today, day), let weekAgo = model.addDays(today, -6), jsTextAtLeast(day, weekAgo) { return weekdayName(day) }
        return words.string(start, .dayMonthLong)
    }

    /// sameAsTitle: `Same as Thursday?` (D2c), `Same as earlier today?`, or
    /// `Same as last time?` with no day.
    public func sameAsTitle(_ day: String?, today: String?) -> String {
        let w = dayWord(day, today: today)
        if w.isEmpty { return "Same as last time?" }
        return w == "today" ? "Same as earlier today?" : "Same as \(w)?"
    }

    /// queueTitle: the desktop queue's heading (DD2): `Last night` for
    /// yesterday's occurrence and `Then` for an older one; else by the hour
    /// of `now` (20 without one): `This morning` before 12, `This
    /// afternoon` before 17, `Tonight`.
    public func queueTitle(_ day: String?, today: String?, now: Date?) -> String {
        if let day, let today, model.isDay(day), model.isDay(today), !JSText.utf8Equal(day, today) {
            let yesterday = model.addDays(today, -1).map { JSText.utf8Equal(day, $0) } ?? false
            return yesterday ? "Last night" : "Then"
        }
        let h = now.map { model.cal.parts(of: $0).hour } ?? 20
        if h < 12 { return "This morning" }
        if h < 17 { return "This afternoon" }
        return "Tonight"
    }

    // MARK: - Entries

    /// `uri.slice(uri.lastIndexOf('/') + 1)`.
    private static func rkeyOfURI(_ uri: String) -> String {
        let bytes = uri.utf8
        guard let slash = bytes.lastIndex(of: UInt8(ascii: "/")) else { return uri }
        return String(decoding: bytes[bytes.index(after: slash)...], as: UTF8.self)
    }

    /// An entry's `date`, where it is a string.
    private static func dateOf(_ e: EntryRef?) -> String? {
        e?.value["date"]?.stringValue
    }

    private static func isOn(_ e: EntryRef, _ date: String) -> Bool {
        dateOf(e).map { JSText.utf8Equal($0, date) } ?? false
    }

    /// dayEntry: a number tracker's entry on a day, the first with that
    /// `date`.
    public static func dayEntry(_ e: [EntryRef], date: String) -> EntryRef? {
        e.first { isOn($0, date) }
    }

    /// occurrenceEntries: what an occurrence wrote for a tracker (D-19),
    /// oldest first. A number tracker's is its entry on the occurrence's
    /// day; an appending one's are the entries whose rkeys the occurrence
    /// lists. A time card answered with the clock that lists none yet is
    /// the session `clockSession` finds.
    public func occurrenceEntries(_ o: OccurrenceRecord?, tracker: TrackerRef?, entries: [EntryRef]) -> [EntryRef] {
        guard let occ = model.readOccurrence(o), let tracker else { return [] }
        if tracker.substrate.usesDayRkey { return Self.dayEntry(entries, date: occ.date).map { [$0] } ?? [] }
        let rkeys = occ.entries.map(Self.rkeyOfURI).filter { !$0.isEmpty }
        let listed = entries.filter { !$0.rkey.isEmpty && CheckinText.contains(rkeys, $0.rkey) }
        if !listed.isEmpty || tracker.substrate != .time || !CheckinText.contains(occ.answered, tracker.uri) { return listed }
        return clockSession(occ, entries: entries).map { [$0] } ?? []
    }

    /// clockSessionFor: a clock answer's session until it is linked: the
    /// earliest entry of that day, not already listed, that started no more
    /// than a minute before the occurrence did. nil when the occurrence has
    /// no start time.
    public func clockSession(_ o: ReadOccurrence, entries: [EntryRef]) -> EntryRef? {
        guard let from = model.time(o.startedAt) else { return nil }
        let rkeys = o.entries.map(Self.rkeyOfURI).filter { !$0.isEmpty }
        var best: (entry: EntryRef, at: Double)?
        for e in entries {
            guard !e.rkey.isEmpty, !CheckinText.contains(rkeys, e.rkey), Self.isOn(e, o.date),
                  let at = model.time(e.value["startedAt"]?.stringValue), at >= from - 60_000
            else { continue }
            if best.map({ at < $0.at }) ?? true { best = (e, at) }
        }
        return best?.entry
    }

    /// clockOnCard: is the running clock this card's: that tracker's,
    /// started on the card's day? A session belongs to the day it started,
    /// so a clock started this morning cannot answer last night's card.
    public func clockOnCard(_ running: RunningClock?, uri: String?, date: String?) -> Bool {
        guard let running, let uri, !uri.isEmpty, JSText.utf8Equal(running.trackerUri, uri), let date, model.isDay(date),
              let at = model.time(running.startedAt)
        else { return false }
        return JSText.utf8Equal(model.dayKey(JSTime.date(ms: at)), date)
    }

    /// gameSessionOn: the newest match played on `date` (the last in the
    /// list), leaving out the rkeys in `exclude`.
    public static func gameSessionOn(_ e: [EntryRef]?, date: String, exclude: [String] = []) -> EntryRef? {
        (e ?? []).last { !$0.rkey.isEmpty && isOn($0, date) && !CheckinText.contains(exclude, $0.rkey) }
    }

    /// claimedOn: the entry rkeys the other occurrences of a check-in on
    /// `date` list (D-19), leaving out the occurrence stored as `except`.
    public func claimedOn(_ records: [OccurrenceRecord], checkinId: String, date: String, except: String? = nil) -> [String] {
        var out: [String] = []
        for r in records {
            guard let o = model.readOccurrence(r), JSText.utf8Equal(o.checkin, checkinId), JSText.utf8Equal(o.date, date) else { continue }
            if let except, let rkey = r.rkey, JSText.utf8Equal(rkey, except) { continue }
            out.append(contentsOf: o.entries.map(Self.rkeyOfURI))
        }
        return out
    }

    /// sessionTimesFor: when a duration typed on a card took place. On
    /// today's card it ends at `now`; on another day's it ends when that
    /// occurrence started (`startedAt`) if it started that day, else at
    /// 21:00. It never starts before the day does. nil for no seconds (the
    /// count is `Math.round`ed) and for what is no day.
    public func sessionTimes(date: String, seconds: Double, now: Date, startedAt: String? = nil) -> (startedAt: Date, endedAt: Date)? {
        let secs = Swift.max(0, jsRound(jsNumberOrZero(seconds)))
        guard secs != 0, let day = model.parseDay(date) else { return nil }
        let began = model.time(startedAt).map(JSTime.date(ms:))
        let anchor: Date
        if JSText.utf8Equal(date, model.dayKey(now)) {
            anchor = now
        } else if let began, JSText.utf8Equal(model.dayKey(began), date) {
            anchor = began
        } else {
            guard let nine = model.atClock(date, "21:00") else { return nil }
            anchor = nine
        }
        let start = Swift.max(JSTime.ms(day), JSTime.ms(anchor) - secs * 1000)
        return (JSTime.date(ms: start), JSTime.date(ms: start + secs * 1000))
    }

    /// realValue: an entry's real (unscaled) value, nil when it holds no
    /// number.
    public static func realValue(_ t: TrackerRef?, _ e: EntryRef?) -> Double? {
        guard let e else { return nil }
        let v = jsNumber(e.value["value"])
        return v.isFinite ? fromStored(v, scale: scaleOf(t)) : nil
    }

    // MARK: - Amounts and counts

    /// `t?.value?.scale || 0`, through `effectiveScale` (00 C-52).
    private static func scaleOf(_ t: TrackerRef?) -> Int {
        t?.tracker.effectiveScale ?? 0
    }

    /// `Number(Number(n).toFixed(scale))`: `n` at the tracker's precision.
    private static func round(_ n: Double, _ scale: Int) -> Double {
        jsStringToNumber(jsToFixed(n, Scale.clamp(scale)))
    }

    /// stepFor: the step an amount moves by, one unit at the tracker's
    /// precision (scale 1 is 0.1).
    public static func step(_ t: TrackerRef) -> Double {
        let scale = scaleOf(t)
        return round(1 / Scale.pow10[scale], scale)
    }

    /// The tracker's raw goal object.
    private static func goalOf(_ t: TrackerRef) -> JSONObject? {
        t.value["goal"]?.objectValue
    }

    private static func isText(_ value: JSONValue?, _ text: String) -> Bool {
        value?.stringValue.map { JSText.utf8Equal($0, text) } ?? false
    }

    /// `x == null`: missing or `null`.
    private static func isAbsent(_ value: JSONValue?) -> Bool {
        value?.isNull ?? true
    }

    /// weeklySumGoal: a reach goal that sums over the current week (D2b's
    /// "14.1 of 20 km this week"): its target in real units, else nil. The
    /// week is its `period`, or with no period a weekly cadence.
    public static func weeklySumGoal(_ t: TrackerRef) -> Double? {
        guard let g = goalOf(t), isText(g["type"], "reach"), isText(g["aggregation"], "sum"), !isAbsent(g["targetValue"]) else { return nil }
        let cadence = g["cadence"]?.objectValue?["frequency"]
        guard isText(g["period"], "week") || (!jsTruthy(g["period"]) && isText(cadence, "weekly")) else { return nil }
        return fromStored(jsNumberOrZero(g["targetValue"]), scale: scaleOf(t))
    }

    /// dailyTarget: a day's own target (a counter's "8 a day", a `latest`
    /// reach) in real units, else nil: a reach goal with a target that is
    /// not a weekly sum and not a mean.
    public static func dailyTarget(_ t: TrackerRef) -> Double? {
        guard let g = goalOf(t), isText(g["type"], "reach"), !isAbsent(g["targetValue"]) else { return nil }
        let weekly = isText(g["period"], "week") || isText(g["cadence"]?.objectValue?["frequency"], "weekly")
        if isText(g["aggregation"], "sum"), weekly { return nil }
        if isText(g["aggregation"], "mean") { return nil }
        return fromStored(jsNumberOrZero(g["targetValue"]), scale: scaleOf(t))
    }

    /// weekSum: the real sum of the Monday-start week holding `date`, up to
    /// it, leaving out `excludeDate`. 0 when `date` is no day. Summed in
    /// the list's order, as the JS adds.
    public func weekSum(_ t: TrackerRef, _ e: [EntryRef], date: String, excludeDate: String? = nil) -> Double {
        guard let from = model.weekStart(date) else { return 0 }
        let scale = Self.scaleOf(t)
        var n = 0.0
        for entry in e {
            guard let d = Self.dateOf(entry), !d.isEmpty, jsTextAtLeast(d, from), !jsTextAfter(d, date) else { continue }
            if let excludeDate, JSText.utf8Equal(d, excludeDate) { continue }
            let v = jsNumber(entry.value["value"])
            if v.isFinite { n += fromStored(v, scale: scale) }
        }
        return n
    }

    /// The presets that set a value (`op` not `add`, a `value` that is a
    /// number), each with its real value at the tracker's precision and its
    /// label (`5 km`), or the figure when it has none.
    private func presetPicks(_ t: TrackerRef, unit: String?) -> [QuickPick] {
        let scale = Self.scaleOf(t)
        return (t.value["presets"]?.arrayValue ?? []).compactMap { item -> QuickPick? in
            guard jsTruthy(item), !Self.isText(item.objectValue?["op"], "add") else { return nil }
            let stored = jsNumber(item.objectValue?["value"])
            guard stored.isFinite else { return nil }
            let real = fromStored(stored, scale: scale)
            let figure = readings.fmtReal(real, scale: scale)
            let label = jsTruthyText(item.objectValue?["label"]) ?? (unit.map { TrackerPage.withUnit(figure, $0) } ?? figure)
            return QuickPick(value: Self.round(real, scale), label: label)
        }
    }

    /// amountPicks: an amount card's quick picks (D2b), at most three in
    /// order of value: the presets that set a value above 0 (one per value),
    /// and the amount that reaches a weekly sum goal from what the week
    /// holds without this day (`5.9 km` "reaches 20"; a preset of that value
    /// takes the sub). With more than three, the reaching pick and those
    /// nearest it.
    public func amountPicks(_ t: TrackerRef, _ e: [EntryRef], date: String) -> [QuickPick] {
        let scale = Self.scaleOf(t)
        let unit = Self.unitOf(t)
        var picks: [QuickPick] = []
        for p in presetPicks(t, unit: unit) where p.value > 0 && !picks.contains(where: { $0.value == p.value }) {
            picks.append(p)
        }
        if let target = Self.weeklySumGoal(t) {
            let left = Self.round(target - weekSum(t, e, date: date, excludeDate: date), scale)
            if left > 0 {
                let sub = "reaches \(readings.fmtShort(target, scale: scale))"
                if let same = picks.firstIndex(where: { $0.value == left }) {
                    picks[same].sub = sub
                } else {
                    picks.append(QuickPick(value: left, label: TrackerPage.withUnit(readings.fmtReal(left, scale: scale), unit), sub: sub))
                }
            }
        }
        picks = picks.stableSorted { $0.value < $1.value }
        if picks.count <= 3 { return picks }
        guard let reach = picks.firstIndex(where: { $0.sub != nil }) else { return Array(picks.prefix(3)) }
        let start = Swift.max(0, Swift.min(picks.count - 3, reach - 1))
        return Array(picks[start..<(start + 3)])
    }

    /// countPicks: a count card's quick picks, at most three in order of
    /// value: its presets and the day's target (`8` "your goal"). With no
    /// presets, a step either side of the target too (6, 8, 10).
    public func countPicks(_ t: TrackerRef) -> [QuickPick] {
        let scale = Self.scaleOf(t)
        var picks = presetPicks(t, unit: nil)
        if let target = Self.dailyTarget(t), target > 0 {
            let sub = "your goal"
            if let same = picks.firstIndex(where: { $0.value == target }) {
                picks[same].sub = sub
            } else {
                picks.append(QuickPick(value: target, label: readings.fmtShort(target, scale: scale), sub: sub))
            }
            if picks.count == 1 {
                let entryStep = jsNumber(t.value["entry"]?.objectValue?["step"])
                let step = entryStep > 0 ? entryStep : 1
                let gap = Swift.max(step, jsRound(target / 4 / step) * step)
                if target - gap > 0 {
                    picks.append(QuickPick(value: Self.round(target - gap, scale), label: readings.fmtShort(target - gap, scale: scale)))
                }
                picks.append(QuickPick(value: Self.round(target + gap, scale), label: readings.fmtShort(target + gap, scale: scale)))
            }
        }
        return Array(picks.stableSorted { $0.value < $1.value }.prefix(3))
    }

    /// amountStart: where an amount card starts: the answer being changed;
    /// else the pick that reaches a weekly goal (D2b opens on "5.9 km
    /// reaches 20"); else the last value logged before `date` when it is
    /// above 0 (a weight reads as yesterday's); else the first quick pick;
    /// else 0, which the card does not log.
    public func amountStart(_ t: TrackerRef, _ e: [EntryRef], date: String) -> Double {
        if let today = Self.realValue(t, Self.dayEntry(e, date: date)) { return today }
        let picks = amountPicks(t, e, date: date)
        if let reach = picks.first(where: { $0.sub != nil }) { return reach.value }
        let last = e.last { entry in Self.dateOf(entry).map { !$0.isEmpty && jsTextAfter(date, $0) } ?? false }
        if let v = Self.realValue(t, last), v > 0 { return Self.round(v, Self.scaleOf(t)) }
        return picks.first?.value ?? 0
    }

    // MARK: - Workouts

    /// rowDetail: one row as D2c prints it beside its name: its words (but
    /// `skipKey`'s), then the unitless figures joined with `×` (`5 × 5`),
    /// then the rest with `·` (`80 kg`).
    public func rowDetail(_ fields: [FieldDef], _ e: EntryRef?, skipKey: String? = nil) -> String {
        var words: [String] = []
        var plain: [String] = []
        var rest: [String] = []
        for f in fields {
            if let skipKey, let key = f.raw["key"]?.stringValue, JSText.utf8Equal(key, skipKey) { continue }
            let text = dataset.fieldDisplay(f, DatasetSchema.cell(f, in: e))
            if text.isEmpty { continue }
            switch f.type {
            case .text?, .choice?: words.append(text)
            case .number? where !jsTruthy(f.raw["unit"]): plain.append(text)
            default: rest.append(text)
            }
        }
        return (words + [plain.joined(separator: " \u{D7} ")] + rest).filter { !$0.isEmpty }.joined(separator: " \u{B7} ")
    }

    /// sessionRows: the rows for RepeatForm in the order written: each
    /// named by the first text field's text (or choice), else `Row <n>`.
    public func sessionRows(_ t: TrackerRef, _ e: [EntryRef]) -> [SessionRow] {
        let fields = t.tracker.fields ?? []
        let namer = DatasetSchema.namingField(fields)
        let key = namer?.raw["key"]?.stringValue
        return e.enumerated().map { i, entry in
            // `find`: the first cell of the naming key.
            let cell = key.flatMap { key in
                (entry.value["fields"]?.arrayValue ?? []).lazy.compactMap(\.objectValue).first { cell in
                    cell["key"]?.stringValue.map { JSText.utf8Equal($0, key) } ?? false
                }
            }
            let named = JSText.trim(jsTruthyText(cell?["text"]) ?? jsTruthyText(cell?["choice"]) ?? "")
            return SessionRow(id: entry.rkey.isEmpty ? "row-\(i)" : entry.rkey, name: named.isEmpty ? "Row \(i + 1)" : named,
                              detail: rowDetail(fields, entry, skipKey: key), entry: entry)
        }
    }

    /// lastSessionBefore: the newest day with rows on or before `date`,
    /// leaving out the rows this occurrence wrote (`exclude`, rkeys): that
    /// day and its rows, oldest first. nil when there is none.
    public static func lastSessionBefore(_ e: [EntryRef], date: String, exclude: [String] = []) -> (date: String, rows: [EntryRef])? {
        let pool = DatasetSchema.newestFirst(e.filter { entry in
            guard let d = dateOf(entry), !d.isEmpty, !jsTextAfter(d, date) else { return false }
            // An entry with no rkey (the JS's `undefined`) is in no list of rkeys.
            return entry.rkey.isEmpty || !CheckinText.contains(exclude, entry.rkey)
        })
        guard let day = pool.first.flatMap(dateOf), !day.isEmpty else { return nil }
        return (day, pool.filter { isOn($0, day) }.reversed())
    }

    /// checkinFlow.js#fieldsKey: a row's cells as `[key, value, text,
    /// choice]` sorted by key, as JSON text. An object among the values is
    /// written with its keys sorted, where the JS keeps the record's order.
    private static func fieldsKey(_ cells: [JSONValue]) -> String {
        let rows = cells.map { cell -> (sortKey: String, tuple: JSONValue) in
            let object = cell.objectValue ?? [:]
            // `String(a[0])`: a missing key sorts as `undefined`, a null one
            // as `null`; both are written `null`.
            return (jsString(object["key"]), .array(["key", "value", "text", "choice"].map { object[$0] ?? .null }))
        }
        let sorted = rows.stableSorted { jsLocaleCompare($0.sortKey, $1.sortKey) < 0 }
        return OrderedJSON(.array(sorted.map(\.tuple))).stringify()
    }

    private static func fieldsKey(_ e: EntryRef) -> String {
        fieldsKey(e.value["fields"]?.arrayValue ?? [])
    }

    private static func fieldsKey(_ row: [FieldValue]) -> String {
        fieldsKey(row.map { .object($0.raw) })
    }

    /// sameRows: two sets of rows that hold the same cells, in the same
    /// order. Nothing is never the same.
    public static func sameRows(_ a: [EntryRef], _ b: [EntryRef]) -> Bool {
        !a.isEmpty && a.count == b.count && zip(a, b).allSatisfy { JSText.utf8Equal(fieldsKey($0), fieldsKey($1)) }
    }

    /// rowChanges: a workout answer changed in place (data-map §2.3): row
    /// `i` of `rows` against the `i`-th entry the answer wrote. The same
    /// cells keep the entry; other cells edit it; rows past the old ones
    /// are added, entries past the new rows removed.
    public static func rowChanges(_ e: [EntryRef], rows: [[FieldValue]]) -> RowChanges {
        let n = Swift.min(e.count, rows.count)
        var changes = RowChanges()
        for i in 0..<n {
            if JSText.utf8Equal(fieldsKey(rows[i]), fieldsKey(e[i])) {
                changes.keep.append(e[i])
            } else {
                changes.edit.append(RowEdit(entry: e[i], fields: rows[i]))
            }
        }
        changes.add = Array(rows.dropFirst(n))
        changes.remove = Array(e.dropFirst(n))
        return changes
    }

    // MARK: - The card's meta

    /// cardMeta: the words at the right of a card's header (D2b "This
    /// week: 14.1 of 20 km", D2c "2 of 3 this week"), or nil. A time card's
    /// clock face prints its own total (one fact, one place).
    public func cardMeta(_ t: TrackerRef, kind: CardKind, entries: [EntryRef], date: String) -> String? {
        let scale = Self.scaleOf(t)
        let unit = Self.unitOf(t)
        switch kind {
        case .amount:
            if let target = Self.weeklySumGoal(t) {
                let week = readings.fmtReal(weekSum(t, entries, date: date, excludeDate: date), scale: scale)
                return "This week: " + TrackerPage.withUnit("\(week) of \(readings.fmtShort(target, scale: scale))", unit)
            }
            return Self.dailyTarget(t).map { "Goal " + TrackerPage.withUnit(readings.fmtShort($0, scale: scale), unit) }
        case .count:
            return Self.dailyTarget(t).map { "Goal \(readings.fmtShort($0, scale: scale)) a day" }
        case .yesno:
            let n = runOfDays(entries, date: date)
            return n > 1 ? "\(n)-day streak" : nil
        case .workout:
            guard let g = Self.goalOf(t) else { return nil }
            let cadence = g["cadence"]?.objectValue
            let per = jsNumber(cadence?["timesPerPeriod"])
            guard Self.isText(g["type"], "streak"), Self.isText(cadence?["frequency"], "weekly"), per > 0 else { return nil }
            var days: [String] = []
            if let from = model.weekStart(date) {
                for entry in entries {
                    guard let d = Self.dateOf(entry), !d.isEmpty, jsTextAtLeast(d, from), jsTextAfter(date, d) else { continue }
                    days.append(d)
                }
            }
            return "\(CheckinText.uniqueStrings(days).count) of \(jsNumberString(per)) this week"
        case .note, .choice:
            let last = entries.last { entry in Self.dateOf(entry).map { !$0.isEmpty && jsTextAfter(date, $0) } ?? false }
            guard let last, let lastDate = Self.dateOf(last) else { return nil }
            let w = dayWord(lastDate, today: date)
            return w.isEmpty ? nil : "Last note \(w)"
        case .project:
            guard let steps = t.value["milestones"]?.arrayValue, !steps.isEmpty else { return nil }
            let done = steps.count { jsTruthy($0.objectValue?["done"]) }
            return "\(done) of \(steps.count) steps"
        case .rating, .time, .game:
            return nil
        }
    }

    /// runOfDays: the days in a row kept (a value above 0) up to the day
    /// before `date`, and `date` itself when it is kept.
    public func runOfDays(_ e: [EntryRef], date: String) -> Int {
        // The JS's Set of kept days: one lookup per day stepped back.
        var kept = JSStringMap<Bool>()
        for entry in e where jsNumberOrZero(entry.value["value"]) > 0 {
            if let d = Self.dateOf(entry) { kept.set(d, true) }
        }
        var n = 0
        var d = kept[date] != nil ? date : model.addDays(date, -1)
        // JS `while (d && kept.has(d))`: an empty day ends the run.
        while let day = d, !day.isEmpty, kept[day] != nil {
            n += 1
            let before = model.addDays(day, -1)
            // A zone that left a day out can step back onto the same day;
            // the JS loops for ever there.
            guard let before, jsTextAfter(day, before) else { break }
            d = before
        }
        return n
    }

    // MARK: - This week and the last note

    /// weekSeries: the Monday-start week holding `date`, up to it, as a
    /// chart's columns (values real, a time tracker's in minutes, a number
    /// tracker's the last entry of the day). `today` names another day's
    /// card (last night's catch-up): its own day is then named (`S`,
    /// `Sunday`), not called Today, and the day before it is named too.
    public func weekSeries(_ t: TrackerRef, _ e: [EntryRef], date: String, today: String? = nil) -> WeekSeries {
        guard let from = model.weekStart(date) else { return WeekSeries() }
        let other = today.map { model.isDay($0) && !JSText.utf8Equal($0, date) } ?? false
        var days: [String] = []
        var d: String? = from
        while let day = d, !jsTextAfter(day, date) {
            days.append(day)
            guard let next = model.addDays(day, 1), jsTextAfter(next, day) else { break }
            d = next
        }
        let time = t.substrate == .time
        let values: [Double?] = days.map { day in
            let on = e.filter { Self.isOn($0, day) }
            guard let last = on.last else { return nil }
            if time { return jsRound(on.reduce(0) { $0 + jsNumberOrZero($1.value["value"]) } / 60) }
            return Self.realValue(t, last)
        }
        let isLast = { (i: Int) in i == days.count - 1 && !other }
        let labels = days.enumerated().map { i, day in
            isLast(i) ? "Today" : model.isoWeekday(day).map { Self.weekdayLetters[$0 - 1] } ?? ""
        }
        let longLabels = days.enumerated().map { i, day in isLast(i) ? "Today" : weekdayName(day) }
        let todayIndex = days.count - 1
        let beforeWord = other ? (model.addDays(date, -1).map(weekdayName) ?? "") : "Yesterday"
        return WeekSeries(labels: labels, longLabels: longLabels, values: values, todayIndex: todayIndex,
                          todayEmpty: values.indices.contains(todayIndex) ? values[todayIndex] == nil : true, beforeWord: beforeWord)
    }

    /// lastNoteBefore: the newest note logged before `date` (the last in
    /// the list), trimmed.
    public static func lastNoteBefore(_ e: [EntryRef], date: String) -> (text: String, date: String)? {
        for entry in e.reversed() {
            guard let d = dateOf(entry), !d.isEmpty, jsTextAfter(date, d) else { continue }
            let note = JSText.trim(jsTruthyText(entry.value["note"]) ?? "")
            if !note.isEmpty { return (note, d) }
        }
        return nil
    }

    /// noteTitle: `Your note yesterday`, `Your note on Thursday`, or `Your
    /// last note` (today, a date, or no day).
    public func noteTitle(_ noteDate: String?, date: String) -> String {
        let w = dayWord(noteDate, today: date)
        if w == "yesterday" { return "Your note yesterday" }
        if !w.isEmpty, w != "today", !w.unicodeScalars.contains(where: { (0x30...0x39).contains($0.value) }) { return "Your note on \(w)" }
        return "Your last note"
    }

    /// ratingWeekNote: `Average 3.3. Yesterday: Good.` (DD2), from a rating
    /// week; nil when the days before hold nothing.
    public func ratingWeekNote(_ t: TrackerRef, _ s: WeekSeries) -> String? {
        let past = s.values.prefix(Swift.max(0, s.todayIndex)).compactMap { $0 }
        guard !past.isEmpty else { return nil }
        let avg = jsRound(past.reduce(0, +) / Double(past.count) * 10) / 10
        let average = "Average \(JSFormat.formatNum(avg, locale: locale))."
        let before = s.todayIndex - 1
        guard s.values.indices.contains(before), let y = s.values[before] else { return average }
        return "\(average) \(s.beforeWord.isEmpty ? "Yesterday" : s.beforeWord): \(ratingWord(t, y))."
    }

    // MARK: - An answer in words

    private static let blank = AnswerReading(strip: "done", value: "Done", extra: nil)

    /// checkinFlow.js#firstWords: whitespace collapsed and trimmed, cut to
    /// `max` UTF-16 units with an ellipsis (the end before it trimmed).
    private static func firstWords(_ text: String, _ max: Int = 28) -> String {
        let s = JSText.trim(JSText.collapseWS(text))
        if s.isEmpty { return "" }
        guard JSText.utf16Count(s) > max else { return s }
        let cut = JSText.utf16Prefix(s, max - 1)
        // A cut through a pair: utf16Prefix drops the lead half (C-60), which
        // the JS keeps, so the JS's trimEnd stops there and keeps a space
        // before it.
        let split = JSText.utf16Count(cut) < max - 1
        return (split ? cut : JSText.trimEnd(cut)) + "\u{2026}"
    }

    /// answerReading: what an answer reads as (the undo strip, the queue,
    /// the summary): a real no in its words, Later, not asked yet, or the
    /// answer by its card's kind.
    public func answerReading(_ t: TrackerRef, kind: CardKind, answer: AnswerInput) -> AnswerReading {
        let scale = Self.scaleOf(t)
        let unit = Self.unitOf(t)
        switch answer.status {
        case .skipped:
            var day: String?
            if let date = answer.date, let today = answer.today, model.isDay(date), model.isDay(today), !JSText.utf8Equal(date, today) {
                day = dayWord(date, today: today)
            }
            let no = Self.noLabel(t, kind: kind, day: day) ?? "Not today"
            return AnswerReading(strip: Self.lower(no), value: no, extra: nil)
        case .later: return AnswerReading(strip: "saved for later", value: "Later", extra: nil)
        case .ask: return AnswerReading(strip: "not asked yet", value: "Not asked yet", extra: nil)
        case .answered, .logged: break
        }
        let entries = answer.entries
        let e = entries.last
        switch kind {
        case .rating:
            guard let v = Self.realValue(t, e) else { return Self.blank }
            let w = ratingWord(t, v)
            return AnswerReading(strip: w, value: w, extra: nil)
        case .yesno:
            guard let v = Self.realValue(t, e) else { return Self.blank }
            return v > 0 ? AnswerReading(strip: "done", value: "Done") : AnswerReading(strip: "not today", value: "Not today")
        case .count:
            guard let v = Self.realValue(t, e) else { return Self.blank }
            if let target = Self.dailyTarget(t), target > 0 {
                let text = "\(readings.fmtReal(v, scale: scale)) of \(readings.fmtShort(target, scale: scale))"
                return AnswerReading(strip: text, value: text, extra: v >= target ? "goal reached" : nil)
            }
            let text = TrackerPage.withUnit(readings.fmtReal(v, scale: scale), unit)
            return AnswerReading(strip: text, value: text, extra: nil)
        case .amount:
            guard let v = Self.realValue(t, e) else { return Self.blank }
            let text = TrackerPage.withUnit(readings.fmtReal(v, scale: scale), unit)
            var extra: String?
            if let target = Self.weeklySumGoal(t), let date = answer.date, !date.isEmpty {
                let week = readings.fmtReal(weekSum(t, answer.allEntries, date: date), scale: scale)
                extra = "\(week) of \(readings.fmtShort(target, scale: scale)) this week"
            }
            return AnswerReading(strip: text, value: text, extra: extra)
        case .workout:
            if entries.isEmpty { return Self.blank }
            if let previous = answer.previous, Self.sameRows(entries, previous.rows) {
                let today = answer.today.flatMap { $0.isEmpty ? nil : $0 } ?? answer.date
                let w = dayWord(previous.date, today: today)
                let text = w.isEmpty ? "same as last time" : "same as \(w)"
                return AnswerReading(strip: text, value: TrackerPage.cap(text), extra: nil)
            }
            let rows = sessionRows(t, entries)
            let text = rows.count == 1 ? rows[0].name : "\(rows.count) rows"
            return AnswerReading(strip: text, value: text, extra: nil)
        case .note:
            let text = Self.firstWords(jsTruthyText(e?.value["title"]) ?? jsTruthyText(e?.value["note"]) ?? "")
            return text.isEmpty ? Self.blank : AnswerReading(strip: "noted", value: text, extra: nil)
        case .choice:
            let text = JSText.trim(jsTruthyText(e?.value["choice"]) ?? "")
            return text.isEmpty ? Self.blank : AnswerReading(strip: text, value: text, extra: nil)
        case .time:
            let started = AnswerReading(strip: "clock started", value: "Clock running", extra: nil)
            if answer.running, entries.isEmpty { return started }
            // Answered with the clock, which was then put away without a session.
            if entries.isEmpty { return AnswerReading(strip: "clock stopped", value: "Clock stopped", extra: nil) }
            let secs = entries.reduce(0) { $0 + jsNumberOrZero($1.value["value"]) }
            // `!secs`: 0, and NaN (infinities of both signs).
            if secs == 0 || secs.isNaN { return answer.running ? started : Self.blank }
            let text = DurationText.formatDurationPadded(secs)
            let category = JSText.trim(jsTruthyText(e?.value["choice"]) ?? "")
            return AnswerReading(strip: text, value: category.isEmpty ? text : "\(text) \u{B7} \(category)", extra: nil)
        case .project: return AnswerReading(strip: "a step done", value: "A step done", extra: nil)
        case .game: return AnswerReading(strip: "played", value: "Played", extra: nil)
        }
    }

    // MARK: - The sequence

    /// JS `entriesByTracker[uri]`: the list under exactly that key (a
    /// dictionary finds a key by its text, so the bytes are checked).
    private static func entries(of uri: String, in entriesByTracker: [String: [EntryRef]]) -> [EntryRef] {
        guard let index = entriesByTracker.index(forKey: uri), JSText.utf8Equal(entriesByTracker[index].key, uri) else { return [] }
        return entriesByTracker[index].value
    }

    /// `queueFor`, without the trackers that fill themselves in through an
    /// Apple Health link only this device holds (00 C-8). The queue leaves
    /// out a connected tracker itself, and judges each tracker on its own,
    /// so taking these out after is the same as taking them out inside.
    // K2.10b: once `queueFor` takes `healthDevice:` (no default), pass
    // `healthDevice: healthDevice` and drop this filter, which the queue
    // then does itself. `sequenceFor`'s own `logsItself` check stays: it
    // is the JS's `hasConnection` in that loop.
    private func asked(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]],
                       later: [String], day: String?, healthDevice: HealthDeviceState?) -> [QueueItem] {
        model.queueFor(c, occurrence: occurrence, trackers: trackers, entriesByTracker: entriesByTracker, later: later, day: day)
            .filter { !Connections.logsItself($0.tracker, device: healthDevice?.trackers[$0.uri]) }
    }

    /// sequenceFor: every tracker this occurrence can ask, for the progress
    /// bar, the desktop queue and the summary: the ones already done
    /// (answered, skipped, or a number logged outside it that day) in the
    /// check-in's order, then the queue (still to ask, Later at the end).
    /// `checkinOrder` keeps every item in the check-in's own order (the
    /// summary).
    ///
    /// A real no stands until the day gets a value: a number tracker said
    /// no to and then logged on its page reads as logged. A tracker that is
    /// missing, archived, in a space or fills itself in is not in it;
    /// `healthDevice` is this device's Apple Health state, which says which
    /// trackers a sensitive link fills in (00 C-8), nil where there is none.
    public func sequenceFor(_ c: CheckinDef, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                            entriesByTracker: [String: [EntryRef]], later: [String], day: String?, checkinOrder: Bool = false,
                            healthDevice: HealthDeviceState?) -> [SequenceItem] {
        let queue = asked(c, occurrence: occurrence, trackers: trackers, entriesByTracker: entriesByTracker, later: later, day: day,
                          healthDevice: healthDevice)
        var queued = JSStringMap<QueueItem>()
        for q in queue { queued.set(q.uri, q) }
        let occ = model.readOccurrence(occurrence)
        let date = occ?.date ?? day.flatMap { model.isDay($0) ? $0 : nil }
        let answered = occ?.answered ?? []
        let skipped = occ?.skipped ?? []
        func loggedOn(_ t: TrackerRef) -> Bool {
            guard let date, t.substrate.usesDayRkey else { return false }
            return Self.dayEntry(Self.entries(of: t.uri, in: entriesByTracker), date: date) != nil
        }
        var byUri = JSStringMap<TrackerRef>()
        for t in trackers where !t.uri.isEmpty { byUri.set(t.uri, t) }
        var all: [SequenceItem] = []
        for uri in CheckinText.uniqueStrings(c.raw["trackers"]) where !SpaceURI.isSpace(uri) {
            guard let t = byUri[uri], !jsTruthy(t.value["archivedAt"]),
                  !Connections.logsItself(t, device: healthDevice?.trackers[uri])
            else { continue }
            let q = queued[uri]
            let status: QueueStatus
            if q != nil {
                status = .ask
            } else if CheckinText.contains(answered, uri) {
                status = .answered
            } else if CheckinText.contains(skipped, uri), !loggedOn(t) {
                status = .skipped
            } else {
                status = .logged
            }
            all.append(SequenceItem(uri: uri, tracker: t, status: status, later: q?.later ?? false))
        }
        if checkinOrder { return all }
        let done = all.filter { $0.status != .ask }
        let ask = queue.compactMap { q in all.first { JSText.utf8Equal($0.uri, q.uri) } }
        return done + ask
    }

    // MARK: - Which occurrence the flow opens

    /// resolveOccurrence: what opening a check-in does at `now` (P3.4), in
    /// order: the occurrence in progress; a slot due, waiting, open or
    /// caught up; an occurrence finished with Later cards still to ask
    /// (today's, then last night's until the catch-up closes); an upcoming
    /// slot of today started early, or one more of an anytime or count
    /// check-in; today's finished one.
    ///
    /// An anytime or count check-in never starts one more with nothing to
    /// ask (its trackers all logged that day, a game played that day): it
    /// shows today's last summary instead, or `.none` with `logged`.
    /// `healthDevice` is as `sequenceFor` takes it: a tracker Apple Health
    /// fills in is nothing to ask.
    public func resolveOccurrence(_ c: CheckinDef?, now: Date, ctx: FlowContext, healthDevice: HealthDeviceState?) -> FlowAction {
        let today = model.dayKey(now)
        guard let c, let id = c.id, !id.isEmpty, !today.isEmpty else { return .none(next: nil, logged: false) }
        let opts = CheckinOptions(pausedUntil: ctx.pausedUntil, pauses: ctx.pauses)
        let next = model.nextOccurrence(c, device: ctx.device, records: ctx.records, now: now, opts: opts)
        let target = model.startTarget(c, device: ctx.device, records: ctx.records, now: now, opts: opts)
        if let target, target.resume { return .resume(rkey: target.rkey, date: target.date, n: target.n) }
        let kind = CheckinModel.normalizeSchedule(c.schedule).kind
        let unscheduled = kind == .anytime || kind == .count
        // What a fresh occurrence would ask: a game already played that day
        // counts as logged (its card would only link that match).
        func asks(_ date: String) -> Bool {
            asked(c, occurrence: nil, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker, later: ctx.laterFor(id, date),
                  day: date, healthDevice: healthDevice).contains { q in
                Self.cardKind(q.tracker) != .game
                    || Self.gameSessionOn(Self.entries(of: q.uri, in: ctx.entriesByTracker), date: date) == nil
            }
        }
        let startable = target.map { !unscheduled || asks($0.date) } ?? false
        if startable, let target, let next, next.state != .upcoming { return .start(date: target.date, n: target.n) }

        // Finished, but with cards put off: carry on with those.
        func leftover(_ o: SlotState?) -> Bool {
            guard let o, let record = o.record, let date = o.date else { return false }
            return !asked(c, occurrence: record, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                          later: ctx.laterFor(id, date), day: date, healthDevice: healthDevice).isEmpty
        }
        let todays = model.occurrenceStates(c, device: ctx.device, records: ctx.records, day: today, now: now, opts: opts)
            .filter { $0.record != nil && $0.finished }
        let lastToday = todays.last
        if leftover(lastToday), let o = lastToday, let date = o.date, let n = o.n { return .resume(rkey: o.rkey, date: date, n: n) }
        if let yesterday = model.addDays(today, -1) {
            var catchUpOpts = opts
            catchUpOpts.later = ctx.laterFor(id, yesterday)
            if let cu = model.catchUpFor(c, device: ctx.device, records: ctx.records, now: now, opts: catchUpOpts), cu.reason == .later,
               leftover(cu.occurrence), let date = cu.occurrence.date, let n = cu.occurrence.n {
                return .resume(rkey: cu.occurrence.rkey, date: date, n: n)
            }
        }

        if startable, let target { return .start(date: target.date, n: target.n) }
        // Today's own (a weekly count's period holds the week's other days too).
        if let o = lastToday, let date = o.date, !unscheduled || JSText.utf8Equal(date, today) { return .summary(rkey: o.rkey, date: date) }
        if target != nil { return .none(next: nil, logged: true) }
        return .none(next: next?.at, logged: false)
    }

    /// summaryOccurrence: the occurrence a summary shows when the route
    /// names none: the newest started one of the check-in dated today, else
    /// yesterday's (a catch-up), else nil.
    public func summaryOccurrence(checkinId: String, records: [OccurrenceRecord], today: String) -> OccurrenceRecord? {
        let yesterday = model.addDays(today, -1)
        let mine = records.compactMap { model.readOccurrence($0) }.filter { o in
            guard JSText.utf8Equal(o.checkin, checkinId), o.startedAt != nil else { return false }
            return JSText.utf8Equal(o.date, today) || yesterday.map { JSText.utf8Equal(o.date, $0) } ?? false
        }.stableSorted { a, b in
            if !JSText.utf8Equal(a.date, b.date) { return a.date.utf16.lexicographicallyPrecedes(b.date.utf16) }
            return a.n < b.n
        }
        let todays = mine.filter { JSText.utf8Equal($0.date, today) }
        return (todays.isEmpty ? mine : todays).last?.record
    }

    // MARK: - The summary's words

    private static let numberWords = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// numberWord: 0 to 10 in words (`five`), digits above and below.
    public static func numberWord(_ n: Double) -> String {
        let k = jsNumberOrZero(n).rounded(.towardZero)
        return k >= 0 && k <= 10 ? numberWords[Int(k)] : jsNumberString(k)
    }

    /// summaryLine: D3's line, "Five answered, one for later. Tap any to
    /// change it." A part with a zero is left out; a desktop says choose.
    public static func summaryLine(answered: Int = 0, skipped: Int = 0, later: Int = 0, open: Int = 0, desktop: Bool = false) -> String {
        var parts: [String] = []
        if answered != 0 { parts.append("\(numberWord(Double(answered))) answered") }
        if skipped != 0 { parts.append("\(numberWord(Double(skipped))) said no to") }
        if later != 0 { parts.append("\(numberWord(Double(later))) for later") }
        if open != 0 { parts.append("\(numberWord(Double(open))) still to ask") }
        if parts.isEmpty { return "Nothing answered yet." }
        return "\(TrackerPage.cap(parts.joined(separator: ", "))). \(desktop ? "Choose" : "Tap") any to change it."
    }

    /// challengePeriodWords: the words after a challenge figure (D3 "53.5 km
    /// in October"): `in <month>` when the challenge runs inside one
    /// calendar month, else `so far`.
    public func challengePeriodWords(start: String?, end: String?) -> String {
        let a = JSText.utf16Prefix(start ?? "", 7)
        let b = JSText.utf16Prefix(end ?? "", 7)
        let shape = a.utf8.count == 7 && a.utf8.enumerated().allSatisfy { i, byte in
            i == 4 ? byte == UInt8(ascii: "-") : (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
        }
        guard shape, JSText.utf8Equal(a, b), let first = model.parseDay("\(a)-01") else { return "so far" }
        return "in \(words.string(first, .monthLong))"
    }

    /// checkinFlow.js#ORDINAL: `1st`, `2nd`, `3rd`, `11th`, `22nd`.
    private static func ordinal(_ n: Int) -> String {
        let t = n % 100
        let last = n % 10
        let suffix = (11...13).contains(t) ? "th" : last == 1 ? "st" : last == 2 ? "nd" : last == 3 ? "rd" : "th"
        return "\(n)\(suffix)"
    }

    /// raceRank: your rank on a challenge's board (ties share one), only on
    /// a board with someone else on it; nil for no board, only you, or you
    /// not on it.
    public static func raceRank(_ board: [(rank: Int?, you: Bool)]) -> Int? {
        guard board.count >= 2, let me = board.first(where: \.you), let rank = me.rank, rank > 0 else { return nil }
        return rank
    }

    /// raceTitle: `Now 2nd in Autumn kilometres`, or the name alone with no
    /// rank (`A challenge` with no name).
    public static func raceTitle(_ name: String?, rank: Int?) -> String {
        let trimmed = JSText.trim(name ?? "")
        let words = trimmed.isEmpty ? "A challenge" : trimmed
        guard let rank, rank > 0 else { return words }
        return "Now \(ordinal(rank)) in \(words)"
    }

    /// laterWords: how long a Later card stays open (D3): till noon for a
    /// `times` check-in (the catch-up), this week for a weekly count, else
    /// today.
    public static func laterWords(_ c: CheckinDef?) -> String {
        let s = CheckinModel.normalizeSchedule(c?.schedule)
        if s.kind == .times {
            return CheckinModel.catchUpUntil == "12:00" ? "Later, open till noon" : "Later, open till \(CheckinModel.catchUpUntil)"
        }
        if s.kind == .count, s.period == .week { return "Later, open this week" }
        return "Later, open today"
    }

    /// privacySentence: the one privacy sentence (spec §7, D3), from the
    /// visibilities of the trackers a summary shows ("Mood is off your
    /// profile. The rest is public."). A tracker that is not `public` is
    /// off the profile. nil with no trackers.
    public static func privacySentence(_ t: [TrackerRef]) -> PrivacySentence? {
        guard let first = t.first else { return nil }
        let off = t.filter { !isText($0.value["visibility"], "public") }
        if off.isEmpty {
            return PrivacySentence(kind: "public", text: t.count == 1 ? "\(nameOf(first)) is public." : "Your answers are public.")
        }
        if off.count == t.count {
            return PrivacySentence(kind: "off-profile",
                                   text: t.count == 1 ? "\(nameOf(first)) is off your profile." : "Your answers are off your profile.")
        }
        let names = off.map(nameOf)
        if names.count > 3 {
            return PrivacySentence(kind: "public",
                                   text: "\(TrackerPage.cap(numberWord(Double(names.count)))) of these are off your profile. The rest is public.")
        }
        let list = names.count <= 1 ? names.joined() : "\(names.dropLast().joined(separator: ", ")) and \(names[names.count - 1])"
        return PrivacySentence(kind: "public", text: "\(list) \(names.count == 1 ? "is" : "are") off your profile. The rest is public.")
    }

    /// streakWords: the streak with its rule printed (D3, spec §9, §10.11):
    /// weeks for a weekly count ("Weeks you checked in twice."), days
    /// otherwise, with a rest day a week forgiven but for anytime. nil with
    /// no streak.
    public static func streakWords(_ c: CheckinDef?, _ r: StreakResult?) -> StreakWordsResult? {
        guard let r, r.length >= 1 else { return nil }
        let n = r.length
        let s = CheckinModel.normalizeSchedule(c?.schedule)
        if r.unit == .week {
            let times = s.count == 1 ? "once" : s.count == 2 ? "twice" : "\(s.count) times"
            return StreakWordsResult(value: "\(n) \(n == 1 ? "week" : "weeks")", rule: "Weeks you checked in \(times).")
        }
        let value = "\(n) \(n == 1 ? "day" : "days")"
        if s.kind == .anytime { return StreakWordsResult(value: value, rule: "Days you checked in.") }
        if s.kind == .count, s.count > 1 {
            let times = s.count == 2 ? "twice" : "\(s.count) times"
            return StreakWordsResult(value: value, rule: "Days you checked in \(times). One rest day a week is fine.")
        }
        return StreakWordsResult(value: value, rule: "Days you checked in. One rest day a week is fine.")
    }
}
