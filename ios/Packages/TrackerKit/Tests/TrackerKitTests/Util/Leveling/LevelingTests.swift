import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture

/// utils/leveling.js (04 §2.14): the rows of 04 §5.13, then the tables and
/// every row of `js-leveling-curve.json`, `js-leveling-stats.json` and
/// `js-leveling-accounts.json`, which hold what the web's own leveling.js
/// answered.
@Suite struct LevelingTests {
    private static let cal = JSCoreFixture.london
    private static let leveling = Leveling(cal: cal)
    /// `NOW`: Sunday 18 October 2026, 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)

    private static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject = [:]) -> TrackerRef {
        JSGoalsFixture.tracker(substrate, value, rkey: rkey)
    }

    private static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static func stats(_ trackers: [TrackerRef], _ entries: [String: [EntryRef]]) -> LevelStats {
        leveling.deriveStats(LevelingInput(trackers: trackers, entriesByTracker: entries), now: now)
    }

    // MARK: - 04 §5.13: the curve

    @Test func cumulativeXpForLevel() {
        let rows = [(1, 0), (2, 100), (3, 300), (4, 600), (5, 1000), (10, 4500), (30, 43500)]
        for (level, xp) in rows {
            #expect(LevelCurve.cumulativeXp(forLevel: level) == xp, "level \(level)")
        }
        // A level below 1 is level 1.
        #expect(LevelCurve.cumulativeXp(forLevel: 0) == 0)
        #expect(LevelCurve.cumulativeXp(forLevel: -7) == 0)
    }

    @Test func levelForXp() {
        // The JS row ends with `junk` (`Number('x') || 0`), which reads level
        // 1: the Swift parameter is an Int, so there is no junk to hand it.
        let rows = [
            (0, 1), (1, 1), (99, 1), (100, 2), (101, 2), (299, 2), (300, 3), (599, 3), (600, 4), (4499, 9), (4500, 10), (4950, 10),
            (5000, 10), (12345, 16), (999_999, 141), (-5, 1),
        ]
        for (xp, level) in rows {
            #expect(LevelCurve.level(forXp: xp) == level, "\(xp) XP")
        }
    }

    @Test func levelProgress() {
        #expect(LevelCurve.progress(0) == LevelProgress(level: 1, xp: 0, floor: 0, ceil: 100, into: 0, span: 100, toNext: 100, pct: 0))
        #expect(LevelCurve.progress(150) == LevelProgress(level: 2, xp: 150, floor: 100, ceil: 300, into: 50, span: 200, toNext: 150, pct: 0.25))
        #expect(LevelCurve.progress(12345)
            == LevelProgress(level: 16, xp: 12345, floor: 12000, ceil: 13600, into: 345, span: 1600, toNext: 1255, pct: 0.215625))
        // Negative XP is none.
        #expect(LevelCurve.progress(-5) == LevelCurve.progress(0))
    }

    @Test func titleForLevel() {
        let rows = [
            (1, "Sprout"), (2, "Sprout"), (3, "Habitual"), (5, "Habitual"), (6, "Committed"), (9, "Committed"), (10, "Dedicated"),
            (14, "Dedicated"), (15, "Relentless"), (19, "Relentless"), (20, "Unstoppable"), (29, "Unstoppable"), (30, "Legendary"),
            (99, "Legendary"),
        ]
        for (level, title) in rows {
            #expect(LevelCurve.title(forLevel: level) == title, "level \(level)")
        }
        #expect(LevelCurve.title(forLevel: 0) == "Sprout")
    }

    @Test func whatALevelUnlocked() {
        func ids(_ from: Int, _ to: Int) -> [String] { LevelCurve.schemesUnlocked(from: from, to: to).map(\.id.rawValue) }
        #expect(ids(0, 3) == ["sunset"])
        #expect(ids(2, 6) == ["sunset", "nebula"])
        #expect(ids(5, 20) == ["nebula", "aurora", "gold"])
        #expect(ids(16, 99) == [])

        #expect(LevelCurve.nextSchemeUnlock(after: 1)?.id == .sunset)
        #expect(LevelCurve.nextSchemeUnlock(after: 3)?.id == .nebula)
        #expect(LevelCurve.nextSchemeUnlock(after: 9)?.id == .aurora)
        #expect(LevelCurve.nextSchemeUnlock(after: 16) == nil)

        #expect(LevelCurve.titleUnlocked(from: 1, to: 3) == "Habitual")
        #expect(LevelCurve.titleUnlocked(from: 3, to: 5) == nil)
        #expect(LevelCurve.titleUnlocked(from: 5, to: 6) == "Committed")
        #expect(LevelCurve.titleUnlocked(from: 19, to: 30) == "Legendary")
    }

    // MARK: - 04 §5.13: badges and weights

    @Test func theReferralBadgesAskForOneThreeAndTen() throws {
        for (id, atLeast) in [("recruiter", 1), ("evangelist", 3), ("ambassador", 10)] {
            let badge = try #require(Leveling.badgesById[id])
            #expect(badge.atLeast == atLeast)
            #expect(badge.stat == .referrals)
            #expect(badge.test(LevelStats(referrals: atLeast)))
            #expect(!badge.test(LevelStats(referrals: atLeast - 1)))
        }
        #expect(XPWeights.referral == 100)
        // referralService.js keeps its own REFERRAL_XP, which XP.referral mirrors.
        #expect(ReferralLadder.xpPerReferral == XPWeights.referral)
    }

    @Test func aBadgeTestsItsOneStat() {
        #expect(LevelStat.allCases.count == 9)
        for badge in Leveling.badges {
            var s = LevelStats()
            #expect(!badge.test(s), "\(badge.id) with nothing")
            // Every other stat as high as it goes earns nothing.
            s = LevelStats(entries: 1000, autoEntries: 1000, activeDays: 1000, streakSum: 1000, bestStreak: 1000, milestones: 1000,
                           trackers: 1000, folders: 1000, challengesCreated: 1000, challengesJoined: 1000, dashboards: 1000,
                           follows: 1000, likes: 1000, referrals: 1000)
            #expect(s.value(badge.stat) == 1000)
            #expect(badge.test(s))
        }
        #expect(Set(Leveling.badges.map(\.id)).count == 13)
        #expect(Leveling.badgesById.count == 13)
        // U+FE0F is kept after the two emoji that carry it.
        #expect(Leveling.badgesById["collector"]?.icon.unicodeScalars.map(\.value) == [0x1F5C2, 0xFE0F])
        #expect(Leveling.badgesById["recruiter"]?.icon.unicodeScalars.map(\.value) == [0x1F39F, 0xFE0F])
    }

    // MARK: - 04 §5.13: deriveStats

    @Test func twoListEntriesTheSameDayCountOnce() {
        let garden = Self.tracker("list", "garden")
        let s = Self.stats([garden], [garden.uri: [
            Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1]),
        ]])
        #expect(s.entries == 1)
        #expect(s.activeDays == 1)
        // By hand and by connection are counted apart, a day each.
        let mixed = Self.stats([garden], [garden.uri: [
            Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1, "auto": true]),
            Self.entry("c", ["date": "2026-10-18", "value": 1, "auto": true]), Self.entry("d", ["date": "2026-10-17", "value": 1]),
        ]])
        #expect(mixed.entries == 2)
        #expect(mixed.autoEntries == 1)
        #expect(mixed.activeDays == 2)
    }

    @Test(arguments: ["time", "list", "dataset", "game"])
    func manyADayIsScoredByTheDay(substrate: String) {
        let t = Self.tracker(substrate, "t")
        let s = Self.stats([t], [t.uri: (0..<6).map { Self.entry("e\($0)", ["date": "2026-10-18"]) }])
        #expect(s.entries == 1, "\(substrate)")
        // An entry with no day is counted by its own record key.
        let undated = Self.stats([t], [t.uri: [Self.entry("a", [:]), Self.entry("b", [:]), Self.entry("a", [:])]])
        #expect(undated.entries == 2)
        #expect(undated.activeDays == 0)
    }

    @Test func aBackfillEntryEarnsNothing() {
        let run = Self.tracker("number", "run")
        let s = Self.stats([run], [run.uri: [Self.entry("a", ["date": "2026-10-17", "value": 5, "auto": true, "backfill": true])]])
        #expect(s.entries == 0)
        #expect(s.autoEntries == 0)
        #expect(s.activeDays == 0)
        #expect(Leveling.computeXp(s).total == XPWeights.tracker)
    }

    @Test func anAutoNumberEntry() {
        let run = Self.tracker("number", "run")
        let s = Self.stats([run], [run.uri: [Self.entry("a", ["date": "2026-10-17", "value": 5, "auto": true])]])
        #expect(s.autoEntries == 1)
        #expect(s.entries == 0)
        // An auto entry's day is an active day too.
        #expect(s.activeDays == 1)
    }

    @Test func entriesUnderAnUnknownTrackerAreScoredOneEach() {
        let gone = "at://did:plc:test/to.atpota.tracker.list/gone"
        let s = Self.stats([], [gone: [
            Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1]),
        ]])
        #expect(s.entries == 2)
        #expect(s.activeDays == 1)
        #expect(s.trackers == 0)
    }

    @Test func aLinkedDoneMilestoneEarnsNothing() {
        let linked = Self.tracker("project", "p", ["milestones": [["id": "a", "done": true, "trackerUri": "at://did:plc:test/to.atpota.tracker.number/run"]]])
        #expect(Self.stats([linked], [:]).milestones == 0)
        let byHand = Self.tracker("project", "q", ["milestones": [
            ["id": "a", "done": true], ["id": "b", "done": false], ["id": "c"], ["id": "d", "done": true, "trackerUri": ""],
        ]])
        #expect(Self.stats([byHand], [:]).milestones == 2)
        // Only a project's steps are counted.
        #expect(Self.stats([Self.tracker("number", "n", ["milestones": [["done": true]]])], [:]).milestones == 0)
    }

    @Test func streaksAreReadOnNumberAndTimeTrackersOnly() {
        let goal: JSONObject = ["goal": ["type": "streak", "cadence": ["frequency": "daily"]]]
        let week = (12...18).map { Self.entry("d\($0)", ["date": .string("2026-10-\($0)"), "value": 1]) }
        for (substrate, streak) in [("number", 7), ("time", 7), ("list", 0), ("dataset", 0), ("game", 0), ("project", 0)] {
            let t = Self.tracker(substrate, "t", goal)
            let s = Self.stats([t], [t.uri: week])
            #expect(s.bestStreak == streak, "\(substrate)")
            #expect(s.streakSum == streak, "\(substrate)")
        }
        // Two streak trackers: the sum of both, the better of the two.
        let a = Self.tracker("number", "a", goal)
        let b = Self.tracker("number", "b", goal)
        let both = Self.stats([a, b], [a.uri: week, b.uri: Array(week.suffix(3))])
        #expect(both.streakSum == 10)
        #expect(both.bestStreak == 7)
        // No streak goal, no streak.
        #expect(Self.stats([Self.tracker("number", "c")], ["at://did:plc:test/to.atpota.tracker.number/c": week]).bestStreak == 0)
    }

    // MARK: - 04 §5.13: the preview account (check-you, check-preview-social)

    private static func input(_ snapshot: JSONObject, likes: Int = 0) throws -> LevelingInput {
        let (trackers, entries) = try X.account(snapshot["trackers"], snapshot["entriesByTracker"])
        func count(_ key: String) throws -> Int { try F.list(snapshot[key]).count }
        return LevelingInput(
            trackers: trackers, entriesByTracker: entries, folders: try count("folders"), challenges: try count("challenges"),
            participations: try count("participations"), dashboards: try count("dashboards"), follows: try count("follows"),
            likes: try count("likes") + likes)
    }

    private static func previewSnapshot(_ variant: String) throws -> JSONObject {
        let variants = try F.object(try X.other("preview-london-2026-10-18T2020")["variants"])
        return try F.object(try F.object(variants[variant])["snapshot"])
    }

    @Test func thePreviewAccountAtItsMoment() throws {
        let state = try Self.input(try Self.previewSnapshot("artboard"))
        let l = Self.leveling.derive(state, now: Self.now)
        #expect(l.xp == 4160)
        #expect(l.stats?.bestStreak == 13)
        #expect(l.stats?.streakSum == 18)
        #expect(l.earnedIds == ["firstSteps", "onFire", "centurion", "collector", "finisher", "dedicated", "competitor"])
        #expect(l.earnedBadges.map(\.id) == l.earnedIds)
        #expect(l.level == 9)
        #expect(l.title == "Committed")
        #expect(l.progress.toNext == 340)
        // check-you: the first source is 282 logs at 12 XP.
        #expect(l.sources.first == XPSource(key: "entry", label: "Logs", count: 282, xp: 3384))
        #expect(l.sources.reduce(0) { $0 + $1.xp } == l.xp)
    }

    @Test func monthsLaterTheXPIsTheSameAndTheStreaksAreGone() throws {
        let state = try Self.input(try Self.previewSnapshot("artboard"))
        let later = Self.leveling.derive(state, now: Self.cal.make(2027, 2, 1, 12))
        #expect(later.xp == 4160)
        #expect(later.stats?.bestStreak == 0)
        #expect(later.stats?.streakSum == 0)
        #expect(!later.earnedIds.contains("onFire"))
        // The JS's third row hands over an Invalid Date and reads the real
        // clock instead. A Swift Date is always a moment, and the caller
        // always hands one over (00 C-31), so there is no such row here.
    }

    @Test func oneLikeMoreIsTwoXPMore() throws {
        // check-preview-social: the local derivation with the --social like.
        let state = try Self.input(try Self.previewSnapshot("artboard"), likes: 1)
        #expect(Self.leveling.derive(state, now: Self.now).xp == 4162)
    }

    // MARK: - The tables are the web's

    @Test func theTablesAreTheWebs() throws {
        let fixture = try X.load("js-leveling-curve")
        // The XP table: every key the JS has, at the JS's weight.
        let weights: JSONObject = [
            "entry": .int(XPWeights.entry), "autoEntry": .int(XPWeights.autoEntry), "activeDay": .int(XPWeights.activeDay),
            "milestone": .int(XPWeights.milestone), "tracker": .int(XPWeights.tracker), "folder": .int(XPWeights.folder),
            "challengeCreated": .int(XPWeights.challengeCreated), "challengeJoined": .int(XPWeights.challengeJoined),
            "follow": .int(XPWeights.follow), "like": .int(XPWeights.like), "referral": .int(XPWeights.referral),
        ]
        #expect(X.text(.object(weights)) == X.text(fixture["xp"]))

        let titles = JSONValue.array(LevelCurve.titles.map { [.int($0.minLevel), .string($0.name)] })
        #expect(X.text(titles) == X.text(fixture["titles"]))

        let badges = JSONValue.array(Leveling.badges.map {
            ["id": .string($0.id), "icon": .string($0.icon), "name": .string($0.name), "desc": .string($0.desc),
             "stat": .string($0.stat.rawValue), "atLeast": .int($0.atLeast)]
        })
        #expect(X.text(badges) == X.text(fixture["badges"]))
        #expect(try F.list(fixture["byId"]).map { try F.string($0) }.sorted() == Leveling.badgesById.keys.sorted())
        #expect(try F.list(fixture["stats"]).map { try F.string($0) } == Self.statNames)
    }

    /// The order the fixtures list a `LevelStats` in: the keys of the JS's
    /// `deriveStats` answer.
    private static let statNames = [
        "entries", "autoEntries", "activeDays", "streakSum", "bestStreak", "milestones", "trackers", "folders", "challengesCreated",
        "challengesJoined", "dashboards", "follows", "likes", "referrals",
    ]

    private static func values(_ s: LevelStats) -> [Int] {
        [s.entries, s.autoEntries, s.activeDays, s.streakSum, s.bestStreak, s.milestones, s.trackers, s.folders, s.challengesCreated,
         s.challengesJoined, s.dashboards, s.follows, s.likes, s.referrals]
    }

    private static func stats(_ list: JSONValue?) throws -> LevelStats {
        let v = try F.list(list).map { try F.int($0) }
        try #require(v.count == 14)
        return LevelStats(entries: v[0], autoEntries: v[1], activeDays: v[2], streakSum: v[3], bestStreak: v[4], milestones: v[5],
                          trackers: v[6], folders: v[7], challengesCreated: v[8], challengesJoined: v[9], dashboards: v[10],
                          follows: v[11], likes: v[12], referrals: v[13])
    }

    private static func sources(_ list: [XPSource]) -> JSONValue {
        .array(list.map { [.string($0.key), .string($0.label), .int($0.count), .int($0.xp)] })
    }

    private static func progress(_ p: LevelProgress) -> JSONValue {
        .array([.int(p.level), .int(p.xp), .int(p.floor), .int(p.ceil), .int(p.into), .int(p.span), .int(p.toNext), X.num(p.pct)])
    }

    /// A summary as the fixtures hold an answer of `deriveLeveling`.
    private static func answer(_ l: LevelingSummary) -> JSONValue {
        [
            "stats": .array((l.stats.map(values) ?? []).map(JSONValue.int)), "xp": .int(l.xp), "sources": sources(l.sources),
            "level": .int(l.level), "title": .string(l.title), "progress": progress(l.progress),
            "earned": .array(l.earnedIds.map(JSONValue.string)),
        ]
    }

    // MARK: - The web's own answers

    @Test func everyRowOfTheCurveFixture() throws {
        let fixture = try X.load("js-leveling-curve")
        var m = Mismatches()
        for row in try F.lists(fixture["cumulative"]) {
            let level = try F.int(row[0])
            m.check(LevelCurve.cumulativeXp(forLevel: level), try F.int(row[1]), "cumulativeXpForLevel(\(level))")
        }
        for row in try F.lists(fixture["levels"]) {
            let xp = try F.int(row[0])
            let p = LevelCurve.progress(xp)
            // A figure past 2^53 is spelled by its bits: an even whole
            // number, which the Int is too.
            let got = [p.level, p.xp, p.floor, p.ceil, p.into, p.span, p.toNext].map { F.text(Double($0)) } + [F.text(p.pct)]
            m.checkLines(got, try row[1...8].map { F.text(try F.num($0)) }, "levelProgress(\(xp))")
            m.check(LevelCurve.level(forXp: xp), p.level, "levelForXp(\(xp))")
            let summary = Leveling.fromXp(xp)
            m.checkText(summary.title, try F.string(row[9]), "levelingFromXp(\(xp)).title")
            m.check(summary, LevelingSummary(xp: p.xp, level: p.level, progress: p, title: LevelCurve.title(forLevel: p.level)),
                    "levelingFromXp(\(xp))")
        }
        for row in try F.lists(fixture["titlesAt"]) {
            let level = try F.int(row[0])
            m.checkText(LevelCurve.title(forLevel: level), try F.string(row[1]), "titleForLevel(\(level))")
        }
        for row in try F.lists(fixture["unlocks"]) {
            let (from, to) = (try F.int(row[0]), try F.int(row[1]))
            m.check(LevelCurve.schemesUnlocked(from: from, to: to).map(\.id.rawValue), try F.list(row[2]).map { try F.string($0) },
                    "schemesUnlockedBetween(\(from), \(to))")
            m.checkText(LevelCurve.titleUnlocked(from: from, to: to), row[3].stringValue, "titleUnlockedBetween(\(from), \(to))")
        }
        for row in try F.lists(fixture["nextScheme"]) {
            let level = try F.int(row[0])
            m.checkText(LevelCurve.nextSchemeUnlock(after: level)?.id.rawValue, row[1].stringValue, "nextSchemeUnlock(\(level))")
        }
        for (index, row) in try F.lists(fixture["xpOf"]).enumerated() {
            let stats = try Self.stats(row[0])
            let (total, sources) = Leveling.computeXp(stats)
            m.check(total, try F.int(row[1]), "computeXp \(index): total")
            m.checkJSON(Self.sources(sources), row[2], "computeXp \(index): sources")
            m.check(Leveling.badges.filter { $0.test(stats) }.map(\.id), try F.list(row[3]).map { try F.string($0) }, "badges of stats \(index)")
        }
        m.report("leveling.js: the curve, the unlocks, computeXp and the badges")
        X.note("the curve fixture", m)
        #expect(m.checked > 1900, "the curve fixture has lost rows (\(m.checked) checked)")
    }

    private static func input(case row: JSONObject) throws -> (LevelingInput, Date) {
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(row["e"]) { entries[uri] = try X.entries(list) }
        let counts = try F.list(row["c"]).map { try F.int($0) }
        try #require(counts.count == 6)
        let state = LevelingInput(
            trackers: try F.list(row["t"]).map(X.tracker), entriesByTracker: entries, folders: counts[0], challenges: counts[1],
            participations: counts[2], dashboards: counts[3], follows: counts[4], likes: counts[5],
            referrals: row["ref"]?.intValue ?? 0)
        return (state, JSCoreFixture.date(ms: try F.int(row["now"])))
    }

    @Test func everyDrawnAccount() throws {
        let fixture = try X.load("js-leveling-stats")
        let (cal, _, otherZoneData) = try X.setting(fixture)
        let leveling = Leveling(cal: cal)
        var m = Mismatches()
        var named = 0
        for (index, row) in try F.rows(fixture["cases"]).enumerated() {
            let (state, now) = try Self.input(case: row)
            let got = leveling.derive(state, now: now)
            let what = row["what"]?.stringValue
            if what != nil { named += 1 }
            m.checkJSON(Self.answer(got), row["r"], "account \(index)\(what.map { " (\($0))" } ?? "")", zoneDataDiffers: otherZoneData)
            // XP never reads the clock.
            m.check(leveling.derive(state, now: Self.cal.make(2031, 0, 1)).xp, got.xp, "account \(index) years later")
        }
        m.report("deriveLeveling over drawn accounts")
        X.note("deriveLeveling over drawn accounts", m)
        #expect(named == 8, "04 §5.13's rows are no longer at the head of the fixture")
        #expect(m.checked > 200, "the stats fixture has lost rows (\(m.checked) checked)")
    }

    @Test func twoWholeAccounts() throws {
        let fixture = try X.load("js-leveling-accounts")
        var m = Mismatches()

        let models = try X.other("models-fixture")
        let (trackers, entries) = try X.account(models["trackers"], models["entriesByTracker"])
        let answers = try F.object(fixture["models"])
        let state = LevelingInput(trackers: trackers, entriesByTracker: entries)
        m.checkJSON(Self.answer(Self.leveling.derive(state, now: JSCoreFixture.date(ms: try F.int(answers["now"])))), answers["r"], "models")

        for (variant, answer) in try F.object(fixture["preview"]) {
            let answer = try F.object(answer)
            let snapshot = try Self.previewSnapshot(variant)
            let now = JSCoreFixture.date(ms: try F.int(answer["now"]))
            m.checkJSON(Self.answer(Self.leveling.derive(try Self.input(snapshot), now: now)), answer["r"], "preview \(variant)")
            m.checkJSON(Self.answer(Self.leveling.derive(try Self.input(snapshot), now: JSCoreFixture.date(ms: try F.int(answer["later"])))),
                        answer["laterR"], "preview \(variant), later")
            m.checkJSON(Self.answer(Self.leveling.derive(try Self.input(snapshot, likes: 1), now: now)), answer["liked"],
                        "preview \(variant), with a like")
        }
        m.report("deriveLeveling over whole accounts")
        #expect(m.checked == 19, "the accounts fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - What only Swift can be asked

    @Test func twoTrackersWithOneURI() {
        // Object.fromEntries keeps the later one: its substrate decides how
        // the entries are scored. Both are still walked for their streaks.
        let goal: JSONObject = ["goal": ["type": "streak"]]
        let first = Self.tracker("number", "t", goal)
        let second = RepoRecord(uri: first.uri, rkey: "t", collection: "to.atpota.tracker.list", value: goal)
        let days = [Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1])]
        #expect(Self.stats([first, second], [first.uri: days]).entries == 1)
        #expect(Self.stats([second, first], [first.uri: days]).entries == 2)
        #expect(Self.stats([first, second], [first.uri: days]).trackers == 2)
        #expect(Self.stats([first, second], [first.uri: days]).streakSum == 1)
    }

    @Test func aDayIsWhateverTheDateHolds() {
        // The JS adds `v.date` to a Set as it is: strings by code unit,
        // numbers by value, a list or an object each time anew.
        let t = Self.tracker("number", "t")
        let s = Self.stats([t], [t.uri: [
            Self.entry("a", ["date": 20_261_018]), Self.entry("b", ["date": 20_261_018.0]), Self.entry("c", ["date": "20261018"]),
            Self.entry("d", ["date": "e\u{301}"]), Self.entry("e", ["date": "\u{E9}"]), Self.entry("f", ["date": [1]]),
            Self.entry("g", ["date": [1]]), Self.entry("h", ["date": true]), Self.entry("i", ["date": 0]), Self.entry("j", ["date": ""]),
            Self.entry("k", ["date": .null]), Self.entry("l", [:]), Self.entry("m", ["date": 1]),
        ]])
        #expect(s.entries == 13)
        // 20261018 twice, its text, two spellings of é, two lists, true, and 1 (which is not true).
        #expect(s.activeDays == 8)
    }

    @Test func nothingTrapsAtTheEdgesOfAnInt() {
        // The highest level an Int of XP reaches, and one whose start no Int holds.
        let top = LevelCurve.level(forXp: .max)
        #expect(LevelCurve.cumulativeXp(forLevel: top) <= Int.max)
        #expect(LevelCurve.cumulativeXp(forLevel: top + 1) == Int.max)
        #expect(top == 429_496_730)
        let p = LevelCurve.progress(.max)
        #expect(p.level == top)
        #expect(p.xp == .max)
        #expect(p.toNext == 0)
        #expect(p.pct > 0 && p.pct <= 1)
        #expect(LevelCurve.cumulativeXp(forLevel: .max) == .max)
        #expect(LevelCurve.cumulativeXp(forLevel: .min) == 0)
        #expect(LevelCurve.level(forXp: .min) == 1)
        #expect(LevelCurve.title(forLevel: .min) == "Sprout")
        #expect(LevelCurve.title(forLevel: .max) == "Legendary")
        #expect(LevelCurve.schemesUnlocked(from: .min, to: .max).count == 4)
        #expect(LevelCurve.nextSchemeUnlock(after: .max) == nil)

        // A count the AppView could hand over.
        let huge = Leveling.computeXp(LevelStats(entries: .max, referrals: .max))
        #expect(huge.total == .max)
        #expect(huge.sources.map(\.xp) == [.max, .max])
        #expect(Leveling.computeXp(LevelStats(referrals: .min)).sources.isEmpty)
        #expect(Leveling.fromXp(.max).level == top)
        #expect(Leveling.fromXp(-5).xp == 0)
        #expect(Self.leveling.deriveStats(LevelingInput(referrals: -3), now: Self.now).referrals == 0)
    }

    @Test func theLevelIsExactWhereADoubleIsNot() {
        // Past 2^53 the closed form is worked out in doubles and can land a
        // level off either way; the whole-number walk after it settles the
        // boundary. (The JS has only the doubles there, so these rows are
        // Swift's own: 50·L·(L-1) is level L's first XP.)
        var levels = [47_453_133, 47_453_134, 94_906_266, 100_000_000, 123_456_789, 300_000_001, 429_496_729, 429_496_730]
        var seed: UInt64 = 0x2C
        for _ in 0..<400 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            levels.append(40_000_000 + Int(seed >> 33) % 389_000_000)
        }
        for level in levels {
            let start = LevelCurve.cumulativeXp(forLevel: level)
            #expect(start == 50 * level * (level - 1))
            #expect(LevelCurve.level(forXp: start) == level, "the first XP of level \(level)")
            #expect(LevelCurve.level(forXp: start - 1) == level - 1, "the last XP of level \(level - 1)")
            #expect(LevelCurve.level(forXp: start + 1) == level)
            let p = LevelCurve.progress(start - 1)
            #expect(p.toNext == 1)
            #expect(p.span == 100 * (level - 1))
            #expect(p.into == p.span - 1)
        }
    }

    @Test func aSummaryFromATotalHasNoStats() {
        let l = Leveling.fromXp(4160)
        #expect(l.stats == nil)
        #expect(l.sources.isEmpty)
        #expect(l.earnedIds.isEmpty)
        #expect(l.earnedBadges.isEmpty)
        #expect(l.level == 9)
        #expect(l.title == "Committed")
        #expect(l.progress == LevelCurve.progress(4160))
    }
}
