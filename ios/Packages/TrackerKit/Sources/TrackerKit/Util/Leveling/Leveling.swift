// `src/utils/leveling.js` (docs/ios/port/04-utils-core.md §2.14, §3.7): XP is
// derived from the person's own records, never stored, so it comes out the same
// on any device and offline. Streaks and dashboards earn badges only. What was
// reached (goals, projects, checkpoints) is read from the trackers, which say
// so themselves (`Reached`).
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

/// `XP` and `XP_CAPS`: what each thing scores, and how many of it do (D-46,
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
    /// A goal reached, one that builds over time (`Reached`).
    public static let goal = 100
    /// A project finished.
    public static let project = 100
    /// A goal's checkpoint reached.
    public static let checkpoint = 25

    /// `WEEK_DAYS`.
    public static let weekDays = 4
    /// `LATE_DAYS`: a log written more than this many days after its day earns
    /// nothing.
    public static let lateDays = 7

    /// How many of each count. A project's steps: this many a day. What was
    /// reached (goals, projects and checkpoints together): the best one a month
    /// on each tracker, and this many a month in all, so a goal set to 1 on
    /// tracker after tracker can't be farmed.
    public enum Cap {
        public static let milestone = 3, reached = 3, tracker = 5, folder = 5, challengeCreated = 5, challengeJoined = 10, follow = 20, like = 100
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
    /// The longest streak ever kept, on a tracker or a check-in, in days.
    public var bestStreak: Int
    /// The longest one going now.
    public var streakNow: Int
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
    /// The most days logged within a month of coming back, after two weeks away.
    public var comebackDays: Int
    /// The days with a workout, and with something written in a journal.
    public var workoutDays: Int
    public var journalDays: Int
    /// Whole hours on the clock.
    public var clockHours: Int
    /// What the Books and Films trackers counted.
    public var books: Int
    public var films: Int
    /// What the trackers say they reached.
    public var goalsReached: Int
    public var projectsFinished: Int
    public var checkpointsReached: Int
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
    /// What was reached and earns: the month's best few.
    public var scoredGoals: Int
    public var scoredProjects: Int
    public var scoredCheckpoints: Int

    public init(entries: Int = 0, autoEntries: Int = 0, activeDays: Int = 0, bestStreak: Int = 0, streakNow: Int = 0,
                milestones: Int = 0, trackers: Int = 0, folders: Int = 0, groupNames: Int = 0,
                challengesCreated: Int = 0, challengesJoined: Int = 0, dashboards: Int = 0, follows: Int = 0,
                likes: Int = 0, referrals: Int = 0, comebackDays: Int = 0, workoutDays: Int = 0, journalDays: Int = 0,
                clockHours: Int = 0, books: Int = 0, films: Int = 0, goalsReached: Int = 0, projectsFinished: Int = 0,
                checkpointsReached: Int = 0, handDays: Int = 0, handXp: Int = 0, autoDays: Int = 0,
                autoXp: Int = 0, fullWeeks: Int = 0, scoredSteps: Int = 0, scoredGoals: Int = 0, scoredProjects: Int = 0,
                scoredCheckpoints: Int = 0) {
        self.entries = entries
        self.autoEntries = autoEntries
        self.activeDays = activeDays
        self.bestStreak = bestStreak
        self.streakNow = streakNow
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
        self.comebackDays = comebackDays
        self.workoutDays = workoutDays
        self.journalDays = journalDays
        self.clockHours = clockHours
        self.books = books
        self.films = films
        self.goalsReached = goalsReached
        self.projectsFinished = projectsFinished
        self.checkpointsReached = checkpointsReached
        self.handDays = handDays
        self.handXp = handXp
        self.autoDays = autoDays
        self.autoXp = autoXp
        self.fullWeeks = fullWeeks
        self.scoredSteps = scoredSteps
        self.scoredGoals = scoredGoals
        self.scoredProjects = scoredProjects
        self.scoredCheckpoints = scoredCheckpoints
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
        case .comebackDays: comebackDays
        case .workoutDays: workoutDays
        case .journalDays: journalDays
        case .clockHours: clockHours
        case .books: books
        case .films: films
        case .goalsReached: goalsReached
        case .projectsFinished: projectsFinished
        }
    }
}

/// The counts a badge can ask for.
public enum LevelStat: String, Sendable {
    case entries, bestStreak, trackers, milestones, activeDays, challengesJoined, follows, dashboards, referrals
    case comebackDays, workoutDays, journalDays, clockHours, books, films, goalsReached, projectsFinished
}

/// One of `BADGES`. The JS's `test` closures are all "a count at least n". One
/// of a family (the same thing at 7, 30, 100 and 365 days) stands for the ones
/// before it: a screen shows the furthest earned and the next to earn
/// (`YouSettings.badgeGallery`).
public struct Badge: Sendable, Hashable, Identifiable {
    public let id: String
    public let icon: String
    public let name: String
    public let desc: String
    public let stat: LevelStat
    public let atLeast: Int
    public let family: String?

    init(_ id: String, _ icon: String, _ name: String, _ desc: String, _ stat: LevelStat, _ atLeast: Int, _ family: String? = nil) {
        self.id = id
        self.icon = icon
        self.name = name
        self.desc = desc
        self.stat = stat
        self.atLeast = atLeast
        self.family = family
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
        Badge("onFire", "🔥", "On Fire", "Reach a 7-day streak", .bestStreak, 7, "streak"),
        Badge("unstoppable", "⚡", "A Month Straight", "Reach a 30-day streak", .bestStreak, 30, "streak"),
        Badge("streak100", "🔥", "100 Days Straight", "Reach a 100-day streak", .bestStreak, 100, "streak"),
        Badge("streak365", "🔥", "A Year Straight", "Reach a 365-day streak", .bestStreak, 365, "streak"),
        Badge("centurion", "💯", "Centurion", "Log 100 entries", .entries, 100),
        Badge("collector", "🗂️", "Collector", "Keep 5 trackers", .trackers, 5),
        Badge("finisher", "🏁", "Finisher", "Complete a project milestone", .milestones, 1, "project"),
        Badge("project1", "🏁", "All Done", "Finish a project", .projectsFinished, 1, "project"),
        Badge("days10", "📅", "10 Days In", "Be active on 10 days", .activeDays, 10, "days"),
        Badge("dedicated", "📅", "30 Days In", "Be active on 30 days", .activeDays, 30, "days"),
        Badge("days100", "📅", "100 Days In", "Be active on 100 days", .activeDays, 100, "days"),
        Badge("days200", "📅", "200 Days In", "Be active on 200 days", .activeDays, 200, "days"),
        Badge("days365", "📅", "365 Days In", "Be active on 365 days", .activeDays, 365, "days"),
        Badge("comeback", "👋", "Back At It", "Log on 7 days in a month after 2 weeks away", .comebackDays, 7),
        Badge("goal1", "🎯", "First Goal", "Reach a goal", .goalsReached, 1, "goals"),
        Badge("goal5", "🎯", "Five Goals", "Reach 5 goals", .goalsReached, 5, "goals"),
        Badge("workouts10", "👟", "10 Workouts", "Work out on 10 days", .workoutDays, 10, "workouts"),
        Badge("workouts50", "👟", "50 Workouts", "Work out on 50 days", .workoutDays, 50, "workouts"),
        Badge("workouts150", "👟", "150 Workouts", "Work out on 150 days", .workoutDays, 150, "workouts"),
        Badge("journal10", "📓", "10 Pages", "Write in a journal on 10 days", .journalDays, 10, "journal"),
        Badge("journal50", "📓", "50 Pages", "Write in a journal on 50 days", .journalDays, 50, "journal"),
        Badge("journal150", "📓", "150 Pages", "Write in a journal on 150 days", .journalDays, 150, "journal"),
        Badge("hours10", "⏱️", "10 Hours", "Track 10 hours", .clockHours, 10, "hours"),
        Badge("hours100", "⏱️", "100 Hours", "Track 100 hours", .clockHours, 100, "hours"),
        Badge("hours500", "⏱️", "500 Hours", "Track 500 hours", .clockHours, 500, "hours"),
        Badge("books1", "📚", "First Book", "Finish a book", .books, 1, "books"),
        Badge("books12", "📚", "12 Books", "Finish 12 books", .books, 12, "books"),
        Badge("books24", "📚", "24 Books", "Finish 24 books", .books, 24, "books"),
        Badge("films1", "🎬", "First Film", "Log a film", .films, 1, "films"),
        Badge("films12", "🎬", "12 Films", "Log 12 films", .films, 12, "films"),
        Badge("films24", "🎬", "24 Films", "Log 24 films", .films, 24, "films"),
        Badge("competitor", "🏆", "Competitor", "Join a challenge", .challengesJoined, 1),
        Badge("connected", "🤝", "Connected", "Follow 5 people", .follows, 5),
        Badge("analyst", "📊", "Analyst", "Build a dashboard", .dashboards, 1),
        Badge("recruiter", "🎟️", "Recruiter", "Refer your first friend", .referrals, 1, "referrals"),
        Badge("evangelist", "📣", "Evangelist", "Refer 3 people", .referrals, 3, "referrals"),
        Badge("ambassador", "🌟", "Ambassador", "Refer 10 people", .referrals, 10, "referrals"),
    ]

    /// `BADGES_BY_ID`.
    public static let badgesById = Dictionary(uniqueKeysWithValues: badges.map { ($0.id, $0) })

    /// What each tracker's entries last came to. One that follows an account
    /// keeps it from one reading to the next: a change reads the trackers it
    /// changed.
    public final class Memory {
        fileprivate struct Context: Equatable { var day: String, zone: TimeZone }
        fileprivate struct Checkins { var context: Context, value: CheckinsValue?, records: [OccurrenceRecord], kept: Kept }
        fileprivate var logged = TrackerMemory<Context, Logged>()
        fileprivate var streaks = TrackerMemory<Context, Kept?>()
        fileprivate var checkins: Checkins?

        public init() {}
    }

    /// A streak in days: the longest there has been, and the one going now.
    fileprivate struct Kept {
        var best = 0, current = 0

        mutating func add(_ other: Kept) {
            best = max(best, other.best)
            current = max(current, other.current)
        }
    }

    /// One tracker's entries, counted.
    fileprivate struct Logged {
        var days = SeenKeys()
        /// The same as days since 1970, those that name one.
        var dayNumbers: Set<Int> = []
        /// What the days were, where a badge asks.
        var isWorkout = false, isJournal = false
        var clockSeconds = 0.0
        var library: LibraryID?
        var libraryCount = 0.0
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
        var kept = checkinsStreak(s, context, memory: memory)
        for t in s.trackers {
            let list = s.entriesByTracker[t.uri] ?? []
            if let one = memory.streaks.value(t.uri, t, list, { streak(t, list, now: now) }) { kept.add(one) }
        }
        stats.bestStreak = kept.best
        stats.streakNow = kept.current
        return stats
    }

    /// Everything but the streaks: all that XP reads.
    private func counts(_ s: LevelingInput, memory: Memory) -> LevelStats {
        let byUri = Dictionary(s.trackers.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        var days = SeenKeys(), workoutDays = SeenKeys(), journalDays = SeenKeys(), dayNumbers: Set<Int> = []
        var entries = 0, autoEntries = 0
        var clockSeconds = 0.0, library: [LibraryID: Double] = [:]
        var scored: [Int: (hand: Int, all: Int)] = [:]
        for (uri, list) in s.entriesByTracker {
            let tracker = byUri[uri]
            let one = memory.logged.value(uri, tracker, list) { logged(list, of: tracker) }
            days.formUnion(one.days)
            dayNumbers.formUnion(one.dayNumbers)
            if one.isWorkout { workoutDays.formUnion(one.days) }
            if one.isJournal { journalDays.formUnion(one.days) }
            clockSeconds += one.clockSeconds
            if let shelf = one.library { library[shelf, default: 0] += one.libraryCount }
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
            follows: s.follows, likes: s.likes, referrals: max(0, s.referrals),
            comebackDays: Self.comebackDays(dayNumbers), workoutDays: workoutDays.count, journalDays: journalDays.count,
            clockHours: Self.whole(clockSeconds / 3600), books: Self.whole(library[.books] ?? 0), films: Self.whole(library[.films] ?? 0))
        stats.scoredSteps = stepDays.values.reduce(0) { $0 + min($1, XPWeights.Cap.milestone) }
        Self.score(scored, into: &stats)
        Self.countReached(s.trackers, into: &stats)
        return stats
    }

    private static func whole(_ n: Double) -> Int { Int(min(n, 9_007_199_254_740_991).rounded(.down)) }

    /// `comebackDays`: the most days logged within a month of coming back,
    /// after two weeks or more with nothing logged (Back at it).
    private static func comebackDays(_ days: Set<Int>) -> Int {
        let at = days.sorted()
        var best = 0
        for i in at.indices.dropFirst() where at[i] - at[i - 1] > awayDays {
            best = max(best, at[i...].prefix { $0 - at[i] < backWithin }.count)
        }
        return best
    }
    private static let awayDays = 14, backWithin = 30

    /// `reachedCounts`: what the trackers say they reached (`reached`, written
    /// by `Reached`), and which of it earns: the best one a month on each
    /// tracker, then the month's best `XPWeights.Cap.reached`. By the month it
    /// was written down, in UTC, as the SQL has it.
    private static func countReached(_ trackers: [TrackerRef], into stats: inout LevelStats) {
        // The ones worth most first.
        let ranks: [CompletionKind] = [.goal, .project, .checkpoint]
        var all = [0, 0, 0], scored = [0, 0, 0]
        var months: [String: [Int]] = [:]
        for t in trackers {
            var best: [String: Int] = [:]
            for r in Reached.of(t) {
                guard let kind = r["kind"]?.stringValue, let rank = ranks.firstIndex(where: { $0.rawValue == kind }) else { continue }
                all[rank] += 1
                let month = String((r["at"]?.stringValue ?? "").prefix(7))
                best[month] = min(best[month] ?? rank, rank)
            }
            for (month, rank) in best { months[month, default: []].append(rank) }
        }
        for ranks in months.values { for rank in ranks.sorted().prefix(XPWeights.Cap.reached) { scored[rank] += 1 } }
        (stats.goalsReached, stats.projectsFinished, stats.checkpointsReached) = (all[0], all[1], all[2])
        (stats.scoredGoals, stats.scoredProjects, stats.scoredCheckpoints) = (scored[0], scored[1], scored[2])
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
    static func scoredDay(_ value: JSONObject, cal: JSCalendar) -> Int? {
        guard let day = CheckinModel.number(ofDay: value["date"]?.stringValue) else { return nil }
        guard let written = JSDate.parseMs(value["createdAt"]?.stringValue, cal: cal) else { return day }
        let late = JSEpoch.floorDiv(Int(written), JSEpoch.msPerDay) - day
        return late >= -1 && late <= XPWeights.lateDays ? day : nil
    }

    /// Many rows a day are one for the badges' counts, by hand and automatic
    /// apart. A number has one a day anyway, and a deleted tracker's entries
    /// count as a number's.
    private func logged(_ list: [EntryRef], of t: TrackerRef?) -> Logged {
        let manyPerDay = t?.substrate?.usesTidRkey ?? false
        var out = Logged(), seenManual = SeenKeys(), seenAuto = SeenKeys()
        out.isWorkout = Workout.isWorkout(t)
        // A journal is written in; a list you pick from is not.
        out.isJournal = t?.substrate == .list && t?.inputMethod != .choice
        out.library = Library.libraryOf(t)
        func figure(_ e: EntryRef) -> Double {
            let n = jsNumber(e.value["value"])
            return n.isFinite ? max(0, n) : 0
        }
        for e in list where !jsTruthy(e.value["backfill"]) {
            let date = e.value["date"].flatMap { jsTruthy($0) ? $0 : nil }
            if let date {
                _ = out.days.insert(date)
                if let day = CheckinModel.number(ofDay: date.stringValue) { out.dayNumbers.insert(day) }
            }
            if t?.substrate == .time { out.clockSeconds += figure(e) }
            if out.library != nil { out.libraryCount += figure(e) }
            let auto = jsTruthy(e.value["auto"])
            if let day = Self.scoredDay(e.value, cal: cal) { out.scored[day] = out.scored[day] == true || !auto }
            let key = date ?? .string(e.rkey)
            if auto {
                if !manyPerDay || seenAuto.insert(key) { out.autoEntries += 1 }
            } else {
                if !manyPerDay || seenManual.insert(key) { out.entries += 1 }
            }
        }
        return out
    }

    /// `inDays`: a weekly streak's weeks are seven days each and a monthly
    /// one's months thirty, from the second on (one alone is no streak yet).
    private static func inDays(_ n: Int, _ period: String) -> Int {
        n > 1 ? n * (period == "weekly" ? 7 : period == "monthly" ? 30 : 1) : n
    }

    /// `trackerStreak`: the streaks of a tracker with a streak goal, read as
    /// `deriveStreak` reads them (a number's own values, any other's rows or
    /// sessions a day); nil with no such goal. An archived one has none going.
    private func streak(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> Kept? {
        guard t.value["goal"]?.objectValue?["type"] == .string("streak") else { return nil }
        let series = t.substrate == .number ? entries.map(\.dayValue) : Analytics.dailyItemCounts(entries)
        let metrics = Metrics(cal: cal), period = Metrics.habitPeriod(t), target = Metrics.habitTarget(t)
        var kept = Kept(best: Self.inDays(metrics.longestStreak(series, period: period, target: target, now: now), period))
        if !jsTruthy(t.value["archivedAt"]) {
            kept.current = Self.inDays(metrics.habitStreak(series, period: period, target: target, now: now), period)
        }
        return kept
    }

    /// `checkinsStreak`: the streaks of the check-ins, by their own rules (rest
    /// days, pauses: `CheckinModel.streak`). One since removed left its
    /// occurrences behind, and they are read as a daily check-in's, its
    /// schedule being gone. Only a check-in changes the answer, so the last
    /// one is kept.
    private func checkinsStreak(_ s: LevelingInput, _ context: Memory.Context, memory: Memory) -> Kept {
        guard !s.occurrences.isEmpty else { return Kept() }
        if let last = memory.checkins, last.context == context, last.value == s.checkins, last.records == s.occurrences { return last.kept }
        let list = (s.checkins?.checkins ?? []).filter { $0.id != nil }
        let ids = Set(list.compactMap(\.id))
        let gone = Set(s.occurrences.compactMap { $0.value["checkin"]?.stringValue }).subtracting(ids)
        let model = CheckinModel(cal: cal)
        let opts = CheckinOptions(pausedUntil: s.checkins?.pausedUntil, pauses: s.checkins?.pauses)
        func streak(_ c: CheckinDef, isGone: Bool) -> Kept {
            let read = model.streak(c, records: s.occurrences, today: context.day, opts: opts)
            let period = read.unit == .week ? "weekly" : "daily"
            return Kept(best: Self.inDays(read.longest, period), current: isGone ? 0 : Self.inDays(read.length, period))
        }
        var kept = Kept()
        for c in list { kept.add(streak(c, isGone: false)) }
        for id in gone.sorted() { kept.add(streak(CheckinDef(raw: ["id": .string(id), "schedule": ["kind": "times"]]), isGone: true)) }
        memory.checkins = Memory.Checkins(context: context, value: s.checkins, records: s.occurrences, kept: kept)
        return kept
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
            some("goal", "Goals reached", s.goalsReached, XPWeights.goal, s.scoredGoals),
            some("project", "Projects finished", s.projectsFinished, XPWeights.project, s.scoredProjects),
            some("checkpoint", "Checkpoints reached", s.checkpointsReached, XPWeights.checkpoint, s.scoredCheckpoints),
            some("tracker", "Trackers", s.trackers, XPWeights.tracker, XPWeights.Cap.tracker),
            areas,
            some("groupFolder", "Circles you named", groupNames, XPWeights.folder, XPWeights.Cap.folder - areas.count),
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

    /// The answers of one occurrence of a check-in.
    public struct CheckinAnswers: Sendable, Hashable {
        /// The trackers it asked, and the entries that answered them.
        public var uris: Set<String>
        public var rkeys: Set<String>
        /// When it began and ended (ISO).
        public var since: String?
        public var until: String?

        public init(uris: Set<String> = [], rkeys: Set<String> = [], since: String? = nil, until: String? = nil) {
            self.uris = uris
            self.rkeys = rkeys
            self.since = since
            self.until = until
        }
    }

    /// `checkinXp(state, …)`: what a check-in earned: your XP with its answers,
    /// less your XP without. An answer logged before it began isn't its own,
    /// what its trackers reached from then on is, and a log made after it ended
    /// changes nothing (the day's first tracker stays the first).
    public func checkinXp(_ s: LevelingInput, _ answers: CheckinAnswers) -> Int {
        let from = JSDate.parseMs(answers.since, cal: cal), to = JSDate.parseMs(answers.until, cal: cal)
        func at(_ value: JSONValue?) -> Double? { JSDate.parseMs(value?.stringValue, cal: cal) }
        func isIts(_ value: JSONValue?) -> Bool {
            guard let from, let at = at(value) else { return true }
            return at >= from
        }
        func isBefore(_ e: EntryRef) -> Bool {
            guard let to, let at = at(e.value["createdAt"]) else { return true }
            return at <= to
        }
        func isAnswer(_ uri: String, _ e: EntryRef) -> Bool {
            answers.uris.contains(uri) && answers.rkeys.contains(e.rkey) && isIts(e.value["createdAt"])
        }
        var with = s, without = s
        for (uri, list) in s.entriesByTracker {
            with.entriesByTracker[uri] = list.filter { isAnswer(uri, $0) || isBefore($0) }
            without.entriesByTracker[uri] = list.filter { !isAnswer(uri, $0) && isBefore($0) }
        }
        if from != nil {
            for (i, t) in s.trackers.enumerated() where answers.uris.contains(t.uri) {
                guard case .array(let list)? = t.value["reached"] else { continue }
                without.trackers[i].value["reached"] = .array(list.filter { !isIts($0.objectValue?["at"]) })
            }
        }
        func xp(_ input: LevelingInput) -> Int { Self.computeXp(counts(input, memory: Memory())).total }
        return max(0, xp(with) - xp(without))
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
