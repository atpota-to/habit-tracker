import Foundation

// utils/checkinSetup.js (04 §1.4, §2.4, §3.11): the pure model behind the
// check-ins list and one check-in's setup (11 §6, §7). A check-in's SHAPE is
// in the public setup record (name, ordered trackers, the schedule's kind,
// count, period and days, paused); its clock times and random window stay on
// this device (D-1, `CheckinDevice`). This file says the two in words, turns
// them into an editable draft, and turns the draft back into the record's
// schedule and this device's settings. Weeks start on Monday (D-18) and
// weekdays are ISO (1 Monday to 7 Sunday), the lexicon's `schedule.days`.
//
// A tracker that fills itself in is never asked (00 C-8): where the JS asks
// `hasConnection` to mean that (`canAsk`, `notAskedWhy`, the choices, the
// order rows, the counts, `toggleIn`), this asks `Connections.logsItself`,
// which also reads this device's Apple Health link, kept in no record for a
// sensitive type. So those functions take this device's Health state as a
// trailing `healthDevice`, with no default.
//
// Where this is narrower than the JS, on purpose:
// - a device's window is a `CheckinWindow`, which keeps `start` over `from`
//   (and `end` over `to`) when a stored window has both spellings, as
//   checkin.js reads it; `windowOf` here reads `from` first. The device
//   store writes `{ from, to }` only;
// - a device's `times` and a draft's are strings, and a draft's numbers are
//   `Int`s: the JS would read a list such as `['7:00']` among the times
//   through its text, and a typed `'3'` as 3;
// - a draft's `original` is a `CheckinSchedule`: a stored schedule that is
//   a list (an object to JS) is kept as `{}`;
// - `draftKey` writes the JS's own text except for a kind this app does not
//   know, whose stored schedule is written with its keys in `OrderedJSON`'s
//   order (a `JSONObject` keeps none). Two drafts are told apart as the JS
//   tells them apart either way;
// - `untilWords` takes a `Date`; the JS also takes a string.

/// daysPhrase: the days a schedule runs on, two ways round.
public struct DaysPhrase: Sendable, Hashable {
    /// `Every day`, `Weekdays`, `Weekends` or `Mon, Wed and Fri`.
    public var lead: String
    /// `every day`, `on weekdays`, `on weekends` or `on Mon, Wed and Fri`.
    public var tail: String
    /// Every day: none named, or all seven.
    public var every: Bool

    public init(lead: String, tail: String, every: Bool) {
        self.lead = lead
        self.tail = tail
        self.every = every
    }
}

/// One weekday as the form offers it (WEEKDAYS).
public struct SetupWeekday: Sendable, Hashable, Identifiable {
    /// The ISO weekday, 1 Monday to 7 Sunday.
    public var value: Int
    public var short: String
    public var long: String

    public var id: Int { value }

    public init(value: Int, short: String, long: String) {
        self.value = value
        self.short = short
        self.long = long
    }
}

/// One schedule kind as the form offers it (SETUP_KINDS).
public struct SetupKind: Sendable, Hashable, Identifiable {
    public var value: ScheduleKind
    public var title: String
    public var description: String

    public var id: ScheduleKind { value }

    public init(value: ScheduleKind, title: String, description: String) {
        self.value = value
        self.title = title
        self.description = description
    }
}

/// The editable draft of a check-in (`draftFrom`).
///
/// `kind` is the raw kind, one this app does not know kept as it is.
/// `times` are the slots of a `times` schedule (`''` for a slot this device
/// has no time for) and `spare` a flag beside each: a spare slot is past
/// the record's count. `timesCount` is a stored `times` check-in's count,
/// or nil when there is none yet (a new check-in, or one turned into
/// `times` here): then the filled-in times are the count. `prompts` holds
/// only the questions edited on this page; `original` the stored schedule,
/// kept whole for a kind this app does not know.
public struct CheckinDraft: Sendable, Hashable {
    public var name: String
    public var trackers: [String]
    public var kind: String
    public var times: [String]
    public var spare: [Bool]
    public var timesCount: Int?
    public var days: [Int]
    public var draws: Int
    public var window: CheckinWindow
    public var perPeriod: Int
    public var period: String
    public var paused: Bool
    public var prompts: [String: String]
    public var original: CheckinSchedule?

    /// With no arguments, a draft with nothing in it, as the JS's `{}` is:
    /// no name, no trackers, no kind this app knows.
    public init(name: String = "", trackers: [String] = [], kind: String = "", times: [String] = [], spare: [Bool] = [],
                timesCount: Int? = nil, days: [Int] = [], draws: Int = 3, window: CheckinWindow = CheckinModel.defaultRandomWindow,
                perPeriod: Int = 2, period: String = "week", paused: Bool = false, prompts: [String: String] = [:],
                original: CheckinSchedule? = nil) {
        self.name = name
        self.trackers = trackers
        self.kind = kind
        self.times = times
        self.spare = spare
        self.timesCount = timesCount
        self.days = days
        self.draws = draws
        self.window = window
        self.perPeriod = perPeriod
        self.period = period
        self.paused = paused
        self.prompts = prompts
        self.original = original
    }

    /// The draft with a slot patch laid over it (`{ ...d, ...patch }`).
    public func with(_ patch: DraftSlotPatch) -> CheckinDraft {
        var d = self
        d.times = patch.times
        d.spare = patch.spare
        d.timesCount = patch.timesCount
        return d
    }
}

/// What `addTimeSlot` and `removeTimeSlot` change in a draft.
public struct DraftSlotPatch: Sendable, Hashable {
    public var times: [String]
    public var spare: [Bool]
    public var timesCount: Int?

    public init(times: [String], spare: [Bool], timesCount: Int?) {
        self.times = times
        self.spare = spare
        self.timesCount = timesCount
    }
}

/// What this device keeps for the check-in after Save (`deviceFromDraft`).
/// `touches` false is the JS's `{}`: a kind this app does not know, whose
/// device settings are left alone. Otherwise a nil `times` or `window`
/// clears the one the kind does not use.
public struct DeviceFromDraft: Sendable, Hashable {
    public var touches: Bool
    public var times: [String]?
    public var window: CheckinWindow?

    public init(touches: Bool, times: [String]?, window: CheckinWindow?) {
        self.touches = touches
        self.times = times
        self.window = window
    }
}

/// One row of the check-in list (`checkinRow`).
public struct CheckinRow: Sendable, Hashable {
    public var id: String?
    public var title: String
    /// `Every day at 20:30 · 6 trackers`.
    public var subtitle: String
    /// This check-in's own pause (the account's is said once, above the list).
    public var paused: Bool
    public var count: Int

    public init(id: String?, title: String, subtitle: String, paused: Bool, count: Int) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.paused = paused
        self.count = count
    }
}

/// Why a tracker cannot be added to a check-in.
public enum ChoiceBlock: String, Sendable, CaseIterable {
    case space, connected
}

/// One tracker the form can offer (`trackerChoices`).
public struct TrackerChoice: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    /// The label id (`brick` … `kraft`, else `grey`).
    public var color: String
    public var included: Bool
    public var blocked: ChoiceBlock?
    public var archived: Bool
    /// It fills itself in (00 C-8): a connection, or an Apple Health link that reads.
    public var connected: Bool
    /// `notAskedWhy`: empty when it would be asked.
    public var why: String

    public var id: String { uri }

    public init(uri: String, name: String, color: String, included: Bool, blocked: ChoiceBlock?, archived: Bool, connected: Bool,
                why: String) {
        self.uri = uri
        self.name = name
        self.color = color
        self.included = included
        self.blocked = blocked
        self.archived = archived
        self.connected = connected
        self.why = why
    }
}

/// One tracker in the ask order the form shows (`orderRows`).
public struct OrderRow: Sendable, Hashable, Identifiable {
    public var uri: String
    public var tracker: TrackerRef
    public var name: String
    public var color: String
    public var archived: Bool
    public var connected: Bool
    /// `canAsk`.
    public var asked: Bool
    public var why: String

    public var id: String { uri }

    public init(uri: String, tracker: TrackerRef, name: String, color: String, archived: Bool, connected: Bool, asked: Bool, why: String) {
        self.uri = uri
        self.tracker = tracker
        self.name = name
        self.color = color
        self.archived = archived
        self.connected = connected
        self.asked = asked
        self.why = why
    }
}

/// The account-wide pause (`pauseState`).
public struct PauseState: Sendable, Hashable {
    public var paused: Bool
    public var until: Date?

    public init(paused: Bool, until: Date?) {
        self.paused = paused
        self.until = until
    }
}

/// What stops a draft saving, by field (`name`, `trackers`, `times`, `days`,
/// `window`: `CheckinSetup.errorOrder`). Empty when it can save.
public typealias DraftErrors = [String: String]

/// checkinSetup.js in one time zone and locale. The functions that read no
/// calendar are `static`.
public struct CheckinSetup: Sendable {
    public let cal: JSCalendar
    public let words: DateWords

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.words = DateWords(locale: locale, cal: cal)
    }

    // MARK: Constants (verbatim)

    /// WEEKDAYS, Monday first (D-18).
    public static let weekdays: [SetupWeekday] = [
        SetupWeekday(value: 1, short: "Mon", long: "Monday"), SetupWeekday(value: 2, short: "Tue", long: "Tuesday"),
        SetupWeekday(value: 3, short: "Wed", long: "Wednesday"), SetupWeekday(value: 4, short: "Thu", long: "Thursday"),
        SetupWeekday(value: 5, short: "Fri", long: "Friday"), SetupWeekday(value: 6, short: "Sat", long: "Saturday"),
        SetupWeekday(value: 7, short: "Sun", long: "Sunday"),
    ]
    public static let allDays = [1, 2, 3, 4, 5, 6, 7]

    /// SETUP_KINDS, in the order the form offers them (D-11).
    public static let setupKinds: [SetupKind] = [
        SetupKind(value: .times, title: "At set times", description: "On the days you pick"),
        SetupKind(value: .random, title: "At random moments",
                  description: "A few times a day inside a window, for sampling something like mood"),
        SetupKind(value: .count, title: "A number of times", description: "Per day or per week, whenever you like"),
        SetupKind(value: .anytime, title: "When you start it", description: "No schedule"),
    ]

    /// PRIVACY_LINE: the one privacy sentence both setup screens show.
    public static let privacyLine = "Anyone can look up when you checked in and what you said no to, but the times stay on this device."

    public static let nameMax = 64
    public static let maxTimes = CheckinModel.maxCount
    public static let maxCheckins = 32
    public static let maxCheckinTrackers = 64

    /// ERROR_ORDER: the first field with an error, in the form's order.
    public static let errorOrder = ["name", "trackers", "times", "days", "window"]

    // DEFAULTS
    private static let defaultDraws = 3
    private static let defaultPerPeriod = 2

    private static let nameForTime = ["07:00": "Morning", "12:00": "Midday", "20:30": "Evening"]
    private static let names = ["Evening", "Morning", "Midday", "Night", "Weekend review"]

    // MARK: Words

    /// howMany: 1 `Once`, 2 `Twice`, else `3 times`, the number held to
    /// 1...24 (a string such as `'3'` is 3, and what is no number is 1).
    public static func howMany(_ n: JSONValue?) -> String {
        howMany(clampCount(jsNumber(n)))
    }

    public static func howMany(_ n: Int) -> String {
        let c = clampCount(Double(n))
        if c == 1 { return "Once" }
        if c == 2 { return "Twice" }
        return "\(c) times"
    }

    /// joinWords: `a`, `a and b`, `a, b and c`. Nils and empty strings are
    /// left out.
    public static func joinWords(_ l: [String?]) -> String {
        let xs = l.compactMap { $0 }.filter { !$0.isEmpty }
        guard xs.count > 1, let last = xs.last else { return xs.joined() }
        return "\(xs.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// cleanClock: `HH:MM`, or nil. Takes `7:00` (and whitespace around it)
    /// and gives `07:00`; `24:00` is none.
    public static func cleanClock(_ t: String?) -> String? {
        guard let m = CheckinModel.parseClock(t ?? ""), m < 1440 else { return nil }
        return JSTime.padded(m / 60, 2) + ":" + JSTime.padded(m % 60, 2)
    }

    /// cleanTimes: the valid times, each once, sorted, at most 24.
    public static func cleanTimes(_ l: [String?]) -> [String] {
        var out: [String] = []
        for t in l {
            guard let clean = cleanClock(t), !out.contains(clean) else { continue }
            out.append(clean)
        }
        // `HH:MM` is ASCII, so bytes order it as the JS's `sort()` does.
        return Array(out.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }.prefix(maxTimes))
    }

    /// cleanDays: the valid ISO weekdays of a record's list (`Math.trunc`
    /// of each as a number), each once, ascending.
    public static func cleanDays(_ l: [JSONValue]) -> [Int] {
        cleanDays(l.map { jsNumber($0).rounded(.towardZero) })
    }

    /// The same for a draft's days.
    public static func cleanDays(_ l: [Int]) -> [Int] {
        cleanDays(l.map(Double.init))
    }

    private static func cleanDays(_ l: [Double]) -> [Int] {
        Set(l.compactMap { $0 >= 1 && $0 <= 7 ? Int($0) : nil }).sorted()
    }

    /// daysPhrase of a record's `days`: none or empty is every day.
    public static func daysPhrase(_ days: [JSONValue]?) -> DaysPhrase {
        phrase(cleanDays(days ?? []))
    }

    /// The same for a draft's days.
    public static func daysPhrase(_ days: [Int]) -> DaysPhrase {
        phrase(cleanDays(days))
    }

    private static func phrase(_ d: [Int]) -> DaysPhrase {
        if d.isEmpty || d.count == 7 { return DaysPhrase(lead: "Every day", tail: "every day", every: true) }
        if d == [1, 2, 3, 4, 5] { return DaysPhrase(lead: "Weekdays", tail: "on weekdays", every: false) }
        if d == [6, 7] { return DaysPhrase(lead: "Weekends", tail: "on weekends", every: false) }
        let names = joinWords(d.map { weekdays[$0 - 1].short })
        return DaysPhrase(lead: names, tail: "on \(names)", every: false)
    }

    /// windowOf: this device's random window, or the default 10:00 to 20:00
    /// (D-11) when it has none, or one with a side missing or both alike.
    public static func windowOf(_ d: CheckinDevice?) -> CheckinWindow {
        let from = cleanClock(d?.window?.from)
        let to = cleanClock(d?.window?.to)
        if let from, let to, from != to { return CheckinWindow(from: from, to: to) }
        return CheckinModel.defaultRandomWindow
    }

    /// scheduleWords: when a check-in asks, from its schedule and this
    /// device's settings for it.
    ///
    /// - times: `Every day at 20:30`, `Weekdays at 07:00 and 12:30`, or
    ///   `Every day · no time on this device yet`; a slot with no time here
    ///   is said (`… · one more with no time on this device yet`);
    /// - random: `3 times between 10:00 and 20:00`, then the days unless
    ///   every day;
    /// - count: `Twice a week`, `Once a day`;
    /// - anytime, and a kind this app does not know: `When you start it`.
    ///
    /// Pausing is said separately, and nothing here promises a reminder.
    public static func scheduleWords(_ c: CheckinDef?, device: CheckinDevice?) -> String {
        let sc = c?.raw["schedule"]?.objectValue ?? [:]
        let kind = knownKind(sc["kind"]?.stringValue) ?? .anytime
        let count = clampCount(jsNumber(sc["count"]))
        let days = daysPhrase(sc["days"]?.arrayValue)
        switch kind {
        case .times:
            // The model asks the earliest `count` device times (CheckinModel.occurrencesFor);
            // a slot with none is still asked, just without a set time here.
            let times = Array(cleanTimes(device?.times ?? []).prefix(count))
            if times.isEmpty { return "\(days.lead) · \(count > 1 ? "no times" : "no time") on this device yet" }
            let missing = count - times.count
            let more = missing > 0 ? " · \(missing == 1 ? "one" : String(missing)) more with no time on this device yet" : ""
            return "\(days.lead) at \(joinWords(times))\(more)"
        case .random:
            let w = windowOf(device)
            return "\(howMany(count)) between \(w.from ?? "") and \(w.to ?? "")\(days.every ? "" : " \(days.tail)")"
        case .count:
            return "\(howMany(count)) a \(isWeek(sc["period"]) ? "week" : "day")"
        case .anytime:
            return "When you start it"
        }
    }

    /// trackerCount: `No trackers`, `1 tracker`, `6 trackers`.
    public static func trackerCount(_ n: Int) -> String {
        let c = max(0, n)
        if c == 0 { return "No trackers" }
        return "\(c) \(c == 1 ? "tracker" : "trackers")"
    }

    // MARK: Trackers a check-in asks

    /// canAsk: can a check-in ask this tracker? Present, not archived, not
    /// in a space, and not one that fills itself in (00 C-8), the one rule
    /// the setup shares with the check-in itself (`CheckinModel.queueFor`).
    public static func canAsk(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> Bool {
        guard let t, !jsTruthy(t.value["archivedAt"]) else { return false }
        return !TrackerPage.inSpace(t) && !logsItself(t, healthDevice)
    }

    /// askedTrackers: the trackers a check-in will ask about (`canAsk`), in
    /// its order, once each. Missing ones are passed over, never rewritten.
    public static func askedTrackers(_ c: CheckinDef?, _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> [TrackerRef] {
        let map = lookup(byUri)
        var seen = JSStringMap<Bool>()
        var out: [TrackerRef] = []
        for uri in (c?.raw["trackers"]?.arrayValue ?? []).compactMap(\.stringValue) {
            // The JS skips the same tracker object twice: one URI is one object.
            guard let t = map[uri], canAsk(t, healthDevice: healthDevice), seen[uri] == nil else { continue }
            seen.set(uri, true)
            out.append(t)
        }
        return out
    }

    /// checkinName: the trimmed name, or `Untitled`.
    public static func checkinName(_ c: CheckinDef?) -> String {
        let name = JSText.trim(jsTruthyText(c?.raw["name"]) ?? "")
        return name.isEmpty ? "Untitled" : name
    }

    /// checkinRow: one row of the check-in list. With no trackers table the
    /// count is the URIs listed; with one, the trackers it would ask.
    public static func checkinRow(_ c: CheckinDef, device: CheckinDevice?, byUri: [String: TrackerRef]?,
                                  healthDevice: HealthDeviceState?) -> CheckinRow {
        let count: Int
        if let byUri {
            count = askedTrackers(c, byUri, healthDevice: healthDevice).count
        } else {
            // `(checkin?.trackers || []).length`: a list's length, or a string's.
            switch c.raw["trackers"] {
            case .array(let items)?: count = items.count
            case .string(let text)?: count = JSText.utf16Count(text)
            default: count = 0
            }
        }
        return CheckinRow(id: c.raw["id"]?.stringValue, title: checkinName(c),
                          subtitle: "\(scheduleWords(c, device: device)) · \(trackerCount(count))",
                          paused: c.raw["paused"] == .bool(true), count: count)
    }

    // MARK: Pausing every check-in

    /// dayAfter: the local day `n` days after `now`, `YYYY-MM-DD`.
    public func dayAfter(_ now: Date, _ n: Int = 1) -> String {
        // new Date(now.getFullYear(), now.getMonth(), now.getDate() + n)
        let p = cal.parts(of: now)
        let year = (0...99).contains(p.year) ? 1900 + p.year : p.year
        let local = JSTime.localMs(year: Double(year), month0: Double(p.month0), day: Double(p.day) + Double(n), timeMs: 0)
        guard abs(local) <= JSTime.maxMs else { return JSCalendar.invalidDayKey }
        return cal.dayKey(JSTime.date(ms: cal.utc(fromLocal: local)))
    }

    /// pauseEndFor: the instant a pause chosen as a day ends, that day's
    /// local midnight (01:00 where the clocks skip it), or nil for no day.
    public func pauseEnd(for dayKey: String?) -> Date? {
        guard let dayKey, LocalDay.isValid(dayKey) else { return nil }
        let b = Array(dayKey.utf8)
        guard let y = JSTime.number(b, 0, 4), let m = JSTime.number(b, 5, 2), let d = JSTime.number(b, 8, 2) else { return nil }
        let date = cal.make(y, m - 1, d)
        let p = cal.parts(of: date)
        return p.year == y && p.month0 == m - 1 && p.day == d ? date : nil
    }

    /// untilWords: the day a pause ends in the locale (`Monday 26 October`
    /// in en-GB), with the year when it is not `now`'s, and `, 14:00` when
    /// not at midnight (clock times are 24-hour everywhere in the app).
    /// Empty for none.
    public func untilWords(_ until: Date?, now: Date?) -> String {
        guard let until else { return "" }
        let p = cal.parts(of: until)
        let otherYear = now.map { cal.parts(of: $0).year != p.year } ?? false
        let day = words.string(until, otherYear ? .weekdayDayMonthYear : .weekdayDayMonth)
        let clock = p.hour != 0 || p.minute != 0 ? ", \(JSTime.padded(p.hour, 2)):\(JSTime.padded(p.minute, 2))" : ""
        return day + clock
    }

    /// pauseState: the account-wide pause. A past, or malformed, one is
    /// not a pause; neither is any with no `now`.
    public func pauseState(_ config: CheckinsValue?, now: Date?) -> PauseState {
        guard let now, let raw = config?.raw["pausedUntil"]?.stringValue, let until = JSDate.parse(raw, cal: cal),
              JSTime.ms(until) > JSTime.ms(now)
        else { return PauseState(paused: false, until: nil) }
        return PauseState(paused: true, until: until)
    }

    // MARK: Suggestions

    /// suggestTime: a new check-in's first time: 20:30, else 07:00 when
    /// 20:30 is taken on this device, else 12:00, else empty.
    public static func suggestTime(_ taken: [String]) -> String {
        let clean = cleanTimes(taken)
        return ["20:30", "07:00", "12:00"].first { !clean.contains($0) } ?? ""
    }

    /// suggestName: the name that goes with `time` (07:00 Morning, 12:00
    /// Midday, 20:30 Evening), else the first of Evening, Morning, Midday,
    /// Night and Weekend review no other check-in uses (any case); empty
    /// when all are taken.
    public static func suggestName(_ used: [String], time: String) -> String {
        let taken = used.map { JSText.lowercased(JSText.trim($0)) }
        let first = cleanClock(time).flatMap { nameForTime[$0] }
        let candidates = ([first] + names.map { Optional($0) }).compactMap { $0 }
        return candidates.first { name in !taken.contains { JSText.utf8Equal($0, JSText.lowercased(name)) } } ?? ""
    }

    // MARK: The draft

    /// draftFrom: the editable draft of a check-in, or of a new one when
    /// `c` is nil. `device` is this device's settings for it; `suggest` the
    /// first time a new check-in offers.
    ///
    /// A stored `times` check-in shows every time this device has, even
    /// past its count: those past it are spare (the model asks the earliest
    /// `count`), and a slot this device has no time for stays a slot (D-1's
    /// second device). So `timesCount` is always how many slots are not
    /// spare.
    public static func draftFrom(_ c: CheckinDef?, device: CheckinDevice?, suggest: String = "20:30") -> CheckinDraft {
        let sc = c?.raw["schedule"]?.objectValue ?? [:]
        let kindText = sc["kind"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        let kind = c == nil ? "times" : (kindText ?? "anytime")
        let count = clampCount(jsNumber(sc["count"]))
        let days = cleanDays(sc["days"]?.arrayValue ?? [])
        let deviceTimes = cleanTimes(device?.times ?? [])
        var times: [String]
        var timesCount: Int?
        if c == nil {
            times = [suggest]
        } else if JSText.utf8Equal(kind, "times") {
            timesCount = count
            times = deviceTimes
            while times.count < min(count, maxTimes) { times.append("") }
        } else {
            times = deviceTimes.isEmpty ? [suggest] : deviceTimes
        }
        let isRandom = JSText.utf8Equal(kind, "random")
        let isCount = JSText.utf8Equal(kind, "count")
        return CheckinDraft(
            name: jsTruthyText(c?.raw["name"]) ?? "",
            trackers: (c?.raw["trackers"]?.arrayValue ?? []).compactMap(\.stringValue),
            kind: kind, times: times,
            // The device times are sorted, so the spare ones are the latest.
            spare: times.indices.map { i in timesCount.map { i >= $0 } ?? false },
            timesCount: timesCount,
            days: days.isEmpty ? allDays : days,
            draws: isRandom ? count : defaultDraws,
            window: windowOf(device),
            perPeriod: isCount ? count : defaultPerPeriod,
            period: isCount ? (isWeek(sc["period"]) ? "week" : "day") : "week",
            paused: c?.raw["paused"] == .bool(true),
            prompts: [:],
            original: c == nil ? nil : CheckinSchedule(raw: sc))
    }

    /// addTimeSlot: a new slot of the count's own (it asks one more time a
    /// day), or nil at 24 slots. A draft with no count keeps none.
    public static func addTimeSlot(_ d: CheckinDraft) -> DraftSlotPatch? {
        guard d.times.count < maxTimes else { return nil }
        return DraftSlotPatch(times: d.times + [""], spare: spareOf(d) + [false],
                              timesCount: d.timesCount.map { min(maxTimes, clampCount(Double($0)) + 1) })
    }

    /// removeTimeSlot: slot `i` taken out, or nil for no such slot. One of
    /// the count's own slots lowers the count by one, never below once (a
    /// spare one then becomes the count's own); a spare one leaves it. The
    /// last slot out leaves an empty one. So taking a time out never makes
    /// it ask more often, and a slot added and taken out again leaves the
    /// draft as it was.
    public static func removeTimeSlot(_ d: CheckinDraft, at i: Int) -> DraftSlotPatch? {
        guard d.times.indices.contains(i) else { return nil }
        let flags = spareOf(d)
        var times = d.times
        times.remove(at: i)
        var spare = flags
        spare.remove(at: i)
        if times.isEmpty {
            times = [""]
            spare = [false]
        }
        guard let stored = d.timesCount else { return DraftSlotPatch(times: times, spare: spare.map { _ in false }, timesCount: nil) }
        var count = clampCount(Double(stored)) - (flags[i] ? 0 : 1)
        if count < 1 || !spare.contains(false) {
            count = max(1, count)
            if !spare.contains(false) { spare[0] = false }
        }
        return DraftSlotPatch(times: times, spare: spare, timesCount: min(count, times.count))
    }

    /// timesNote: the line under a stored `times` check-in's times when its
    /// slots and this device's times do not line up one to one, else empty.
    public static func timesNote(_ d: CheckinDraft) -> String {
        guard JSText.utf8Equal(d.kind, "times"), let stored = d.timesCount else { return "" }
        let c = clampCount(Double(stored))
        let filled = cleanTimes(d.times).count
        if filled > c {
            return "It asks \(JSText.lowercased(howMany(c))) a day, so this device uses the earliest \(c == 1 ? "one" : String(c))."
        }
        if filled < c { return "A time left empty isn’t set on this device, so that one shows up when you open the app." }
        return ""
    }

    /// scheduleFromDraft: the draft's schedule in the lexicon's shape, never
    /// a clock time (D-11). `days` is left out for every day, and from a
    /// `count` schedule. A `times` count is the stored one, else how many
    /// times are filled in. A kind this app does not know keeps the stored
    /// schedule whole.
    public static func scheduleFromDraft(_ d: CheckinDraft) -> CheckinSchedule {
        CheckinSchedule(raw: scheduleText(d).json.objectValue ?? [:])
    }

    /// deviceFromDraft: what this device keeps for the check-in. Every time
    /// of a `times` schedule (never cut to the count), the window of a
    /// `random` one; the one the kind does not use is cleared, and a kind
    /// this app does not know touches nothing.
    public static func deviceFromDraft(_ d: CheckinDraft) -> DeviceFromDraft {
        switch knownKind(d.kind) {
        case .times?: DeviceFromDraft(touches: true, times: cleanTimes(d.times), window: nil)
        case .random?: DeviceFromDraft(touches: true, times: nil, window: CheckinWindow(from: cleanClock(d.window.from), to: cleanClock(d.window.to)))
        case .anytime?, .count?: DeviceFromDraft(touches: true, times: nil, window: nil)
        case nil: DeviceFromDraft(touches: false, times: nil, window: nil)
        }
    }

    /// promptChanges: the questions edited on this page that differ from
    /// their tracker's own, for the trackers in the draft. A question
    /// changed on another device is never put back.
    public static func promptChanges(_ d: CheckinDraft, _ byUri: [String: TrackerRef]) -> [(tracker: TrackerRef, prompt: String)] {
        let map = lookup(byUri)
        var prompts = JSStringMap<String>()
        for (uri, text) in d.prompts { prompts.set(uri, text) }
        var out: [(tracker: TrackerRef, prompt: String)] = []
        for uri in d.trackers {
            guard let t = map[uri], let edited = prompts[uri] else { continue }
            let next = JSText.trim(edited)
            let current = JSText.trim(jsTruthyText(t.value["prompt"]) ?? "")
            if !JSText.utf8Equal(next, current) { out.append((t, next)) }
        }
        return out
    }

    /// draftKey: what Save would write to the record and this device, as
    /// one text (`JSON.stringify` of name, trackers, schedule, device and
    /// paused, in that order); empty for no draft.
    public static func draftKey(_ d: CheckinDraft?) -> String {
        guard let d else { return "" }
        return OrderedJSON.object([
            .init("name", .string(JSText.trim(d.name))),
            .init("trackers", .array(d.trackers.map(OrderedJSON.string))),
            .init("schedule", scheduleText(d)),
            .init("device", deviceText(d)),
            .init("paused", .bool(d.paused)),
        ]).stringify()
    }

    /// isDirty: is anything in the draft unsaved, against the draft the
    /// page started from?
    public static func isDirty(_ d: CheckinDraft?, initial: CheckinDraft?, _ byUri: [String: TrackerRef]) -> Bool {
        guard let d else { return false }
        return !JSText.utf8Equal(draftKey(d), draftKey(initial)) || !promptChanges(d, byUri).isEmpty
    }

    /// savedTrackerUris: the URIs Save would keep: public `at://` URIs,
    /// once each.
    public static func savedTrackerUris(_ l: [String]) -> [String] {
        var out: [String] = []
        for u in l where u.utf8.starts(with: "at://".utf8) && !SpaceURI.isSpace(u) && !out.contains(where: { JSText.utf8Equal($0, u) }) {
            out.append(u)
        }
        return out
    }

    /// validateDraft: what stops the draft saving. `asked` is how many of
    /// its trackers it would ask (`canAsk`; the draft's URIs when nil),
    /// `missing` how many of its URIs name trackers that are gone (they are
    /// kept, and count toward the 64), `nameHint` the name to suggest (none
    /// when empty). A stored `times` check-in may have no time on this
    /// device (D-1's second device); one whose times are its count needs one.
    public static func validateDraft(_ d: CheckinDraft, asked: Int? = nil, missing: Int = 0, nameHint: String = "Evening") -> DraftErrors {
        var errors: DraftErrors = [:]
        if JSText.trim(d.name).isEmpty { errors["name"] = nameHint.isEmpty ? "Give it a name." : "Give it a name, like \(nameHint)." }
        let n = asked ?? d.trackers.count
        let total = savedTrackerUris(d.trackers).count
        if n == 0 {
            errors["trackers"] = "Pick at least one tracker to ask about."
        } else if total > maxCheckinTrackers {
            let gone = missing > 0 ? ", counting \(missing) deleted \(missing == 1 ? "one" : "ones") it still lists" : ""
            errors["trackers"] = "A check-in can ask up to \(maxCheckinTrackers) trackers\(gone). Take \(total - maxCheckinTrackers) out."
        }
        let kind = knownKind(d.kind)
        if kind == .times {
            let filled = d.times.compactMap(cleanClock)
            if d.timesCount == nil, filled.isEmpty {
                errors["times"] = "Add a time, like 20:30."
            } else if Set(filled).count < filled.count {
                errors["times"] = "Two of the times are the same. Change one or take it out."
            }
        }
        if kind == .times || kind == .random, cleanDays(d.days).isEmpty { errors["days"] = "Pick at least one day." }
        if kind == .random {
            let from = cleanClock(d.window.from)
            let to = cleanClock(d.window.to)
            if from == nil || to == nil {
                errors["window"] = "Give the window a start and an end."
            } else if from == to {
                errors["window"] = "The window needs to end at a different time."
            }
        }
        return errors
    }

    /// windowCrossesMidnight: does a random window run past midnight
    /// (22:00 to 02:00)?
    public static func windowCrossesMidnight(_ w: CheckinWindow?) -> Bool {
        guard let a = CheckinModel.parseClock(cleanClock(w?.from)), let b = CheckinModel.parseClock(cleanClock(w?.to)) else { return false }
        return b < a
    }

    // MARK: The trackers in a check-in

    /// notAskedWhy: why a check-in will not ask a tracker it lists or could
    /// list, in words for the row; empty when it would ask it. In a space
    /// (a public record must never hold a space URI, the leak rule), filling
    /// itself in, or archived.
    ///
    /// A tracker that fills itself in from another app names the app
    /// (`TrackerPage.sourceName`); one that fills in from Apple Health
    /// names it (`HealthWords.name`) in the same words, since its link is
    /// no connection with a collection to name.
    public static func notAskedWhy(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> String {
        guard let t else { return "" }
        if TrackerPage.inSpace(t) { return "In a space, so it can’t be added: anyone can look up a check-in" }
        if Connections.hasConnection(t) {
            let collection = jsTruthyText(t.value["connection"]?.objectValue?["collection"])
            return "Logs itself from \(TrackerPage.sourceName(collection)), so a check-in doesn’t ask it"
        }
        if logsItself(t, healthDevice) { return "Logs itself from \(HealthWords.name), so a check-in doesn’t ask it" }
        if jsTruthy(t.value["archivedAt"]) { return "Archived, so it isn’t asked" }
        return ""
    }

    /// trackerChoices: every tracker the form can offer, by name, the ones
    /// that cannot be added last. A space tracker is never added; one that
    /// fills itself in is not either, but one already in the check-in can
    /// be taken out. An archived tracker is offered only while it is in the
    /// check-in.
    public static func trackerChoices(_ t: [TrackerRef], included: [String], healthDevice: HealthDeviceState?) -> [TrackerChoice] {
        var on = JSStringMap<Bool>()
        for uri in included { on.set(uri, true) }
        var rows: [TrackerChoice] = []
        for tracker in t where !tracker.uri.isEmpty {
            let isOn = on[tracker.uri] != nil
            let archived = jsTruthy(tracker.value["archivedAt"])
            if archived, !isOn { continue }
            let connected = logsItself(tracker, healthDevice)
            let blocked: ChoiceBlock? = TrackerPage.inSpace(tracker) ? .space : connected && !isOn ? .connected : nil
            rows.append(TrackerChoice(uri: tracker.uri, name: nameOf(tracker), color: TrackerLabels.colorIdOf(tracker).rawValue,
                                      included: isOn, blocked: blocked, archived: archived, connected: connected,
                                      why: notAskedWhy(tracker, healthDevice: healthDevice)))
        }
        return rows.stableSorted { a, b in
            let blockedA = a.blocked == nil ? 0 : 1
            let blockedB = b.blocked == nil ? 0 : 1
            if blockedA != blockedB { return blockedA < blockedB }
            let byName = jsLocaleCompareBase(a.name, b.name)
            if byName != 0 { return byName < 0 }
            return jsLocaleCompare(a.uri, b.uri) < 0
        }
    }

    /// orderRows: the trackers in ask order that the form shows (present,
    /// not in a space, each URI once). URIs of missing trackers stay in the
    /// draft untouched, so nothing is rewritten silently.
    public static func orderRows(_ list: [String], _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> [OrderRow] {
        let map = lookup(byUri)
        var out: [OrderRow] = []
        for uri in list {
            guard let t = map[uri], !TrackerPage.inSpace(t), !out.contains(where: { JSText.utf8Equal($0.uri, uri) }) else { continue }
            out.append(OrderRow(uri: uri, tracker: t, name: nameOf(t), color: TrackerLabels.colorIdOf(t).rawValue,
                                archived: jsTruthy(t.value["archivedAt"]), connected: logsItself(t, healthDevice),
                                asked: canAsk(t, healthDevice: healthDevice), why: notAskedWhy(t, healthDevice: healthDevice)))
        }
        return out
    }

    /// trackerCounts: of the URIs Save would keep, how many trackers a
    /// check-in would ask (`canAsk`) and how many are gone.
    public static func trackerCounts(_ list: [String], _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> (asked: Int, missing: Int) {
        let map = lookup(byUri)
        var asked = 0
        var missing = 0
        for uri in savedTrackerUris(list) {
            guard let t = map[uri] else {
                missing += 1
                continue
            }
            if canAsk(t, healthDevice: healthDevice) { asked += 1 }
        }
        return (asked, missing)
    }

    /// toggleIn: a tracker added at the end of the ask order (on), or taken
    /// out (off). A space tracker and one that fills itself in are refused:
    /// the list comes back as it was. One already in it moves to the end.
    public static func toggleIn(_ list: [String], uri: String, on: Bool, _ byUri: [String: TrackerRef],
                                healthDevice: HealthDeviceState?) -> [String] {
        let rest = list.filter { !JSText.utf8Equal($0, uri) }
        guard on else { return rest }
        let t = lookup(byUri)[uri]
        if TrackerPage.inSpace(t) { return list }
        if let t, logsItself(t, healthDevice) { return list }
        return rest + [uri]
    }

    /// moveIn: a tracker moved one place up (`delta` below 0) or down among
    /// the rows the form shows, swapped with the next shown one; hidden
    /// URIs keep their places. `index` is its place among the shown rows,
    /// from 0. Nil when it cannot move that way.
    public static func moveIn(_ list: [String], uri: String, delta: Int,
                              isShown: (String) -> Bool = { _ in true }) -> (list: [String], index: Int, total: Int)? {
        var all = list
        let shown = all.filter(isShown)
        guard let from = shown.firstIndex(where: { JSText.utf8Equal($0, uri) }) else { return nil }
        let to = from + (delta < 0 ? -1 : 1)
        guard shown.indices.contains(to),
              let a = all.firstIndex(where: { JSText.utf8Equal($0, uri) }),
              let b = all.firstIndex(where: { JSText.utf8Equal($0, shown[to]) })
        else { return nil }
        all.swapAt(a, b)
        return (all, to, shown.count)
    }

    /// movedWords: what a move says to VoiceOver: `Run moved up, 2 of 6.`
    public static func movedWords(_ name: String, delta: Int, index: Int, total: Int) -> String {
        "\(name) moved \(delta < 0 ? "up" : "down"), \(index + 1) of \(total)."
    }

    // MARK: Inside

    /// clampCount: `Math.trunc(Number(n))` held to 1...24, or `fallback`
    /// for what is no number.
    static func clampCount(_ n: Double, fallback: Int = 1) -> Int {
        let x = n.rounded(.towardZero)
        guard x.isFinite else { return fallback }
        return Int(max(1, min(Double(CheckinModel.maxCount), x)))
    }

    /// The kind a raw string names, when it is one of SCHEDULE_KINDS byte
    /// for byte (JS `===`).
    private static func knownKind(_ raw: String?) -> ScheduleKind? {
        guard let raw, let kind = ScheduleKind(rawValue: raw), JSText.utf8Equal(kind.rawValue, raw) else { return nil }
        return kind
    }

    /// JS `x === 'week'`.
    private static func isWeek(_ value: JSONValue?) -> Bool {
        value?.stringValue.map { JSText.utf8Equal($0, "week") } ?? false
    }

    /// JS `x === 'week'` of a draft's period.
    private static func isWeek(_ text: String) -> Bool {
        JSText.utf8Equal(text, "week")
    }

    /// A tracker's trimmed name, or `Untitled`.
    private static func nameOf(_ t: TrackerRef) -> String {
        let name = JSText.trim(jsTruthyText(t.value["name"]) ?? "")
        return name.isEmpty ? "Untitled" : name
    }

    /// `Connections.logsItself` with this device's entry for the tracker.
    private static func logsItself(_ t: TrackerRef, _ healthDevice: HealthDeviceState?) -> Bool {
        Connections.logsItself(t, device: healthDevice?.trackers[t.uri])
    }

    /// A trackers table looked up as a JS `Map` is: by the URI's code units.
    private static func lookup(_ byUri: [String: TrackerRef]) -> JSStringMap<TrackerRef> {
        var map = JSStringMap<TrackerRef>()
        for (uri, t) in byUri { map.set(uri, t) }
        return map
    }

    /// spareOf: the draft's flags when there is one per slot; else the
    /// slots past the count are spare, as `draftFrom` lays them out.
    private static func spareOf(_ d: CheckinDraft) -> [Bool] {
        if d.spare.count == d.times.count { return d.spare }
        let c = d.timesCount.map { clampCount(Double($0)) } ?? .max
        return d.times.indices.map { $0 >= c }
    }

    /// scheduleFromDraft as `JSON.stringify` writes it: the keys in the
    /// JS's order.
    private static func scheduleText(_ d: CheckinDraft) -> OrderedJSON {
        let days = cleanDays(d.days)
        func withDays(_ members: [OrderedJSON.Member]) -> OrderedJSON {
            .object(!days.isEmpty && days.count != 7 ? members + [.init("days", .array(days.map(OrderedJSON.int)))] : members)
        }
        switch knownKind(d.kind) {
        case .times?:
            let count = d.timesCount.map { clampCount(Double($0)) } ?? clampCount(Double(max(cleanTimes(d.times).count, 1)))
            return withDays([.init("kind", .string("times")), .init("count", .int(count))])
        case .random?:
            return withDays([.init("kind", .string("random")), .init("count", .int(clampCount(Double(d.draws), fallback: defaultDraws)))])
        case .count?:
            return .object([.init("kind", .string("count")), .init("count", .int(clampCount(Double(d.perPeriod), fallback: defaultPerPeriod))),
                            .init("period", .string(isWeek(d.period) ? "week" : "day"))])
        case .anytime?:
            return .object([.init("kind", .string("anytime"))])
        case nil:
            // A kind a newer client wrote: keep it whole.
            if let original = d.original { return OrderedJSON(.object(original.raw)) }
            return .object([.init("kind", .string("anytime"))])
        }
    }

    /// deviceFromDraft as `JSON.stringify` writes it (a side of a window
    /// that is no clock is `null`).
    private static func deviceText(_ d: CheckinDraft) -> OrderedJSON {
        let device = deviceFromDraft(d)
        guard device.touches else { return .object([]) }
        let times = device.times.map { OrderedJSON.array($0.map(OrderedJSON.string)) } ?? .null
        let window = device.window.map { w in
            OrderedJSON.object([.init("from", w.from.map(OrderedJSON.string) ?? .null), .init("to", w.to.map(OrderedJSON.string) ?? .null)])
        } ?? .null
        return .object([.init("times", times), .init("window", window)])
    }
}
