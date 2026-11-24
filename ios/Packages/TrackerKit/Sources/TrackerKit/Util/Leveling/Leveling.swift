import Foundation

// utils/leveling.js (04 §1.13, §2.14): levels, titles and badges. XP is
// DERIVED from the records the account already holds and never stored, so
// it comes out the same on any device, offline.
//
// PARITY. The weights in `XPWeights` are the JS's `XP` table, which the
// AppView's `trackerapp_levels` view mirrors (sql/017, last re-created in
// sql/023). The view is the source of truth for the number when it
// answers; this derivation is the offline answer and must give the same
// one. So the table is here once and nothing else in the app spells a
// weight, and only what the AppView can see is scored: streaks and boards
// feed badges, never XP.
//
// A record is read as the JS reads it: `backfill`, `auto`, a step's `done`
// and `trackerUri` by truthiness, and an entry's `date` as whatever value it
// holds (a day is a member of a JS `Set`: strings by code unit, numbers by
// value). Where the JS throws (a project whose `milestones` is no list, a
// `null` among them), the item is passed over.
//
// XP and its figures are `Int`s here and doubles in JS. They agree up to
// 2^53. Past it the JS rounds and Swift does not, and nothing here traps:
// a product or a sum that an `Int` cannot hold stops at `Int.max`.

/// leveling.js#XP: what each thing earns. The one place a weight is
/// written (see PARITY above).
public enum XPWeights {
    /// A datapoint logged by hand.
    public static let entry = 12
    /// A datapoint a connection made.
    public static let autoEntry = 3
    /// A day with any activity.
    public static let activeDay = 4
    /// A project step ticked by hand.
    public static let milestone = 30
    public static let tracker = 20
    public static let folder = 8
    public static let challengeCreated = 50
    public static let challengeJoined = 30
    public static let follow = 6
    public static let like = 2
    /// Each person brought to the app. Counted by the AppView alone, from
    /// records other people wrote.
    public static let referral = 100
}

/// leveling.js#levelProgress: where a total of XP stands on the curve.
public struct LevelProgress: Sendable, Hashable {
    public var level: Int
    /// The total, never below 0.
    public var xp: Int
    /// The XP the level starts at.
    public var floor: Int
    /// The XP the next level starts at.
    public var ceil: Int
    /// `xp - floor`.
    public var into: Int
    /// `ceil - floor`: what the level costs, 100 times the level.
    public var span: Int
    /// `ceil - xp`.
    public var toNext: Int
    /// `into / span`, 0 up to 1.
    public var pct: Double

    public init(level: Int, xp: Int, floor: Int, ceil: Int, into: Int, span: Int, toNext: Int, pct: Double) {
        self.level = level
        self.xp = xp
        self.floor = floor
        self.ceil = ceil
        self.into = into
        self.span = span
        self.toNext = toNext
        self.pct = pct
    }
}

/// One of `TITLES`: the rank a level has from `minLevel` on.
public struct LevelTitle: Sendable, Hashable {
    public let minLevel: Int
    public let name: String

    public init(minLevel: Int, name: String) {
        self.minLevel = minLevel
        self.name = name
    }
}

/// The level curve, the titles and what a level once unlocked.
///
/// Reaching level L takes `50·L·(L-1)` XP in all: level 1 is 0 XP, and each
/// level costs 100 more than the one before (100, 200, 300, ...).
public enum LevelCurve {
    /// `cumulativeXpForLevel`: the XP level `level` starts at. A level
    /// below 1 reads as 1. `Int.max` for a level so high that an `Int`
    /// cannot hold the answer (past 429 million).
    public static func cumulativeXp(forLevel level: Int) -> Int {
        cumulative(level) ?? .max
    }

    /// `50·L·(L-1)`, or nil when an `Int` cannot hold it.
    private static func cumulative(_ level: Int) -> Int? {
        let l = max(1, level)
        let (pairs, overflow) = l.multipliedReportingOverflow(by: l - 1)
        if overflow { return nil }
        let (total, tooLarge) = pairs.multipliedReportingOverflow(by: 50)
        return tooLarge ? nil : total
    }

    /// `levelForXp`: the level a total of XP is at. Negative XP is level 1.
    public static func level(forXp xp: Int) -> Int {
        let x = max(0, xp)
        // The inverse of 50·L·(L-1) <= x in closed form, then the boundary
        // settled in whole numbers.
        var level = max(1, jsInt(saturating: ((1 + (1 + Double(x) / 12.5).squareRoot()) / 2).rounded(.down)))
        // A level whose start an `Int` cannot hold is past every `x`.
        while let next = cumulative(level + 1), next <= x { level += 1 }
        while level > 1, cumulative(level).map({ $0 > x }) ?? true { level -= 1 }
        return level
    }

    /// `levelProgress`: the level of a total of XP and how far into it the
    /// total is.
    public static func progress(_ xp: Int) -> LevelProgress {
        let x = max(0, xp)
        let level = level(forXp: x)
        let floor = cumulativeXp(forLevel: level)
        let ceil = cumulativeXp(forLevel: level + 1)
        let span = ceil - floor
        let into = x - floor
        return LevelProgress(level: level, xp: x, floor: floor, ceil: ceil, into: into, span: span, toNext: ceil - x,
                             pct: span != 0 ? Double(into) / Double(span) : 0)
    }

    /// `TITLES`, lowest first.
    public static let titles: [LevelTitle] = [
        LevelTitle(minLevel: 1, name: "Sprout"),
        LevelTitle(minLevel: 3, name: "Habitual"),
        LevelTitle(minLevel: 6, name: "Committed"),
        LevelTitle(minLevel: 10, name: "Dedicated"),
        LevelTitle(minLevel: 15, name: "Relentless"),
        LevelTitle(minLevel: 20, name: "Unstoppable"),
        LevelTitle(minLevel: 30, name: "Legendary"),
    ]

    /// `titleForLevel`: the last title whose `minLevel` the level has
    /// reached; the first one for a level below 1.
    public static func title(forLevel level: Int) -> String {
        var title = titles[0]
        for candidate in titles where level >= candidate.minLevel { title = candidate }
        return title.name
    }

    /// `schemesUnlockedBetween`: the schemes that were once a reward at a
    /// level after `from` and up to `to`. Nothing in the app reads it: a
    /// scheme changes nothing visible (`ColorSchemes`).
    public static func schemesUnlocked(from: Int, to: Int) -> [ColorSchemeDef] {
        ColorSchemes.unlockable.filter { scheme in
            guard let level = scheme.unlockLevel else { return false }
            return level > from && level <= to
        }
    }

    /// `titleUnlockedBetween`: the title at `to` when it is not the one at
    /// `from`, else nil.
    public static func titleUnlocked(from: Int, to: Int) -> String? {
        let next = title(forLevel: to)
        return next != title(forLevel: from) ? next : nil
    }

    /// `nextSchemeUnlock`: the scheme with the lowest unlock level above
    /// `level`, or nil. Nothing in the app reads it either.
    public static func nextSchemeUnlock(after level: Int) -> ColorSchemeDef? {
        ColorSchemes.unlockable
            .filter { ($0.unlockLevel ?? 0) > level }
            .stableSorted { ($0.unlockLevel ?? 0) < ($1.unlockLevel ?? 0) }
            .first
    }
}

/// The figure of `LevelStats` a badge is earned on.
public enum LevelStat: String, Sendable, CaseIterable {
    case entries, bestStreak, trackers, milestones, activeDays, challengesJoined, follows, dashboards, referrals
}

/// One of `BADGES`. Every JS test is "a stat has reached a number", so a
/// badge here is that stat and that number, which makes it plain data
/// (`referrals.js#badgeThreshold` probes the JS closure for the number;
/// `atLeast` is it).
public struct Badge: Sendable, Hashable, Identifiable {
    public let id: String
    /// An emoji. Two of them end in U+FE0F, which is kept.
    public let icon: String
    public let name: String
    public let desc: String
    public let stat: LevelStat
    public let atLeast: Int

    public init(id: String, icon: String, name: String, desc: String, stat: LevelStat, atLeast: Int) {
        self.id = id
        self.icon = icon
        self.name = name
        self.desc = desc
        self.stat = stat
        self.atLeast = atLeast
    }

    /// The JS `test`: whether these stats earn the badge.
    public func test(_ s: LevelStats) -> Bool {
        s.value(stat) >= atLeast
    }
}

/// leveling.js#deriveStats: the counts XP and badges are worked out from.
public struct LevelStats: Sendable, Hashable {
    /// Datapoints logged by hand. A time, list, dataset or game tracker
    /// counts one for each day it has any.
    public var entries: Int
    /// Datapoints a connection made, counted the same way.
    public var autoEntries: Int
    /// Distinct days with any entry that is not backfill.
    public var activeDays: Int
    /// Every streak tracker's current run, added up.
    public var streakSum: Int
    /// The longest current run among them. Badges read it; XP does not.
    public var bestStreak: Int
    /// Project steps ticked by hand. A linked step earns nothing.
    public var milestones: Int
    public var trackers: Int
    public var folders: Int
    public var challengesCreated: Int
    public var challengesJoined: Int
    public var dashboards: Int
    public var follows: Int
    public var likes: Int
    /// From the AppView; 0 without it.
    public var referrals: Int

    public init(entries: Int = 0, autoEntries: Int = 0, activeDays: Int = 0, streakSum: Int = 0, bestStreak: Int = 0,
                milestones: Int = 0, trackers: Int = 0, folders: Int = 0, challengesCreated: Int = 0, challengesJoined: Int = 0,
                dashboards: Int = 0, follows: Int = 0, likes: Int = 0, referrals: Int = 0) {
        self.entries = entries
        self.autoEntries = autoEntries
        self.activeDays = activeDays
        self.streakSum = streakSum
        self.bestStreak = bestStreak
        self.milestones = milestones
        self.trackers = trackers
        self.folders = folders
        self.challengesCreated = challengesCreated
        self.challengesJoined = challengesJoined
        self.dashboards = dashboards
        self.follows = follows
        self.likes = likes
        self.referrals = referrals
    }

    /// The figure a badge tests.
    public func value(_ s: LevelStat) -> Int {
        switch s {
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

/// A row of `computeXp`'s `sources`: what one kind of activity earned.
public struct XPSource: Sendable, Hashable {
    /// The JS key of the weight: `entry`, `autoEntry`, `activeDay`, ...
    public var key: String
    public var label: String
    public var count: Int
    /// `count` times the weight.
    public var xp: Int

    public init(key: String, label: String, count: Int, xp: Int) {
        self.key = key
        self.label = label
        self.count = count
        self.xp = xp
    }
}

/// The slice of the store's state `deriveStats` reads. The lists it only
/// counts are their counts.
public struct LevelingInput: Sendable {
    public var trackers: [TrackerRef]
    /// The stored entries by tracker URI, never the Health overlay's
    /// (00 C-87: XP keeps SQL parity).
    public var entriesByTracker: [String: [EntryRef]]
    public var folders: Int
    /// Challenges made.
    public var challenges: Int
    /// Challenges joined.
    public var participations: Int
    public var dashboards: Int
    public var follows: Int
    public var likes: Int
    /// The AppView's count of people this account brought in; 0 when it
    /// has not answered.
    public var referrals: Int

    public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], folders: Int = 0, challenges: Int = 0,
                participations: Int = 0, dashboards: Int = 0, follows: Int = 0, likes: Int = 0, referrals: Int = 0) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.folders = folders
        self.challenges = challenges
        self.participations = participations
        self.dashboards = dashboards
        self.follows = follows
        self.likes = likes
        self.referrals = referrals
    }
}

/// What `deriveLeveling` and `levelingFromXp` answer.
public struct LevelingSummary: Sendable, Hashable {
    /// nil when the summary was made from a total alone (`fromXp`).
    public var stats: LevelStats?
    public var xp: Int
    /// What earned the XP, in the JS's order. Empty from `fromXp`.
    public var sources: [XPSource]
    public var level: Int
    public var progress: LevelProgress
    public var title: String
    /// The ids of the badges earned, in `Leveling.badges`' order.
    public var earnedIds: [String]
    public var earnedBadges: [Badge]

    public init(stats: LevelStats? = nil, xp: Int, sources: [XPSource] = [], level: Int, progress: LevelProgress, title: String,
                earnedIds: [String] = [], earnedBadges: [Badge] = []) {
        self.stats = stats
        self.xp = xp
        self.sources = sources
        self.level = level
        self.progress = progress
        self.title = title
        self.earnedIds = earnedIds
        self.earnedBadges = earnedBadges
    }
}

/// utils/leveling.js in one time zone. Only the streaks read the zone and
/// the moment; XP reads neither.
public struct Leveling: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `BADGES`, in the JS's order.
    public static let badges: [Badge] = [
        Badge(id: "firstSteps", icon: "\u{1F331}", name: "First Steps", desc: "Log your first entry", stat: .entries, atLeast: 1),
        Badge(id: "onFire", icon: "\u{1F525}", name: "On Fire", desc: "Reach a 7-day streak", stat: .bestStreak, atLeast: 7),
        Badge(id: "unstoppable", icon: "\u{26A1}", name: "Unstoppable", desc: "Reach a 30-day streak", stat: .bestStreak, atLeast: 30),
        Badge(id: "centurion", icon: "\u{1F4AF}", name: "Centurion", desc: "Log 100 entries", stat: .entries, atLeast: 100),
        Badge(id: "collector", icon: "\u{1F5C2}\u{FE0F}", name: "Collector", desc: "Keep 5 trackers", stat: .trackers, atLeast: 5),
        Badge(id: "finisher", icon: "\u{1F3C1}", name: "Finisher", desc: "Complete a project milestone", stat: .milestones, atLeast: 1),
        Badge(id: "dedicated", icon: "\u{1F4C5}", name: "Dedicated", desc: "Be active on 30 days", stat: .activeDays, atLeast: 30),
        Badge(id: "competitor", icon: "\u{1F3C6}", name: "Competitor", desc: "Join a challenge", stat: .challengesJoined, atLeast: 1),
        Badge(id: "connected", icon: "\u{1F91D}", name: "Connected", desc: "Follow 5 people", stat: .follows, atLeast: 5),
        Badge(id: "analyst", icon: "\u{1F4CA}", name: "Analyst", desc: "Build a dashboard", stat: .dashboards, atLeast: 1),
        Badge(id: "recruiter", icon: "\u{1F39F}\u{FE0F}", name: "Recruiter", desc: "Refer your first friend", stat: .referrals, atLeast: 1),
        Badge(id: "evangelist", icon: "\u{1F4E3}", name: "Evangelist", desc: "Refer 3 people", stat: .referrals, atLeast: 3),
        Badge(id: "ambassador", icon: "\u{1F31F}", name: "Ambassador", desc: "Refer 10 people", stat: .referrals, atLeast: 10),
    ]

    /// `BADGES_BY_ID`.
    public static let badgesById: [String: Badge] = Dictionary(uniqueKeysWithValues: badges.map { ($0.id, $0) })

    // MARK: - Stats

    /// `deriveStats`: the store's records as the counts XP and badges read.
    ///
    /// `now` is the moment the streaks are read at (the JS's `state.now`).
    /// XP does not depend on it.
    ///
    /// Entries are scored by their tracker's substrate. A number tracker
    /// has one entry a day, so each counts. Time, list, dataset and game
    /// trackers take many a day, so each of their days counts once by hand
    /// and once by connection, however many entries it holds (sql/019, 022
    /// and 023 collapse the same way). Entries filed under a URI that is no
    /// tracker of the account, or under a tracker of no known substrate,
    /// count one each. Backfill counts for nothing: no XP and no active
    /// day.
    public func deriveStats(_ s: LevelingInput, now: Date) -> LevelStats {
        // Object.fromEntries: of two trackers with one URI the later is kept.
        var byUri: [String: TrackerRef] = [:]
        for tracker in s.trackers { byUri[tracker.uri] = tracker }

        var days = Set<DayMember>()
        var unlike = 0
        var entries = 0
        var autoEntries = 0
        for (uri, list) in s.entriesByTracker {
            let manyPerDay = byUri[uri]?.substrate.usesTidRkey ?? false
            var seenManual = Set<DayMember>()
            var seenAuto = Set<DayMember>()
            for entry in list {
                let v = entry.value
                if jsTruthy(v["backfill"]) { continue }
                let date = DayMember(v["date"], unlike: &unlike)
                if let date { days.insert(date) }
                let auto = jsTruthy(v["auto"])
                if manyPerDay {
                    // v.date || e.rkey: an entry with no day counts once by its own key.
                    let key = date ?? .text(Array(entry.rkey.utf8))
                    if auto {
                        if seenAuto.insert(key).inserted { autoEntries += 1 }
                    } else if seenManual.insert(key).inserted {
                        entries += 1
                    }
                } else if auto {
                    autoEntries += 1
                } else {
                    entries += 1
                }
            }
        }

        let metrics = Metrics(cal: cal)
        var milestones = 0
        var streakSum = 0
        var bestStreak = 0
        for tracker in s.trackers {
            if let streak = Self.streak(of: tracker, s.entriesByTracker[tracker.uri] ?? [], metrics, now) {
                streakSum = Self.sum(streakSum, streak)
                bestStreak = max(bestStreak, streak)
            }
            if tracker.substrate == .project {
                // Steps ticked by hand only: a linked step stores no `done`
                // and earns nothing (sql/019's `trackerUri IS NULL`).
                for step in tracker.value["milestones"]?.arrayValue ?? [] {
                    guard let step = step.objectValue else { continue }
                    if jsTruthy(step["done"]), !jsTruthy(step["trackerUri"]) { milestones += 1 }
                }
            }
        }

        return LevelStats(
            entries: entries, autoEntries: autoEntries, activeDays: days.count, streakSum: streakSum, bestStreak: bestStreak,
            milestones: milestones, trackers: s.trackers.count, folders: s.folders, challengesCreated: s.challenges,
            challengesJoined: s.participations, dashboards: s.dashboards, follows: s.follows, likes: s.likes,
            referrals: max(0, s.referrals))
    }

    /// The current streak of a tracker whose goal is a streak, read as
    /// `goals.js` reads it: a number tracker's own values, a time tracker's
    /// sessions a day. nil for any other tracker (a list's, a dataset's or
    /// a game's streak is not counted here).
    private static func streak(of tracker: TrackerRef, _ entries: [EntryRef], _ metrics: Metrics, _ now: Date) -> Int? {
        guard tracker.value["goal"]?.objectValue?["type"]?.stringValue == "streak" else { return nil }
        let series: [DayValue]
        switch tracker.substrate {
        case .number?: series = entries.map(\.dayValue)
        case .time?: series = Analytics.dailyItemCounts(entries)
        default: return nil
        }
        return metrics.habitStreak(series, period: Metrics.habitPeriod(tracker), target: Metrics.habitTarget(tracker), now: now)
    }

    /// A day as a member of the JS's `Set` of active days: whatever truthy
    /// value an entry's `date` holds. Two strings are one day when their
    /// code units are, two numbers when they are equal, and a list or an
    /// object is a member of its own every time.
    private enum DayMember: Hashable {
        case text([UInt8])
        case number(Double)
        case yes
        case unlike(Int)

        /// nil for a `date` that is missing or falsy.
        init?(_ value: JSONValue?, unlike: inout Int) {
            guard let value, jsTruthy(value) else { return nil }
            switch value {
            case .string(let text): self = .text(Array(text.utf8))
            case .int, .double: self = .number(jsNumber(value))
            case .bool: self = .yes
            case .array, .object:
                unlike += 1
                self = .unlike(unlike)
            case .null: return nil
            }
        }
    }

    // MARK: - XP

    /// `computeXp`: the total, and what each kind of activity earned, in
    /// the JS's fixed order. A kind with a count of 0 or less is left out.
    public static func computeXp(_ s: LevelStats) -> (total: Int, sources: [XPSource]) {
        let rows: [(key: String, label: String, count: Int, weight: Int)] = [
            ("entry", "Logs", s.entries, XPWeights.entry),
            ("autoEntry", "Auto-tracked", s.autoEntries, XPWeights.autoEntry),
            ("activeDay", "Active days", s.activeDays, XPWeights.activeDay),
            ("milestone", "Milestones", s.milestones, XPWeights.milestone),
            ("tracker", "Trackers", s.trackers, XPWeights.tracker),
            ("folder", "Folders", s.folders, XPWeights.folder),
            ("challengeCreated", "Challenges started", s.challengesCreated, XPWeights.challengeCreated),
            ("challengeJoined", "Challenges joined", s.challengesJoined, XPWeights.challengeJoined),
            ("follow", "Following", s.follows, XPWeights.follow),
            ("like", "Likes given", s.likes, XPWeights.like),
            ("referral", "Referrals", s.referrals, XPWeights.referral),
        ]
        var total = 0
        var sources: [XPSource] = []
        for row in rows where row.count > 0 {
            let (product, overflow) = row.count.multipliedReportingOverflow(by: row.weight)
            let xp = overflow ? Int.max : product
            sources.append(XPSource(key: row.key, label: row.label, count: row.count, xp: xp))
            total = sum(total, xp)
        }
        return (total, sources)
    }

    /// `a + b` of two counts, stopping at `Int.max`.
    private static func sum(_ a: Int, _ b: Int) -> Int {
        let (total, overflow) = a.addingReportingOverflow(b)
        return overflow ? .max : total
    }

    // MARK: - Summaries

    /// `levelingFromXp`: a summary from a total alone, for the AppView's
    /// XP and for other people, whose records are not here to derive stats
    /// or badges from.
    public static func fromXp(_ xp: Int) -> LevelingSummary {
        let progress = LevelCurve.progress(xp)
        return LevelingSummary(xp: progress.xp, level: progress.level, progress: progress,
                               title: LevelCurve.title(forLevel: progress.level))
    }

    /// `deriveLeveling`: everything about the account's progression, from
    /// the store's state.
    public func derive(_ s: LevelingInput, now: Date) -> LevelingSummary {
        let stats = deriveStats(s, now: now)
        let (xp, sources) = Self.computeXp(stats)
        let progress = LevelCurve.progress(xp)
        let earned = Self.badges.filter { $0.test(stats) }
        return LevelingSummary(stats: stats, xp: xp, sources: sources, level: progress.level, progress: progress,
                               title: LevelCurve.title(forLevel: progress.level), earnedIds: earned.map(\.id), earnedBadges: earned)
    }
}
