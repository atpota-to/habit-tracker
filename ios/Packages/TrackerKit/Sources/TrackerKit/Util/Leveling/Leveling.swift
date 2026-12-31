// `src/utils/leveling.js` (docs/ios/port/04-utils-core.md §2.14, §3.7): XP is
// derived from the person's own records, never stored, so it comes out the same
// on any device and offline. Streaks and dashboards earn badges only.
//
// PARITY: `XPWeights` and the rules around it are mirrored by the
// `trackerapp_levels` view (`sql/035_level_scoring.sql`): the view is what
// other people see of your level, this is what you see, and the two must score
// the same public records the same way. Referrals are the AppView's alone
// (other people write them), passed in.
//
// Two totals. Yours counts everything you log, what you keep in a private space
// included; the public one leaves the spaces out, since no server ever sees
// them (`publicXp`, `own(_:remote:)`).
//
// The JS reads the real clock when it is given none, or an Invalid Date; here
// `now` is always passed (C-31). XP is a whole number, so `Int`; a figure too
// big for one stops at the largest instead of trapping.

import Foundation

// MARK: XP

/// `XP` and `XP_CAPS`: what each thing scores, and how many of it do (D-43,
/// `docs/design/leveling.md`).
public enum XPWeights {
    /// A day's first, second, third and fourth tracker; no more after. One
    /// that only another app logged is worth half.
    public static let day = [20, 10, 6, 4]
    /// A week, Monday to Sunday, with `weekDays` days logged.
    public static let week = 30
    /// A project's step finished by hand.
    public static let milestone = 30
    public static let tracker = 20
    /// Each folder record: an area, or a group's descriptor.
    public static let folder = 8
    public static let challengeCreated = 50
    public static let challengeJoined = 30
    public static let follow = 6
    public static let like = 2
    public static let referral = 100

    /// `WEEK_DAYS`.
    public static let weekDays = 4
    /// `LATE_DAYS`: a log written more than this many days after its day earns
    /// nothing.
    public static let lateDays = 7

    /// How many of each count. A project's steps: this many a day.
    public enum Cap {
        public static let milestone = 3, tracker = 5, folder = 5, challengeCreated = 5, challengeJoined = 10, follow = 20, like = 100
    }

    /// The most a day can come to.
    public static let dayMost = day.reduce(0, +)

    /// `dayXp(hand, all)`: a day with `all` trackers logged, `hand` of them by
    /// hand.
    public static func day(byHand hand: Int, of all: Int) -> Int {
        func upTo(_ n: Int) -> Int { day.prefix(max(0, n)).reduce(0, +) }
        return (upTo(hand) + upTo(max(hand, all))) / 2
    }
}

/// `n * weight`, stopping at `Int.max` (a count comes from an array, but the
/// referrals are a server's).
private func scored(_ n: Int, _ weight: Int) -> Int {
    let (xp, overflow) = n.multipliedReportingOverflow(by: weight)
    return overflow ? .max : xp
}

// MARK: The curve

/// `levelProgress`: where an XP total stands within its level.
public struct LevelProgress: Sendable, Hashable {
    public var level: Int
    public var xp: Int
    /// The XP this level starts at.
    public var floor: Int
    /// The XP the next level starts at.
    public var ceil: Int
    public var into: Int
    public var span: Int
    public var toNext: Int
    /// `into / span`, 0..<1.
    public var pct: Double
}

/// 100, 200, 300, 400 and 500 XP for the first five levels, then 25 more each
/// time: a level always costs more than the last.
public enum LevelCurve {
    /// The most XP the curve reads: past it the next level's floor would not
    /// fit an `Int`.
    private static let most = 1 << 62
    /// `LEVEL_STEP`, `LEVEL_FAST`, `LEVEL_RISE`, `FAST_COST`, and the XP the
    /// first level after the fast ones starts at.
    private static let step = 100, fast = 5, rise = 25, fastCost = 500, fastXp = 1500

    /// `cumulativeXpForLevel(level)`: the XP that reaches `level`. Level 1, and
    /// anything lower, is 0.
    public static func cumulativeXp(forLevel level: Int) -> Int {
        let l = max(1, level)
        if l <= fast + 1 { return step * l * (l - 1) / 2 }
        let more = l - fast - 1
        // 500 a level, and 25 for each time it has gone up: 25 · n(n+1)/2.
        let (steps, tooMany) = more.multipliedReportingOverflow(by: more + 1)
        let (sum, overflow) = scored(steps / 2, rise).addingReportingOverflow(scored(more, fastCost))
        let (total, over) = sum.addingReportingOverflow(fastXp)
        return tooMany || overflow || over ? .max : total
    }

    /// `levelForXp(xp)`: the closed-form inverse, then its boundary settled in
    /// whole numbers. Below 0 reads as 0.
    public static func level(forXp xp: Int) -> Int {
        let x = min(max(0, xp), most)
        var level: Int
        if x < fastXp {
            level = Int((1 + (1 + 8 * Double(x) / Double(step)).squareRoot()) / 2)
        } else {
            let b = Double(fastCost) + Double(rise) / 2
            level = fast + 1 + Int(((b * b + 2 * Double(rise) * Double(x - fastXp)).squareRoot() - b) / Double(rise))
        }
        level = max(1, level)
        while cumulativeXp(forLevel: level + 1) <= x { level += 1 }
        while level > 1, cumulativeXp(forLevel: level) > x { level -= 1 }
        return level
    }

    /// `levelProgress(xp)`.
    public static func progress(_ xp: Int) -> LevelProgress {
        let x = min(max(0, xp), most)
        let level = level(forXp: x)
        let floor = cumulativeXp(forLevel: level), ceil = cumulativeXp(forLevel: level + 1)
        let span = ceil - floor, into = x - floor
        return LevelProgress(level: level, xp: x, floor: floor, ceil: ceil, into: into, span: span, toNext: ceil - x,
                             pct: Double(into) / Double(span))
    }

    /// `TITLES`: the rank a level reads as.
    public static let titles: [(minLevel: Int, name: String)] = [
        (1, "Sprout"), (3, "Habitual"), (6, "Committed"), (10, "Dedicated"), (15, "Relentless"), (20, "Unstoppable"),
        (30, "Legendary"),
    ]

    /// `titleForLevel(level)`: the last title reached; Sprout below them all.
    public static func title(forLevel level: Int) -> String {
        (titles.last { level >= $0.minLevel } ?? titles[0]).name
    }

    /// `schemesUnlockedBetween(from, to)`: the schemes that were once a reward
    /// past `from`, up to `to`. No screen reads it (`Model/Schemes.swift`).
    public static func schemesUnlocked(from: Int, to: Int) -> [ColorSchemeDef] {
        ColorSchemes.unlockable.filter { $0.unlockLevel.map { $0 > from && $0 <= to } ?? false }
    }

    /// `titleUnlockedBetween(from, to)`: `to`'s title when it isn't `from`'s.
    public static func titleUnlocked(from: Int, to: Int) -> String? {
        let next = title(forLevel: to)
        return next == title(forLevel: from) ? nil : next
    }

    /// `nextSchemeUnlock(level)`: the next scheme once a reward above `level`.
    /// No screen reads it.
    public static func nextSchemeUnlock(after level: Int) -> ColorSchemeDef? {
        ColorSchemes.unlockable.filter { ($0.unlockLevel ?? 0) > level }
            .stableSorted { ($0.unlockLevel ?? 0) < ($1.unlockLevel ?? 0) }.first
    }
}

// MARK: What is counted

/// `deriveStats`' counts, what XP and the badges read.
public struct LevelStats: Sendable, Hashable {
    /// Logged by hand; a time, list, form or game tracker's once per day.
    public var entries: Int
    /// Connected or imported, counted the same way.
    public var autoEntries: Int
    public var activeDays: Int
    /// The longest streak ever kept, on a tracker or a check-in.
    public var bestStreak: Int
    public var milestones: Int
    public var trackers: Int
    /// Every folder record, areas and descriptors.
    public var folders: Int
    /// The folders that are a group's descriptor.
    public var groupNames: Int
    public var challengesCreated: Int
    public var challengesJoined: Int
    public var dashboards: Int
    public var follows: Int
    public var likes: Int
    public var referrals: Int
    /// The days with something logged by hand in time, and their XP.
    public var handDays: Int
    public var handXp: Int
    /// The days another app added to, and what it added.
    public var autoDays: Int
    public var autoXp: Int
    /// The weeks with `XPWeights.weekDays` days logged.
    public var fullWeeks: Int
    /// The steps that earn: the first three of the day they were ticked.
    public var scoredSteps: Int

    public init(entries: Int = 0, autoEntries: Int = 0, activeDays: Int = 0, bestStreak: Int = 0,
                milestones: Int = 0, trackers: Int = 0, folders: Int = 0, groupNames: Int = 0,
                challengesCreated: Int = 0, challengesJoined: Int = 0, dashboards: Int = 0, follows: Int = 0,
                likes: Int = 0, referrals: Int = 0, handDays: Int = 0, handXp: Int = 0, autoDays: Int = 0,
                autoXp: Int = 0, fullWeeks: Int = 0, scoredSteps: Int = 0) {
        self.entries = entries
        self.autoEntries = autoEntries
        self.activeDays = activeDays
        self.bestStreak = bestStreak
        self.milestones = milestones
        self.trackers = trackers
        self.folders = folders
        self.groupNames = groupNames
        self.challengesCreated = challengesCreated
        self.challengesJoined = challengesJoined
        self.dashboards = dashboards
        self.follows = follows
        self.likes = likes
        self.referrals = referrals
        self.handDays = handDays
        self.handXp = handXp
        self.autoDays = autoDays
        self.autoXp = autoXp
        self.fullWeeks = fullWeeks
        self.scoredSteps = scoredSteps
    }

    /// The count a badge reads.
    public func value(_ stat: LevelStat) -> Int {
        switch stat {
        case .entries: entries
        case .bestStreak: bestStreak
        case .trackers: trackers
        case .milestones: milestones
        case .activeDays: activeDays
        case .challengesJoined: challengesJoined
        case .follows: follows
        case .dashboards: dashboards
        case .referrals: referrals
        }
    }
}

/// The counts a badge can ask for.
public enum LevelStat: String, Sendable {
    case entries, bestStreak, trackers, milestones, activeDays, challengesJoined, follows, dashboards, referrals
}

/// One of `BADGES`. The JS's `test` closures are all "a count at least n".
public struct Badge: Sendable, Hashable, Identifiable {
    public let id: String
    public let icon: String
    public let name: String
    public let desc: String
    public let stat: LevelStat
    public let atLeast: Int

    init(_ id: String, _ icon: String, _ name: String, _ desc: String, _ stat: LevelStat, _ atLeast: Int) {
        self.id = id
        self.icon = icon
        self.name = name
        self.desc = desc
        self.stat = stat
        self.atLeast = atLeast
    }

    public func test(_ stats: LevelStats) -> Bool { stats.value(stat) >= atLeast }
}

/// One line of how the XP was earned.
public struct XPSource: Sendable, Hashable {
    /// The weight's name in the JS's `XP`, `auto` or `groupFolder`.
    public var key: String
    public var label: String
    /// How many earned.
    public var count: Int
    public var xp: Int
    /// What one is worth, where they are all worth the same.
    public var each: Int?
    /// How many there are, where only `count` of them earn.
    public var of: Int?

    public init(key: String, label: String, count: Int, xp: Int, each: Int? = nil, of: Int? = nil) {
        self.key = key
        self.label = label
        self.count = count
        self.xp = xp
        self.each = each
        self.of = of
    }
}

/// The slice of the store `deriveLeveling` reads.
public struct LevelingInput: Sendable {
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The folder records themselves (never an area's private part), so a
    /// group's descriptor can be told from an area.
    public var folders: [FolderRef]
    public var challenges: Int
    public var participations: Int
    public var dashboards: Int
    public var follows: Int
    public var likes: Int
    /// The AppView's count, 0 offline.
    public var referrals: Int
    /// The check-ins as they are set up, and every occurrence of one.
    public var checkins: CheckinsValue?
    public var occurrences: [OccurrenceRecord]
    /// How many of `challenges` and `participations` are in a space.
    public var spaceChallenges: Int
    public var spaceParticipations: Int

    public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], folders: [FolderRef] = [],
                challenges: Int = 0, participations: Int = 0, dashboards: Int = 0, follows: Int = 0, likes: Int = 0,
                referrals: Int = 0, checkins: CheckinsValue? = nil, occurrences: [OccurrenceRecord] = [],
                spaceChallenges: Int = 0, spaceParticipations: Int = 0) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.folders = folders
        self.challenges = challenges
        self.participations = participations
        self.dashboards = dashboards
        self.follows = follows
        self.likes = likes
        self.referrals = referrals
        self.checkins = checkins
        self.occurrences = occurrences
        self.spaceChallenges = spaceChallenges
        self.spaceParticipations = spaceParticipations
    }

    /// `publicState`: without what is kept in a space, which no server sees;
    /// nil when there is nothing in one.
    fileprivate var outsideSpaces: LevelingInput? {
        func isOut(_ uri: String) -> Bool { !SpaceURI.isSpace(uri) }
        var out = self
        out.trackers = trackers.filter { isOut($0.uri) }
        out.entriesByTracker = entriesByTracker.filter { isOut($0.key) }
        out.folders = folders.filter { isOut($0.uri) }
        out.challenges = max(0, challenges - spaceChallenges)
        out.participations = max(0, participations - spaceParticipations)
        let isSame = out.trackers.count == trackers.count && out.entriesByTracker.count == entriesByTracker.count
            && out.folders.count == folders.count && out.challenges == challenges && out.participations == participations
        return isSame ? nil : out
    }
}

/// `deriveLeveling`'s answer, or `levelingFromXp`'s: then `stats` is nil and
/// the sources and badges are empty.
public struct LevelingSummary: Sendable, Hashable {
    public var stats: LevelStats?
    public var xp: Int
    /// The part of `xp` that public records earned: all of it, but for what
    /// is kept in a space.
    public var publicXp: Int
    public var sources: [XPSource]
    public var level: Int
    public var progress: LevelProgress
    public var title: String
    public var earnedIds: [String]
    public var earnedBadges: [Badge]

    /// What private spaces earned: it counts for you alone.
    public var privateXp: Int { max(0, xp - publicXp) }
    /// The level other people see, or will once the index has caught up.
    public var publicLevel: Int { LevelCurve.level(forXp: publicXp) }
}

// MARK: Leveling

public struct Leveling: Sendable {
    /// Reads the streaks' days.
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `BADGES`, in order.
    public static let badges: [Badge] = [
        Badge("firstSteps", "🌱", "First Steps", "Log your first entry", .entries, 1),
        Badge("onFire", "🔥", "On Fire", "Reach a 7-day streak", .bestStreak, 7),
        Badge("unstoppable", "⚡", "Unstoppable", "Reach a 30-day streak", .bestStreak, 30),
        Badge("centurion", "💯", "Centurion", "Log 100 entries", .entries, 100),
        Badge("collector", "🗂️", "Collector", "Keep 5 trackers", .trackers, 5),
        Badge("finisher", "🏁", "Finisher", "Complete a project milestone", .milestones, 1),
        Badge("dedicated", "📅", "Dedicated", "Be active on 30 days", .activeDays, 30),
        Badge("competitor", "🏆", "Competitor", "Join a challenge", .challengesJoined, 1),
        Badge("connected", "🤝", "Connected", "Follow 5 people", .follows, 5),
        Badge("analyst", "📊", "Analyst", "Build a dashboard", .dashboards, 1),
        Badge("recruiter", "🎟️", "Recruiter", "Refer your first friend", .referrals, 1),
        Badge("evangelist", "📣", "Evangelist", "Refer 3 people", .referrals, 3),
        Badge("ambassador", "🌟", "Ambassador", "Refer 10 people", .referrals, 10),
    ]

    /// `BADGES_BY_ID`.
    public static let badgesById = Dictionary(uniqueKeysWithValues: badges.map { ($0.id, $0) })

    /// What each tracker's entries last came to. One that follows an account
    /// keeps it from one reading to the next: a change reads the trackers it
    /// changed.
    public final class Memory {
        fileprivate struct Context: Equatable { var day: String, zone: TimeZone }
        fileprivate struct Checkins { var context: Context, value: CheckinsValue?, records: [OccurrenceRecord], longest: Int }
        fileprivate var logged = TrackerMemory<Context, Logged>()
        fileprivate var streaks = TrackerMemory<Context, Int?>()
        fileprivate var checkins: Checkins?

        public init() {}
    }

    /// One tracker's entries, counted.
    fileprivate struct Logged {
        var days = SeenKeys()
        var entries = 0
        var autoEntries = 0
        /// The days it scores on, as days since 1970, and whether anything
        /// that day was by hand.
        var scored: [Int: Bool] = [:]
    }

    /// `deriveStats(state)`: the records rolled up into counts, streaks read
    /// up to `now`. Backfilled entries count for nothing, not even an active day.
    public func deriveStats(_ s: LevelingInput, now: Date, memory: Memory = Memory()) -> LevelStats {
        // A streak is read at its day, never at the time of day.
        let context = Memory.Context(day: cal.dayKey(now), zone: cal.timeZone)
        memory.logged.begin(context, count: s.entriesByTracker.count)
        memory.streaks.begin(context, count: s.trackers.count)
        var stats = counts(s, memory: memory)
        let streaks = s.trackers.compactMap { t in
            let list = s.entriesByTracker[t.uri] ?? []
            return memory.streaks.value(t.uri, t, list) { streak(t, list, now: now) }
        }
        stats.bestStreak = max(streaks.max() ?? 0, checkinsStreak(s, context, memory: memory))
        return stats
    }

    /// Everything but the streaks: all that XP reads.
    private func counts(_ s: LevelingInput, memory: Memory) -> LevelStats {
        let byUri = Dictionary(s.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        var days = SeenKeys()
        var entries = 0, autoEntries = 0
        var scored: [Int: (hand: Int, all: Int)] = [:]
        for (uri, list) in s.entriesByTracker {
            let tracker = byUri[uri]
            let one = memory.logged.value(uri, tracker, list) { logged(list, manyPerDay: tracker?.substrate?.usesTidRkey ?? false) }
            days.formUnion(one.days)
            entries += one.entries
            autoEntries += one.autoEntries
            for (day, byHand) in one.scored { // however many rows, its tracker counts once
                scored[day, default: (0, 0)].all += 1
                if byHand { scored[day]!.hand += 1 }
            }
        }
        var stepDays: [String: Int] = [:]
        for day in s.trackers.flatMap(Self.stepsDone) { stepDays[day, default: 0] += 1 }
        var stats = LevelStats(
            entries: entries, autoEntries: autoEntries, activeDays: days.count,
            milestones: stepDays.values.reduce(0, +),
            trackers: s.trackers.count, folders: s.folders.count,
            groupNames: s.folders.filter(TrackerList.isSpaceDescriptor).count,
            challengesCreated: s.challenges, challengesJoined: s.participations, dashboards: s.dashboards,
            follows: s.follows, likes: s.likes, referrals: max(0, s.referrals))
        stats.scoredSteps = stepDays.values.reduce(0) { $0 + min($1, XPWeights.Cap.milestone) }
        Self.score(scored, into: &stats)
        return stats
    }

    /// `scoredDays`: what the days logged come to, and the full weeks.
    private static func score(_ days: [Int: (hand: Int, all: Int)], into stats: inout LevelStats) {
        var weeks: [Int: Int] = [:]
        for (day, n) in days {
            let byHand = XPWeights.day(byHand: n.hand, of: n.hand)
            if n.hand > 0 { stats.handDays += 1 }
            stats.handXp += byHand
            if n.all > n.hand { stats.autoDays += 1 }
            stats.autoXp += XPWeights.day(byHand: n.hand, of: n.all) - byHand
            weeks[CheckinModel.monday(of: day), default: 0] += 1
        }
        stats.fullWeeks = weeks.values.count { $0 >= XPWeights.weekDays }
    }

    /// `scoredDay`: the day an entry earns for, as days since 1970; nil with no
    /// day, or written too long after it. By its own `createdAt` in UTC, as the
    /// SQL has it; a day ahead of that is only somebody's time zone.
    private func scoredDay(_ value: JSONObject) -> Int? {
        guard let day = CheckinModel.number(ofDay: value["date"]?.stringValue) else { return nil }
        guard let written = JSDate.parseMs(value["createdAt"]?.stringValue, cal: cal) else { return day }
        let late = JSEpoch.floorDiv(Int(written), JSEpoch.msPerDay) - day
        return late >= -1 && late <= XPWeights.lateDays ? day : nil
    }

    /// Many rows a day are one for the badges' counts, by hand and automatic
    /// apart. A number has one a day anyway, and a deleted tracker's entries
    /// count as a number's.
    private func logged(_ list: [EntryRef], manyPerDay: Bool) -> Logged {
        var out = Logged(), seenManual = SeenKeys(), seenAuto = SeenKeys()
        for e in list where !jsTruthy(e.value["backfill"]) {
            let date = e.value["date"].flatMap { jsTruthy($0) ? $0 : nil }
            if let date { _ = out.days.insert(date) }
            let auto = jsTruthy(e.value["auto"])
            if let day = scoredDay(e.value) { out.scored[day] = out.scored[day] == true || !auto }
            let key = date ?? .string(e.rkey)
            if auto {
                if !manyPerDay || seenAuto.insert(key) { out.autoEntries += 1 }
            } else {
                if !manyPerDay || seenManual.insert(key) { out.entries += 1 }
            }
        }
        return out
    }

    /// `trackerStreak`: the longest streak a tracker with a streak goal has
    /// had, read as `deriveStreak` reads it (a number's own values, any
    /// other's rows or sessions a day); nil with no such goal.
    private func streak(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> Int? {
        guard t.value["goal"]?.objectValue?["type"] == .string("streak") else { return nil }
        let series = t.substrate == .number ? entries.map(\.dayValue) : Analytics.dailyItemCounts(entries)
        return Metrics(cal: cal).longestStreak(series, period: Metrics.habitPeriod(t), target: Metrics.habitTarget(t),
                                               now: now)
    }

    /// `checkinsStreak`: the longest a check-in has had, by its own rules
    /// (rest days, pauses: `CheckinModel.streak`). One since removed left its
    /// occurrences behind, and they are read as a daily check-in's, its
    /// schedule being gone. Only a check-in changes the answer, so the last
    /// one is kept.
    private func checkinsStreak(_ s: LevelingInput, _ context: Memory.Context, memory: Memory) -> Int {
        guard !s.occurrences.isEmpty else { return 0 }
        if let last = memory.checkins, last.context == context, last.value == s.checkins, last.records == s.occurrences { return last.longest }
        let list = (s.checkins?.checkins ?? []).filter { $0.id != nil }
        let kept = Set(list.compactMap(\.id))
        let gone = Set(s.occurrences.compactMap { $0.value["checkin"]?.stringValue }).subtracting(kept)
        let model = CheckinModel(cal: cal)
        let opts = CheckinOptions(pausedUntil: s.checkins?.pausedUntil, pauses: s.checkins?.pauses)
        let longest = (list + gone.sorted().map { CheckinDef(raw: ["id": .string($0), "schedule": ["kind": "times"]]) })
            .map { model.streak($0, records: s.occurrences, today: context.day, opts: opts).longest }.max() ?? 0
        memory.checkins = Memory.Checkins(context: context, value: s.checkins, records: s.occurrences, longest: longest)
        return longest
    }

    /// The day each of a project's steps was ticked by hand, "" for one that
    /// doesn't say. A linked step (`trackerUri`) earns nothing, as the SQL has
    /// it.
    private static func stepsDone(_ t: TrackerRef) -> [String] {
        guard t.substrate == .project, case .array(let steps)? = t.value["milestones"] else { return [] }
        return steps.compactMap(\.objectValue).filter { $0["done"] == .bool(true) && !jsTruthy($0["trackerUri"]) }
            .map { String(($0["doneAt"]?.stringValue ?? "").prefix(10)) }
    }

    /// `computeXp(stats)`: the total, and what earned it in the JS's order,
    /// only what counts for something. The folder records are cut in two at
    /// the same weight: the areas, and the groups you named. They share one
    /// cap, the areas first.
    public static func computeXp(_ s: LevelStats) -> (total: Int, sources: [XPSource]) {
        let groupNames = max(0, min(s.folders, s.groupNames))
        let steps = min(s.milestones, s.scoredSteps)
        func some(_ key: String, _ label: String, _ all: Int, _ weight: Int, _ cap: Int = .max) -> XPSource {
            let count = min(all, cap)
            return XPSource(key: key, label: label, count: count, xp: scored(count, weight), each: weight, of: all > count ? all : nil)
        }
        let areas = some("folder", "Areas", max(0, s.folders - groupNames), XPWeights.folder, XPWeights.Cap.folder)
        let sources = [
            XPSource(key: "day", label: "Days logged", count: s.handDays, xp: s.handXp),
            XPSource(key: "auto", label: "Auto-tracked", count: s.autoDays, xp: s.autoXp),
            some("week", "Full weeks", s.fullWeeks, XPWeights.week),
            some("milestone", "Milestones", s.milestones, XPWeights.milestone, steps),
            some("tracker", "Trackers", s.trackers, XPWeights.tracker, XPWeights.Cap.tracker),
            areas,
            some("groupFolder", "Groups you named", groupNames, XPWeights.folder, XPWeights.Cap.folder - areas.count),
            some("challengeCreated", "Challenges started", s.challengesCreated, XPWeights.challengeCreated, XPWeights.Cap.challengeCreated),
            some("challengeJoined", "Challenges joined", s.challengesJoined, XPWeights.challengeJoined, XPWeights.Cap.challengeJoined),
            some("follow", "Following", s.follows, XPWeights.follow, XPWeights.Cap.follow),
            some("like", "Likes given", s.likes, XPWeights.like, XPWeights.Cap.like),
            some("referral", "Referrals", s.referrals, XPWeights.referral),
        ].filter { $0.count > 0 }
        let total = sources.reduce(0) { sum, s in
            let (next, overflow) = sum.addingReportingOverflow(s.xp)
            return overflow ? .max : next
        }
        return (total, sources)
    }

    /// `levelingFromXp(xp)`: the summary when only the total is known (someone
    /// else's).
    public static func fromXp(_ xp: Int) -> LevelingSummary {
        let progress = LevelCurve.progress(xp)
        return LevelingSummary(stats: nil, xp: progress.xp, publicXp: progress.xp, sources: [], level: progress.level, progress: progress,
                               title: LevelCurve.title(forLevel: progress.level), earnedIds: [], earnedBadges: [])
    }

    /// `deriveLeveling(state)`: everything a screen reads of a person's
    /// progress, from their own records.
    public func derive(_ s: LevelingInput, now: Date, memory: Memory = Memory()) -> LevelingSummary {
        let stats = deriveStats(s, now: now, memory: memory)
        let (xp, sources) = Self.computeXp(stats)
        let earned = Self.badges.filter { $0.test(stats) }
        var summary = Self.fromXp(xp)
        summary.stats = stats
        if let outside = s.outsideSpaces { summary.publicXp = Self.computeXp(counts(outside, memory: memory)).total }
        summary.sources = sources
        summary.earnedIds = earned.map(\.id)
        summary.earnedBadges = earned
        return summary
    }

    /// `ownLeveling(local, remoteXp)`: your own total, from this device's
    /// count and the AppView's figure for you (nil for none). The AppView is
    /// always a moment behind a log just made, and never sees a private space,
    /// so its figure counts only where it is the higher of the two public
    /// ones: it also has what this device hasn't loaded. What a private space
    /// earned goes on top. The breakdown and the badges stay this device's.
    public static func own(_ local: LevelingSummary, remote: Int?) -> LevelingSummary {
        var own = local
        own.publicXp = max(remote ?? 0, local.publicXp)
        let (xp, overflow) = own.publicXp.addingReportingOverflow(local.privateXp)
        let total = fromXp(overflow ? .max : xp)
        (own.xp, own.level, own.progress, own.title) = (total.xp, total.level, total.progress, total.title)
        return own
    }
}

/// A JS `Set` of days and rkeys: text is one with text spelled the same code
/// unit by code unit, `5` and `"5"` are two, and an object is never one with
/// another.
private struct SeenKeys {
    private enum Key: Hashable { case text(CodeUnits), other(String) }

    private var seen: Set<Key> = []
    private var objects = 0
    var count: Int { seen.count + objects }

    /// Whether it is new here.
    mutating func insert(_ value: JSONValue) -> Bool {
        switch value {
        case .string(let text): return seen.insert(.text(CodeUnits(text))).inserted
        case .array, .object:
            objects += 1
            return true
        default: return seen.insert(.other(jsString(value))).inserted
        }
    }

    mutating func formUnion(_ other: SeenKeys) {
        seen.formUnion(other.seen)
        objects += other.objects
    }
}
