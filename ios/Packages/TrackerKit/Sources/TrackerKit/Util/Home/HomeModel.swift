import Foundation

// utils/homeModel.js (05 §1.10, §2.10; spec §5 CheckinHero, §6 Home;
// artboards D1, D1b, DD1): what Home says. The hero and the rows under it,
// the check-ins still to come today, last night's leftovers, what was logged
// so far today, the Monday "A new week" readings, the week ledger (iPad),
// the friends rail and the challenge you are in.
//
// Everything is derived from the store's own shapes and `now`, always an
// argument. The check-in maths is `CheckinModel` (checkin.js); this file only
// decides which of its answers Home shows, and in what words (spec §7:
// sentence case, no em dashes, durations `1h 06m`).
//
// Two of the JS's rules shape the whole file (05 §0 facts 14, 15):
// `homeCheckins` ranks over the occurrence records with this device's let-go
// occurrences read as finished (`HomeLetGo.withLetGo`), and then describes
// each ranked check-in; the hero is the first one that can be done now. The
// streak always reads the real records, never the stand-ins.
//
// A tracker that fills itself in (a connection, or an Apple Health link that
// reads) is never "to log" and is never asked (00 C-8): where the JS calls
// `hasConnection` to mean that, this calls `Connections.logsItself` with this
// device's Apple Health state, `healthDevice`, which every such function
// takes last. A sensitive type's link is kept only on the device, so without
// it a tracker Apple Health fills in would read as one to log.
//
// A record is read from its raw value, as the JS reads it: a word by the
// string it is (`g.type === 'streak'`), a figure as `Number(x) || 0` where
// the JS writes that. A URI, a day key and a let-go key are told apart by
// code unit, as the JS's `===`, `Set` and `Map` tell them apart. Where this
// is narrower than the JS, on purpose (none is met in a record this app
// writes):
// - a scale is `TrackerValue.effectiveScale` (00 C-52), and a unit is read as
//   its text, as `TrackerPage.unitOf` reads it;
// - an entry's `date` that is no string is on no day (the JS compares a
//   number with a day key as a number), and a stamp that is no string is no
//   time;
// - the JS's Invalid Date is nil (a `Date` that is not finite reads as nil
//   too).

/// The state `describe` gives one check-in (homeModel.js#describe's
/// `state`).
public enum CheckinHeroState: String, Sendable, CaseIterable {
    /// Due now, in progress, or a set time within the hour.
    case due
    /// Last night's occurrence, still open until noon.
    case catchup
    /// A random moment passed unanswered.
    case waiting
    /// A count or random check-in with some of its slots done.
    case partial
    /// Later today or on a later day: the smaller card, not the hero.
    case upcoming
    /// An anytime check-in: a row with Start.
    case anytime
}

/// What a week ledger cell draws (homeModel.js#ledgerCell's `kind`).
public enum HomeCellKind: String, Sendable, CaseIterable {
    case value, partial, done, nothing, note, pending, future
}

/// One ranked check-in as Home reads it at a moment (homeModel.js#describe).
///
/// An anytime row (`state == .anytime`) carries no occurrence: its `n`,
/// `rkey`, `at`, `remaining`, `done`, `total`, `toGo`, `line` and
/// `lineDesktop` are nil, as the JS leaves them out.
public struct DescribedCheckin: Sendable, Hashable, Identifiable {
    /// A tracker still to ask, as the hero's queue draws it.
    public struct Chip: Sendable, Hashable, Identifiable {
        /// The tracker's URI.
        public var id: String
        /// Its name, or `Untitled`.
        public var name: String
        public var color: TrackerLabel

        public init(id: String, name: String, color: TrackerLabel) {
            self.id = id
            self.name = name
            self.color = color
        }
    }

    /// The check-in's id.
    public var id: String
    public var checkin: CheckinDef
    /// `Evening check-in`.
    public var name: String
    public var kind: ScheduleKind
    public var state: CheckinHeroState
    /// Can be done now: the hero is the first that can.
    public var actionable: Bool
    /// A set time within the hour (`dueSoon`).
    public var soon: Bool
    public var catchUp: Bool
    /// Its occurrence is today's (false for an anytime row).
    public var today: Bool
    /// The day the occurrence's answers are dated.
    public var date: String
    public var n: Int?
    public var rkey: String?
    /// When it asks, nil for no clock time.
    public var at: Date?
    /// The figure the hero prints: what is still to ask, or the moments
    /// waiting.
    public var remaining: Int?
    public var done: Int?
    public var total: Int?
    public var toGo: Int?
    public var headline: String?
    public var line: String?
    /// The desktop's longer line; `line` when it has none of its own.
    public var lineDesktop: String?
    /// `Continue` (in progress), `Start` (anytime), else nil.
    public var startLabel: String?
    public var startable: Bool
    public var subtitle: String
    public var queue: [Chip]
    /// The URIs still to ask, in the queue's order.
    public var pending: [String]
    /// The hero's or the upcoming card's streak words (`23-day streak`, `""`
    /// for none); nil on every other row.
    public var streak: String?
    /// The last finished occurrence the streak links to; nil without a
    /// streak and on every other row.
    public var streakRkey: String?

    public init(id: String, checkin: CheckinDef, name: String, kind: ScheduleKind, state: CheckinHeroState, actionable: Bool,
                soon: Bool = false, catchUp: Bool = false, today: Bool, date: String, n: Int? = nil, rkey: String? = nil,
                at: Date? = nil, remaining: Int? = nil, done: Int? = nil, total: Int? = nil, toGo: Int? = nil,
                headline: String? = nil, line: String? = nil, lineDesktop: String? = nil, startLabel: String? = nil,
                startable: Bool, subtitle: String, queue: [Chip], pending: [String], streak: String? = nil,
                streakRkey: String? = nil) {
        self.id = id
        self.checkin = checkin
        self.name = name
        self.kind = kind
        self.state = state
        self.actionable = actionable
        self.soon = soon
        self.catchUp = catchUp
        self.today = today
        self.date = date
        self.n = n
        self.rkey = rkey
        self.at = at
        self.remaining = remaining
        self.done = done
        self.total = total
        self.toGo = toGo
        self.headline = headline
        self.line = line
        self.lineDesktop = lineDesktop
        self.startLabel = startLabel
        self.startable = startable
        self.subtitle = subtitle
        self.queue = queue
        self.pending = pending
        self.streak = streak
        self.streakRkey = streakRkey
    }
}

/// Last night's leftovers (D1b): one card above the hero
/// (homeModel.js#homeCheckins' `catchUps`). 00 §5's name: the app's
/// `Screens/Home/CatchUpCard` is the view.
public struct CatchUpCardModel: Sendable, Hashable, Identifiable {
    /// The let-go key of the occurrence, `<id>|<date>|<n>`.
    public var key: String
    /// The check-in's id.
    public var id: String
    /// `Evening check-in`.
    public var name: String
    /// Yesterday: the day its answers are dated.
    public var date: String
    public var n: Int?
    public var rkey: String?
    public var reason: CatchUpReason
    /// `One left from last night`, `6 left from last night`.
    public var title: String
    /// `Garden log is open until noon, and will be dated Sunday.`
    public var text: String
    /// The first tracker's colour.
    public var color: TrackerLabel
    public var uris: [String]
    public var names: [String]

    public init(key: String, id: String, name: String, date: String, n: Int?, rkey: String?, reason: CatchUpReason, title: String,
                text: String, color: TrackerLabel, uris: [String], names: [String]) {
        self.key = key
        self.id = id
        self.name = name
        self.date = date
        self.n = n
        self.rkey = rkey
        self.reason = reason
        self.title = title
        self.text = text
        self.color = color
        self.uris = uris
        self.names = names
    }
}

/// Before noon, last night's finished check-in (D1b "Last night").
public struct LastNight: Sendable, Hashable {
    /// The check-in's id.
    public var id: String
    public var date: String
    public var n: Int
    public var rkey: String
    /// `Last night`.
    public var title: String
    /// `Evening check-in · 5 answered · 21:14`.
    public var subtitle: String

    public init(id: String, date: String, n: Int, rkey: String, title: String, subtitle: String) {
        self.id = id
        self.date = date
        self.n = n
        self.rkey = rkey
        self.title = title
        self.subtitle = subtitle
    }
}

/// The trackers still to come today, each with the moment it is asked
/// (homeModel.js#homeCheckins' `pending` Set and `pendingAt` Map, which are
/// always filled together): in the order they were first met, a URI once,
/// the first moment met kept. URIs are told apart by code unit.
public struct PendingTrackers: Sendable, Hashable {
    public struct Item: Sendable, Hashable {
        public var uri: String
        /// When it is asked; nil for a slot with no clock time.
        public var at: Date?

        public init(uri: String, at: Date?) {
            self.uri = uri
            self.at = at
        }
    }

    public private(set) var items: [Item] = []

    public init() {}

    /// A set of URIs with no moments, as a caller of `soFarToday` or
    /// `weekLedger` may hold one.
    public init(_ uris: [String]) {
        for uri in uris { add(uri, at: nil) }
    }

    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }
    public var uris: [String] { items.map(\.uri) }

    /// `pending.has(uri)`.
    public func contains(_ uri: String) -> Bool {
        item(for: uri) != nil
    }

    /// `pendingAt.get(uri)` with whether it is there: nil when the tracker
    /// is not still to come.
    public func item(for uri: String) -> Item? {
        items.first { JSText.utf8Equal($0.uri, uri) }
    }

    /// `pending.add(uri)` and `if (!pendingAt.has(uri)) pendingAt.set(uri, at)`.
    mutating func add(_ uri: String, at: Date?) {
        guard !contains(uri) else { return }
        items.append(Item(uri: uri, at: at))
    }
}

/// Everything Home says about check-ins at a moment (homeModel.js#homeCheckins).
public struct HomeCheckins: Sendable, Hashable {
    /// Any check-in set up at all (D-15: without, Home shows today's
    /// trackers).
    public var hasCheckins: Bool
    /// The one due soonest, with its streak; nil when nothing can be done
    /// now.
    public var hero: DescribedCheckin?
    /// Nothing due: the next one, as the smaller card, with its streak.
    public var upcoming: DescribedCheckin?
    /// The rest with something to do now, and the anytime ones: rows under
    /// the hero.
    public var others: [DescribedCheckin]
    public var catchUps: [CatchUpCardModel]
    public var lastNight: LastNight?
    /// The trackers still to come today (the ledger's dashed days) and when
    /// each is asked.
    public var pending: PendingTrackers
    /// `tonight` when all of it is asked from `EVENING_FROM` on, else `today`.
    public var pendingWord: String
    /// Every check-in, or the account, is paused.
    public var allPaused: Bool

    public init(hasCheckins: Bool = false, hero: DescribedCheckin? = nil, upcoming: DescribedCheckin? = nil,
                others: [DescribedCheckin] = [], catchUps: [CatchUpCardModel] = [], lastNight: LastNight? = nil,
                pending: PendingTrackers = PendingTrackers(), pendingWord: String = "tonight", allPaused: Bool = false) {
        self.hasCheckins = hasCheckins
        self.hero = hero
        self.upcoming = upcoming
        self.others = others
        self.catchUps = catchUps
        self.lastNight = lastNight
        self.pending = pending
        self.pendingWord = pendingWord
        self.allPaused = allPaused
    }

    /// The answer with no check-ins, or no moment.
    public static let empty = HomeCheckins()
}

/// One tracker's day in words for "So far today" (homeModel.js#dayWords).
public struct DayWords: Sendable, Hashable {
    /// `Done`, `71.4 kg`, `1h 06m`, `A note`.
    public var text: String
    /// Whether the row adds the time it was logged.
    public var clock: Bool

    public init(text: String, clock: Bool) {
        self.text = text
        self.clock = clock
    }
}

/// A row of "So far today" or "A new week": `{ uri, name, color, glyph,
/// value }`.
public struct SoFarRow: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    public var color: TrackerLabel
    public var glyph: GlyphName
    /// `Done · 07:12`, `0 of 20 km · last week 20.0`.
    public var value: String

    public var id: String { uri }

    public init(uri: String, name: String, color: TrackerLabel, glyph: GlyphName, value: String) {
        self.uri = uri
        self.name = name
        self.color = color
        self.glyph = glyph
        self.value = value
    }
}

/// A row of Monday's "A new week": the same shape as "So far today".
public typealias NewWeekRow = SoFarRow

/// Today's trackers for Home without a check-in due (homeModel.js#todayTrackers).
public struct TodaySplit: Sendable, Hashable {
    /// Which list a pressed row stays in for a visit (`steadySplit`'s pins).
    public enum Side: String, Sendable, CaseIterable {
        case todo, done
    }

    /// Nothing logged today.
    public var todo: [TrackerRef]
    /// Something logged today.
    public var done: [TrackerRef]
    /// Both, in check-in order then store order.
    public var all: [TrackerRef]

    /// `all` left out is `todo` then `done` (steadySplit's `today.all ||
    /// [...todo, ...done]`); an `all` given, even empty, is kept as given.
    public init(todo: [TrackerRef] = [], done: [TrackerRef] = [], all: [TrackerRef]? = nil) {
        self.todo = todo
        self.done = done
        self.all = all ?? todo + done
    }
}

/// One day of a ledger row (homeModel.js#ledgerCell). 00 §5: not Kept's
/// `LedgerCell`, which this is made from.
public struct LedgerCellModel: Sendable, Hashable {
    public var kind: HomeCellKind
    /// The figure printed on the tint (`value` and `partial` only).
    public var text: String?
    /// The words a cell with no figure carries (`Not done`, `Still to come
    /// tonight`).
    public var sr: String?

    public init(kind: HomeCellKind, text: String? = nil, sr: String? = nil) {
        self.kind = kind
        self.text = text
        self.sr = sr
    }
}

/// One tracker's ledger row (homeModel.js#weekLedger's `rowsFor`). 00 §5: not
/// Kept's `LedgerRow`.
public struct LedgerRowModel: Sendable, Hashable, Identifiable {
    /// The tracker's URI.
    public var id: String
    public var name: String
    public var color: TrackerLabel
    /// Its visibility is not `public`.
    public var offProfile: Bool
    /// Where its name links, from the caller's `hrefFor`.
    public var href: String?
    public var cells: [LedgerCellModel]
    /// The "This week" column (`weekFigure`).
    public var summary: String

    public init(id: String, name: String, color: TrackerLabel, offProfile: Bool, href: String?, cells: [LedgerCellModel],
                summary: String) {
        self.id = id
        self.name = name
        self.color = color
        self.offProfile = offProfile
        self.href = href
        self.cells = cells
        self.summary = summary
    }
}

/// A group of ledger rows: a check-in's trackers, or the rest.
public struct LedgerGroup: Sendable, Hashable, Identifiable {
    /// The check-in's id, or `none` for the rest.
    public var id: String
    /// `Evening check-in`, `Not in a check-in`; nil for the lone group of an
    /// account without check-ins.
    public var title: String?
    public var rows: [LedgerRowModel]

    public init(id: String, title: String?, rows: [LedgerRowModel]) {
        self.id = id
        self.title = title
        self.rows = rows
    }
}

/// The iPad's week (DD1 "This week"; homeModel.js#weekLedger): the ledger's
/// props.
public struct WeekLedger: Sendable, Hashable {
    /// A day column's head.
    public struct Day: Sendable, Hashable {
        /// `Mon 12`, `Today`.
        public var short: String
        /// `Monday 12`, `Today`.
        public var long: String
        public var today: Bool

        public init(short: String, long: String, today: Bool = false) {
            self.short = short
            self.long = long
            self.today = today
        }
    }

    public var caption: String
    public var days: [Day]
    public var groups: [LedgerGroup]
    public var footnote: String
    /// `public`, or `offProfile` when a row is off your profile.
    public var footnoteKind: VisibilityKind
    /// `Still to come tonight`: the words of a dashed cell (`words.pending`);
    /// nil with no moment.
    public var pendingWords: String?
    public var empty: Bool

    public init(caption: String, days: [Day], groups: [LedgerGroup], footnote: String, footnoteKind: VisibilityKind,
                pendingWords: String?, empty: Bool) {
        self.caption = caption
        self.days = days
        self.groups = groups
        self.footnote = footnote
        self.footnoteKind = footnoteKind
        self.pendingWords = pendingWords
        self.empty = empty
    }
}

/// Someone you follow who logged today (homeModel.js#friendsToday).
public struct FriendToday: Sendable, Hashable, Identifiable {
    public var did: String
    /// Their name, `@handle`, or `Someone`.
    public var name: String
    public var handle: String
    public var avatar: String
    /// What they logged, each tracker once in the order it happened, with
    /// its figure for an amount or a time: `Run 8.4 km, Water`.
    public var what: String
    /// `20:12`, the latest item's time; `""` for none.
    public var time: String
    public var count: Int
    /// The latest item's time in milliseconds, 0 for none: the sort key.
    public var latest: Double

    public var id: String { did }

    public init(did: String, name: String, handle: String, avatar: String, what: String, time: String, count: Int,
                latest: Double) {
        self.did = did
        self.name = name
        self.handle = handle
        self.avatar = avatar
        self.what = what
        self.time = time
        self.count = count
        self.latest = latest
    }
}

/// The challenge the rail shows (homeModel.js#pickChallenge).
public struct ChallengePick: Sendable, Hashable {
    public var participation: ParticipantRef
    public var challenge: ChallengeRef

    public init(participation: ParticipantRef, challenge: ChallengeRef) {
        self.participation = participation
        self.challenge = challenge
    }
}

/// homeModel.js in one time zone and locale.
public struct HomeModel: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// checkin.js in the same zone.
    public let model: CheckinModel
    private let readings: Readings
    private let letGoReader: HomeLetGo

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.locale = locale
        model = CheckinModel(cal: cal)
        readings = Readings(cal: cal, locale: locale)
        letGoReader = HomeLetGo(model: model)
    }

    private var kept: Kept { readings.kept }
    private var dates: Dates { readings.dates }

    // MARK: - Constants (verbatim)

    /// SOON_MINUTES: an upcoming check-in this close reads as the hero's "6
    /// to go" (D1 at 20:20, asking at 20:30).
    public static let soonMinutes = 60
    /// EVENING_FROM: still to come after it is "tonight", before it "today".
    public static let eveningFrom = "17:00"
    /// FRIENDS_FAILED: the friends strip's words when the AppView's read
    /// failed (an error, with its icon).
    public static let friendsFailed = "Friends’ check-ins didn’t load just now."

    /// The states of a slot today that will still ask.
    private static let stillToCome: [OccurrenceState] = [.upcoming, .due, .waiting, .open, .inProgress]
    private static let dayLong = Dates.dayLong
    private static var eveningMinutes: Int { CheckinModel.parseClock(eveningFrom) ?? 1020 }

    // MARK: - Words

    /// partOfDay: `morning` before noon, `afternoon` before six, then
    /// `evening`, by local time. No moment reads as noon.
    public func partOfDay(_ now: Date?) -> String {
        let h = Self.valid(now).map { cal.parts(of: $0).hour } ?? 12
        if h < 12 { return "morning" }
        if h < 18 { return "afternoon" }
        return "evening"
    }

    /// remindsHere: does this device remind you about this check-in? Its
    /// switch is on here (`device.remind`), the check-in has moments to
    /// remind at (`Reminders.eligibility`), and `live`: a reminder can reach
    /// this device now (spec §10.10). Copy mentions a reminder only then.
    public static func remindsHere(_ checkin: CheckinDef?, _ device: CheckinDevice?, live: Bool = true) -> Bool {
        live && device?.remind == true && Reminders.eligibility(checkin, device: device) == .ok
    }

    /// greetingFor: `Good morning`, `Good afternoon`, `Good evening`.
    public func greetingFor(_ now: Date?) -> String {
        "Good \(partOfDay(now))"
    }

    /// dateLine: `Sunday 18 October` in the locale (`toLocaleDateString`
    /// with a long weekday, the day and a long month); `""` for no moment.
    public func dateLine(_ now: Date?) -> String {
        guard let now = Self.valid(now) else { return "" }
        return DateWords(locale: locale, cal: cal).string(now, .weekdayDayMonth)
    }

    /// checkinTitle: `Evening check-in`, or `Your check-in` with no name.
    public static func checkinTitle(_ checkin: CheckinDef?) -> String {
        // String(checkin?.name || '').trim()
        let name = JSText.trim(jsTruthyText(checkin?.raw["name"]) ?? "")
        return name.isEmpty ? "Your check-in" : "\(name) check-in"
    }

    /// timeWords: how long the cards take: `Under a minute`, `About a
    /// minute`, `About 2 minutes` (`CheckinModel.secondsPerCard` a card).
    public static func timeWords(_ seconds: Double?) -> String {
        let s = jsNumberOrZero(seconds)
        if s < 60 { return "Under a minute" }
        let m = jsRound(s / 60)
        return m <= 1 ? "About a minute" : "About \(jsNumberString(m)) minutes"
    }

    /// streakText: `23-day streak`, `6-week streak`, `""` for none.
    public static func streakText(_ st: StreakResult?) -> String {
        guard let st, st.length > 0 else { return "" }
        return "\(st.length)-\(st.unit == .week ? "week" : "day") streak"
    }

    /// weekdayOf: the English weekday of a day key (`Sunday`; the date line
    /// follows the locale, this the copy); `""` for no day.
    public func weekdayOf(_ day: String?) -> String {
        guard let day, let d = model.parseDay(day) else { return "" }
        return Self.dayLong[cal.parts(of: d).weekday0]
    }

    /// untilWords: `noon` for 12:00 (and for no moment), else `07:00`.
    private func untilWords(_ d: Date?) -> String {
        guard let d = Self.valid(d) else { return "noon" }
        let p = cal.parts(of: d)
        return p.hour == 12 && p.minute == 0 ? "noon" : hhmm(d)
    }

    /// listWords: `Water`, `Water and Run`, `Water, Run and Mood`; empty
    /// names left out, `""` for none.
    public static func listWords(_ names: [String]) -> String {
        let n = names.filter { !$0.isEmpty }
        guard n.count > 1, let last = n.last else { return n.first ?? "" }
        return n.dropLast().joined(separator: ", ") + " and " + last
    }

    /// clockOf: minutes as `HH:MM`, wrapped into the day. A minute that is
    /// no number (a slot of an infinite count, `0 * Infinity`) is the JS's
    /// `NaN:NaN`: `Infinity % 1440` is NaN there too.
    private static func clockOf(_ minutes: Double) -> String {
        guard minutes.isFinite else { return "NaN:NaN" }
        let r = jsRound(minutes).truncatingRemainder(dividingBy: 1440)
        let m = Int((r + 1440).truncatingRemainder(dividingBy: 1440))
        return JSTime.padded(m / 60, 2) + ":" + JSTime.padded(m % 60, 2)
    }

    /// A stretch of a random check-in's window, as clock words.
    public struct Stretch: Sendable, Hashable {
        public var from: String
        public var to: String

        public init(from: String, to: String) {
            self.from = from
            self.to = to
        }
    }

    /// randomStretch: the stretch of the day a random check-in's slot `k`
    /// (1-based) of `count` falls in: the device's window cut into equal
    /// parts, as `CheckinModel.randomMinutes` draws them. Telling the
    /// stretch, never the moment, keeps the sampling a surprise. A window
    /// that is none, empty or starts at 24:00 is the default 10:00 to 20:00;
    /// one that ends before it starts runs past midnight.
    public static func randomStretch(_ window: CheckinWindow?, _ count: Double?, _ k: Double?) -> Stretch {
        var start = CheckinModel.parseClock(window?.from)
        var end = CheckinModel.parseClock(window?.to)
        if start == nil || end == nil || start == end || (start ?? 0) >= 1440 {
            start = CheckinModel.parseClock(CheckinModel.defaultRandomWindow.from)
            end = CheckinModel.parseClock(CheckinModel.defaultRandomWindow.to)
        }
        let first = Double(start ?? 600)
        var last = Double(end ?? 1200)
        if last <= first { last += 1440 }
        let n = Swift.max(1, jsNumberOrOne(jsNumberOrZero(count)))
        let i = Swift.min(n, Swift.max(1, jsNumberOrOne(jsNumberOrZero(k))))
        let w = (last - first) / n
        return Stretch(from: clockOf(first + w * (i - 1)), to: clockOf(first + w * i))
    }

    // MARK: - Let go (homeLetGo.js, re-exported)

    /// letGoKey: `<id>|<date>|<n>` (`HomeLetGo.letGoKey`).
    public static func letGoKey(_ id: String, _ date: String, _ n: Int?) -> String {
        HomeLetGo.letGoKey(id, date, n)
    }

    /// withLetGo: `HomeLetGo.withLetGo`, for ranking only.
    public func withLetGo(_ records: [OccurrenceRecord], letGo: [String], now: Date?) -> [OccurrenceRecord] {
        letGoReader.withLetGo(records, letGo: letGo, now: now)
    }

    /// laterWithLetGo: `HomeLetGo.laterWithLetGo`.
    public static func laterWithLetGo(_ laterFor: (@Sendable (String, String) -> [String])?, letGo: [String])
        -> @Sendable (String, String) -> [String] {
        HomeLetGo.laterWithLetGo(laterFor, letGo: letGo)
    }

    // MARK: - Check-ins: the hero, the rest, last night

    /// configOf: the check-ins with a string id, in the owner's order, and
    /// the account's pause.
    private static func configOf(_ config: CheckinsValue?) -> (list: [CheckinDef], opts: CheckinOptions) {
        // `c && typeof c.id === 'string'`: an empty id counts here; ranking
        // leaves out one that is no valid id.
        let list = (config?.raw["checkins"]?.arrayValue ?? []).compactMap { item -> CheckinDef? in
            guard let raw = item.objectValue, raw["id"]?.stringValue != nil else { return nil }
            return CheckinDef(raw: raw)
        }
        return (list, CheckinOptions(pausedUntil: config?.pausedUntil, pauses: config?.pauses))
    }

    /// hasCheckins: does the account have any check-ins at all (D-15)?
    public static func hasCheckins(_ config: CheckinsValue?) -> Bool {
        !configOf(config).list.isEmpty
    }

    /// dueSoon: does an upcoming occurrence read as due now? A set time
    /// later today within `soonMinutes` (D1 at 20:20, asking at 20:30: "6
    /// to go"); a random moment never does. `next` is
    /// `CheckinModel.nextOccurrence`'s (or `soonestCheckin`'s). Home's hero
    /// and the sidebar's chip (11's `NextCheckin.summary`) both ask it, so
    /// they say the same at 20:20. A time already past with the state still
    /// `upcoming` reads due.
    public static func dueSoon(_ checkin: CheckinDef?, _ next: SlotState?, now: Date?, cal: JSCalendar) -> Bool {
        guard let next, next.state == .upcoming, let now = valid(now), let at = valid(next.at) else { return false }
        if CheckinModel.normalizeSchedule(checkin?.schedule).kind == .random { return false }
        guard let date = next.date, JSText.utf8Equal(date, cal.dayKey(now)) else { return false }
        return (JSTime.ms(at) - JSTime.ms(now)) / 60_000 <= Double(soonMinutes)
    }

    /// What `describe` reads besides the ranked check-in.
    private struct Context {
        let now: Date
        let today: String
        let trackers: [TrackerRef]
        let entriesByTracker: [String: [EntryRef]]
        let laterFor: @Sendable (String, String) -> [String]
        let records: [OccurrenceRecord]
        let opts: CheckinOptions
        let deviceFor: CheckinDeviceLookup?
        let remindersLive: Bool
        let healthDevice: HealthDeviceState?
    }

    /// describe: one ranked check-in as Home reads it at `now`: its state,
    /// its numbers and words, whether it can start, and the trackers still
    /// to come. nil for one with nothing to show (paused, done for the day,
    /// nothing left to ask).
    private func describe(_ r: RankedCheckin, _ ctx: Context) -> DescribedCheckin? {
        let checkin = r.checkin
        guard let id = checkin.id else { return nil }
        let device = ctx.deviceFor?.device(for: id)
        let sched = CheckinModel.normalizeSchedule(checkin.schedule)
        let name = Self.checkinTitle(checkin)
        let startable = model.startTarget(checkin, device: device, records: ctx.records, now: ctx.now, opts: ctx.opts) != nil

        guard let next = r.next else {
            // anytime (and anything else with no occurrence to show): a row with Start.
            guard sched.kind == .anytime, startable, !model.isPaused(checkin, now: ctx.now, pausedUntil: ctx.opts.pausedUntil)
            else { return nil }
            let progress = model.progressFor(checkin, occurrence: nil, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                             later: ctx.laterFor(id, ctx.today), day: ctx.today, healthDevice: ctx.healthDevice)
            guard progress.total > 0 else { return nil }
            return DescribedCheckin(id: id, checkin: checkin, name: name, kind: sched.kind, state: .anytime, actionable: false,
                                    today: false, date: ctx.today, startLabel: "Start", startable: startable,
                                    subtitle: "\(Self.plural(progress.total, "tracker", "trackers")) · start any time",
                                    queue: [], pending: [])
        }

        // next.date || today
        let day = next.date.flatMap { $0.isEmpty ? nil : $0 } ?? ctx.today
        let later = ctx.laterFor(id, day)
        let progress = model.progressFor(checkin, occurrence: next.record, trackers: ctx.trackers,
                                         entriesByTracker: ctx.entriesByTracker, later: later, day: day,
                                         healthDevice: ctx.healthDevice)
        let queue = model.queueFor(checkin, occurrence: next.record, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                   later: later, day: day, healthDevice: ctx.healthDevice)
        guard progress.toGo > 0 else { return nil }
        let slots = sched.kind == .random || sched.kind == .count
            ? model.slotProgress(checkin, device: device, records: ctx.records, day: day, now: ctx.now, opts: ctx.opts) : nil
        let at = Self.valid(next.at)
        let words = Self.timeWords(Double(progress.seconds))
        let weekly = sched.kind == .count && sched.period == .week
        let periodWord = weekly ? "this week" : "today"
        // This device reminds you about it: only then may the words say so (spec §10.10).
        let reminds = Self.remindsHere(checkin, device, live: ctx.remindersLive)

        let state: CheckinHeroState
        var actionable = true
        var soon = false
        var headline: String?
        let line: String
        var lineDesktop: String?
        var startLabel: String?
        let subtitle: String
        let catchUp = next.catchUp || next.rank == CheckinModel.catchUpRank
        let isToday = next.date.map { JSText.utf8Equal($0, ctx.today) } ?? false
        let tomorrow = model.addDays(ctx.today, 1)
        let isTomorrow = next.date.map { date in tomorrow.map { JSText.utf8Equal(date, $0) } ?? false } ?? false

        switch next.state {
        case .inProgress, .due:
            if catchUp {
                state = .catchup
                line = "Open until \(untilWords(next.closesAt)), and dated \(weekdayOf(day))."
                subtitle = "Left from last night"
            } else {
                state = .due
                line = words
                subtitle = "\(progress.toGo) to go"
            }
            if next.state == .inProgress { startLabel = "Continue" }
        case .waiting:
            state = .waiting
            line = at.map { "A moment came at \(hhmm($0)). \(words)." } ?? "\(words)."
            let waiting = slots.map { $0.waiting } ?? 0
            subtitle = (waiting == 0 ? 1 : waiting) > 1 ? "\(waiting) are waiting" : "One is waiting"
        case .open:
            if sched.kind == .count {
                state = .partial
                let head = "\(slots?.done ?? 0) of \(slots?.total ?? 0) \(periodWord)"
                headline = head
                line = "\(words). Any time \(periodWord)."
                subtitle = head
            } else {
                // A times slot this device has no time for: due all day.
                state = .due
                line = words
                subtitle = "\(progress.toGo) to go"
            }
        case .upcoming:
            if sched.kind == .random {
                let stretch = Self.randomStretch(device?.window, Double(sched.count), Double(next.slot.slot))
                let between = "between \(stretch.from) and \(stretch.to)"
                if isToday, let slots, slots.done > 0 {
                    state = .partial
                    line = reminds ? "This device reminds you next \(between), or answer now." : "The next moment comes \(between), or answer now."
                    subtitle = "\(slots.done) of \(slots.total) today"
                } else {
                    actionable = false
                    state = .upcoming
                    headline = isToday ? "Later today" : isTomorrow ? "Tomorrow" : weekdayOf(next.date)
                    if reminds {
                        line = isToday ? "This device reminds you \(between), or answer now." : "This device reminds you \(between)."
                    } else {
                        line = isToday ? "The first moment comes \(between), or answer now." : "Between \(stretch.from) and \(stretch.to)."
                    }
                    subtitle = "Between \(stretch.from) and \(stretch.to)"
                }
            } else if Self.dueSoon(checkin, next, now: ctx.now, cal: cal), let at {
                state = .due
                soon = true
                line = words
                lineDesktop = "\(words). It asks at \(hhmm(at)), or start now."
                subtitle = "At \(hhmm(at)) · \(progress.toGo) to go"
            } else {
                actionable = false
                state = .upcoming
                let when = at.map { hhmm($0) }
                let head: String
                if isToday {
                    head = when.map { "Next at \($0)" } ?? "Later today"
                } else if isTomorrow {
                    head = when.map { "Tomorrow at \($0)" } ?? "Tomorrow"
                } else {
                    head = when.map { "\(weekdayOf(next.date)) at \($0)" } ?? weekdayOf(next.date)
                }
                headline = head
                let early = isToday && startable
                let tail = reminds
                    ? (early ? " This device will remind you, or start it early." : " This device will remind you.")
                    : early ? " You can start it early." : ""
                line = "\(Self.plural(progress.toGo, "tracker", "trackers")), \(Self.lowerFirst(words)).\(tail)"
                subtitle = head
            }
        case .done, .missed, .paused:
            return nil
        }

        let remaining: Int
        if state == .waiting {
            let waiting = slots.map { $0.waiting } ?? 0
            remaining = Swift.max(1, waiting == 0 ? 1 : waiting)
        } else {
            remaining = progress.toGo
        }
        return DescribedCheckin(
            id: id, checkin: checkin, name: name, kind: sched.kind, state: state, actionable: actionable, soon: soon,
            catchUp: state == .catchup, today: JSText.utf8Equal(day, ctx.today), date: day, n: next.n, rkey: next.rkey, at: at,
            remaining: remaining, done: slots?.done ?? progress.done, total: slots?.total ?? progress.total, toGo: progress.toGo,
            headline: headline, line: line, lineDesktop: lineDesktop ?? line, startLabel: startLabel, startable: startable,
            subtitle: subtitle,
            queue: queue.map { q in
                DescribedCheckin.Chip(id: q.uri, name: jsTruthyText(q.tracker.value["name"]) ?? "Untitled",
                                      color: TrackerLabels.colorIdOf(q.tracker))
            },
            pending: queue.map(\.uri))
    }

    /// homeCheckins: everything Home says about check-ins at `now`.
    ///
    /// - `config`: the `checkins` singleton, or nil.
    /// - `deviceFor`: this device's settings of each check-in (times,
    ///   window, `remind`).
    /// - `records`: the occurrence records.
    /// - `laterFor(id, day)`: this device's Later list of an occurrence day.
    /// - `letGo`: the let-go keys `<id>|<date>|<n>` of last night's
    ///   unfinished occurrences this device chose not to catch up on, in
    ///   the order they were let go (`CheckinDeviceStore.letGo`).
    /// - `remindersLive`: a reminder can reach this device now (11's iOS
    ///   rule); false keeps every "This device will remind you" out.
    /// - `healthDevice`: this device's Apple Health state, so a tracker that
    ///   fills itself in is never asked (00 C-8); nil where it has none.
    ///
    /// Ranking reads the records with let-go occurrences finished; the
    /// streak reads the real ones (05 §0 facts 14, 15). nil `now` (the JS's
    /// Invalid Date) is `HomeCheckins.empty`.
    public func homeCheckins(config: CheckinsValue?, deviceFor: CheckinDeviceLookup? = nil, records: [OccurrenceRecord] = [],
                             trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:],
                             laterFor: (@Sendable (String, String) -> [String])? = nil, letGo: [String] = [],
                             remindersLive: Bool = true, now: Date?, healthDevice: HealthDeviceState?) -> HomeCheckins {
        guard let now = Self.valid(now) else { return .empty }
        let (list, opts) = Self.configOf(config)
        guard !list.isEmpty else { return .empty }
        let today = model.dayKey(now)
        let recordsR = withLetGo(records, letGo: letGo, now: now)
        // Nothing put off on a let-go day: its Later cards can't bring it back
        // as a "later" catch-up (the check-in route reads the same, HomeLetGo).
        let laterR = Self.laterWithLetGo(laterFor, letGo: letGo)
        let ctx = Context(now: now, today: today, trackers: trackers, entriesByTracker: entriesByTracker, laterFor: laterR,
                          records: recordsR, opts: opts, deviceFor: deviceFor, remindersLive: remindersLive,
                          healthDevice: healthDevice)

        let ranked = model.rankCheckins(list, devices: deviceFor, records: recordsR, now: now, opts: opts)
        let described = ranked.compactMap { describe($0, ctx) }

        var hero = described.first { $0.actionable }
        var upcoming = hero == nil ? described.first { $0.state == .upcoming } : nil
        let leadIndex = hero != nil ? described.firstIndex { $0.actionable }
            : upcoming != nil ? described.firstIndex { $0.state == .upcoming } : nil
        // Rows under the hero: what can be done now, and anytime check-ins. A
        // later one today stays off the page (D1b has no evening row in the
        // morning) but its trackers still count as still to come. Last night's
        // leftovers are the catch-up cards above the hero, not rows.
        let otherIndices = described.indices.filter { i in
            i != leadIndex && !described[i].catchUp && (described[i].actionable || described[i].state == .anytime)
        }
        let others = otherIndices.map { described[$0] }
        let laterToday = described.indices.filter { i in
            i != leadIndex && !otherIndices.contains(i) && described[i].state == .upcoming && described[i].today
        }.map { described[$0] }

        if let lead = hero ?? upcoming {
            // The real records: streaks never read the let-go stand-ins (fact 14).
            let st = model.streak(lead.checkin, records: records, now: now,
                                  opts: CheckinOptions(pausedUntil: opts.pausedUntil, pauses: opts.pauses,
                                                       device: deviceFor?.device(for: lead.id)))
            let text = Self.streakText(st)
            // The streak link opens the summary of the last finished occurrence.
            let rkey = text.isEmpty ? nil : lastFinishedRkey(records, lead.id)
            if hero != nil {
                hero?.streak = text
                hero?.streakRkey = rkey
            } else {
                upcoming?.streak = text
                upcoming?.streakRkey = rkey
            }
        }

        // Still to come today: the hero's, the upcoming card's and the rows'
        // queues, except last night's catch-up (its answers are dated yesterday).
        var pending = PendingTrackers()
        var early = false
        for d in [hero ?? upcoming].compactMap({ $0 }) + others + laterToday {
            if !d.today || d.catchUp || d.state == .anytime { continue }
            for u in d.pending { pending.add(u, at: d.at) }
            let t = d.at.map { minutesOf($0) }
            if t == nil || (t ?? 0) < Self.eveningMinutes { early = true }
        }
        // A check-in whose rank went to last night's catch-up still asks today
        // (tonight's evening while last night's is open until noon): its own
        // slots today are still to come too.
        for r in ranked {
            guard let next = r.next, next.catchUp || next.rank == CheckinModel.catchUpRank,
                  CheckinModel.normalizeSchedule(r.checkin.schedule).kind != .anytime, let id = r.checkin.id
            else { continue }
            for o in model.occurrenceStates(r.checkin, device: deviceFor?.device(for: id), records: recordsR, day: today, now: now,
                                            opts: opts) {
                if !Self.stillToCome.contains(o.state) { continue }
                if let date = o.date, !date.isEmpty, !JSText.utf8Equal(date, today) { continue }
                let queue = model.queueFor(r.checkin, occurrence: o.record, trackers: trackers, entriesByTracker: entriesByTracker,
                                           later: laterR(id, today), day: today, healthDevice: healthDevice)
                if queue.isEmpty { continue }
                let at = Self.valid(o.at)
                for q in queue { pending.add(q.uri, at: at) }
                let t = at.map { minutesOf($0) }
                if t == nil || (t ?? 0) < Self.eveningMinutes { early = true }
            }
        }

        // Last night's leftovers, unless the hero is that very occurrence.
        let yesterday = model.addDays(today, -1) ?? ""
        var catchUps: [CatchUpCardModel] = []
        for checkin in list {
            guard let id = checkin.id else { continue }
            var cuOpts = opts
            cuOpts.later = laterR(id, yesterday)
            guard let cu = model.catchUpFor(checkin, device: deviceFor?.device(for: id), records: recordsR, now: now, opts: cuOpts)
            else { continue }
            let occ = cu.occurrence
            if let hero, hero.catchUp, JSText.utf8Equal(hero.id, id), JSText.utf8Equal(hero.date, cu.date) { continue }
            let key = Self.letGoKey(id, cu.date, occ.n)
            if cu.reason == .unfinished, letGo.contains(where: { JSText.utf8Equal($0, key) }) { continue }
            let queue = model.queueFor(checkin, occurrence: occ.record, trackers: trackers, entriesByTracker: entriesByTracker,
                                       later: laterR(id, cu.date), day: cu.date, healthDevice: healthDevice)
            let uris = cu.reason == .later
                ? cu.later.filter { u in queue.contains { JSText.utf8Equal($0.uri, u) } }
                : queue.map(\.uri)
            guard let first = uris.first else { continue }
            // new Map(queue.map((q) => [q.uri, q.tracker])): the last of a URI wins.
            func trackerOf(_ u: String) -> TrackerRef? {
                queue.last { JSText.utf8Equal($0.uri, u) }?.tracker
            }
            let names = uris.map { jsTruthyText(trackerOf($0)?.value["name"]) ?? "Untitled" }
            let n = uris.count
            let subject = n <= 3 ? Self.listWords(names) : Self.checkinTitle(checkin)
            let verb = n == 1 || n > 3 ? "is" : "are"
            catchUps.append(CatchUpCardModel(
                key: key, id: id, name: Self.checkinTitle(checkin), date: cu.date, n: occ.n, rkey: occ.rkey, reason: cu.reason,
                title: n == 1 ? "One left from last night" : "\(n) left from last night",
                text: "\(subject) \(verb) open until \(untilWords(cu.until)), and will be dated \(weekdayOf(cu.date)).",
                color: TrackerLabels.colorIdOf(trackerOf(first)), uris: uris, names: names))
        }

        // Before noon: last night's finished check-in (D1b "Last night"), from the real records.
        var lastNight: LastNight?
        if cal.parts(of: now).hour < 12 {
            var best: ReadOccurrence?
            for r in records {
                guard let o = model.readOccurrence(r), JSText.utf8Equal(o.date, yesterday), o.finished,
                      list.contains(where: { $0.id.map { JSText.utf8Equal($0, o.checkin) } ?? false })
                else { continue }
                // msOf(o.finishedAt) > msOf(best.finishedAt): NaN on either side is false.
                if best == nil || (msOf(o.finishedAt) ?? .nan) > (best.flatMap { msOf($0.finishedAt) } ?? .nan) { best = o }
            }
            if let best, let ms = msOf(best.finishedAt) {
                let fin = JSTime.date(ms: ms)
                if minutesOf(fin) >= Self.eveningMinutes,
                   let checkin = list.first(where: { $0.id.map { JSText.utf8Equal($0, best.checkin) } ?? false }) {
                    lastNight = LastNight(id: best.checkin, date: best.date, n: best.n, rkey: best.rkey, title: "Last night",
                                          subtitle: "\(Self.checkinTitle(checkin)) · \(best.answered.count) answered · \(hhmm(fin))")
                }
            }
        }

        let allPaused = list.allSatisfy { model.isPaused($0, now: now, pausedUntil: opts.pausedUntil) }
        return HomeCheckins(hasCheckins: true, hero: hero, upcoming: upcoming, others: others, catchUps: catchUps,
                            lastNight: lastNight, pending: pending, pendingWord: early ? "today" : "tonight", allPaused: allPaused)
    }

    /// lastFinishedRkey: the rkey of a check-in's newest finished
    /// occurrence (by date, then `n`), or nil.
    public func lastFinishedRkey(_ records: [OccurrenceRecord], _ checkinId: String) -> String? {
        var best: ReadOccurrence?
        for r in records {
            guard let o = model.readOccurrence(r), JSText.utf8Equal(o.checkin, checkinId), o.finished, !o.rkey.isEmpty else { continue }
            if let b = best {
                let later = jsTextAfter(o.date, b.date)
                let same = JSText.utf8Equal(o.date, b.date)
                if later || (same && o.n > b.n) { best = o }
            } else {
                best = o
            }
        }
        return best?.rkey
    }

    /// whenAsked: `Tonight` when a tracker still to come is asked from
    /// `EVENING_FROM` on, `Today` otherwise (or with no time), `""` when it
    /// is not still to come.
    public func whenAsked(_ pending: PendingTrackers?, _ uri: String) -> String {
        guard let item = pending?.item(for: uri) else { return "" }
        guard let at = Self.valid(item.at) else { return "Today" }
        return minutesOf(at) >= Self.eveningMinutes ? "Tonight" : "Today"
    }

    // MARK: - Today's trackers

    /// dayWords: one tracker's day in words for "So far today": `Done`,
    /// `71.4 kg`, `1h 06m`, `A note`; nil when nothing was logged, and for a
    /// project.
    public func dayWords(_ t: TrackerRef, entries: [EntryRef], key: String) -> DayWords? {
        let list = Self.onDay(entries, key)
        guard let last = list.last else { return nil }
        switch t.substrate {
        case .time?:
            return DayWords(text: DurationText.formatDurationPadded(list.reduce(0) { $0 + jsNumberOrZero($1.value["value"]) }),
                            clock: false)
        case .list?:
            return DayWords(text: list.count == 1 ? "A note" : Self.plural(list.count, "note", "notes"), clock: true)
        case .dataset?:
            return DayWords(text: "Done", clock: true)
        case .game?:
            return DayWords(text: "\(list.count) played", clock: true)
        case .number?:
            break
        default:
            return nil
        }
        let scale = t.tracker.effectiveScale
        let real = fromStored(jsNumberOrZero(last.value["value"]), scale: scale)
        if Self.input(t, is: "toggle") { return DayWords(text: real > 0 ? "Done" : "Not done", clock: true) }
        if Self.input(t, is: "rating") {
            let word = Kept.ratingWordOf(t, real)
            return DayWords(text: word.isEmpty ? figure(real, scale) : word, clock: true)
        }
        let unit = TrackerPage.unitOf(t)
        return DayWords(text: figure(real, scale) + (unit.isEmpty ? "" : " \(unit)"), clock: true)
    }

    /// inCheckinOrder: the trackers in the check-ins' order (each once, by
    /// the check-ins' `trackers` lists), then the rest in store order.
    private static func inCheckinOrder(_ trackers: [TrackerRef], _ config: CheckinsValue?) -> [TrackerRef] {
        // new Map(trackers.map((t) => [t.uri, t])): the last of a URI wins.
        var byUri = JSStringMap<TrackerRef>()
        for t in trackers { byUri.set(t.uri, t) }
        var out: [TrackerRef] = []
        var seen = JSStringMap<Bool>()
        for c in configOf(config).list {
            for item in c.raw["trackers"]?.arrayValue ?? [] {
                guard let u = item.stringValue, let t = byUri[u], seen[u] == nil else { continue }
                seen.set(u, true)
                out.append(t)
            }
        }
        for t in trackers where seen[t.uri] == nil { out.append(t) }
        return out
    }

    /// soFarToday: "So far today" (D1): what was logged today, in check-in
    /// order then the rest, leaving out what a check-in will still ask
    /// (`pending`), projects and archived trackers. A row's value is
    /// `Done · 07:12` (the time of its latest stamp), `1h 06m`.
    public func soFarToday(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                           pending: PendingTrackers = PendingTrackers(), now: Date?, healthDevice: HealthDeviceState?) -> [SoFarRow] {
        guard let now = Self.valid(now) else { return [] }
        let key = model.dayKey(now)
        var out: [SoFarRow] = []
        for t in Self.inCheckinOrder(trackers, config) {
            if !Self.live(t) || pending.contains(t.uri) || t.substrate == .project { continue }
            let entries = Self.entriesOf(entriesByTracker, t.uri)
            guard let w = dayWords(t, entries: entries, key: key) else { continue }
            // The latest stamp that is a time, by string order (`.sort().pop()`).
            let stamps = Self.onDay(entries, key).compactMap { Self.stampOf($0) }.filter { JSDate.parse($0, cal: cal) != nil }
            let last = stamps.max { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            let clock = w.clock ? last.flatMap { JSDate.parse($0, cal: cal) }.map { hhmm($0) } : nil
            out.append(SoFarRow(uri: t.uri, name: jsTruthyText(t.value["name"]) ?? "Untitled", color: TrackerLabels.colorIdOf(t),
                                glyph: TrackerGlyph.name(for: t, healthDevice: healthDevice),
                                value: clock.map { "\(w.text) · \($0)" } ?? w.text))
        }
        return out
    }

    /// todayTrackers: today's trackers for Home without a check-in due
    /// (D-15): the live ones (no projects), split into what has nothing
    /// logged today and what has, in check-in order then store order. A
    /// tracker that fills itself in is never "to log": it shows only once it
    /// has something today.
    public func todayTrackers(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:],
                              config: CheckinsValue? = nil, now: Date?, healthDevice: HealthDeviceState?) -> TodaySplit {
        let key = Self.valid(now).map { model.dayKey($0) }
        var out = TodaySplit()
        for t in Self.inCheckinOrder(trackers, config) {
            if !Self.live(t) || t.substrate == .project { continue }
            let logged = key.map { key in
                Self.entriesOf(entriesByTracker, t.uri).contains { e in e.value["date"]?.stringValue.map { JSText.utf8Equal($0, key) } ?? false }
            } ?? false
            // The JS's `hasConnection`, which means "logs itself" here (00 C-8).
            if !logged, Connections.logsItself(t, device: healthDevice?.trackers[t.uri]) { continue }
            if logged { out.done.append(t) } else { out.todo.append(t) }
            out.all.append(t)
        }
        return out
    }

    /// steadySplit: the two lists as drawn during one visit to Home: a row
    /// the person pressed stays in the list it was in (`pins`, by URI), so
    /// logging moves nothing under the finger; the next visit sorts afresh.
    /// The order is `today.all`'s, which a split made of `todo` and `done`
    /// alone holds as `[...todo, ...done]` (`TodaySplit.init`).
    public static func steadySplit(_ today: TodaySplit?, pins: [String: TodaySplit.Side]?) -> (todo: [TrackerRef], done: [TrackerRef]) {
        var done = JSStringMap<Bool>()
        for t in today?.done ?? [] { done.set(t.uri, true) }
        var out: (todo: [TrackerRef], done: [TrackerRef]) = ([], [])
        for t in today?.all ?? [] {
            let pinned = pins.flatMap { pins -> TodaySplit.Side? in
                guard let at = pins.index(forKey: t.uri), JSText.utf8Equal(pins[at].key, t.uri) else { return nil }
                return pins[at].value
            }
            let side = pinned ?? (done[t.uri] != nil ? .done : .todo)
            if side == .done { out.done.append(t) } else { out.todo.append(t) }
        }
        return out
    }

    /// rowReading: a tracker row's reading on Home: a yes or no reads its
    /// streak (`13-day streak`) or today (`Done today`, `Not done yet`), a
    /// clock reads today's time when there is some (`1h 06m today`), a
    /// rating not given yet reads `Not rated yet` (D4), a measurement with
    /// no target and nothing today reads its last value (`Last 71.4 kg
    /// yesterday`); anything else is `Readings.trackerReading`, with nothing
    /// yet toward a target read as `0 of 20 km`.
    public func rowReading(_ t: TrackerRef, entries: [EntryRef]?, now: Date, ctx: ProjectContext?) -> String {
        let list = entries ?? []
        let sub = t.substrate
        let key = model.dayKey(now)
        let today = Self.onDay(list, key)
        if sub == .number, Self.input(t, is: "toggle") {
            let week = kept.weekSummary(t, entries: list, window: dates.weekWindow(anchor: now, now: now), now: now, ctx: ctx)
            // /-day streak$/
            if week.utf8.reversed().starts(with: "-day streak".utf8.reversed()) { return week }
            guard let last = today.last else { return "Not done yet" }
            return jsNumberOrZero(last.value["value"]) > 0 ? "Done today" : "Not done today"
        }
        if sub == .time {
            let secs = today.reduce(0) { $0 + jsNumberOrZero($1.value["value"]) }
            if secs > 0 { return "\(DurationText.formatDurationPadded(secs)) today" }
        }
        if sub == .number, Self.input(t, is: "rating"), today.isEmpty { return "Not rated yet" }
        // A measurement with no target and nothing today reads its last value,
        // not a week's sum ("0.0 kg this week" would be false).
        let g = t.hasActiveGoal ? t.value["goal"]?.objectValue : nil
        let reachWithTarget = g.map { $0["type"] == .string("reach") && !($0["targetValue"] ?? .null).isNull } ?? false
        if sub == .number, Self.inputOrValue(t) == "value", today.isEmpty, !reachWithTarget {
            guard let last = list.last, jsTruthy(last.value["date"]) else { return "Nothing logged yet" }
            // An entry whose date is no string is on no day (the header's narrowing).
            guard let date = last.value["date"]?.stringValue, let w = dayWords(t, entries: [last], key: date) else {
                return "Nothing logged yet"
            }
            let yesterday = model.addDays(key, -1)
            let when = yesterday.map { JSText.utf8Equal(date, $0) } ?? false ? "yesterday" : "on \(dates.dayName(date))"
            return "Last \(w.text) \(when)"
        }
        return Self.zeroOf(readings.trackerReading(t, entries: list, now: now, ctx: ctx))
    }

    /// trackerSubtitle: the line under a tracker row (D4): its reading,
    /// `automatic` for one that fills itself in (it can't be logged by
    /// hand), and who can see it when that isn't public: `off your profile`,
    /// or `private space` (Trackers' words). `offProfile: false` leaves `off
    /// your profile` out where another part of the screen already says it
    /// (the iPad ledger's footnote).
    public func trackerSubtitle(_ t: TrackerRef, entries: [EntryRef]?, now: Date, ctx: ProjectContext?, offProfile: Bool = true,
                                healthDevice: HealthDeviceState?) -> String {
        // The JS's `hasConnection`, which means "logs itself" here (00 C-8).
        let auto = Connections.logsItself(t, device: healthDevice?.trackers[t.uri])
        var reading = rowReading(t, entries: entries, now: now, ctx: ctx)
        if auto { reading = Self.droppingSuffix(reading, " · auto") }
        var bits = [reading]
        if auto { bits.append("automatic") }
        if SpaceURI.isSpace(t.uri) || !(t.space ?? "").isEmpty {
            bits.append("private space")
        } else if offProfile, t.value["visibility"] != .string("public") {
            bits.append("off your profile")
        }
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: - "A new week" (D1b, Mondays)

    private static func isWeeklyGoal(_ g: JSONObject) -> Bool {
        g["cadence"]?.objectValue?["frequency"] == .string("weekly") || g["period"] == .string("week")
    }

    private func weekKeys(_ anchor: Date, _ now: Date) -> [String] {
        dates.weekWindow(anchor: anchor, now: now).cols.map(\.key)
    }

    /// newWeekReadings: on a Monday, the trackers whose goal counts by the
    /// week, with this week so far and last week: `0 of 20 km · last week
    /// 20.0`, `0 of 3 · last week 3`. `[]` on other days.
    public func newWeekReadings(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:],
                                config: CheckinsValue? = nil, now: Date?, healthDevice: HealthDeviceState?) -> [NewWeekRow] {
        guard let now = Self.valid(now), model.isoWeekday(model.dayKey(now)) == 1 else { return [] }
        let thisWeek = weekKeys(now, now)
        let p = cal.parts(of: now)
        let lastWeek = weekKeys(cal.make(p.year, p.month0, p.day - 7, 12), now)
        var out: [NewWeekRow] = []
        for t in Self.inCheckinOrder(trackers, config) {
            guard Self.live(t), t.hasActiveGoal, let g = t.value["goal"]?.objectValue, Self.isWeeklyGoal(g) else { continue }
            let entries = Self.entriesOf(entriesByTracker, t.uri)
            func inSet(_ set: [String]) -> [EntryRef] {
                entries.filter { e in e.value["date"]?.stringValue.map { d in set.contains { JSText.utf8Equal($0, d) } } ?? false }
            }
            let sub = t.substrate
            let type = g["type"]
            var value: String?
            if type == .string("streak") || (type == .string("reach") && g["basis"] == .string("count")) {
                let streak = type == .string("streak")
                let target = streak ? jsNumberOrOne(jsNumberOrZero(g["cadence"]?.objectValue?["timesPerPeriod"]))
                    : jsNumberOrZero(g["targetValue"])
                if target == 0 { continue }
                func days(_ set: [String]) -> Int {
                    let list = inSet(set).filter { sub != .number || jsNumberOrZero($0.value["value"]) > 0 }
                    guard streak else { return list.count }
                    var distinct = JSStringMap<Bool>()
                    for e in list { distinct.set(e.value["date"]?.stringValue ?? "", true) }
                    return distinct.count
                }
                value = "\(days(thisWeek)) of \(jsNumberString(target)) · last week \(days(lastWeek))"
            } else if type == .string("reach"), g["aggregation"] == .string("sum"), !(g["targetValue"] ?? .null).isNull {
                if sub == .time {
                    func sum(_ set: [String]) -> Double { inSet(set).reduce(0) { $0 + jsNumberOrZero($1.value["value"]) } }
                    let target = jsNumberOrZero(g["targetValue"])
                    value = "\(DurationText.formatDurationPadded(sum(thisWeek))) of \(DurationText.formatDurationPadded(target)) · last week \(DurationText.formatDurationPadded(sum(lastWeek)))"
                } else if sub == .number {
                    let scale = t.tracker.effectiveScale
                    let unit = TrackerPage.unitOf(t)
                    func sum(_ set: [String]) -> Double {
                        inSet(set).reduce(0) { $0 + fromStored(jsNumberOrZero($1.value["value"]), scale: scale) }
                    }
                    let target = fromStored(jsNumberOrZero(g["targetValue"]), scale: scale)
                    // This week's figure as the row reads it ("0", "5.0"); the target as
                    // short as it is true ("20"), with I-28's rule (05 §2.10.7).
                    let short = GoalText.fmtShort(target, digits: Readings.fixedDigits(scale), locale: locale)
                    value = Self.zeroOf("\(figure(sum(thisWeek), scale)) of \(short)\(unit.isEmpty ? "" : " \(unit)")")
                        + " · last week \(figure(sum(lastWeek), scale))"
                }
            }
            if let value {
                out.append(NewWeekRow(uri: t.uri, name: jsTruthyText(t.value["name"]) ?? "Untitled", color: TrackerLabels.colorIdOf(t),
                                      glyph: TrackerGlyph.name(for: t, healthDevice: healthDevice), value: value))
            }
        }
        return out
    }

    // MARK: - The week ledger (DD1)

    /// ledgerCell: a `Kept.ledgerRows` cell as a ledger cell. `pending`: the
    /// tracker is still to come today (a dashed cell, or today's figure "so
    /// far").
    private static func ledgerCell(_ c: LedgerCell, pending: Bool, pendingWords: String) -> LedgerCellModel {
        switch c.mark {
        case .figure:
            return LedgerCellModel(kind: c.today && pending ? .partial : .value, text: c.figure)
        case .done:
            return LedgerCellModel(kind: .done, sr: c.text.isEmpty ? "Done" : c.text)
        case .notDone:
            return LedgerCellModel(kind: .nothing, sr: c.text.isEmpty ? "Not done" : c.text)
        case .note:
            return LedgerCellModel(kind: .note, sr: c.text.isEmpty ? "A note" : c.text)
        case .pending:
            // Today with nothing yet: dashed when a check-in still asks for it,
            // else blank like the days ahead (an outline would read as missed).
            return pending ? LedgerCellModel(kind: .pending, sr: pendingWords) : LedgerCellModel(kind: .future, sr: "Nothing yet")
        case .future:
            return LedgerCellModel(kind: .future, sr: "Not yet")
        case .nothing:
            return LedgerCellModel(kind: .nothing)
        }
    }

    /// weekFigure: the ledger's "This week" figure: `Kept.weekSummary`'s
    /// (`summary`), with two of DD1's readings it doesn't give: a weekly
    /// streak counts its days against the times a week (`2 of 3`), and a
    /// daily target drops its unit (`4 days at 8`). Zero reads as the
    /// phone's "A new week" does: `0 days at 8`, `0 of 20 km`.
    public func weekFigure(_ t: TrackerRef, entries: [EntryRef]?, summary: String?, window: WeekWindow, now: Date) -> String {
        let g = t.hasActiveGoal ? t.value["goal"]?.objectValue : nil
        let per = jsNumber(g?["cadence"]?.objectValue?["timesPerPeriod"])
        if let g, g["type"] == .string("streak"), g["cadence"]?.objectValue?["frequency"] == .string("weekly"), per > 0 {
            let todayKey = model.dayKey(now)
            let keys = window.cols.map(\.key).filter { !jsTextAfter($0, todayKey) }
            let sub = t.substrate
            var days = JSStringMap<Bool>()
            for e in entries ?? [] {
                guard let d = e.value["date"]?.stringValue, keys.contains(where: { JSText.utf8Equal($0, d) }),
                      sub != .number || jsNumberOrZero(e.value["value"]) > 0
                else { continue }
                days.set(d, true)
            }
            return "\(days.count) of \(jsNumberString(per))"
        }
        let unit = TrackerPage.unitOf(t)
        var out = Self.zeroOf(Self.replacingPrefix(summary ?? "", "No days at ", with: "0 days at "))
        if !unit.isEmpty, Self.startsWithDaysAt(out), out.utf16.reversed().starts(with: " \(unit)".utf16.reversed()) {
            out = JSText.utf16Prefix(out, JSText.utf16Count(out) - JSText.utf16Count(unit) - 1)
        }
        return out
    }

    /// `/^\d+ days? at /`, with ASCII digits.
    private static func startsWithDaysAt(_ s: String) -> Bool {
        let units = Array(s.utf8)
        var i = 0
        while i < units.count, units[i] >= 0x30, units[i] <= 0x39 { i += 1 }
        guard i > 0 else { return false }
        let rest = units[i...]
        return rest.starts(with: Array(" days at ".utf8)) || rest.starts(with: Array(" day at ".utf8))
    }

    /// spaceSentence: `Resting pulse is in a private space.`, `Resting pulse
    /// and Crew km are in private spaces.`, `4 of these are in private
    /// spaces.` (the not-encrypted sentence follows it); `""` for none.
    public static func spaceSentence(_ names: [String]) -> String {
        let n = names.filter { !$0.isEmpty }
        guard let first = n.first else { return "" }
        if n.count == 1 { return "\(first) is in a private space." }
        return "\(n.count <= 3 ? listWords(n) : "\(n.count) of these") are in private spaces."
    }

    /// visibilitySentence: `Mood is off your profile. The rest is public.`,
    /// from the rows' own visibility.
    public static func visibilitySentence(_ rows: [(name: String, offProfile: Bool)]) -> String {
        let off = rows.filter(\.offProfile).map(\.name)
        if rows.isEmpty { return "" }
        if off.isEmpty { return "All of these are public." }
        if off.count == rows.count {
            return rows.count == 1 ? "\(off[0]) is off your profile." : "All of these are off your profile."
        }
        let shown = off.count <= 3 ? listWords(off) : "\(off.count) of these"
        return "\(shown) \(off.count == 1 ? "is" : "are") off your profile. The rest is public."
    }

    /// weekLedger: the iPad's week (DD1 "This week"): Monday to Sunday, one
    /// row per tracker, grouped by check-in in the order they come up
    /// (`order`: check-in ids, soonest first; a tracker sits in the first
    /// group that asks it), then "Not in a check-in". Projects, archived
    /// trackers and trackers in a space are left out (a space has its own
    /// sentence). `pending` and `pendingWord` are `homeCheckins`'.
    public func weekLedger(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                           order: [String] = [], pending: PendingTrackers = PendingTrackers(), pendingWord: String = "tonight",
                           now: Date?, hrefFor: (TrackerRef) -> String? = { _ in nil }) -> WeekLedger {
        guard let now = Self.valid(now) else {
            return WeekLedger(caption: "", days: [], groups: [], footnote: "", footnoteKind: .public, pendingWords: nil, empty: true)
        }
        let win = dates.weekWindow(anchor: now, now: now)
        let days = win.cols.map { c -> WeekLedger.Day in
            if c.today { return WeekLedger.Day(short: "Today", long: "Today", today: true) }
            guard let d = cal.parseLocal(day: c.key, hour: 12) else { return WeekLedger.Day(short: "undefined NaN", long: "undefined NaN") }
            let p = cal.parts(of: d)
            return WeekLedger.Day(short: dates.dayName(d), long: "\(Self.dayLong[p.weekday0]) \(p.day)")
        }
        func inSpace(_ t: TrackerRef) -> Bool { SpaceURI.isSpace(t.uri) || !(t.space ?? "").isEmpty }
        func usable(_ t: TrackerRef) -> Bool { Self.live(t) && t.substrate != .project && !inSpace(t) }
        var byUri = JSStringMap<TrackerRef>()
        for t in trackers where usable(t) { byUri.set(t.uri, t) }
        let spacesLeftOut = trackers.contains { Self.live($0) && $0.substrate != .project && inSpace($0) }
        let list = Self.configOf(config).list
        let listIds = list.compactMap(\.id)
        let ids = order.filter { id in listIds.contains { JSText.utf8Equal($0, id) } }
            + listIds.filter { id in !order.contains { JSText.utf8Equal($0, id) } }
        var used = JSStringMap<Bool>()
        let pendingWords = "Still to come \(pendingWord)"
        let ctx = ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker)
        func rowsFor(_ ts: [TrackerRef]) -> [LedgerRowModel] {
            let rows = kept.ledgerRows(ts, entriesByTracker: entriesByTracker, window: win, now: now, ctx: ctx)
            return zip(rows, ts).map { r, t in
                let isPending = pending.contains(r.trackerUri)
                return LedgerRowModel(id: r.id, name: r.name, color: TrackerLabels.colorIdOf(t),
                                      offProfile: t.value["visibility"] != .string("public"), href: hrefFor(t),
                                      cells: r.cells.map { Self.ledgerCell($0, pending: isPending, pendingWords: pendingWords) },
                                      summary: weekFigure(t, entries: Self.entriesOf(entriesByTracker, t.uri), summary: r.week,
                                                          window: win, now: now))
            }
        }

        var groups: [LedgerGroup] = []
        for id in ids {
            guard let c = list.first(where: { $0.id.map { JSText.utf8Equal($0, id) } ?? false }) else { continue }
            var ts: [TrackerRef] = []
            for item in c.raw["trackers"]?.arrayValue ?? [] {
                guard let u = item.stringValue, let t = byUri[u], used[u] == nil else { continue }
                used.set(u, true)
                ts.append(t)
            }
            if !ts.isEmpty { groups.append(LedgerGroup(id: id, title: Self.checkinTitle(c), rows: rowsFor(ts))) }
        }
        let rest = trackers.filter { byUri[$0.uri] != nil && used[$0.uri] == nil }
        if !rest.isEmpty {
            groups.append(LedgerGroup(id: "none", title: groups.isEmpty ? nil : "Not in a check-in", rows: rowsFor(rest)))
        }

        let rows = groups.flatMap(\.rows)
        let anyPending = rows.contains { r in r.cells.contains { $0.kind == .pending || $0.kind == .partial } }
        let sentence = Self.visibilitySentence(rows.map { ($0.name, $0.offProfile) })
        let footnote = [sentence, anyPending ? "Dashed days are still to come \(pendingWord)." : ""].filter { !$0.isEmpty }
            .joined(separator: " ")
        let grouped = groups.count > 1 || !list.isEmpty ? ", grouped by check-in" : ""
        return WeekLedger(
            caption: "\(spacesLeftOut ? "Your trackers outside spaces" : "Every tracker"), Monday to Sunday\(grouped)",
            days: days, groups: groups, footnote: footnote,
            footnoteKind: rows.contains(where: \.offProfile) ? .offProfile : .public,
            pendingWords: pendingWords, empty: rows.isEmpty)
    }

    // MARK: - Friends today (the rail, the phone strip)

    /// itemDay: the local day of an item's `createdAt` (else `startedAt`),
    /// else its `date`.
    private func itemDay(_ it: FeedItem) -> String? {
        // Date.parse(it.createdAt || it.startedAt || '')
        let stamp = [it.createdAt, it.startedAt].lazy.compactMap { $0 }.first { !$0.isEmpty } ?? ""
        if let t = JSDate.parse(stamp, cal: cal) { return model.dayKey(t) }
        return it.date.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// friendsToday: the people you follow who logged something today,
    /// latest first. `what` names what they logged, each tracker once in the
    /// order it happened, with its figure for an amount or a time (`Run 8.4
    /// km, Water, Meditate`); never a score (spec 2.5). Your own items are
    /// left out.
    public func friendsToday(_ items: [FeedItem]?, now: Date?, myDid: String? = nil) -> [FriendToday] {
        guard let now = Self.valid(now) else { return [] }
        let today = model.dayKey(now)
        struct Person {
            var did: String
            var name: String
            var handle: String
            var avatar: String
            var items: [FeedItem]
        }
        var people = JSStringMap<Person>()
        for it in items ?? [] {
            guard let did = it.actorDid, !did.isEmpty, !(myDid.map { JSText.utf8Equal($0, did) } ?? false),
                  itemDay(it).map({ JSText.utf8Equal($0, today) }) ?? false
            else { continue }
            let handle = it.actorHandle ?? ""
            let name = it.actorName.flatMap { $0.isEmpty ? nil : $0 } ?? (handle.isEmpty ? "Someone" : "@\(handle)")
            people.update(did, default: Person(did: did, name: name, handle: handle, avatar: it.actorAvatar, items: [])) {
                $0.items.append(it)
            }
        }
        var out: [FriendToday] = []
        for p in people.values {
            // String(a.createdAt).localeCompare(String(b.createdAt))
            let sorted = p.items.stableSorted { jsLocaleCompare($0.createdAt ?? "undefined", $1.createdAt ?? "undefined") < 0 }
            var tracks = JSStringMap<(name: String, items: [FeedItem])>()
            for it in sorted {
                let key = it.trackerUri.flatMap { $0.isEmpty ? nil : $0 } ?? it.name
                tracks.update(key, default: (it.name.isEmpty ? "a tracker" : it.name, [])) { $0.items.append(it) }
            }
            let what = tracks.values.map { track -> String in
                guard let first = track.items.first else { return track.name }
                if first.substrate == "time" {
                    let secs = track.items.reduce(0) { $0 + jsNumberOrZero($1.value) }
                    return "\(track.name) \(DurationText.formatDurationPadded(secs))"
                }
                let input = first.inputMethod.flatMap { $0.isEmpty ? nil : $0 } ?? "value"
                if first.substrate == "number", input == "value", first.value != nil, let last = track.items.last {
                    let real = fromStored(jsNumberOrZero(last.value), scale: last.scale)
                    let figure = last.scale > 0 ? jsToFixed(real, Swift.min(last.scale, 3)) : JSFormat.formatReading(real, unit: "", dash: "", locale: locale)
                    return "\(track.name) \(figure)\(last.unit.isEmpty ? "" : " \(last.unit)")"
                }
                return track.name
            }.joined(separator: ", ")
            let latest = sorted.last.flatMap { $0.createdAt }.flatMap { JSDate.parse($0, cal: cal) }
            out.append(FriendToday(did: p.did, name: p.name, handle: p.handle, avatar: p.avatar, what: what,
                                   time: latest.map { hhmm($0) } ?? "", count: sorted.count, latest: latest.map(JSTime.ms) ?? 0))
        }
        // b.latest - a.latest
        return out.stableSorted { $0.latest > $1.latest }
    }

    /// friendsQuiet: what the friends strip and card say with no rows, `""`
    /// when there are rows to show, or nil while loading. People already
    /// read stay shown (offline, while a read runs again, after one that
    /// failed). `configured` means the AppView is set up, not deployed, so
    /// an empty read says "no one checked in" only once `live`; offline it
    /// says so first; a read that failed says so (`friendsFailed`).
    /// `following` is how many people you follow and `people` how many rows
    /// the strip holds.
    public static func friendsQuiet(configured: Bool, following: Int, loading: Bool, people: Int, online: Bool = true,
                                    live: Bool = false, failed: Bool = false) -> String? {
        if !configured { return "Friends’ check-ins are coming online." }
        if following == 0 { return "Follow people to see their check-ins here." }
        if people > 0 { return "" }
        if !online { return "Friends’ check-ins load when you’re online." }
        if loading { return nil }
        return failed ? friendsFailed : live ? "No one you follow has checked in today." : "Friends’ check-ins are coming online."
    }

    /// friendsCountText: `3 people checked in today`, `1 person checked in
    /// today`.
    public static func friendsCountText(_ n: Int) -> String {
        "\(plural(n, "person", "people")) checked in today"
    }

    // MARK: - The challenge you're in (the rail)

    /// ordinal: `1st`, `2nd`, `3rd`, `4th`, `11th`, `12th`, `13th`, `21st`,
    /// `22nd`: the English rule (the JS's table lookup gives it for every
    /// whole number). `Groups.ordinal` is the same rule.
    public static func ordinal(_ n: Int) -> String {
        Groups.ordinal(Double(n))
    }

    /// pickChallenge: which of your challenges the rail shows: the active
    /// ones you joined, the one ending soonest, then the one joined first.
    /// `challengeOf(uri)` returns the challenge record when it is known.
    public func pickChallenge(_ participations: [ParticipantRef], challengeOf: (String) -> ChallengeRef?,
                              lifecycleOf: (ChallengeValue) -> ChallengeLifecycle) -> ChallengePick? {
        let active = participations.compactMap { p -> ChallengePick? in
            let raw = p.value["challenge"]
            guard jsTruthy(raw), let challenge = raw?.stringValue.flatMap(challengeOf), lifecycleOf(challenge.challenge) == .active
            else { return nil }
            return ChallengePick(participation: p, challenge: challenge)
        }
        // Date.parse(endDate || ''), else Infinity: two ends of Infinity are
        // level (their difference is NaN) and fall through to `joined`.
        func endOf(_ x: ChallengePick) -> Double {
            let text = jsTruthyText(x.challenge.value["endDate"]) ?? ""
            return JSDate.parse(text, cal: cal).map(JSTime.ms) ?? .infinity
        }
        func joined(_ x: ChallengePick) -> String {
            jsTruthyText(x.participation.value["createdAt"]) ?? (x.participation.rkey.isEmpty ? "" : x.participation.rkey)
        }
        return active.stableSorted { a, b in
            let (ea, eb) = (endOf(a), endOf(b))
            if ea != eb { return ea < eb }
            return jsLocaleCompare(joined(a), joined(b)) < 0
        }.first
    }

    /// daysFmt: a figure counted in days, as words: `1 day`, `5 days` (a
    /// streak, a board of days logged); `1.4` is `1 day`, nil `0 days`.
    public static func daysFmt(_ n: Double?) -> String {
        let k = jsRound(jsNumberOrZero(n))
        return "\(jsNumberString(k)) \(k == 1 ? "day" : "days")"
    }

    /// rankLine: the words around a challenge's standings, ranks not names
    /// (spec 2.5): `4.4 km to 2nd.`, `6.3 km ahead of 2nd.`, `Level with
    /// 1st.`; `""` alone or not on the board. `ranked` is
    /// `Groups.rankRows`' output and `v` the challenge (its goal decides
    /// whether lower is better); the words are `Groups.gapWords`, which the
    /// challenge's page uses, with the rail's full stop (C-108).
    public static func rankLine(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: (Double?) -> String, unit: String = "") -> String {
        let words = Groups.gapWords(ranked, v, fmt: fmt, unit: unit)
        return words.isEmpty ? "" : "\(words)."
    }

    // MARK: - Pieces

    /// `validDate`: nil for none and for a moment no JS Date can hold.
    static func valid(_ d: Date?) -> Date? {
        guard let d else { return nil }
        let ms = d.timeIntervalSince1970 * 1000
        return ms.isFinite && abs(ms) <= JSTime.maxMs ? d : nil
    }

    /// `msOf` of a stamp: `Date.parse`, nil for no time.
    private func msOf(_ stamp: String?) -> Double? {
        stamp.flatMap { JSDate.parse($0, cal: cal) }.map(JSTime.ms)
    }

    private func minutesOf(_ d: Date) -> Int {
        let p = cal.parts(of: d)
        return p.hour * 60 + p.minute
    }

    private func hhmm(_ d: Date) -> String {
        dates.hhmm(d)
    }

    /// The home model's `figure`: `toFixed(min(scale, 3))` above scale 0,
    /// `formatNum` at 0, `""` for what is not finite (readings.js#fmtReal's
    /// rule).
    private func figure(_ n: Double, _ scale: Int) -> String {
        Readings.fmtReal(n, scale: scale, locale: locale)
    }

    /// `${n} ${n === 1 ? one : many}`.
    private static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// `s.charAt(0).toLowerCase() + s.slice(1)` of the time words, which
    /// start with an ASCII capital.
    private static func lowerFirst(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.isASCII else { return s }
        return String(first).lowercased() + String(s.unicodeScalars.dropFirst())
    }

    /// zeroOf: nothing yet toward a target reads `0 of 20 km`, not the
    /// scale's `0.0 of 20 km` (`/^0\.0+ of /` to `0 of `).
    static func zeroOf(_ text: String) -> String {
        let units = Array(text.utf8)
        guard units.count > 2, units[0] == 0x30, units[1] == 0x2E else { return text }
        var i = 2
        while i < units.count, units[i] == 0x30 { i += 1 }
        guard i > 2, units[i...].starts(with: Array(" of ".utf8)) else { return text }
        return "0 of " + String(decoding: units[(i + 4)...], as: UTF8.self)
    }

    /// `s.replace(/^prefix/, with)`, by code unit.
    private static func replacingPrefix(_ s: String, _ prefix: String, with replacement: String) -> String {
        guard s.utf8.starts(with: prefix.utf8) else { return s }
        return replacement + String(decoding: Array(s.utf8).dropFirst(prefix.utf8.count), as: UTF8.self)
    }

    /// `s.replace(/suffix$/, '')`, by code unit.
    private static func droppingSuffix(_ s: String, _ suffix: String) -> String {
        guard s.utf8.reversed().starts(with: suffix.utf8.reversed()) else { return s }
        return String(decoding: Array(s.utf8).dropLast(suffix.utf8.count), as: UTF8.self)
    }

    /// `t && !t.value?.archivedAt`.
    private static func live(_ t: TrackerRef) -> Bool {
        !jsTruthy(t.value["archivedAt"])
    }

    /// `inputMethodOf(t) === word`.
    private static func input(_ t: TrackerRef, is word: String) -> Bool {
        t.value["inputMethod"] == .string(word)
    }

    /// `inputMethodOf(t) || 'value'`, as text for the one comparison it
    /// meets (a truthy value that is no string is no word).
    private static func inputOrValue(_ t: TrackerRef) -> String? {
        let raw = t.value["inputMethod"]
        guard jsTruthy(raw) else { return "value" }
        return raw?.stringValue
    }

    /// `stampOf`: `updatedAt || createdAt || endedAt`, as text.
    private static func stampOf(_ e: EntryRef) -> String? {
        for key in ["updatedAt", "createdAt", "endedAt"] where jsTruthy(e.value[key]) {
            return e.value[key]?.stringValue
        }
        return nil
    }

    /// `onDay`: the entries on a day, by code unit.
    private static func onDay(_ entries: [EntryRef], _ key: String) -> [EntryRef] {
        entries.filter { e in e.value["date"]?.stringValue.map { JSText.utf8Equal($0, key) } ?? false }
    }

    /// `entriesOf(byTracker, uri)`: the list under exactly that key, or `[]`.
    private static func entriesOf(_ entriesByTracker: [String: [EntryRef]], _ uri: String) -> [EntryRef] {
        guard let index = entriesByTracker.index(forKey: uri), JSText.utf8Equal(entriesByTracker[index].key, uri) else { return [] }
        return entriesByTracker[index].value
    }
}
