// Home's words (docs/ios/port/05-utils-trackers.md §2.10; the first part of
// `src/utils/homeModel.js`; vectors §5.8): the greeting and the date line,
// how long a check-in takes, its streak, and how names join in a sentence.
// The rest of Home's model is beside this file: which check-in is the hero
// and what is left from last night (`HomeModel+Checkins`), what was logged
// today and each tracker's line (`HomeModel+Today`), the week as a table
// (`HomeModel+Ledger`), and the friends and the challenge beside it
// (`HomeModel+Social`).
//
// Everything is worked out from the store's records and `now`: nothing here
// reads a clock. The check-in rules are `CheckinModel`'s; this only decides
// which of its answers Home shows, and in what words.

import Foundation

public enum HomeModel {
    /// `SOON_MINUTES`: a set time this close reads as due ("6 to go").
    public static let soonMinutes = CheckinModel.soonMinutes
    /// `EVENING_FROM`: what is asked from here on is "tonight", before it
    /// "today".
    public static let eveningFrom = "17:00"
    static let eveningMinutes = 17 * 60

    /// `dueSoon(checkin, next, now)`: whether an upcoming occurrence reads as
    /// due now. The sidebar's next check-in asks the same question, so the
    /// two never disagree.
    public static func dueSoon(_ checkin: CheckinDef?, _ next: SlotState?, now: Date, cal: JSCalendar) -> Bool {
        CheckinModel(cal: cal).dueSoon(checkin, next, now: now)
    }

    /// `partOfDay(now)`: "morning" before noon, "afternoon" before six, then
    /// "evening".
    public static func partOfDay(_ now: Date, cal: JSCalendar) -> String {
        switch cal.parts(of: now).hour {
        case ..<12: "morning"
        case ..<18: "afternoon"
        default: "evening"
        }
    }

    /// `remindsHere(checkin, device, live)`: whether this device reminds you
    /// about it: its switch is on here, it has moments to remind at, and
    /// reminders can reach this device now (`live`). Words mention a reminder
    /// only then.
    public static func remindsHere(_ checkin: CheckinDef?, device: CheckinDevice?, live: Bool = true) -> Bool {
        live && device?.remind == true && Reminders.eligibility(checkin, device: device) == .ok
    }

    /// `greetingFor(now)`: "Good evening".
    public static func greetingFor(_ now: Date, cal: JSCalendar) -> String { "Good \(partOfDay(now, cal: cal))" }

    /// `dateLine(now, locale)`: "Sunday 18 October", in the locale's own words
    /// and order.
    public static func dateLine(_ now: Date, cal: JSCalendar, locale: Locale) -> String {
        DateWords(locale: locale, cal: cal).string(now, .weekdayDayMonth)
    }

    /// `checkinTitle(checkin)`: "Evening check-in".
    public static func checkinTitle(_ checkin: CheckinDef?) -> String {
        let raw = checkin?.raw["name"]
        let name = jsTruthy(raw) ? JSText.trim(jsString(raw)) : ""
        return name.isEmpty ? "Your check-in" : "\(name) check-in"
    }

    /// `timeWords(seconds)`: "Under a minute", "About a minute", "About 2
    /// minutes".
    public static func timeWords(_ seconds: Double) -> String {
        let s = seconds.isNaN ? 0 : seconds
        if s < 60 { return "Under a minute" }
        let m = jsRound(s / 60)
        return m <= 1 ? "About a minute" : "About \(jsNumberString(m)) minutes"
    }

    public static func timeWords(_ seconds: Int) -> String { timeWords(Double(seconds)) }

    /// `streakText(st)`: "23-day streak", "6-week streak", "" for none.
    public static func streakText(_ streak: StreakResult?) -> String {
        guard let streak, streak.length > 0 else { return "" }
        return "\(streak.length)-\(streak.unit == .week ? "week" : "day") streak"
    }

    /// `weekdayOf(day)`: "Sunday", in English as the rest of the words are; ""
    /// for what isn't a day.
    public static func weekdayOf(_ day: String?, cal: JSCalendar) -> String {
        guard let day, let d = CheckinModel(cal: cal).parseDay(day) else { return "" }
        return Dates.dayLong[cal.parts(of: d).weekday0]
    }

    /// `listWords(names)`: "Water, Run and Mood".
    public static func listWords(_ names: [String]) -> String {
        let names = names.filter { !$0.isEmpty }
        guard names.count > 1 else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(names[names.count - 1])"
    }

    /// `randomStretch(window, count, k)`: the stretch of the day a random
    /// check-in's moment `k` of `count` falls in, as clocks: the window cut
    /// into equal parts, as the moments are drawn. It tells the stretch and
    /// never the moment, so the moment stays a surprise.
    public static func randomStretch(_ window: CheckinWindow?, count: Int, k: Int) -> (from: String, to: String) {
        var start = CheckinModel.parseClock(window?.from), end = CheckinModel.parseClock(window?.to)
        if start == nil || end == nil || start == end || (start ?? 0) >= 1440 {
            start = CheckinModel.parseClock(CheckinModel.defaultRandomWindow.from)
            end = CheckinModel.parseClock(CheckinModel.defaultRandomWindow.to)
        }
        let from = Double(start ?? 0), to = Double(end ?? 0)
        let span = (to <= from ? to + 1440 : to) - from
        let n = max(1, count), i = min(n, max(1, k)), w = span / Double(n)
        return (clock(from + w * Double(i - 1)), clock(from + w * Double(i)))
    }

    private static func clock(_ minutes: Double) -> String {
        let m = (Int(jsRound(minutes)) % 1440 + 1440) % 1440
        return "\(JSEpoch.pad2(m / 60)):\(JSEpoch.pad2(m % 60))"
    }

    // MARK: Shared

    /// `untilWords(d)`: "noon" for 12:00, else "07:00".
    static func untilWords(_ d: Date?, _ cal: JSCalendar) -> String {
        guard let d else { return "noon" }
        let p = cal.parts(of: d)
        return p.hour == 12 && p.minute == 0 ? "noon" : "\(JSEpoch.pad2(p.hour)):\(JSEpoch.pad2(p.minute))"
    }

    /// Minutes past local midnight.
    static func minutes(_ d: Date, _ cal: JSCalendar) -> Int {
        let p = cal.parts(of: d)
        return p.hour * 60 + p.minute
    }

    /// `configOf(config).list`: the check-ins with an id.
    static func list(_ config: CheckinsValue?) -> [CheckinDef] { (config?.checkins ?? []).filter { $0.id != nil } }

    static func isLive(_ t: TrackerRef) -> Bool { !jsTruthy(t.value["archivedAt"]) }

    /// A tracker's name, or "Untitled".
    static func name(_ t: TrackerRef?) -> String { t?.nameWord(or: "Untitled") ?? "Untitled" }

    static func pageCount(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
}
