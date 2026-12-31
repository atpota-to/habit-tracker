// Setting a check-in up (docs/ios/port/04-utils-core.md §2.4, §3.11; vectors
// §5.6; `src/utils/checkinSetup.js`; D-1, D-2, D-11, D-15, D-18): what the
// check-in list says about each one, the editable draft behind a check-in's
// page, and the draft turned back into the record's schedule and this
// device's settings.
//
// TWO HALVES. The record holds the shape (name, trackers in ask order,
// schedule, paused), the device the clock times and the random window, which
// never reach it. `CheckinDraft` holds both; `scheduleFromDraft` and
// `deviceFromDraft` take them apart again.
//
// A SLOT WITHOUT A TIME. A stored `times` check-in asks `timesCount` times a
// day on every device. This device may have fewer times (a slot stays, empty)
// or more (those past the count are spare: kept, never asked). Only adding or
// taking out a slot changes the count.
//
// RAW READS. A kind this build doesn't know is kept whole and saved back as it
// was. Counts and weekdays go through `Number()` and are cut to whole ones
// here ("3" is 3, 2.5 is 2), unlike `CheckinModel.normalizeSchedule`.

import Foundation

/// The days a schedule runs on, two ways round.
public struct DaysPhrase: Sendable, Hashable {
    /// "Every day", "Weekdays", "Mon, Wed and Fri".
    public var lead: String
    /// "every day", "on weekdays", "on Mon, Wed and Fri".
    public var tail: String
    public var every: Bool

    public init(lead: String, tail: String, every: Bool) {
        self.lead = lead
        self.tail = tail
        self.every = every
    }
}

/// A check-in while it is edited.
public struct CheckinDraft: Sendable, Hashable {
    public var name: String
    /// Ask order; URIs the form hides (missing trackers) keep their places.
    public var trackers: [String]
    /// The raw kind, so one this build doesn't know is kept.
    public var kind: String
    /// The slots of a `times` schedule; "" has no time on this device.
    public var times: [String]
    /// Beside `times`: past the count, kept here but never asked.
    public var spare: [Bool]
    /// The stored count; nil when there is none yet, and then the times filled
    /// in are the count.
    public var timesCount: Int?
    /// ISO weekdays.
    public var days: [Int]
    /// Random moments a day.
    public var draws: Int
    public var window: CheckinWindow
    /// A count's times per `period` ("day" or "week").
    public var perPeriod: Int
    public var period: String
    public var paused: Bool
    /// Only the questions edited on this page, by tracker URI.
    public var prompts: [String: String]
    /// The stored schedule, whole.
    public var original: CheckinSchedule?

    public init(name: String = "", trackers: [String] = [], kind: String, times: [String] = [], spare: [Bool] = [],
                timesCount: Int? = nil, days: [Int] = CheckinSetup.allDays, draws: Int = 3,
                window: CheckinWindow = CheckinModel.defaultRandomWindow, perPeriod: Int = 2, period: String = "week",
                paused: Bool = false, prompts: [String: String] = [:], original: CheckinSchedule? = nil) {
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
}

/// What adding or taking out a time slot changes.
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

extension CheckinDraft {
    /// The slots `addTimeSlot` or `removeTimeSlot` came to.
    public mutating func take(_ slots: DraftSlotPatch) {
        (times, spare, timesCount) = (slots.times, slots.spare, slots.timesCount)
    }
}

/// What this device keeps for the check-in. nil clears the setting its kind
/// doesn't use; `touches` is false for a kind this build doesn't know, whose
/// settings are left alone.
public struct DeviceFromDraft: Sendable, Hashable {
    public var touches: Bool
    public var times: [String]?
    public var window: CheckinWindow?

    public init(touches: Bool, times: [String]? = nil, window: CheckinWindow? = nil) {
        self.touches = touches
        self.times = times
        self.window = window
    }
}

/// One row of the check-in list.
public struct CheckinRow: Sendable, Hashable {
    public var id: String?
    public var title: String
    /// "Every day at 20:30 · 6 trackers".
    public var subtitle: String
    /// Its own pause; the account's is said once, above the list.
    public var paused: Bool
    /// The trackers it asks.
    public var count: Int

    public init(id: String?, title: String, subtitle: String, paused: Bool, count: Int) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.paused = paused
        self.count = count
    }
}

/// Why a tracker can't be added to a check-in.
public enum ChoiceBlock: String, Sendable {
    case space
    /// It logs itself, connected or from Apple Health.
    case connected
}

/// One tracker the form offers.
public struct TrackerChoice: Sendable, Hashable {
    public var uri: String
    public var name: String
    public var color: TrackerLabel
    public var included: Bool
    public var blocked: ChoiceBlock?
    public var archived: Bool
    /// It logs itself (`Connections.logsItself`).
    public var connected: Bool
    /// `CheckinSetup.notAskedWhy`.
    public var why: String

    public init(uri: String, name: String, color: TrackerLabel, included: Bool, blocked: ChoiceBlock?, archived: Bool,
                connected: Bool, why: String) {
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

/// One tracker in the ask order.
public struct OrderRow: Sendable, Hashable, Identifiable {
    public var uri: String
    public var tracker: TrackerRef
    public var name: String
    public var color: TrackerLabel
    public var archived: Bool
    /// It logs itself (`Connections.logsItself`).
    public var connected: Bool
    /// A card asks it (`CheckinSetup.canAsk`).
    public var asked: Bool
    public var why: String
    public var id: String { uri }

    public init(uri: String, tracker: TrackerRef, name: String, color: TrackerLabel, archived: Bool, connected: Bool,
                asked: Bool, why: String) {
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

/// The account-wide pause.
public struct PauseState: Sendable, Hashable {
    public var paused: Bool
    public var until: Date?

    public init(paused: Bool = false, until: Date? = nil) {
        self.paused = paused
        self.until = until
    }
}

/// What stops a draft saving, by field (`CheckinSetup.errorOrder`).
public typealias DraftErrors = [String: String]

public struct CheckinSetup: Sendable {
    public let cal: JSCalendar
    public let words: DateWords

    public init(cal: JSCalendar, words: DateWords) {
        self.cal = cal
        self.words = words
    }

    /// Monday first (D-18).
    public static let weekdays: [(value: Int, short: String, long: String)] = [
        (1, "Mon", "Monday"), (2, "Tue", "Tuesday"), (3, "Wed", "Wednesday"), (4, "Thu", "Thursday"),
        (5, "Fri", "Friday"), (6, "Sat", "Saturday"), (7, "Sun", "Sunday"),
    ]
    public static let allDays = [1, 2, 3, 4, 5, 6, 7]

    /// The four kinds in plain words, in the order the form offers them (D-11).
    public static let setupKinds: [(value: ScheduleKind, title: String, description: String)] = [
        (.times, "At set times", "On the days you pick"),
        (.random, "At random moments", "A few times a day inside a window, for sampling something like mood"),
        (.count, "A number of times", "Per day or per week, whenever you like"),
        (.anytime, "When you start it", "No schedule"),
    ]

    /// The one privacy sentence both setup screens show; where this device's
    /// times leave it, `Reminders.privacyLineReminding` instead.
    public static let privacyLine =
        "Anyone can look up when you checked in and what you said no to, but the times stay on this device."

    /// The limits the form enforces (the store clamps to the same).
    public static let nameMax = 64
    public static let maxTimes = CheckinModel.maxCount
    public static let maxCheckins = 32
    public static let maxCheckinTrackers = 64
    /// The first field with an error is the first of these.
    public static let errorOrder = ["name", "trackers", "times", "days", "window"]

    // MARK: Words

    /// "Once", "Twice", "3 times".
    public static func howMany(_ n: JSONValue?) -> String {
        switch clampCount(n) {
        case 1: "Once"
        case 2: "Twice"
        case let c: "\(c) times"
        }
    }

    /// "a", "a and b", "a, b and c"; nil and "" are left out.
    public static func joinWords(_ l: [String?]) -> String {
        let xs = l.compactMap(\.self).filter { !$0.isEmpty }
        guard xs.count > 1 else { return xs.joined() }
        return "\(xs.dropLast().joined(separator: ", ")) and \(xs[xs.count - 1])"
    }

    /// "07:00" for "7:00"; nil for anything but a time of day.
    public static func cleanClock(_ t: String?) -> String? {
        guard let m = CheckinModel.parseClock(t), m < 1440 else { return nil }
        return clockText(m)
    }

    /// Distinct clock times, sorted, at most `maxTimes`.
    public static func cleanTimes(_ l: [String?]) -> [String] { Array(clockTimes(l).prefix(maxTimes)) }

    /// Distinct ISO weekdays, sorted.
    public static func cleanDays(_ l: [JSONValue]) -> [Int] {
        Set(l.compactMap { v -> Int? in
            let d = jsNumber(v).rounded(.towardZero)
            return d >= 1 && d <= 7 ? Int(d) : nil
        }).sorted()
    }

    /// No days is every day (the lexicon's rule).
    public static func daysPhrase(_ days: [JSONValue]?) -> DaysPhrase {
        let d = cleanDays(days ?? [])
        if d.isEmpty || d.count == 7 { return DaysPhrase(lead: "Every day", tail: "every day", every: true) }
        if d == [1, 2, 3, 4, 5] { return DaysPhrase(lead: "Weekdays", tail: "on weekdays", every: false) }
        if d == [6, 7] { return DaysPhrase(lead: "Weekends", tail: "on weekends", every: false) }
        let names = joinWords(d.map { weekdays[$0 - 1].short })
        return DaysPhrase(lead: names, tail: "on \(names)", every: false)
    }

    /// This device's random window, or the default (10:00 to 20:00).
    public static func windowOf(_ d: CheckinDevice?) -> CheckinWindow {
        guard let from = cleanClock(d?.window?.from), let to = cleanClock(d?.window?.to), from != to
        else { return CheckinModel.defaultRandomWindow }
        return CheckinWindow(from: from, to: to)
    }

    /// When a check-in asks, in words: "Weekdays at 07:00 and 12:30", "3 times
    /// between 10:00 and 20:00", "Twice a week", "When you start it" (also a
    /// kind this build doesn't know). A slot this device has no time for is
    /// said, since it is still asked.
    public static func scheduleWords(_ c: CheckinDef?, device: CheckinDevice?) -> String {
        let sc = c?.schedule ?? CheckinSchedule()
        let count = clampCount(sc.raw["count"])
        let days = daysPhrase(sc.raw["days"]?.arrayValue)
        switch sc.effectiveKind {
        case .times:
            // The model asks the earliest `count` times.
            let times = cleanTimes(device?.times ?? []).prefix(count)
            if times.isEmpty { return "\(days.lead) · \(count > 1 ? "no times" : "no time") on this device yet" }
            let missing = count - times.count
            let more = missing > 0 ? " · \(missing == 1 ? "one" : "\(missing)") more with no time on this device yet" : ""
            return "\(days.lead) at \(joinWords(Array(times)))\(more)"
        case .random:
            let w = windowOf(device)
            return "\(howMany(.int(count))) between \(w.from ?? "") and \(w.to ?? "")\(days.every ? "" : " \(days.tail)")"
        case .count:
            return "\(howMany(.int(count))) a \(sc.effectivePeriod == .week ? "week" : "day")"
        case .anytime:
            return "When you start it"
        }
    }

    /// "No trackers", "1 tracker", "6 trackers".
    public static func trackerCount(_ n: Int) -> String {
        n <= 0 ? "No trackers" : "\(n) \(n == 1 ? "tracker" : "trackers")"
    }

    /// Can a check-in ask it? The queue's own rule (`CheckinModel.queueFor`):
    /// present, not archived nor past the free limit (D-43), not in a space, and
    /// nothing else logs it here
    /// (`Connections.logsItself`, over `device`, its Health entry on this
    /// device).
    public static func canAsk(_ t: TrackerRef?, device: HealthDeviceEntry?) -> Bool {
        guard let t else { return false }
        return !t.isReadOnly && !inSpace(t) && !Connections.logsItself(t, device: device)
    }

    /// The trackers a check-in will actually ask, in order, once each.
    /// `health` here and below is `HealthDeviceStore`'s entries, by tracker
    /// URI.
    public static func askedTrackers(_ c: CheckinDef?, _ byUri: [String: TrackerRef], health: [String: HealthDeviceEntry]) -> [TrackerRef] {
        CheckinModel.unique(c?.trackers ?? []).compactMap { uri in byUri[uri].flatMap { canAsk($0, device: health[uri]) ? $0 : nil } }
    }

    /// Its name, or "Untitled".
    public static func checkinName(_ c: CheckinDef?) -> String { named(c?.raw["name"]) }

    /// One row of the list. With no map (the trackers aren't loaded) every one
    /// it lists is counted.
    public static func checkinRow(_ c: CheckinDef, device: CheckinDevice?, byUri: [String: TrackerRef]?,
                                  health: [String: HealthDeviceEntry]) -> CheckinRow {
        let count = byUri.map { askedTrackers(c, $0, health: health).count } ?? c.raw["trackers"]?.arrayValue?.count ?? 0
        return CheckinRow(id: c.id, title: checkinName(c),
                          subtitle: "\(scheduleWords(c, device: device)) · \(trackerCount(count))",
                          paused: c.paused == true, count: count)
    }

    // MARK: Pausing every check-in

    /// The local day `n` days after `now`.
    public func dayAfter(_ now: Date, _ n: Int = 1) -> String { cal.dayKey(cal.addingDays(n, to: cal.startOfDay(now))) }

    /// The instant a pause chosen as a day ends: its first local instant.
    public func pauseEnd(for dayKey: String?) -> Date? { dayKey.flatMap(CheckinModel(cal: cal).parseDay) }

    /// The day a pause ends in the reader's locale, with the year when it isn't
    /// `now`'s, and ", 14:00" when it doesn't end at midnight.
    public func untilWords(_ until: Date?, now: Date?) -> String {
        guard let until else { return "" }
        let p = cal.parts(of: until)
        let otherYear = now.map { cal.parts(of: $0).year != p.year } ?? false
        let day = words.string(until, otherYear ? .weekdayDayMonthYear : .weekdayDayMonth)
        return p.hour != 0 || p.minute != 0 ? "\(day), \(JSEpoch.pad2(p.hour)):\(JSEpoch.pad2(p.minute))" : day
    }

    /// A past or malformed end is not paused. An instance method where 04
    /// §3.11 has a static one, as `CheckinModel.isPaused`.
    public func pauseState(_ config: CheckinsValue?, now: Date?) -> PauseState {
        guard let now, let until = JSDate.parseMs(config?.pausedUntil, cal: cal), until > Double(JSEpoch.ms(now))
        else { return PauseState() }
        return PauseState(paused: true, until: JSEpoch.date(ms: Int(until)))
    }

    // MARK: Suggestions

    /// A new check-in's first time: 20:30, else 07:00, else 12:00, whichever
    /// this device doesn't use yet; else "".
    public static func suggestTime(_ taken: [String]) -> String {
        let taken = cleanTimes(taken)
        return ["20:30", "07:00", "12:00"].first { !taken.contains($0) } ?? ""
    }

    /// A time a check-in with these doesn't have yet: a suggested one, else an
    /// hour after its latest, and so on round the clock. A time picker has no
    /// empty state for a new slot to wait in, as the web's field does.
    public static func freeTime(_ taken: [String]) -> String {
        let taken = cleanTimes(taken), suggested = suggestTime(taken)
        guard suggested.isEmpty, let latest = CheckinModel.parseClock(taken.last) else { return suggested }
        let hours = (1...24).map { (latest + 60 * $0) % 1440 }
        return hours.map(clockText).first { !taken.contains($0) } ?? ""
    }

    /// "20:30", of minutes into the day.
    public static func clockText(_ minutes: Int) -> String {
        "\(JSEpoch.pad2(minutes / 60)):\(JSEpoch.pad2(minutes % 60))"
    }

    /// A name for it: the one that goes with `time`, else the first no other
    /// check-in uses; "" when all are taken.
    public static func suggestName(_ used: [String], time: String) -> String {
        let taken = used.map { GoalText.jsLowerCase(JSText.trim($0)) }
        let forTime = cleanClock(time).flatMap { ["07:00": "Morning", "12:00": "Midday", "20:30": "Evening"][$0] }
        return ([forTime].compactMap(\.self) + ["Evening", "Morning", "Midday", "Night", "Weekend review"])
            .first { name in !taken.contains { JSText.utf8Equal($0, name.lowercased()) } } ?? ""
    }

    // MARK: The draft

    /// The draft of a check-in, or of a new one (nil). `suggest` is the first
    /// time a `times` schedule offers.
    public static func draftFrom(_ c: CheckinDef?, device: CheckinDevice?, suggest: String = "20:30") -> CheckinDraft {
        let sc = c?.schedule ?? CheckinSchedule()
        let stored = sc.kindRaw.flatMap { $0.isEmpty ? nil : $0 } ?? "anytime"
        let kind = c == nil ? "times" : stored
        let count = clampCount(sc.raw["count"])
        let days = cleanDays(sc.raw["days"]?.arrayValue ?? [])
        let deviceTimes = cleanTimes(device?.times ?? [])
        var times = deviceTimes
        var timesCount: Int?
        if c != nil, kind == "times" {
            timesCount = count
            times += Array(repeating: "", count: max(0, count - times.count))
        } else if c == nil || times.isEmpty {
            times = [suggest]
        }
        return CheckinDraft(
            name: jsTruthy(c?.raw["name"]) ? jsString(c?.raw["name"]) : "", trackers: c?.trackers ?? [], kind: kind,
            // The device's times are sorted, so the spare ones are the latest.
            times: times, spare: times.indices.map { $0 >= timesCount ?? .max }, timesCount: timesCount,
            days: days.isEmpty ? allDays : days, draws: kind == "random" ? count : defaultDraws, window: windowOf(device),
            perPeriod: kind == "count" ? count : defaultPerPeriod,
            period: kind == "count" ? sc.effectivePeriod.rawValue : "week", paused: c?.paused == true,
            original: c == nil ? nil : sc)
    }

    /// Add a slot of the count's own: it asks one more time a day. nil when it
    /// has as many as it can.
    public static func addTimeSlot(_ d: CheckinDraft) -> DraftSlotPatch? {
        guard d.times.count < maxTimes else { return nil }
        return DraftSlotPatch(times: d.times + [""], spare: spareFlags(d) + [false],
                              timesCount: d.timesCount.map { min(maxTimes, clamp($0) + 1) })
    }

    /// Take slot `i` out. One of the count's own asks one fewer, never fewer
    /// than once (a spare one then becomes the count's own); a spare one leaves
    /// the count, since it was never asked. nil when there is no slot `i`.
    public static func removeTimeSlot(_ d: CheckinDraft, at i: Int) -> DraftSlotPatch? {
        guard d.times.indices.contains(i) else { return nil }
        var times = d.times
        var spare = spareFlags(d)
        times.remove(at: i)
        let wasSpare = spare.remove(at: i)
        if times.isEmpty { (times, spare) = ([""], [false]) }
        guard let stored = d.timesCount else {
            return DraftSlotPatch(times: times, spare: spare.map { _ in false }, timesCount: nil)
        }
        let count = max(1, clamp(stored) - (wasSpare ? 0 : 1))
        if !spare.contains(false) { spare[0] = false }
        return DraftSlotPatch(times: times, spare: spare, timesCount: min(count, times.count))
    }

    /// The line under a stored check-in's times when they don't line up with
    /// its count, else "".
    public static func timesNote(_ d: CheckinDraft) -> String {
        guard d.kind == "times", let stored = d.timesCount else { return "" }
        let count = clamp(stored)
        let filled = cleanTimes(d.times).count
        if filled > count {
            let often = howMany(.int(count)).lowercased()
            return "It asks \(often) a day, so this device uses the earliest \(count == 1 ? "one" : "\(count)")."
        }
        return filled < count
            ? "A time left empty isn’t set on this device, so that one shows up when you open the app." : ""
    }

    /// The draft's schedule as the record holds it: never a clock time, and no
    /// `days` for every day.
    public static func scheduleFromDraft(_ d: CheckinDraft) -> CheckinSchedule {
        func onDays(_ schedule: JSONObject) -> CheckinSchedule {
            var s = CheckinSchedule(raw: schedule)
            let days = cleanDays(d.days.map(JSONValue.int))
            if !days.isEmpty, days.count < 7 { s.days = days }
            return s
        }
        switch ScheduleKind(rawValue: d.kind) {
        case .times:
            return onDays(["kind": "times", "count": .int(d.timesCount.map(clamp) ?? max(1, cleanTimes(d.times).count))])
        case .random:
            return onDays(["kind": "random", "count": .int(clamp(d.draws))])
        case .count:
            return CheckinSchedule(raw: ["kind": "count", "count": .int(clamp(d.perPeriod)),
                                         "period": d.period == "week" ? "week" : "day"])
        case .anytime:
            return CheckinSchedule(raw: ["kind": "anytime"])
        case nil:
            // A kind a newer build wrote: kept whole.
            return d.original ?? CheckinSchedule(raw: ["kind": "anytime"])
        }
    }

    /// What this device keeps: every time it has, never cut to the count, or
    /// the window.
    public static func deviceFromDraft(_ d: CheckinDraft) -> DeviceFromDraft {
        switch ScheduleKind(rawValue: d.kind) {
        case .times: DeviceFromDraft(touches: true, times: cleanTimes(d.times))
        case .random: DeviceFromDraft(touches: true, window: CheckinWindow(from: cleanClock(d.window.from), to: cleanClock(d.window.to)))
        case .count, .anytime: DeviceFromDraft(touches: true)
        case nil: DeviceFromDraft(touches: false)
        }
    }

    /// The questions this page changed, with the trackers they belong to. One
    /// that wasn't edited here, or reads as the tracker's own, isn't written,
    /// so a question changed on another device is never put back.
    public static func promptChanges(_ d: CheckinDraft, _ byUri: [String: TrackerRef]) -> [(tracker: TrackerRef, prompt: String)] {
        d.trackers.compactMap { uri in
            guard let t = byUri[uri], let edited = d.prompts[uri] else { return nil }
            let next = JSText.trim(edited)
            return JSText.utf8Equal(next, text(t.value["prompt"])) ? nil : (t, next)
        }
    }

    /// What Save would write to the record and this device, as one string to
    /// compare; "" for no draft. The keys are sorted, so it isn't the web's
    /// string, only equal when that is.
    public static func draftKey(_ d: CheckinDraft?) -> String {
        guard let d else { return "" }
        let device = deviceFromDraft(d)
        let kept: JSONObject = device.touches ? [
            "times": device.times?.json ?? .null,
            "window": device.window.map { ["from": $0.from?.json ?? .null, "to": $0.to?.json ?? .null] } ?? .null,
        ] : [:]
        return OrderedJSON([
            "name": .string(JSText.trim(d.name)), "trackers": d.trackers.json, "schedule": scheduleFromDraft(d).json,
            "device": .object(kept), "paused": .bool(d.paused),
        ]).stringify()
    }

    /// Is anything unsaved, against the draft the page started from?
    public static func isDirty(_ d: CheckinDraft?, initial: CheckinDraft?, _ byUri: [String: TrackerRef]) -> Bool {
        guard let d else { return false }
        return !JSText.utf8Equal(draftKey(d), draftKey(initial)) || !promptChanges(d, byUri).isEmpty
    }

    /// The URIs Save keeps: public `at://` ones, once each.
    public static func savedTrackerUris(_ l: [String]) -> [String] {
        CheckinModel.unique(l).filter { $0.utf8.starts(with: "at://".utf8) && !SpaceURI.isSpace($0) }
    }

    /// What stops the draft saving, in words by field; empty when it can.
    /// `asked` is how many of its trackers a card would ask, `missing` how many
    /// of its URIs name trackers that are gone. A stored `times` check-in may
    /// have no time on this device; a new one needs one.
    public static func validateDraft(_ d: CheckinDraft, asked: Int? = nil, missing: Int = 0,
                                     nameHint: String = "Evening") -> DraftErrors {
        var errors: DraftErrors = [:]
        if JSText.trim(d.name).isEmpty {
            errors["name"] = nameHint.isEmpty ? "Give it a name." : "Give it a name, like \(nameHint)."
        }
        let over = savedTrackerUris(d.trackers).count - maxCheckinTrackers
        if (asked ?? d.trackers.count) == 0 {
            errors["trackers"] = "Pick at least one tracker to ask about."
        } else if over > 0 {
            let gone = missing > 0 ? ", counting \(missing) deleted \(missing == 1 ? "one" : "ones") it still lists" : ""
            errors["trackers"] = "A check-in can ask up to \(maxCheckinTrackers) trackers\(gone). Take \(over) out."
        }
        let kind = ScheduleKind(rawValue: d.kind)
        if kind == .times {
            let filled = d.times.compactMap(cleanClock)
            if d.timesCount == nil, filled.isEmpty {
                errors["times"] = "Add a time, like 20:30."
            } else if Set(filled).count < filled.count {
                errors["times"] = "Two of the times are the same. Change one or take it out."
            }
        }
        if kind == .times || kind == .random, cleanDays(d.days.map(JSONValue.int)).isEmpty {
            errors["days"] = "Pick at least one day."
        }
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

    /// Does a random window run past midnight (22:00 to 02:00)?
    public static func windowCrossesMidnight(_ w: CheckinWindow?) -> Bool {
        guard let from = CheckinModel.parseClock(cleanClock(w?.from)), let to = CheckinModel.parseClock(cleanClock(w?.to))
        else { return false }
        return to < from
    }

    // MARK: The trackers in a check-in

    /// Why a check-in won't ask a tracker it lists or could list, "" when it
    /// would. A public record must never hold a space URI (the leak rule).
    public static func notAskedWhy(_ t: TrackerRef?, device: HealthDeviceEntry?) -> String {
        guard let t else { return "" }
        if inSpace(t) { return "In a space, so it can’t be added: anyone can look up a check-in" }
        if Connections.hasConnection(t) {
            let collection = t.value["connection"]?.objectValue?["collection"]
            return "Logs itself from \(TrackerPage.sourceName(jsString(collection))), so a check-in doesn’t ask it"
        }
        if Connections.logsItself(t, device: device) { return "Logs itself from Apple Health, so a check-in doesn’t ask it" }
        if jsTruthy(t.value["archivedAt"]) { return "Archived, so it isn’t asked" }
        return t.isReadOnly ? "Read only, so it isn’t asked" : ""
    }

    /// Every tracker the form can offer, by name, the ones that can't be added
    /// last. An archived one, or one past the free limit (D-43), is offered only
    /// while it is in the check-in, and one in it that logs itself can still be
    /// taken out.
    public static func trackerChoices(_ t: [TrackerRef], included: [String], health: [String: HealthDeviceEntry]) -> [TrackerChoice] {
        t.compactMap { t -> TrackerChoice? in
            guard !t.uri.isEmpty else { return nil }
            let on = included.contains { JSText.utf8Equal($0, t.uri) }
            let archived = t.isReadOnly
            if archived, !on { return nil }
            let device = health[t.uri], connected = Connections.logsItself(t, device: device)
            return TrackerChoice(uri: t.uri, name: named(t.value["name"]), color: TrackerLabels.colorIdOf(t), included: on,
                                 blocked: inSpace(t) ? .space : connected && !on ? .connected : nil, archived: archived,
                                 connected: connected, why: notAskedWhy(t, device: device))
        }
        .stableSorted { a, b in
            if (a.blocked == nil) != (b.blocked == nil) { return a.blocked == nil }
            let byName = jsLocaleCompareBase(a.name, b.name)
            return byName != 0 ? byName < 0 : jsLocaleCompare(a.uri, b.uri) < 0
        }
    }

    /// The trackers in ask order that the form shows. A missing one stays in
    /// the draft untouched, so nothing is rewritten silently.
    public static func orderRows(_ list: [String], _ byUri: [String: TrackerRef], health: [String: HealthDeviceEntry]) -> [OrderRow] {
        CheckinModel.unique(list).compactMap { uri in
            guard let t = byUri[uri], !inSpace(t) else { return nil }
            let device = health[uri]
            return OrderRow(uri: uri, tracker: t, name: named(t.value["name"]), color: TrackerLabels.colorIdOf(t),
                            archived: t.isReadOnly, connected: Connections.logsItself(t, device: device), asked: canAsk(t, device: device),
                            why: notAskedWhy(t, device: device))
        }
    }

    /// How many of a list's trackers a check-in would ask, and how many of its
    /// URIs name trackers that are gone.
    public static func trackerCounts(_ list: [String], _ byUri: [String: TrackerRef],
                                     health: [String: HealthDeviceEntry]) -> (asked: Int, missing: Int) {
        let uris = savedTrackerUris(list)
        return (uris.count { canAsk(byUri[$0], device: health[$0]) }, uris.count { byUri[$0] == nil })
    }

    /// Add a tracker at the end of the ask order, or take it out. One in a
    /// space, or that logs itself, is refused: the list comes back as it was.
    public static func toggleIn(_ list: [String], uri: String, on: Bool, _ byUri: [String: TrackerRef],
                                health: [String: HealthDeviceEntry]) -> [String] {
        let without = list.filter { !JSText.utf8Equal($0, uri) }
        guard on else { return without }
        if let t = byUri[uri], inSpace(t) || Connections.logsItself(t, device: health[uri]) { return list }
        return without + [uri]
    }

    /// Move a tracker one place up (`delta` below 0) or down among the rows the
    /// form shows, swapping it with its shown neighbour; hidden URIs keep their
    /// places. `index` is its new 0-based place among the shown; nil when it
    /// can't move that way.
    public static func moveIn(_ list: [String], uri: String, delta: Int, isShown: (String) -> Bool = { _ in true })
        -> (list: [String], index: Int, total: Int)? {
        func place(_ s: String, in l: [String]) -> Int? { l.firstIndex { JSText.utf8Equal($0, s) } }
        let shown = list.filter(isShown)
        guard let from = place(uri, in: shown) else { return nil }
        let to = from + (delta < 0 ? -1 : 1)
        guard shown.indices.contains(to), let a = place(uri, in: list), let b = place(shown[to], in: list) else { return nil }
        var moved = list
        moved.swapAt(a, b)
        return (moved, to, shown.count)
    }

    /// Drag a tracker to stand before `next` among the rows the form shows, or
    /// last; hidden URIs keep their places. `delta` is which way it went; nil
    /// when it is there already.
    public static func dropIn(_ list: [String], uri: String, before next: String?, isShown: (String) -> Bool = { _ in true })
        -> (list: [String], delta: Int, index: Int, total: Int)? {
        var shown = list.filter(isShown)
        guard let from = shown.firstIndex(where: { JSText.utf8Equal($0, uri) }), next.map({ !JSText.utf8Equal($0, uri) }) ?? true
        else { return nil }
        shown.remove(at: from)
        let to = next.flatMap { next in shown.firstIndex { JSText.utf8Equal($0, next) } } ?? shown.count
        guard to != from else { return nil }
        shown.insert(uri, at: to)
        var moved = shown.makeIterator()
        return (list.map { isShown($0) ? moved.next() ?? $0 : $0 }, to < from ? -1 : 1, to, shown.count)
    }

    /// What a move says to a screen reader: "Run moved up, 2 of 6."
    public static func movedWords(_ name: String, delta: Int, index: Int, total: Int) -> String {
        "\(name) moved \(delta < 0 ? "up" : "down"), \(index + 1) of \(total)."
    }
}

extension CheckinSetup {
    private static let defaultDraws = 3
    private static let defaultPerPeriod = 2

    private static func clamp(_ n: Int) -> Int { min(CheckinModel.maxCount, max(1, n)) }

    /// `clampCount(n)`: `Number(n)` cut to a whole number and clamped to 1…24;
    /// 1 when it isn't a finite one.
    private static func clampCount(_ n: JSONValue?) -> Int {
        let x = jsNumber(n)
        return x.isFinite ? Int(min(Double(CheckinModel.maxCount), max(1, x.rounded(.towardZero)))) : 1
    }

    /// Distinct clock times, sorted (a "HH:MM" sorts as its time).
    static func clockTimes(_ l: [String?]) -> [String] { Set(l.compactMap(cleanClock)).sorted() }

    /// `String(x || '').trim()`.
    static func text(_ v: JSONValue?) -> String { jsTruthy(v) ? JSText.trim(jsString(v)) : "" }

    /// The same, or "Untitled".
    private static func named(_ v: JSONValue?) -> String {
        let name = text(v)
        return name.isEmpty ? "Untitled" : name
    }

    /// The draft's spare flags, one a slot. Flags that no longer line up with
    /// the times read as `draftFrom` lays them out: the slots past the count.
    private static func spareFlags(_ d: CheckinDraft) -> [Bool] {
        if d.spare.count == d.times.count { return d.spare }
        let count = d.timesCount.map(clamp) ?? .max
        return d.times.indices.map { $0 >= count }
    }

    private static func inSpace(_ t: TrackerRef) -> Bool { !(t.space ?? "").isEmpty || SpaceURI.isSpace(t.uri) }
}
