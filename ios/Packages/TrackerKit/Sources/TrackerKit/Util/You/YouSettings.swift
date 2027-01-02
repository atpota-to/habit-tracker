// You and settings (docs/ios/port/05-utils-trackers.md §2.31, vectors §5.14;
// `src/utils/youSettings.js`): the words each settings row prints, the
// choices its sheet offers, the level card's figures and note, the badges'
// look, and how XP was earned.
//
// Pure: the screens pass the store's records in. A preference is read through
// `PreferencesValue`'s read defaults, so a word this build doesn't know reads
// as the JS reads it. `backParent`, which check-you.mjs tests beside these, is
// `hooks/useYouBack.js`' (13's).

import Foundation

// MARK: Models

/// One choice a settings sheet offers.
public struct SettingChoice<Value: Sendable & Hashable>: Sendable, Hashable, Identifiable {
    public var value: Value
    public var title: String
    public var description: String
    /// "Default" on the choice the app starts with; nil for none.
    public var badge: String?
    public var id: Value { value }

    public init(_ value: Value, _ title: String, _ description: String, badge: String? = nil) {
        self.value = value
        self.title = title
        self.description = description
        self.badge = badge
    }
}

/// One of the pause sheet's "Until" choices.
public struct PauseChoice: Sendable, Hashable, Identifiable {
    public enum Length: String, Sendable, CaseIterable { case tomorrow, week, fortnight, pick }

    public var value: Length
    public var title: String
    public var description: String
    /// The day they come back; "" for a day you pick.
    public var day: String
    public var id: Length { value }

    public init(value: Length, title: String, description: String, day: String) {
        self.value = value
        self.title = title
        self.description = description
        self.day = day
    }
}

/// What a pause chosen in the sheet comes to.
public enum PauseEnd: Sendable, Hashable {
    /// The chosen day's local midnight, and that day in words.
    case until(Date, words: String)
    /// Why it can't start.
    case problem(String)
}

/// Your current check-in streak.
public struct YourStreak: Sendable, Hashable {
    public var length: Int
    public var unit: SchedulePeriod

    public init(length: Int, unit: SchedulePeriod) {
        self.length = length
        self.unit = unit
    }
}

/// `levelCardProps`' reading: what the level card prints.
public struct LevelCardModel: Sendable, Hashable {
    public var level: Int
    /// "" without one.
    public var title: String
    /// The number itself, which the card prints in the locale's digits; nil
    /// when there is no next level to say.
    public var xpToNext: Int?
    public var nextLevel: Int
    /// 0...1.
    public var progress: Double
    /// "Level 9, Committed. 340 XP to 10.": the card's words in the order it
    /// prints them.
    public var label: String
}

/// A badge as the app draws it: an icon on a label's tint, its name, and how
/// it is earned in plain words.
public struct BadgeLook: Sendable, Hashable, Identifiable {
    public var id: String
    /// The icon's name in the design system.
    public var icon: String
    public var color: TrackerLabel
    public var name: String
    public var how: String
}

/// How far along a badge still to earn is.
public struct BadgeAlong: Sendable, Hashable {
    public var n: Int
    public var at: Int
    /// "24 of 30".
    public var words: String
    public var share: Double { Double(n) / Double(at) }
}

/// One still to earn; `along` once it is begun.
public struct LockedBadge: Sendable, Hashable, Identifiable {
    public var look: BadgeLook
    public var along: BadgeAlong?
    public var id: String { look.id }
}

/// `badgeGallery`'s reading. Badges come in families (a streak of 7, 30, 100
/// and 365 days; D-46).
public struct BadgeGallery: Sendable, Hashable {
    /// Every one earned, in the catalogue's order.
    public var earned: [BadgeLook]
    /// The ones to choose from, in the same order: of a family only the
    /// furthest, and the one worn.
    public var wear: [BadgeLook]
    /// Still to earn: only the next of each family, the nearest first.
    public var locked: [LockedBadge]
    /// How many there are.
    public var total: Int
    /// The worn badge, only while it is still earned.
    public var wearing: BadgeLook?
    /// The worn badge once it is no longer earned (its trackers deleted, the
    /// people unfollowed), so the screen can offer to take it off.
    public var lost: BadgeLook?
}

/// One line of how XP was earned.
public struct XPRow: Sendable, Hashable, Identifiable {
    public var key: String
    public var title: String
    /// "142 logs × 12 XP".
    public var detail: String
    public var xp: Int
    /// "1,704 XP".
    public var xpText: String
    public var id: String { key }
}

/// What a check-in's answers earned (D-46).
public struct EarnedWords: Sendable, Hashable {
    /// "36 XP".
    public var value: String
    /// "140 to level 8".
    public var rule: String
}

/// You's head: the name, and whether the handle goes under it.
public struct YouName: Sendable, Hashable {
    public var name: String
    public var showHandle: Bool
}

/// A blocked account as its row names it.
public struct BlockedAccountWords: Sendable, Hashable {
    public var name: String
    /// The handle under the name; nil when the name is the handle.
    public var sub: String?
    /// The account in the Unblock button and the toast.
    public var who: String
    /// What stands in on the avatar when there is no name to draw from.
    public var initials: String?
}

// MARK: Row values

public enum YouSettings {
    /// "3" check-ins, "None" with none, "" while the record is unknown.
    public static func checkinsWord(_ count: Int, known: Bool = true) -> String {
        guard known else { return "" }
        return count > 0 ? String(count) : "None"
    }

    public static func visibilityWord(_ visibility: TrackerVisibility) -> String {
        visibilityWords(visibility).title
    }

    /// The two choices for "New trackers start as" (D-6), in the words New
    /// tracker uses; Public is the app's default. A health tracker takes
    /// neither (D-35).
    public static func visibilityChoices() -> [SettingChoice<TrackerVisibility>] {
        [TrackerVisibility.public, .unlisted].map { v in
            let words = visibilityWords(v)
            return SettingChoice(v, words.title, words.description, badge: v == .public ? "Default" : nil)
        }
    }

    /// Under them.
    public static let visibilitySheetWords = "Each tracker can change it later, in its own settings. "
        + "Copies start this way too, unless your original is off your profile. Health trackers always ask."

    private static func visibilityWords(_ visibility: TrackerVisibility) -> TrackerVisibilityWords {
        visibility == .public ? .public : .unlisted
    }

    /// Who can like and reply: absent is everyone.
    public static func engagementOf(_ preferences: PreferencesValue?) -> Engagement {
        preferences?.effectiveDefaultEngagement ?? .everyone
    }

    public static func engagementWord(_ mode: Engagement) -> String { mode.label }

    /// The choices for who can like and reply, each with its line.
    public static func engagementChoices() -> [SettingChoice<Engagement>] {
        Engagement.options.map { option in
            let line = switch option.value {
            case .everyone: "Anyone can like and reply."
            case .followers: "Only people who follow you."
            case .following: "Only people you follow."
            case .mutuals: "Only people you follow who follow you back."
            case .nobody: "No new likes or replies."
            }
            return SettingChoice(option.value, option.label, line)
        }
    }

    /// The account's default for who can like and reply is only what a NEW
    /// tracker is stamped with (docs/MODERATION.md §2). The row is one line,
    /// so its sheet says what the choice reaches, first, before the options.
    public static let engagementSheetWords =
        "New trackers start with this. Each tracker can change it in its own settings."

    /// The toast after "Use it for all", a sentence for each mode; `n` is how
    /// many trackers it stamped. A mode this build doesn't know (nil) reads as
    /// everyone.
    public static func engagementAppliedWords(_ mode: Engagement?, _ n: Int) -> String {
        let count = max(0, n)
        let who: String
        switch mode ?? .everyone {
        case .everyone: who = "Anyone"
        case .followers: who = "Only people who follow you"
        case .following: who = "Only people you follow"
        case .mutuals: who = "Only people you follow who follow you back"
        case .nobody:
            return "No one can like or reply on \(count == 1 ? "your tracker" : "any of your \(count) trackers") now."
        }
        return "\(who) can like and reply on \(count == 1 ? "your tracker" : "all \(count) trackers") now."
    }

    /// Show my streak on my profile (D-10, D-16): only a plain yes shows it.
    public static func showStreakOf(_ preferences: PreferencesValue?) -> Bool {
        preferences?.effectiveShowStreak ?? false
    }

    public static func onOffWord(_ on: Bool) -> String { on ? "On" : "Off" }

    /// D-10's line with the streak setting: the records stay public either
    /// way. The row is one line, so its sheet says it, under the choice.
    public static let streakHonestyFull = "Check-in records are public, so anyone can still work out your streak."

    // MARK: Email (D-41)

    /// Email newsletter (`emailNewsChoices`).
    public static func emailNewsChoices() -> [SettingChoice<Bool>] {
        [
            SettingChoice(true, "On", "Get our newsletter: tips and what’s new in the app, now and then."),
            SettingChoice(false, "Off", "No newsletter. We’ll still email you about your account if we need to."),
        ]
    }

    /// Email notifications (`emailNotificationChoices`).
    public static func emailNotificationChoices() -> [SettingChoice<Bool>] {
        [
            SettingChoice(true, "On", "Get notifications by email as well as in the app."),
            SettingChoice(false, "Off", "Notifications stay in the app."),
        ]
    }

    /// Where either goes (`emailSheetWords`); "" with no address.
    public static func emailSheetWords(_ email: String?) -> String {
        guard let email, !email.isEmpty else { return "" }
        return "Sent to \(email), the address your account host shares with us. Change it with your account host."
    }

    /// A choice that wasn't kept (`useEmailChoices`).
    public static let emailChoiceFailed = "Couldn’t save your email choice. Try again."

    /// Show my streak on my profile, each choice with what it does here.
    public static func streakChoices() -> [SettingChoice<Bool>] {
        [
            SettingChoice(true, "On", "Your check-in streak shows on your profile in this app."),
            SettingChoice(false, "Off", "This app keeps it off your profile."),
        ]
    }

    /// The theme row (D-5).
    public static func themeWord(_ choice: ThemePreference) -> String {
        switch choice {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    public static func themeChoices() -> [SettingChoice<ThemePreference>] {
        [
            SettingChoice(.system, "System", "Follows this device’s light or dark setting."),
            SettingChoice(.light, "Light", "Always light."),
            SettingChoice(.dark, "Dark", "Always dark."),
        ]
    }

    /// Units (D-24): the account's choice, else the device's region, which is
    /// what shows selected; nothing is written until a choice is made.
    public static func unitsOf(_ preferences: PreferencesValue?, locale: Locale) -> UnitSystem {
        Units.systemFromPreference(preferences?.unitsRaw, locale: locale)
    }

    public static func unitsWord(_ system: UnitSystem) -> String { system.words }

    public static func unitsChoices() -> [SettingChoice<UnitSystem>] {
        [
            SettingChoice(.metric, "Metric", "km, kg, °C"),
            SettingChoice(.imperial, "Imperial", "mi, lb, °F"),
        ]
    }

    /// Keyboard shortcuts, on this device only (D-17).
    public static func shortcutChoices() -> [SettingChoice<Bool>] {
        [
            SettingChoice(true, "On", "Space starts a check-in on Home, N makes a tracker, / searches, "
                + "and a check-in answers to 1 to 5, N and L."),
            SettingChoice(false, "Off", "No single-key shortcuts. Tab and Enter still reach everything."),
        ]
    }

    /// Posting to Bluesky as you log, for every tracker at once.
    public static func autoShareChoices() -> [SettingChoice<Bool>] {
        [
            SettingChoice(true, "On", "Trackers set to post to Bluesky do, on your own account."),
            SettingChoice(false, "Paused", "Nothing posts, whatever each tracker is set to."),
        ]
    }

    /// "2 new" for the unread count, "" with none.
    public static func notificationsWord(_ unread: Int) -> String { unread > 0 ? "\(unread) new" : "" }

    /// "2" blocked accounts, "None" with none.
    public static func blockedWord(_ count: Int) -> String { count > 0 ? String(count) : "None" }
}

// MARK: Pause check-ins

public extension YouSettings {
    /// The day `n` days after `now`, as a key.
    static func dayAfterKey(_ now: Date, _ n: Int = 1, cal: JSCalendar) -> String {
        let today = cal.parts(of: now)
        return cal.dayKey(cal.make(today.year, today.month0, today.day + n))
    }

    /// Local midnight that starts a day key; nil when it is no real day.
    static func startOfDayKey(_ key: String?, cal: JSCalendar) -> Date? {
        let digits = Array((key ?? "").utf8)
        guard digits.count == 10, digits[4] == UInt8(ascii: "-"), digits[7] == UInt8(ascii: "-") else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            var n = 0
            for byte in digits[range] {
                guard (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) else { return nil }
                n = n * 10 + Int(byte - UInt8(ascii: "0"))
            }
            return n
        }
        guard let y = number(0..<4), let m = number(5..<7), let d = number(8..<10) else { return nil }
        let date = cal.make(y, m - 1, d)
        let parts = cal.parts(of: date)
        return parts.month0 == m - 1 && parts.day == d ? date : nil
    }

    /// "Monday 19 October", with the year when it isn't `now`'s.
    static func longDay(_ date: Date?, now: Date, cal: JSCalendar, locale: Locale) -> String {
        day(date, now, cal, locale, .weekdayDayMonth, .weekdayDayMonthYear)
    }

    /// "Mon 26 Oct": the short day a row has room for.
    static func shortDay(_ date: Date?, now: Date, cal: JSCalendar, locale: Locale) -> String {
        day(date, now, cal, locale, .weekdayMonthDayShort, .weekdayMonthDayYearShort)
    }

    private static func day(_ date: Date?, _ now: Date, _ cal: JSCalendar, _ locale: Locale,
                            _ sameYear: DateTemplate, _ otherYear: DateTemplate) -> String {
        guard let date else { return "" }
        let template = cal.parts(of: now).year == cal.parts(of: date).year ? sameYear : otherYear
        return DateWords(locale: locale, cal: cal).string(date, template)
    }

    /// Are the account's check-ins paused at `now`?
    static func pauseOf(_ checkins: CheckinsValue?, now: Date, cal: JSCalendar) -> PauseState {
        guard let until = JSDate.parseMs(checkins?.pausedUntil, cal: cal), until > Double(JSEpoch.ms(now)) else {
            return PauseState()
        }
        return PauseState(paused: true, until: JSEpoch.date(ms: Int(until)))
    }

    /// The row's value: "Off", "Until tomorrow", or "Until Mon 26 Oct", the
    /// day they come back.
    static func pauseWord(_ pause: PauseState?, now: Date, cal: JSCalendar, locale: Locale) -> String {
        guard let pause, pause.paused, let until = pause.until else { return "Off" }
        let parts = cal.parts(of: until)
        if cal.dayKey(until) == dayAfterKey(now, cal: cal), parts.hour == 0, parts.minute == 0 { return "Until tomorrow" }
        return "Until \(shortDay(until, now: now, cal: cal, locale: locale))"
    }

    /// The "Until" choices: check-ins come back on that day, at midnight.
    static func pauseChoices(now: Date, cal: JSCalendar, locale: Locale) -> [PauseChoice] {
        func at(_ value: PauseChoice.Length, _ title: String, _ days: Int) -> PauseChoice {
            let day = dayAfterKey(now, days, cal: cal)
            let words = longDay(startOfDayKey(day, cal: cal), now: now, cal: cal, locale: locale)
            return PauseChoice(value: value, title: title, description: "Back on \(words)", day: day)
        }
        return [
            at(.tomorrow, "Tomorrow", 1),
            at(.week, "A week from now", 7),
            at(.fortnight, "Two weeks from now", 14),
            PauseChoice(value: .pick, title: "A day you pick", description: "Check-ins come back that day.", day: ""),
        ]
    }

    /// When a pause chosen in the sheet ends, or why it can't start: nothing
    /// chosen, no day picked, a day that isn't after today, or one more than
    /// a year out.
    static func pauseEnd(_ choice: PauseChoice.Length?, pickedDay: String?, now: Date, cal: JSCalendar,
                         locale: Locale) -> PauseEnd {
        let day: String?
        switch choice {
        case nil: return .problem("Choose how long.")
        case .tomorrow?: day = dayAfterKey(now, 1, cal: cal)
        case .week?: day = dayAfterKey(now, 7, cal: cal)
        case .fortnight?: day = dayAfterKey(now, 14, cal: cal)
        case .pick?: day = pickedDay
        }
        guard let day, let start = startOfDayKey(day, cal: cal) else { return .problem("Pick a day.") }
        if Analytics.precedes(day, dayAfterKey(now, 1, cal: cal)) { return .problem("Pick a day after today.") }
        if Analytics.precedes(dayAfterKey(now, 366, cal: cal), day) { return .problem("Pick a day within a year.") }
        return .until(start, words: longDay(start, now: now, cal: cal, locale: locale))
    }
}

// MARK: The level card

public extension YouSettings {
    /// Your current check-in streak: the longest current one across your
    /// check-ins, or nil with none. A check-in's device settings say when
    /// yesterday's closes; nil leaves that to its schedule.
    static func yourStreak(_ checkins: CheckinsValue?, records: [OccurrenceRecord], now: Date,
                           devices: CheckinDeviceLookup? = nil, model: CheckinModel) -> YourStreak? {
        guard let checkins else { return nil }
        var best: YourStreak?
        for checkin in checkins.checkins ?? [] {
            guard let id = checkin.id, isValidCheckinId(id) else { continue }
            let opts = CheckinOptions(pausedUntil: checkins.pausedUntil, pauses: checkins.pauses, device: devices?[id])
            let streak = model.streak(checkin, records: records, now: now, opts: opts)
            if streak.length > best?.length ?? 0 { best = YourStreak(length: streak.length, unit: streak.unit) }
        }
        return best
    }

    /// The level card's note: "23 days checked in"; "" with no streak. Who
    /// sees it is the "Show my streak on my profile" row's to say.
    static func streakNote(_ streak: YourStreak?) -> String {
        guard let streak, streak.length > 0 else { return "" }
        return "\(JSFormat.pluralize(streak.length, streak.unit == .week ? "week" : "day")) checked in"
    }

    /// The level card, from a leveling summary; nil is level 1 with nothing
    /// known of the next.
    static func levelCardProps(_ leveling: LevelingSummary?, locale: Locale) -> LevelCardModel {
        levelCardProps(level: leveling?.level ?? 1, title: leveling?.title, into: leveling?.progress.into,
                       span: leveling?.progress.span, locale: locale)
    }

    /// The same from its figures.
    static func levelCardProps(level: Int, title: String?, into: Int?, span: Int?, locale: Locale) -> LevelCardModel {
        let level = max(1, level), title = title ?? ""
        let next = level == .max ? level : level + 1
        let words = LevelWords.make(level: level, title: title, into: into, span: span, locale: locale)
        let known = words.span > 0
        var label = "Level \(level)\(title.isEmpty ? "" : ", \(title)")."
        if known { label += " \(grouped(words.left, locale)) XP to \(next)." }
        return LevelCardModel(level: level, title: title, xpToNext: known ? words.left : nil, nextLevel: next,
                              progress: known ? Double(words.into) / Double(words.span) : 0, label: label)
    }

    /// The next title up and the level it comes at; nil at the top.
    static func nextTitle(_ level: Int) -> (title: String, level: Int)? {
        LevelCurve.titles.first { $0.minLevel > max(1, level) }.map { ($0.name, $0.minLevel) }
    }

    /// Achievements' note: "4,160 XP in all · Dedicated at level 10".
    static func levelNote(_ leveling: LevelingSummary?, locale: Locale) -> String {
        var note = "\(grouped(max(0, leveling?.xp ?? 0), locale)) XP in all"
        if let next = nextTitle(leveling?.level ?? 1) { note += " · \(next.title) at level \(next.level)" }
        return note
    }

    /// `n.toLocaleString()`.
    private static func grouped(_ n: Int, _ locale: Locale) -> String { JSFormat.formatNum(Double(n), locale: locale) }
}

// MARK: Badges

public extension YouSettings {
    /// Each badge as the app draws it. The emoji in `Leveling.badges` stay in
    /// the catalogue; the ids are the contract.
    private static let looks: [String: BadgeLook] = {
        let rows: [(String, String, TrackerLabel, String, String)] = [
            ("firstSteps", "garden", .moss, "First steps", "Log your first entry."),
            ("onFire", "run", .brick, "On fire", "Keep a streak for 7 days."),
            ("unstoppable", "star", .plum, "A month straight", "Keep a streak for 30 days."),
            ("streak100", "star", .brick, "100 days straight", "Keep a streak for 100 days."),
            ("streak365", "star", .mustard, "A year straight", "Keep a streak for 365 days."),
            ("centurion", "count", .slate, "Centurion", "Log 100 entries."),
            ("collector", "form", .kraft, "Collector", "Keep 5 trackers."),
            ("finisher", "flag", .mustard, "Finisher", "Finish a step of a project."),
            ("project1", "project", .mustard, "All done", "Finish every step of a project."),
            ("days10", "calendar", .moss, "10 days in", "Log something on 10 different days."),
            ("dedicated", "calendar", .slate, "30 days in", "Log something on 30 different days."),
            ("days100", "calendar", .plum, "100 days in", "Log something on 100 different days."),
            ("days200", "calendar", .brick, "200 days in", "Log something on 200 different days."),
            ("days365", "calendar", .mustard, "365 days in", "Log something on 365 different days."),
            ("comeback", "play", .moss, "Back at it", "Log on 7 days in a month, after two weeks away."),
            ("goal1", "check", .moss, "First goal", "Reach a goal that builds up, such as 100 km or 12 books."),
            ("goal5", "check", .plum, "Five goals", "Reach 5 goals that build up."),
            ("workouts10", "strength", .moss, "10 workouts", "Log a workout on 10 different days."),
            ("workouts50", "strength", .slate, "50 workouts", "Log a workout on 50 different days."),
            ("workouts150", "strength", .plum, "150 workouts", "Log a workout on 150 different days."),
            ("journal10", "pencil", .moss, "10 pages", "Write in a journal on 10 different days."),
            ("journal50", "pencil", .slate, "50 pages", "Write in a journal on 50 different days."),
            ("journal150", "pencil", .plum, "150 pages", "Write in a journal on 150 different days."),
            ("hours10", "time", .moss, "10 hours", "Track 10 hours on the clock."),
            ("hours100", "time", .slate, "100 hours", "Track 100 hours on the clock."),
            ("hours500", "time", .plum, "500 hours", "Track 500 hours on the clock."),
            ("books1", "book", .moss, "First book", "Finish a book, kept in Bookhive."),
            ("books12", "book", .slate, "12 books", "Finish 12 books, kept in Bookhive."),
            ("books24", "book", .plum, "24 books", "Finish 24 books, kept in Bookhive."),
            ("films1", "film", .moss, "First film", "Log a film, kept in Popfeed."),
            ("films12", "film", .slate, "12 films", "Log 12 films, kept in Popfeed."),
            ("films24", "film", .plum, "24 films", "Log 24 films, kept in Popfeed."),
            ("competitor", "trophy", .mustard, "Competitor", "Join a challenge."),
            ("connected", "people", .moss, "Connected", "Follow 5 people."),
            ("analyst", "amount", .plum, "Analyst", "Make a board of your own."),
            ("recruiter", "invite", .brick, "Recruiter", "Bring one friend to the app."),
            ("evangelist", "share", .kraft, "Evangelist", "Bring 3 friends to the app."),
            ("ambassador", "globe", .plum, "Ambassador", "Bring 10 friends to the app."),
        ]
        return Dictionary(uniqueKeysWithValues: rows.map { id, icon, color, name, how in
            (id, BadgeLook(id: id, icon: icon, color: color, name: name, how: how))
        })
    }()

    /// How a badge looks; an id with no look reads plainly.
    static func badgeLook(_ id: String) -> BadgeLook {
        if let look = looks[id] { return look }
        let badge = Leveling.badges.first { $0.id == id }
        return BadgeLook(id: id, icon: "star", color: .grey, name: badge?.name ?? "A badge",
                         how: badge.map { "\($0.desc)." } ?? "")
    }

    /// The gallery: what is earned, what to earn next, and the badge you wear
    /// (`equipped`), which is lost once it is no longer earned.
    ///
    /// - Parameter stats: what says how far along the next ones are.
    static func badgeGallery(_ earnedIds: [String], equipped: String?, stats: LevelStats? = nil, locale: Locale) -> BadgeGallery {
        let have = Set(earnedIds), worn = equipped.flatMap { $0.isEmpty ? nil : $0 }
        let got = Leveling.badges.filter { have.contains($0.id) }
        let furthest = Dictionary(got.map { ($0.family ?? $0.id, $0.id) }, uniquingKeysWith: { $1 })
        var families: Set<String> = []
        let next = Leveling.badges.filter { !have.contains($0.id) && families.insert($0.family ?? $0.id).inserted }
        return BadgeGallery(
            earned: got.map { badgeLook($0.id) },
            wear: got.filter { $0.id == worn || furthest[$0.family ?? $0.id] == $0.id }.map { badgeLook($0.id) },
            locked: next.map { LockedBadge(look: badgeLook($0.id), along: along($0, stats, locale)) }
                .stableSorted { ($0.along?.share ?? 0) > ($1.along?.share ?? 0) },
            total: Leveling.badges.count,
            wearing: worn.flatMap { have.contains($0) ? badgeLook($0) : nil },
            lost: worn.flatMap { have.contains($0) ? nil : badgeLook($0) })
    }

    /// A streak's is the one going now, however long the last was; coming back
    /// has no such count.
    private static func along(_ badge: Badge, _ stats: LevelStats?, _ locale: Locale) -> BadgeAlong? {
        guard let stats, badge.atLeast > 1, badge.stat != .comebackDays else { return nil }
        let n = min(badge.stat == .bestStreak ? stats.streakNow : stats.value(badge.stat), badge.atLeast)
        guard n > 0 else { return nil }
        return BadgeAlong(n: n, at: badge.atLeast, words: "\(grouped(n, locale)) of \(grouped(badge.atLeast, locale))")
    }

    /// Earned badge ids with the worn one first; You's stack shows three.
    static func stackOrder(_ earned: [BadgeLook], wearing: BadgeLook?) -> [String] {
        let ids = earned.map(\.id)
        guard let worn = wearing?.id, !worn.isEmpty, ids.contains(worn) else { return ids }
        return [worn] + ids.filter { $0 != worn }
    }

    /// "12 badges", "1 badge", "No badges yet".
    static func badgesWord(_ n: Int) -> String { n > 0 ? JSFormat.pluralize(n, "badge") : "No badges yet" }
}

// MARK: How XP was earned

public extension YouSettings {
    /// `SOURCE_NOUNS` and `SOURCE_TITLES`: each source's title, and what one
    /// and many of it are called.
    private static let xpSources: [String: (title: String, one: String, many: String)] = [
        "day": ("Logging", "day", "days"),
        "auto": ("From other apps", "day logged for you", "days logged for you"),
        "week": ("Full weeks", "week with 4 days logged", "weeks with 4 days logged"),
        "milestone": ("Project steps", "step finished", "steps finished"),
        "goal": ("Goals reached", "goal", "goals"),
        "project": ("Projects finished", "project", "projects"),
        "checkpoint": ("Checkpoints reached", "checkpoint", "checkpoints"),
        "tracker": ("Trackers", "tracker", "trackers"),
        "folder": ("Areas", "area", "areas"),
        "groupFolder": ("Circles you named", "circle named", "circles named"),
        "challengeCreated": ("Challenges you started", "challenge started", "challenges started"),
        "challengeJoined": ("Challenges you joined", "challenge joined", "challenges joined"),
        "follow": ("Following", "person followed", "people followed"),
        "like": ("Likes", "like given", "likes given"),
        "referral": ("Invites", "friend brought in", "friends brought in"),
    ]

    /// `XP_DAY_NOTE`, under the breakdown: what a day comes to, which no row
    /// can show as a sum.
    static let xpDayNote = "The first tracker you log in a day earns \(XPWeights.day[0]) XP, and the next three \(XPWeights.day[1]), \(XPWeights.day[2]) and \(XPWeights.day[3])."

    /// `XP_REACHED_NOTE`, under the breakdown when a month held more goals,
    /// checkpoints and finished projects than earn (`reachedCut`).
    static let xpReachedNote = "Goals, checkpoints and finished projects earn for one a month on each tracker, and \(XPWeights.Cap.reached) a month in all."
    private static let reachedKeys: Set<String> = ["goal", "project", "checkpoint"]
    static func reachedCut(_ sources: [XPSource]) -> Bool {
        sources.contains { reachedKeys.contains($0.key) && ($0.of ?? 0) > $0.count }
    }

    /// `earnedWords`: what a check-in earned, for its summary: "36 XP", "140 to
    /// level 8"; nil when it earned nothing (its trackers had scored already).
    static func earnedWords(_ xp: Int, _ leveling: LevelingSummary, locale: Locale) -> EarnedWords? {
        guard xp > 0 else { return nil }
        let card = levelCardProps(leveling, locale: locale)
        return EarnedWords(value: "\(grouped(xp, locale)) XP", rule: card.xpToNext.map { "\(grouped($0, locale)) to level \(card.nextLevel)" } ?? "")
    }

    /// How XP was earned, biggest first: "Logging", "142 days, up to 40 XP
    /// each", "4,704 XP"; "Project steps", "4 steps finished × 30 XP". Where only
    /// the first few of something earn, it says how many: "The first 5 of 12
    /// trackers × 20 XP".
    static func xpRows(_ sources: [XPSource], locale: Locale) -> [XPRow] {
        sources.filter { $0.count > 0 }.map { source in
            let known = xpSources[source.key]
            let many = known?.many ?? "times", n = grouped(source.count, locale)
            let title = known?.title ?? (source.label.isEmpty ? "Other" : source.label)
            // Steps are cut by the day and what was reached by the month, not to
            // the first ones.
            let isCut = source.key == "milestone" || reachedKeys.contains(source.key)
            let counted = source.of.map { "\(isCut ? "" : "The first ")\(n) of \(grouped($0, locale)) \(many)" }
                ?? "\(n) \(source.count == 1 ? known?.one ?? "time" : many)"
            let tail = switch source.key {
            case "day": ", up to \(XPWeights.dayMost) XP each"
            case "auto": ", at half XP"
            default: source.each.map { " × \($0) XP" } ?? ""
            }
            return XPRow(key: source.key, title: title, detail: counted + tail, xp: source.xp, xpText: "\(grouped(source.xp, locale)) XP")
        }
        .stableSorted { a, b in a.xp == b.xp ? jsLocaleCompare(a.title, b.title) < 0 : a.xp > b.xp }
    }

    /// The rows' sum, to tell the AppView's total from this device's.
    static func xpRowsTotal(_ rows: [XPRow]) -> Int {
        rows.reduce(0) { sum, row in
            let (next, overflow) = sum.addingReportingOverflow(row.xp)
            return overflow ? .max : next
        }
    }

    /// Achievements' note when the server's total is over this device's count:
    /// it also sees what other people's records add (invites). "" otherwise: a
    /// server that is behind isn't counted (`Leveling.own`).
    static func xpDifferenceWords(_ counted: Int, _ xp: Int, locale: Locale) -> String {
        let here = max(0, counted), total = max(0, xp)
        if total <= here { return "" }
        return "This device counts \(grouped(here, locale)) XP. "
            + "Your total, \(grouped(total, locale)) XP, comes from the server, which also sees what other people’s records add."
    }

    /// Where your own XP includes what private spaces earned: what other
    /// people's view leaves out.
    static let privateXpNote = "What you keep in private spaces counts here, but not in the level other people see."
}

// MARK: Sign out

public extension YouSettings {
    /// What signing out does to the changes still queued on this device (they
    /// stay in its outbox and sync the next time you sign in here; the
    /// `unkept` of them it couldn't store are lost); "" with none.
    static func signOutWarning(_ pending: Int, unkept: Int = 0) -> String {
        AccountList.pendingWords(pending, unkept: unkept, when: "the next time you sign in here", back: "signing back in")
    }

    /// Does this device keep check-in settings for the account that signing
    /// out deletes (`CheckinDeviceStore`'s `checkins` and `later`)? D-1 keeps
    /// them off the PDS, so signing back in can't bring them back.
    static func hasDeviceCheckinSettings(checkins: [String: JSONObject], later: [String: [String]]) -> Bool {
        checkins.values.contains { !$0.isEmpty } || later.values.contains { !$0.isEmpty }
    }

    /// What signing out forgets on this device.
    static let signOutDeviceLine = "This device forgets your check-in times and anything saved for later. "
        + "Signing back in won’t bring them back."

    /// Swift only (25, C-236): the same for the trackers Apple Health fills in
    /// on this iPhone.
    static let signOutHealthLine =
        "This iPhone stops reading Apple Health for this account and forgets which trackers use it here."

    /// What the sign-out question says: the queued changes, the device line,
    /// the Health line, and who you carry on as when another account is signed
    /// in here, each when it applies. "" when signing out loses nothing and
    /// leaves no one: it then happens at once.
    static func signOutMessage(_ pending: Int, _ hasDevice: Bool, hasHealth: Bool = false, next: AccountEntry? = nil,
                               unkept: Int = 0) -> String {
        [signOutWarning(pending, unkept: unkept), hasDevice ? signOutDeviceLine : "", hasHealth ? signOutHealthLine : "",
         AccountList.carryOnWords(next)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Why a sign-out was refused (`useAuth.js`): signing out again within a
    /// minute goes through, and loses the clock.
    static let signOutClockWords =
        "The running clock is only on this device and can’t be saved yet. Sign out again to discard it."
}

// MARK: Names

public extension YouSettings {
    /// You's head: your app profile's name, else Bluesky's; with neither, the
    /// handle itself, which then isn't said twice.
    static func youName(_ profile: ProfileValue?, session: ProfileSessionLite?) -> YouName {
        let name = JSText.trim([profile?.displayName, session?.displayName].lazy.compactMap { $0 }
            .first { !$0.isEmpty } ?? "")
        let handle = session?.handle ?? ""
        if !name.isEmpty { return YouName(name: name, showHandle: !handle.isEmpty) }
        return YouName(name: handle.isEmpty ? "You" : "@\(handle)", showHandle: false)
    }

    /// "did:plc:preview7…ed7two": a DID short enough for a row.
    static func shortDid(_ did: String?) -> String {
        let did = did ?? ""
        let units = Array(did.utf16)
        guard units.count > 24 else { return did }
        return "\(String(decoding: units.prefix(16), as: UTF16.self))…\(String(decoding: units.suffix(6), as: UTF16.self))"
    }

    /// A blocked account, named by its display name, else its handle, else its
    /// short DID, so two rows are never "that account" twice.
    static func blockedAccountWords(_ did: String?, handle: String?, displayName: String?) -> BlockedAccountWords {
        let handle = handle ?? "", named = displayName ?? ""
        let who = !named.isEmpty ? named : !handle.isEmpty ? "@\(handle)" : shortDid(did)
        var initials: String?
        if named.isEmpty, handle.isEmpty {
            let own = (did ?? "").split(separator: ":", omittingEmptySubsequences: false).last.map(String.init) ?? ""
            initials = own.isEmpty ? "?" : JSText.utf16Prefix(own, 2).uppercased()
        }
        return BlockedAccountWords(name: who, sub: named.isEmpty || handle.isEmpty ? nil : "@\(handle)", who: who,
                                   initials: initials)
    }
}

// MARK: Your data, Agent access, the version, Use it for all

public extension YouSettings {
    /// What "Your data" saves (`ExportData.exportDocument` holds exactly these).
    static let yourDataWords = "Your trackers and entries, check-ins, areas, challenges, boards, follows, likes, "
        + "blocks, profile and settings as one file, saved to this device. Your replies aren’t in it yet. "
        + "Your account keeps it all; this is a copy."

    /// What "Agent access" hands over (`AgentInstructions`).
    static let agentAccessWords = "Instructions for an AI agent, like Claude, to read your trackers and log to them "
        + "in your own account. The app isn’t in between."

    /// How many trackers the instructions name; "" with none.
    static func agentTrackersWords(_ n: Int) -> String {
        switch n {
        case ...0: ""
        case 1: "They name the one tracker you log by hand."
        default: "They name the \(n) trackers you log by hand."
        }
    }

    /// The trackers left out because they are in a space; "" with none.
    static func agentSpaceWords(_ n: Int) -> String {
        guard n > 0 else { return "" }
        let which = n == 1 ? "Your tracker in a space isn’t" : "Your \(n) trackers in a space aren’t"
        return "\(which) in them, because what an agent logs is public."
    }

    /// The toast after "Check for a new version": found, none, or (nil) it
    /// couldn't check.
    static func updateCheckWords(_ found: Bool?) -> String {
        switch found {
        case true?: "A new version is ready. It opens the next time you come back to the app."
        case false?: "You have the latest version."
        case nil: "Couldn’t check for a new version. Try again later."
        }
    }

    /// The trackers "Use it for all" stamps: those in your public repo. One in
    /// a space can't be liked or replied to (its records are off the firehose).
    static func engagementTargets(_ trackers: [TrackerRef], inSpace: (TrackerRef) -> Bool = { _ in false })
        -> [TrackerRef] {
        trackers.filter { !inSpace($0) }
    }
}
