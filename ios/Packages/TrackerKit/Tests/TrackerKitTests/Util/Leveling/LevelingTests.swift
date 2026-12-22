// Leveling: `src/utils/leveling.js` (docs/ios/port/04-utils-core.md §2.14,
// §3.7, vectors §5.13, from check-you.mjs, check-tracker-models.mjs,
// check-referrals.mjs, check-preview-social.mjs and check-spaces.mjs).
// Europe/London. The fixture is check-you's: the preview account at
// 2026-10-18 20:20. The rows marked Node were printed by Node 22.
//
// One row of §5.13 has no Swift form: `now` an Invalid Date reads the real
// clock in the JS, and here `now` is always a date (C-31).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LevelingTests {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let leveling = Leveling(cal: london)
    static let me = "did:plc:me"

    static func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }
    static let now = at("2026-10-18T19:20:00Z")

    static func tracker(_ kind: String, _ rkey: String, _ value: JSONObject = [:]) -> TrackerRef {
        let nsid = "to.atpota.tracker.\(kind)"
        return TrackerRef(uri: "at://\(me)/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, value: value)
    }

    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry",
                 value: value)
    }

    static func folder(_ uri: String, space: String? = nil) -> FolderRef {
        FolderRef(uri: uri, rkey: "f", collection: "to.atpota.tracker.folder", space: space, value: ["name": "F"])
    }

    static func stats(_ t: TrackerRef, _ entries: [EntryRef]) -> LevelStats {
        leveling.deriveStats(LevelingInput(trackers: [t], entriesByTracker: [t.uri: entries]), now: now)
    }

    // MARK: The curve

    @Test func cumulative() {
        #expect([1, 2, 3, 4, 5, 10, 30].map { LevelCurve.cumulativeXp(forLevel: $0) }
            == [0, 100, 300, 600, 1000, 4500, 43500])
        #expect(LevelCurve.cumulativeXp(forLevel: 0) == 0)
        #expect(LevelCurve.cumulativeXp(forLevel: -3) == 0)
    }

    @Test func levels() {
        let xp = [0, 1, 99, 100, 101, 299, 300, 599, 600, 4499, 4500, 4950, 5000, 12345, 999_999, -5]
        #expect(xp.map { LevelCurve.level(forXp: $0) } == [1, 1, 1, 2, 2, 2, 3, 3, 4, 9, 10, 10, 10, 16, 141, 1])
        // Every boundary, to a level no one reaches.
        for level in 2 ... 2000 {
            let floor = LevelCurve.cumulativeXp(forLevel: level)
            #expect(LevelCurve.level(forXp: floor) == level)
            #expect(LevelCurve.level(forXp: floor - 1) == level - 1)
        }
    }

    @Test func progress() {
        #expect(LevelCurve.progress(0) == LevelProgress(level: 1, xp: 0, floor: 0, ceil: 100, into: 0, span: 100,
                                                        toNext: 100, pct: 0))
        #expect(LevelCurve.progress(150) == LevelProgress(level: 2, xp: 150, floor: 100, ceil: 300, into: 50, span: 200,
                                                          toNext: 150, pct: 0.25))
        #expect(LevelCurve.progress(12345) == LevelProgress(level: 16, xp: 12345, floor: 12000, ceil: 13600, into: 345,
                                                            span: 1600, toNext: 1255, pct: 0.215625))
        #expect(LevelCurve.progress(-5) == LevelCurve.progress(0))
        // Node: the largest whole number a JS total holds.
        #expect(LevelCurve.progress(9_007_199_254_740_991) == LevelProgress(
            level: 13_421_773, xp: 9_007_199_254_740_991, floor: 9_007_198_852_087_800, ceil: 9_007_200_194_265_100,
            into: 402_653_191, span: 1_342_177_300, toNext: 939_524_109, pct: 0.30000000074505806))
    }

    /// The AppView's XP is a server's number: no figure traps.
    @Test func extremesDoNotTrap() {
        let far = LevelCurve.progress(.max)
        #expect(far.into >= 0 && far.toNext > 0 && far.pct < 1)
        #expect(LevelCurve.cumulativeXp(forLevel: .max) == .max)
        #expect(LevelCurve.progress(.min).level == 1)
        #expect(Leveling.computeXp(LevelStats(entries: 1, referrals: .max)).total == .max)
    }

    @Test func titles() {
        #expect([1, 2, 3, 5, 6, 9, 10, 14, 15, 19, 20, 29, 30, 99, -4].map { LevelCurve.title(forLevel: $0) } == [
            "Sprout", "Sprout", "Habitual", "Habitual", "Committed", "Committed", "Dedicated", "Dedicated", "Relentless",
            "Relentless", "Unstoppable", "Unstoppable", "Legendary", "Legendary", "Sprout",
        ])
        #expect(LevelCurve.titleUnlocked(from: 1, to: 3) == "Habitual")
        #expect(LevelCurve.titleUnlocked(from: 3, to: 5) == nil)
        #expect(LevelCurve.titleUnlocked(from: 5, to: 6) == "Committed")
        #expect(LevelCurve.titleUnlocked(from: 19, to: 30) == "Legendary")
    }

    @Test func schemes() {
        func unlocked(_ from: Int, _ to: Int) -> [PaletteScheme] { LevelCurve.schemesUnlocked(from: from, to: to).map(\.id) }
        #expect(unlocked(0, 3) == [.sunset])
        #expect(unlocked(2, 6) == [.sunset, .nebula])
        #expect(unlocked(5, 20) == [.nebula, .aurora, .gold])
        #expect(unlocked(16, 99) == [])
        #expect([1, 3, 9, 16].map { LevelCurve.nextSchemeUnlock(after: $0)?.id } == [.sunset, .nebula, .aurora, nil])
    }

    // MARK: Badges

    @Test func badgeThresholds() {
        #expect(Leveling.badges.map(\.id) == [
            "firstSteps", "onFire", "unstoppable", "centurion", "collector", "finisher", "dedicated", "competitor",
            "connected", "analyst", "recruiter", "evangelist", "ambassador",
        ])
        #expect(Leveling.badges.map(\.atLeast) == [1, 7, 30, 100, 5, 1, 30, 1, 5, 1, 1, 3, 10])
        for (id, need) in [("recruiter", 1), ("evangelist", 3), ("ambassador", 10)] {
            let badge = Leveling.badgesById[id]
            #expect(badge?.test(LevelStats(referrals: need)) == true)
            #expect(badge?.test(LevelStats(referrals: need - 1)) == false)
        }
        #expect(XPWeights.referral == 100)
    }

    /// Each badge reads its own count and no other.
    @Test func badgesReadTheirOwnCount() {
        func only(_ s: LevelStats) -> [String] { Leveling.badges.filter { $0.test(s) }.map(\.id) }
        #expect(only(LevelStats()) == [])
        #expect(only(LevelStats(entries: 99)) == ["firstSteps"])
        #expect(only(LevelStats(bestStreak: 30)) == ["onFire", "unstoppable"])
        #expect(only(LevelStats(trackers: 5)) == ["collector"])
        #expect(only(LevelStats(milestones: 1)) == ["finisher"])
        #expect(only(LevelStats(activeDays: 30)) == ["dedicated"])
        #expect(only(LevelStats(challengesJoined: 1)) == ["competitor"])
        #expect(only(LevelStats(follows: 5)) == ["connected"])
        #expect(only(LevelStats(dashboards: 1)) == ["analyst"])
        #expect(only(LevelStats(autoEntries: 999, streakSum: 999, folders: 999, groupNames: 9, challengesCreated: 9,
                                likes: 999)) == [])
    }

    @Test func theIconsKeepTheirScalars() {
        #expect(Leveling.badgesById["collector"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x1F5C2, 0xFE0F])
        #expect(Leveling.badgesById["recruiter"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x1F39F, 0xFE0F])
        #expect(Leveling.badgesById["unstoppable"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x26A1])
    }

    // MARK: What is counted

    @Test(arguments: ["time", "list", "dataset", "game"])
    func manyADayScoreOnce(_ kind: String) {
        let rows = [Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1])]
        let s = Self.stats(Self.tracker(kind, "x"), rows)
        #expect(s.entries == 1 && s.activeDays == 1 && s.autoEntries == 0)
    }

    @Test func aNumberScoresPerEntry() {
        let rows = [Self.entry("a", ["date": "2026-10-18", "value": 1]), Self.entry("b", ["date": "2026-10-18", "value": 1])]
        let s = Self.stats(Self.tracker("number", "x"), rows)
        #expect(s.entries == 2 && s.activeDays == 1)
        // Entries under a tracker that is gone score as a number's.
        let gone = Self.leveling.deriveStats(
            LevelingInput(entriesByTracker: ["at://did:plc:me/to.atpota.tracker.list/gone": rows]), now: Self.now)
        #expect(gone.entries == 2 && gone.activeDays == 1 && gone.trackers == 0)
    }

    @Test func importedHistoryScoresNothing() {
        let s = Self.stats(Self.tracker("number", "x"), [
            Self.entry("a", ["date": "2026-10-01", "value": 1, "backfill": true]),
            Self.entry("b", ["date": "2026-10-02", "value": 1, "auto": true, "backfill": true]),
        ])
        #expect(s == LevelStats(trackers: 1))
    }

    @Test func anAutomaticEntry() {
        let s = Self.stats(Self.tracker("number", "x"), [Self.entry("a", ["date": "2026-10-01", "value": 1, "auto": true])])
        #expect(s.autoEntries == 1 && s.entries == 0 && s.activeDays == 1)
    }

    /// Node: a row with no day is one under its rkey, and no active day.
    @Test func rowsWithNoDay() {
        let s = Self.stats(Self.tracker("list", "x"), [
            Self.entry("a", ["value": 1]), Self.entry("b", ["date": "", "value": 1]), Self.entry("b", ["date": .null]),
        ])
        #expect(s.entries == 2 && s.activeDays == 0)
    }

    @Test func aLinkedStepEarnsNothing() {
        let project = Self.tracker("project", "p", ["milestones": [
            ["id": "1", "title": "By hand", "done": true],
            ["id": "2", "title": "Linked", "done": true, "trackerUri": "at://did:plc:me/to.atpota.tracker.number/x"],
            ["id": "3", "title": "Open", "done": false],
        ]])
        let linked = Self.tracker("project", "q", ["milestones": [
            ["id": "2", "title": "Linked", "done": true, "trackerUri": "at://did:plc:me/to.atpota.tracker.number/x"],
        ]])
        #expect(Self.stats(project, []).milestones == 1)
        #expect(Self.stats(linked, []).milestones == 0)
    }

    /// A streak is a number's or a clock's (sessions a day); a journal's isn't counted.
    @Test func streaks() {
        let goal: JSONValue = ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]]
        let days = ["2026-10-16", "2026-10-17", "2026-10-18"]
        func input(_ kinds: [String]) -> LevelingInput {
            let trackers = kinds.map { Self.tracker($0, $0, ["goal": goal]) }
            let rows = days.map { Self.entry($0, ["date": .string($0), "value": 1]) }
            return LevelingInput(trackers: trackers, entriesByTracker: Dictionary(uniqueKeysWithValues: trackers.map { ($0.uri, rows) }))
        }
        let two = Self.leveling.deriveStats(input(["number", "time"]), now: Self.now)
        #expect(two.streakSum == 6 && two.bestStreak == 3)
        let none = Self.leveling.deriveStats(input(["list", "dataset", "game"]), now: Self.now)
        #expect(none.streakSum == 0 && none.bestStreak == 0)
    }

    // MARK: Areas and the groups you named

    static let descriptorURI = "at://did:plc:me/space/to.atpota.tracker.group/3abc/did:plc:me/to.atpota.tracker.folder/self"

    @Test func foldersAndGroupNames() {
        let areas = [Self.folder("at://did:plc:me/to.atpota.tracker.folder/a"),
                     Self.folder("at://did:plc:me/to.atpota.tracker.folder/b")]
        let s = Self.leveling.deriveStats(LevelingInput(folders: areas + [Self.folder(Self.descriptorURI)]), now: Self.now)
        #expect(s.folders == 3 && s.groupNames == 1)
        let held = Self.folder("at://did:plc:me/to.atpota.tracker.folder/c", space: "at://did:plc:me/space/x/y")
        #expect(Self.leveling.deriveStats(LevelingInput(folders: [held]), now: Self.now).groupNames == 1)
    }

    @Test func theAreasLine() {
        func xp(_ folders: Int, _ groupNames: Int) -> (total: Int, sources: [XPSource]) {
            Leveling.computeXp(LevelStats(folders: folders, groupNames: groupNames))
        }
        #expect(xp(3, 1).total == 24)
        #expect(xp(3, 1).sources == [
            XPSource(key: "folder", label: "Areas", count: 2, xp: 16),
            XPSource(key: "groupFolder", label: "Groups you named", count: 1, xp: 8, each: 8),
        ])
        #expect(xp(3, 9).sources == [XPSource(key: "groupFolder", label: "Groups you named", count: 3, xp: 24, each: 8)])
        #expect(xp(1, -2).sources == [XPSource(key: "folder", label: "Areas", count: 1, xp: 8)])
    }

    /// 13 §20.2's row: 3 logs, 2 active days, 2 trackers and 3 folders, one a descriptor.
    @Test func everySource() {
        let s = LevelStats(entries: 3, activeDays: 2, trackers: 2, folders: 3, groupNames: 1)
        #expect(Leveling.computeXp(s).sources.map { "\($0.label) \($0.count) / \($0.xp)" }
            == ["Logs 3 / 36", "Active days 2 / 8", "Trackers 2 / 40", "Areas 2 / 16", "Groups you named 1 / 8"])
        let one = LevelStats(entries: 1, autoEntries: 1, activeDays: 1, streakSum: 1, bestStreak: 1, milestones: 1,
                             trackers: 1, folders: 2, groupNames: 1, challengesCreated: 1, challengesJoined: 1,
                             dashboards: 1, follows: 1, likes: 1, referrals: 1)
        #expect(Leveling.computeXp(one).sources.map { "\($0.key) \($0.label) \($0.xp)" } == [
            "entry Logs 12", "autoEntry Auto-tracked 3", "activeDay Active days 4", "milestone Milestones 30",
            "tracker Trackers 20", "folder Areas 8", "groupFolder Groups you named 8",
            "challengeCreated Challenges started 50", "challengeJoined Challenges joined 30", "follow Following 6",
            "like Likes given 2", "referral Referrals 100",
        ])
        #expect(Leveling.computeXp(one).total == 273)
    }

    // MARK: Workouts and imports (P8.5, P8.6)

    @Test func aWorkoutScoresAsAForm() {
        func derive(_ value: JSONObject) -> LevelingSummary {
            let t = Self.tracker("dataset", "wk", value)
            let rows = [("2026-10-16", false), ("2026-10-16", false), ("2026-10-17", false), ("2026-10-17", true)]
                .enumerated().map { i, row in
                    Self.entry("e\(i)", ["date": .string(row.0), "fields": [["key": "distance", "value": 5_000_000]]]
                        .merging(row.1 ? ["backfill": true] : [:]) { $1 })
                }
            return Self.leveling.derive(LevelingInput(trackers: [t], entriesByTracker: [t.uri: rows]), now: Self.now)
        }
        let workout = derive(["name": "Running", "entryMode": "workout", "sport": "run"])
        #expect(workout.stats?.entries == 2 && workout.stats?.activeDays == 2)
        #expect(workout == derive(["name": "Log"]))
    }

    @Test func imports() {
        let t = Self.tracker("dataset", "wk", ["entryMode": "workout", "sport": "run"])
        let rows = [
            Self.entry("a", ["date": "2026-10-17", "auto": true]), Self.entry("b", ["date": "2026-10-17", "auto": true]),
            Self.entry("c", ["date": "2026-10-18", "auto": true]),
            Self.entry("d", ["date": "2026-08-01", "auto": true, "backfill": true]),
            Self.entry("e", ["date": "2026-10-18"]),
        ]
        let got = Self.leveling.derive(LevelingInput(trackers: [t], entriesByTracker: [t.uri: rows]), now: Self.now)
        #expect(got.stats?.entries == 1 && got.stats?.autoEntries == 2 && got.stats?.activeDays == 2)
        #expect(got.xp == 46)
        #expect(got.sources == [
            XPSource(key: "entry", label: "Logs", count: 1, xp: 12),
            XPSource(key: "autoEntry", label: "Auto-tracked", count: 2, xp: 6),
            XPSource(key: "activeDay", label: "Active days", count: 2, xp: 8),
            XPSource(key: "tracker", label: "Trackers", count: 1, xp: 20),
        ])
    }

    // MARK: From an XP total

    @Test func fromATotal() {
        let level = Leveling.fromXp(4160)
        #expect(level.level == 9 && level.title == "Committed" && level.progress.toNext == 340)
        #expect(level.stats == nil && level.sources == [] && level.earnedIds == [] && level.earnedBadges == [])
        #expect(Leveling.fromXp(12345).progress.toNext == 1255)
        #expect(Leveling.fromXp(-1).xp == 0)
        #expect(Leveling.fromXp(999_999).level == 141)
    }

    // MARK: check-you's account

    struct Account {
        var input: LevelingInput
        var did: String

        /// A variant of `preview-london-2026-10-18T2020.json`, as the store holds it.
        init(_ variant: String) throws {
            let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
            let v = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue)
            let snapshot = try #require(v["snapshot"]?.objectValue)
            let did = try #require(v["did"]?.stringValue)
            func records(_ list: JSONValue?, _ collection: String) throws -> [RepoRecord] {
                try (list?.arrayValue ?? []).map {
                    try RepoRecord(persisted: $0.objectValue ?? [:], defaultCollection: collection, did: did)
                }
            }
            func count(_ key: String) -> Int { snapshot[key]?.arrayValue?.count ?? 0 }
            self.did = did
            input = try LevelingInput(
                trackers: records(snapshot["trackers"], "to.atpota.tracker.number"),
                entriesByTracker: (snapshot["entriesByTracker"]?.objectValue ?? [:])
                    .mapValues { try records($0, "to.atpota.tracker.entry") },
                folders: records(snapshot["folders"], "to.atpota.tracker.folder"),
                challenges: count("challenges"), participations: count("participations"), dashboards: count("dashboards"),
                follows: count("follows"), likes: count("likes"))
        }
    }

    @Test func thePreviewAccount() throws {
        let got = Self.leveling.derive(try Account("artboard").input, now: Self.now)
        #expect(got.xp == 4160 && got.level == 9 && got.title == "Committed")
        // Node.
        #expect(got.stats == LevelStats(entries: 282, activeDays: 58, streakSum: 18, bestStreak: 13, milestones: 5,
                                        trackers: 10, folders: 2, challengesCreated: 2, challengesJoined: 2, follows: 3))
        #expect(got.earnedIds == ["firstSteps", "onFire", "centurion", "collector", "finisher", "dedicated", "competitor"])
        #expect(got.earnedBadges.map(\.id) == got.earnedIds)
        #expect(got.sources.map(\.xp) == [3384, 232, 150, 200, 16, 100, 60, 18])
        #expect(got.progress.toNext == 340)
    }

    /// XP never reads the clock; the streak badges do.
    @Test func monthsLater() throws {
        let got = Self.leveling.derive(try Account("artboard").input, now: Self.at("2027-03-01T12:00:00Z"))
        #expect(got.xp == 4160)
        #expect(got.stats?.bestStreak == 0 && got.stats?.streakSum == 0)
        #expect(!got.earnedIds.contains("onFire"))
    }

    /// Node, for each account the fixture holds.
    @Test(arguments: [("count", 4160, 18), ("evening:2", 4172, 19), ("no-checkins", 4160, 18), ("random-due", 4160, 18),
                      ("dashboards", 4160, 18), ("metrics,private-fields", 4440, 18), ("workouts", 4520, 18),
                      ("areas", 4160, 18)])
    func everyAccount(_ variant: String, _ xp: Int, _ streakSum: Int) throws {
        let got = Self.leveling.derive(try Account(variant).input, now: Self.now)
        #expect(got.xp == xp && got.stats?.streakSum == streakSum && got.stats?.bestStreak == 13)
        #expect(got.earnedIds.contains("analyst") == (variant == "dashboards"))
    }

    /// check-preview-social: the social account is this one and one like.
    @Test func withALike() throws {
        var input = try Account("artboard").input
        input.likes = 1
        #expect(Self.leveling.derive(input, now: Self.now).xp == 4162)
    }

    /// The fixture has two areas; a group owner's descriptor is a line of its own.
    @Test func withAGroupNamed() throws {
        let account = try Account("artboard")
        #expect(Self.leveling.deriveStats(account.input, now: Self.now).groupNames == 0)
        var input = account.input
        let space = "at://\(account.did)/space/to.atpota.tracker.group/3crew"
        input.folders.append(Self.folder("\(space)/\(account.did)/to.atpota.tracker.folder/3crew", space: space))
        let got = Self.leveling.derive(input, now: Self.now)
        #expect(got.stats?.groupNames == 1 && got.stats?.folders == 3)
        #expect(got.xp == 4168)
        #expect(got.sources.first { $0.key == "folder" }?.count == 2)
        #expect(got.sources.first { $0.key == "groupFolder" }?.xp == 8)
    }
}
