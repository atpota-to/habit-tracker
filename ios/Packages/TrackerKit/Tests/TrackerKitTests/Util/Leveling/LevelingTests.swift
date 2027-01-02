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
        let nsid = "app.ethogram.\(kind)"
        return TrackerRef(uri: "at://\(me)/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, value: value)
    }

    static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://\(me)/app.ethogram.entry/\(rkey)", rkey: rkey, collection: "app.ethogram.entry",
                 value: value)
    }

    static func folder(_ uri: String, space: String? = nil) -> FolderRef {
        FolderRef(uri: uri, rkey: "f", collection: "app.ethogram.folder", space: space, value: ["name": "F"])
    }

    static func stats(_ t: TrackerRef, _ entries: [EntryRef]) -> LevelStats {
        leveling.deriveStats(LevelingInput(trackers: [t], entriesByTracker: [t.uri: entries]), now: now)
    }

    // MARK: The curve

    @Test func cumulative() {
        #expect([1, 2, 3, 4, 5, 6, 7, 10, 20, 30].map { LevelCurve.cumulativeXp(forLevel: $0) }
            == [0, 100, 300, 600, 1000, 1500, 2025, 3750, 11125, 21000])
        #expect(LevelCurve.cumulativeXp(forLevel: 0) == 0)
        #expect(LevelCurve.cumulativeXp(forLevel: -3) == 0)
    }

    /// 100 to 500 XP, then 25 more each time.
    @Test func aLevelCostsMoreThanTheLast() {
        func cost(_ level: Int) -> Int { LevelCurve.progress(LevelCurve.cumulativeXp(forLevel: level)).span }
        #expect((1 ... 9).map(cost) == [100, 200, 300, 400, 500, 525, 550, 575, 600])
        #expect((1 ... 400).allSatisfy { cost($0 + 1) > cost($0) })
    }

    @Test func levels() {
        let xp = [0, 1, 99, 100, 101, 299, 300, 599, 600, 1499, 1500, 2024, 2025, 3749, 3750, 12345, 999_999, -5]
        #expect(xp.map { LevelCurve.level(forXp: $0) } == [1, 1, 1, 2, 2, 2, 3, 3, 4, 5, 6, 6, 7, 9, 10, 21, 268, 1])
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
        #expect(LevelCurve.progress(12345) == LevelProgress(level: 21, xp: 12345, floor: 12000, ceil: 12900, into: 345,
                                                            span: 900, toNext: 555, pct: 0.38333333333333336))
        #expect(LevelCurve.progress(-5) == LevelCurve.progress(0))
        // The largest whole number a JS total holds, worked out in Node's
        // BigInt: as a Double the web's own `ceil` there is one short.
        #expect(LevelCurve.progress(9_007_199_254_740_991) == LevelProgress(
            level: 26_843_531, xp: 9_007_199_254_740_991, floor: 9_007_199_187_628_375, ceil: 9_007_199_858_717_025,
            into: 67_112_616, span: 671_088_650, toNext: 603_976_034, pct: 0.10000558942548052))
    }

    /// The AppView's XP is a server's number: no figure traps.
    @Test func extremesDoNotTrap() {
        let far = LevelCurve.progress(.max)
        #expect(far.into >= 0 && far.toNext > 0 && far.pct < 1)
        #expect(LevelCurve.cumulativeXp(forLevel: .max) == .max)
        #expect(LevelCurve.progress(.min).level == 1)
        #expect(Leveling.computeXp(LevelStats(trackers: 1, referrals: .max)).total == .max)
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
            "firstSteps", "onFire", "unstoppable", "streak100", "streak365", "centurion", "collector", "finisher", "project1",
            "days10", "dedicated", "days100", "days200", "days365", "comeback", "goal1", "goal5", "workouts10", "workouts50",
            "workouts150", "journal10", "journal50", "journal150", "hours10", "hours100", "hours500", "books1", "books12",
            "books24", "films1", "films12", "films24", "competitor", "connected", "analyst", "recruiter", "evangelist", "ambassador",
        ])
        #expect(Leveling.badges.map(\.atLeast) == [
            1, 7, 30, 100, 365, 100, 5, 1, 1, 10, 30, 100, 200, 365, 7, 1, 5, 10, 50, 150, 10, 50, 150, 10, 100, 500, 1, 12, 24, 1, 12, 24,
            1, 5, 1, 1, 3, 10,
        ])
        // A family asks for more of one thing each time.
        for steps in Dictionary(grouping: Leveling.badges.filter { $0.family != nil }, by: \.family).values {
            #expect(zip(steps, steps.dropFirst()).allSatisfy { $0.atLeast < $1.atLeast || $0.stat != $1.stat })
        }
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
        #expect(only(LevelStats(activeDays: 30)) == ["days10", "dedicated"])
        #expect(only(LevelStats(projectsFinished: 1)) == ["project1"])
        #expect(only(LevelStats(comebackDays: 10)) == ["comeback"])
        #expect(only(LevelStats(goalsReached: 5)) == ["goal1", "goal5"])
        #expect(only(LevelStats(workoutDays: 49)) == ["workouts10"])
        #expect(only(LevelStats(journalDays: 50)) == ["journal10", "journal50"])
        #expect(only(LevelStats(clockHours: 500)) == ["hours10", "hours100", "hours500"])
        #expect(only(LevelStats(books: 12)) == ["books1", "books12"])
        #expect(only(LevelStats(films: 1)) == ["films1"])
        #expect(only(LevelStats(challengesJoined: 1)) == ["competitor"])
        #expect(only(LevelStats(follows: 5)) == ["connected"])
        #expect(only(LevelStats(dashboards: 1)) == ["analyst"])
        #expect(only(LevelStats(autoEntries: 999, streakNow: 999, folders: 999, groupNames: 9, challengesCreated: 9,
                                likes: 999, checkpointsReached: 999)) == [])
    }

    @Test func theIconsKeepTheirScalars() {
        #expect(Leveling.badgesById["collector"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x1F5C2, 0xFE0F])
        #expect(Leveling.badgesById["recruiter"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x1F39F, 0xFE0F])
        #expect(Leveling.badgesById["unstoppable"].map { Array($0.icon.unicodeScalars.map(\.value)) } == [0x26A1])
    }

    // MARK: What is counted

    /// `check-leveling`'s logs: a day's number from 1 January 2026, written on
    /// `on`, and the XP they come to with the trackers' own left out.
    static func logged(_ day: Int, on: Int? = nil, _ extra: JSONObject = [:]) -> EntryRef {
        func key(_ n: Int) -> String { CheckinModel.text(ofDay: CheckinModel.number(ofDay: "2026-01-01")! + n) }
        return entry("e\(day)-\(on ?? day)", ["date": .string(key(day)), "value": 1, "createdAt": .string("\(key(on ?? day))T12:00:00.000Z")]
            .merging(extra) { $1 })
    }

    static func logsXp(_ lists: [EntryRef]..., kind: String = "number") -> Int { logsXp(lists, kind: kind) }
    static func logsXp(_ lists: [[EntryRef]], kind: String = "number") -> Int {
        let trackers = lists.indices.map { tracker(kind, "t\($0)") }
        let input = LevelingInput(trackers: trackers, entriesByTracker: Dictionary(uniqueKeysWithValues: zip(trackers.map(\.uri), lists)))
        return leveling.derive(input, now: now).sources.filter { ["day", "auto", "week"].contains($0.key) }.reduce(0) { $0 + $1.xp }
    }

    @Test func aDayPaysForItsFirstFourTrackers() {
        #expect((1 ... 7).map { Self.logsXp(Array(repeating: [Self.logged(8)], count: $0)) } == [20, 30, 36, 40, 40, 40, 40])
        #expect([(0, 0), (1, 1), (9, 9), (0, 1), (1, 2), (4, 9)].map { XPWeights.day(byHand: $0.0, of: $0.1) } == [0, 20, 40, 10, 25, 40])
        #expect(XPWeights.dayMost == 40)
    }

    @Test(arguments: ["time", "list", "dataset", "game", "number"])
    func manyRowsADayAreOneTracker(_ kind: String) {
        #expect(Self.logsXp([Self.logged(8), Self.logged(8, on: 9), Self.logged(8, ["auto": true])], kind: kind) == 20, "by hand wins")
        #expect(Self.logsXp([Self.logged(8, ["auto": true])], kind: kind) == 10)
        #expect(Self.logsXp([Self.logged(8, ["auto": true])], [Self.logged(8)], kind: kind) == 25)
        #expect(Self.logsXp([Self.logged(8, ["auto": true, "backfill": true])], kind: kind) == 0)
    }

    /// More than seven days after its day, or more than one before it.
    @Test func aLogWrittenLate() {
        #expect([0, 1, 7, 8, 200].map { Self.logsXp([Self.logged(50, on: 50 + $0)]) } == [20, 20, 20, 0, 0])
        #expect([-1, -2, -40].map { Self.logsXp([Self.logged(50, on: 50 + $0)]) } == [20, 0, 0])
        #expect(Self.logsXp([Self.entry("a", ["date": "soon"]), Self.entry("b", [:])]) == 0)
        #expect(Self.logsXp([Self.entry("a", ["date": "2026-01-06"])]) == 20, "with no time of its own it is taken at its word")
        // The day in UTC, whatever the time was written as: check-leveling's edges.
        func on(_ createdAt: JSONValue) -> Int { Self.logsXp([Self.entry("a", ["date": "2026-01-06", "createdAt": createdAt])]) }
        #expect(on("2026-01-13T23:30:00.000Z") == 20 && on("2026-01-13T23:30:00-05:00") == 0 && on("2026-01-05T01:00:00+02:00") == 0)
        let s = Self.stats(Self.tracker("number", "x"), [Self.logged(50, on: 90)])
        #expect(s.entries == 1 && s.activeDays == 1, "it still counts toward the badges")
    }

    /// Four days of a Monday-start week. Day 4 is Monday 5 January.
    @Test func aFullWeek() {
        func week(_ days: Int...) -> Int { Self.logsXp([days.map { Self.logged($0) }]) - 20 * days.count }
        #expect(week(4, 5, 6) == 0 && week(4, 5, 6, 7) == 30 && week(4, 5, 6, 7, 8, 9, 10) == 30)
        #expect(week(4, 5, 6, 10) == 30 && week(4, 5, 6, 11) == 0 && week(9, 10, 11, 12) == 0)
        #expect(Self.logsXp([Self.logged(4), Self.logged(5)], [Self.logged(6), Self.logged(7, ["auto": true])]) == 100, "any trackers, an app's too")
    }

    /// What can be made in one sitting counts only so often.
    @Test func theCaps() {
        let (total, sources) = Leveling.computeXp(LevelStats(trackers: 30, folders: 9, challengesCreated: 9, challengesJoined: 40, follows: 500, likes: 5000))
        #expect(sources.map { "\($0.key) \($0.count) of \($0.of ?? 0)" }
            == ["tracker 5 of 30", "folder 5 of 9", "challengeCreated 5 of 9", "challengeJoined 10 of 40", "follow 20 of 500", "like 100 of 5000"])
        #expect(total == 1010)
        #expect(Leveling.computeXp(LevelStats(referrals: 40)).total == 4000, "every friend counts")
    }

    /// The first three a day; with no day they share one.
    @Test func aProjectsSteps() {
        func steps(_ days: Int?...) -> XPSource? {
            let list = days.map { day -> JSONValue in
                var step: JSONObject = ["title": "x", "done": true]
                if let day { step["doneAt"] = Self.logged(day).value["createdAt"] }
                return .object(step)
            }
            let t = Self.tracker("project", "p", ["milestones": .array(list)])
            return Self.leveling.derive(LevelingInput(trackers: [t]), now: Self.now).sources.first { $0.key == "milestone" }
        }
        #expect(steps(1, 2, 3)?.xp == 90 && steps(1, 1, 1, 1, 1)?.xp == 90 && steps(1, 1, 1, 1, 2)?.xp == 120)
        #expect(steps(1, 1, 1, 1, 1)?.of == 5 && steps(1, 2)?.of == nil && steps(nil, nil, nil, nil)?.xp == 90)
    }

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
            LevelingInput(entriesByTracker: ["at://did:plc:me/app.ethogram.list/gone": rows]), now: Self.now)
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
            ["id": "2", "title": "Linked", "done": true, "trackerUri": "at://did:plc:me/app.ethogram.number/x"],
            ["id": "3", "title": "Open", "done": false],
        ]])
        let linked = Self.tracker("project", "q", ["milestones": [
            ["id": "2", "title": "Linked", "done": true, "trackerUri": "at://did:plc:me/app.ethogram.number/x"],
        ]])
        #expect(Self.stats(project, []).milestones == 1)
        #expect(Self.stats(linked, []).milestones == 0)
    }

    static let streakGoal: JSONValue = ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]]

    /// The last `n` days up to `ending`, a log on each.
    static func daily(_ n: Int, ending: String = "2026-10-18") -> [EntryRef] {
        let cal = leveling.cal, last = cal.parseLocal(day: ending)!
        return (0..<n).map { entry("e\($0)", ["date": .string(cal.dayKey(cal.addingDays(-$0, to: last))), "value": 1]) }
    }

    /// Every tracker with a streak goal, whatever it is made of; none without.
    @Test(arguments: ["number", "time", "list", "dataset", "game"])
    func streaksOnATracker(_ kind: String) {
        let t = Self.tracker(kind, "x", ["goal": Self.streakGoal])
        #expect(Self.stats(t, Self.daily(30)).bestStreak == 30)
        #expect(Self.stats(Self.tracker(kind, "x"), Self.daily(30)).bestStreak == 0)
    }

    /// The longest there has been: a break takes nothing back.
    @Test func aStreakThatEnded() {
        let t = Self.tracker("number", "x", ["goal": Self.streakGoal])
        let rows = Self.daily(31, ending: "2026-08-20") + Self.daily(3)
        let got = Self.leveling.derive(LevelingInput(trackers: [t], entriesByTracker: [t.uri: rows]), now: Self.now)
        #expect(got.stats?.bestStreak == 31 && got.earnedIds.contains("unstoppable"))
        // Nothing after today counts.
        #expect(Self.stats(t, Self.daily(9, ending: "2026-10-20")).bestStreak == 7)
    }

    static func occurrence(_ id: String, _ day: String) -> OccurrenceRecord {
        OccurrenceRecord(rkey: "\(id)-\(day)-1", value: ["checkin": .string(id), "date": .string(day), "n": 1, "finishedAt": .string("\(day)T20:00:00.000Z")])
    }

    /// A check-in's by its own rules (a rest day a week), and it outlives the
    /// check-in.
    @Test func streaksOnACheckin() {
        let days = Self.daily(12).compactMap { $0.value["date"]?.stringValue }.filter { $0 != "2026-10-14" }
        let evening = CheckinsValue(raw: ["checkins": [["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "times", "count": 1]]]])
        let records = days.map { Self.occurrence("evening", $0) }
        func best(_ checkins: CheckinsValue?, _ records: [OccurrenceRecord], _ memory: Leveling.Memory = .init()) -> Int {
            Self.leveling.deriveStats(LevelingInput(checkins: checkins, occurrences: records), now: Self.now, memory: memory).bestStreak
        }
        #expect(best(evening, records) == 11)
        #expect(best(CheckinsValue(raw: ["checkins": []]), records) == 11 && best(nil, records) == 11, "the check-in removed")
        #expect(best(evening, []) == 0 && best(evening, [OccurrenceRecord(value: [:])]) == 0)
        let memory = Leveling.Memory()
        #expect(best(evening, records, memory) == 11 && best(evening, Array(records.prefix(3)), memory) == 3 && best(evening, records, memory) == 11)
        #expect(Self.leveling.derive(LevelingInput(checkins: evening, occurrences: records), now: Self.now).xp == 0, "a badge, never XP")
    }

    /// check-leveling: a weekly goal's weeks are seven days each and a monthly
    /// one's months thirty, from the second on.
    @Test(arguments: [("weekly", 1, 1), ("weekly", 2, 14), ("weekly", 5, 35), ("monthly", 1, 1), ("monthly", 3, 90), ("daily", 9, 9)])
    func aStreakIsInDays(_ frequency: String, _ n: Int, _ days: Int) {
        let step = frequency == "weekly" ? 7 : frequency == "monthly" ? 30 : 1
        let t = Self.tracker("number", "x", ["goal": ["type": "streak", "cadence": ["frequency": .string(frequency), "timesPerPeriod": 1]]])
        let cal = Self.leveling.cal, last = cal.parseLocal(day: "2026-10-18")!
        let rows = (0..<n).map { Self.entry("e\($0)", ["date": .string(cal.dayKey(cal.addingDays(-$0 * step, to: last))), "value": 1]) }
        let s = Self.stats(t, rows)
        #expect(s.bestStreak == days && s.streakNow == days)
        var archived = t
        archived.value["archivedAt"] = "2026-10-18T10:00:00.000Z"
        let put = Self.stats(archived, rows)
        #expect(put.bestStreak == days && put.streakNow == 0, "one put away has none going")
    }

    // MARK: What the badges count

    @Test func daysAfterComingBack() {
        func days(_ list: Int...) -> Int { Self.stats(Self.tracker("number", "x"), list.map { Self.logged($0) }).comebackDays }
        #expect(days(1, 2, 3) == 0 && days(1, 15, 16) == 0, "fourteen days on is no break")
        #expect(days(1, 16) == 1 && days(1, 16, 17, 45) == 3 && days(1, 16, 17, 46) == 2, "within thirty days of it")
        #expect(days(1, 16, 40, 60, 61, 62) == 4, "the best of them")
    }

    @Test func whatTheDaysWere() {
        let rows = [Self.logged(1), Self.logged(1, on: 2), Self.logged(3)]
        #expect(Self.stats(Self.tracker("list", "x", ["inputMethod": "note"]), rows).journalDays == 2)
        #expect(Self.stats(Self.tracker("list", "x", ["inputMethod": "choice"]), rows).journalDays == 0, "a list you pick from")
        #expect(Self.stats(Self.tracker("dataset", "x", ["entryMode": "workout"]), rows).workoutDays == 2)
        let hours = Self.stats(Self.tracker("time", "x"), [Self.logged(1, ["value": 3000]), Self.logged(1, ["value": 4100]), Self.logged(2, ["value": -9])])
        #expect(hours.clockHours == 1, "whole hours of them all")
        for shelf in LibraryID.allCases {
            let t = Self.tracker("number", "x", ["connection": .object(Library.libraryConnection(shelf.rawValue) ?? [:])])
            let read = Self.stats(t, [Self.logged(1, ["value": 2, "auto": true]), Self.logged(9, ["value": 3, "auto": true])])
            #expect(read.books == (shelf == .books ? 5 : 0) && read.films == (shelf == .films ? 5 : 0))
        }
    }

    // MARK: What was reached

    static func reached(_ list: (String, String)...) -> JSONValue {
        .array(list.map { ["kind": .string($0.0), "value": 1, "at": .string("\($0.1)T12:00:00.000Z")] })
    }

    /// check-leveling: the best one a month on each tracker, then the month's
    /// best three.
    @Test func whatWasReachedEarns() {
        func got(_ lists: JSONValue...) -> LevelingSummary {
            Self.leveling.derive(LevelingInput(trackers: lists.enumerated().map { Self.tracker("number", "t\($0)", ["reached": $1]) }), now: Self.now)
        }
        func xp(_ g: LevelingSummary) -> Int { g.sources.filter { ["goal", "project", "checkpoint"].contains($0.key) }.reduce(0) { $0 + $1.xp } }
        #expect(xp(got(Self.reached(("goal", "2026-03-02")))) == 100 && xp(got(Self.reached(("project", "2026-03-02")))) == 100)
        #expect(xp(got(Self.reached(("checkpoint", "2026-03-02")))) == 25)
        let one = got(Self.reached(("checkpoint", "2026-03-02"), ("goal", "2026-03-30"), ("checkpoint", "2026-04-01")))
        #expect(xp(one) == 125 && one.stats?.goalsReached == 1 && one.stats?.checkpointsReached == 2 && one.stats?.scoredCheckpoints == 1)
        let goal = Self.reached(("goal", "2026-03-02")), mark = Self.reached(("checkpoint", "2026-03-09"))
        let many = got(goal, mark, goal, mark, mark)
        #expect(xp(many) == 225, "a month's best three")
        #expect(many.sources.first { $0.key == "checkpoint" } == XPSource(key: "checkpoint", label: "Checkpoints reached", count: 1, xp: 25, each: 25, of: 3))
        #expect(YouSettings.reachedCut(many.sources) && !YouSettings.reachedCut(got(goal).sources))
        #expect(xp(got(Self.reached(("streak", "2026-03-02")), "soon", ["soon"])) == 0)
        #expect(got(goal).publicXp == 120)
    }

    // MARK: Yours, and what other people see

    @Test func whatIsInASpaceCountsForYouAlone() {
        let me = "did:plc:me/app.ethogram", at = "at:space/did:plc:me/app.ethogram.group/3abc/\(me)"
        let mine = TrackerRef(uri: "\(at).number/a", rkey: "a", collection: "app.ethogram.number", value: [:])
        let seen = TrackerRef(uri: "at://\(me).number/b", rkey: "b", collection: "app.ethogram.number", value: [:])
        let log = Self.entry("e", ["date": "2026-10-18", "value": 1])
        let got = Self.leveling.derive(LevelingInput(
            trackers: [mine, seen], entriesByTracker: [mine.uri: [log], seen.uri: [log]], folders: [Self.folder("\(at).folder/self")],
            challenges: 1, participations: 1, spaceChallenges: 1, spaceParticipations: 1), now: Self.now)
        // check-leveling's figures.
        #expect(got.xp == 2 * 20 + 30 + 8 + 50 + 30)
        #expect(got.publicXp == 20 + 20 && got.privateXp == got.xp - 40 && got.publicLevel == 1)
        let open = Self.leveling.derive(LevelingInput(trackers: [seen], entriesByTracker: [seen.uri: [log]], challenges: 1), now: Self.now)
        #expect(open.publicXp == open.xp && open.privateXp == 0)
    }

    @Test func theHigherOfTheTwo() {
        let t = Self.tracker("number", "x")
        let local = Self.leveling.derive(LevelingInput(trackers: [t], entriesByTracker: [t.uri: Self.daily(5)]), now: Self.now)
        #expect(local.xp == 150 && local.level == 2)
        for remote in [nil, 0, 84, 100] as [Int?] { #expect(Leveling.own(local, remote: remote) == local) }
        let more = Leveling.own(local, remote: 300)
        #expect(more.xp == 300 && more.level == 3 && more.publicLevel == 3 && more.title == "Habitual")
        #expect(more.sources == local.sources && more.earnedIds == local.earnedIds && more.stats == local.stats)
        #expect(Leveling.own(local, remote: .max).xp > 1 << 61)
    }

    // MARK: Areas and the groups you named

    static let descriptorURI = "at:space/did:plc:me/app.ethogram.group/3abc/did:plc:me/app.ethogram.folder/self"

    @Test func foldersAndGroupNames() {
        let areas = [Self.folder("at://did:plc:me/app.ethogram.folder/a"),
                     Self.folder("at://did:plc:me/app.ethogram.folder/b")]
        let s = Self.leveling.deriveStats(LevelingInput(folders: areas + [Self.folder(Self.descriptorURI)]), now: Self.now)
        #expect(s.folders == 3 && s.groupNames == 1)
        let held = Self.folder("at://did:plc:me/app.ethogram.folder/c", space: "at:space/did:plc:me/x/y")
        #expect(Self.leveling.deriveStats(LevelingInput(folders: [held]), now: Self.now).groupNames == 1)
    }

    @Test func theAreasLine() {
        func xp(_ folders: Int, _ groupNames: Int) -> (total: Int, sources: [XPSource]) {
            Leveling.computeXp(LevelStats(folders: folders, groupNames: groupNames))
        }
        #expect(xp(3, 1).total == 24)
        #expect(xp(3, 1).sources == [
            XPSource(key: "folder", label: "Areas", count: 2, xp: 16, each: 8),
            XPSource(key: "groupFolder", label: "Circles you named", count: 1, xp: 8, each: 8),
        ])
        #expect(xp(3, 9).sources == [XPSource(key: "groupFolder", label: "Circles you named", count: 3, xp: 24, each: 8)])
        #expect(xp(1, -2).sources == [XPSource(key: "folder", label: "Areas", count: 1, xp: 8, each: 8)])
        // They share the five, areas first.
        #expect(xp(7, 4).sources.map { "\($0.key) \($0.count) of \($0.of ?? 0)" } == ["folder 3 of 0", "groupFolder 2 of 4"])
    }

    /// 13 §20.2's row: 2 days, 2 trackers and 3 folders, one a descriptor.
    @Test func everySource() {
        let s = LevelStats(trackers: 2, folders: 3, groupNames: 1, handDays: 2, handXp: 50)
        #expect(Leveling.computeXp(s).sources.map { "\($0.label) \($0.count) / \($0.xp)" }
            == ["Days logged 2 / 50", "Trackers 2 / 40", "Areas 2 / 16", "Circles you named 1 / 8"])
        let one = LevelStats(entries: 1, autoEntries: 1, activeDays: 1, bestStreak: 1, streakNow: 1, milestones: 1,
                             trackers: 1, folders: 2, groupNames: 1, challengesCreated: 1, challengesJoined: 1,
                             dashboards: 1, follows: 1, likes: 1, referrals: 1, comebackDays: 1, workoutDays: 1, journalDays: 1,
                             clockHours: 1, books: 1, films: 1, goalsReached: 1, projectsFinished: 1, checkpointsReached: 1,
                             handDays: 1, handXp: 20, autoDays: 1, autoXp: 5, fullWeeks: 1, scoredSteps: 1, scoredGoals: 1,
                             scoredProjects: 1, scoredCheckpoints: 1)
        #expect(Leveling.computeXp(one).sources.map { "\($0.key) \($0.label) \($0.xp)" } == [
            "day Days logged 20", "auto Auto-tracked 5", "week Full weeks 30", "milestone Milestones 30",
            "goal Goals reached 100", "project Projects finished 100", "checkpoint Checkpoints reached 25",
            "tracker Trackers 20", "folder Areas 8", "groupFolder Circles you named 8",
            "challengeCreated Challenges started 50", "challengeJoined Challenges joined 30", "follow Following 6",
            "like Likes given 2", "referral Referrals 100",
        ])
        #expect(Leveling.computeXp(one).total == 534)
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
        #expect(workout.stats?.entries == 2 && workout.stats?.activeDays == 2 && workout.stats?.workoutDays == 2)
        let form = derive(["name": "Log"])
        #expect(workout.xp == form.xp && workout.sources == form.sources && form.stats?.workoutDays == 0)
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
        // The 17th an app's alone, the 18th by hand as well.
        #expect(got.xp == 50)
        #expect(got.sources == [
            XPSource(key: "day", label: "Days logged", count: 1, xp: 20),
            XPSource(key: "auto", label: "Auto-tracked", count: 1, xp: 10),
            XPSource(key: "tracker", label: "Trackers", count: 1, xp: 20, each: 20),
        ])
    }

    // MARK: From an XP total

    @Test func fromATotal() {
        let level = Leveling.fromXp(4160)
        #expect(level.level == 10 && level.title == "Dedicated" && level.progress.toNext == 215)
        #expect(level.stats == nil && level.sources == [] && level.earnedIds == [] && level.earnedBadges == [])
        #expect(Leveling.fromXp(12345).progress.toNext == 555)
        #expect(Leveling.fromXp(-1).xp == 0)
        #expect(Leveling.fromXp(999_999).level == 268)
    }

    // MARK: check-you's account

    struct Account {
        var input: LevelingInput
        var did: String
        /// `input` with the account's check-ins and their occurrences.
        var withCheckins: LevelingInput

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
                trackers: records(snapshot["trackers"], "app.ethogram.number"),
                entriesByTracker: (snapshot["entriesByTracker"]?.objectValue ?? [:])
                    .mapValues { try records($0, "app.ethogram.entry") },
                folders: records(snapshot["folders"], "app.ethogram.folder"),
                challenges: count("challenges"), participations: count("participations"), dashboards: count("dashboards"),
                follows: count("follows"), likes: count("likes"))
            withCheckins = input
            withCheckins.checkins = snapshot["checkins"]?.objectValue?["value"]?.objectValue.map(CheckinsValue.init(raw:))
            withCheckins.occurrences = try records(snapshot["checkinRecords"], "app.ethogram.checkin").map(OccurrenceRecord.init)
        }
    }

    @Test func thePreviewAccount() throws {
        let got = Self.leveling.derive(try Account("artboard").input, now: Self.now)
        #expect(got.xp == 2870 && got.level == 8 && got.title == "Committed")
        // Node.
        #expect(got.stats == LevelStats(entries: 282, activeDays: 58, bestStreak: 42, streakNow: 42, milestones: 5,
                                        trackers: 10, folders: 2, challengesCreated: 2, challengesJoined: 2, follows: 3,
                                        journalDays: 15, clockHours: 28, handDays: 58, handXp: 2186, fullWeeks: 8, scoredSteps: 5))
        #expect(got.earnedIds == ["firstSteps", "onFire", "unstoppable", "centurion", "collector", "finisher", "days10", "dedicated",
                                  "journal10", "hours10", "competitor"])
        #expect(got.earnedBadges.map(\.id) == got.earnedIds)
        #expect(got.sources.map(\.xp) == [2186, 240, 150, 100, 16, 100, 60, 18])
        #expect(got.progress.toNext == 280)
    }

    /// XP never reads the clock, and time takes no streak badge back.
    @Test func monthsLater() throws {
        let got = Self.leveling.derive(try Account("artboard").input, now: Self.at("2027-03-01T12:00:00Z"))
        #expect(got.xp == 2870 && got.stats?.bestStreak == 42 && got.stats?.streakNow == 0 && got.earnedIds.contains("unstoppable"))
    }

    /// With its check-ins, whose 31 is under a weekly goal's six weeks.
    @Test func withItsCheckins() throws {
        let account = try Account("artboard")
        let got = Self.leveling.derive(account.withCheckins, now: Self.now)
        #expect(got.stats?.bestStreak == 42 && got.xp == 2870 && got.publicXp == 2870)
        var alone = account.withCheckins
        (alone.trackers, alone.entriesByTracker) = ([], [:])
        let own = Self.leveling.deriveStats(alone, now: Self.now)
        #expect(own.bestStreak == 31)
    }

    /// Node, for each account the fixture holds.
    @Test(arguments: [("count", 2870), ("evening:2", 2870), ("no-checkins", 2870), ("random-due", 2870), ("dashboards", 2870),
                      ("metrics,private-fields", 2970), ("workouts", 2900), ("areas", 2870)])
    func everyAccount(_ variant: String, _ xp: Int) throws {
        let got = Self.leveling.derive(try Account(variant).input, now: Self.now)
        #expect(got.xp == xp && got.stats?.bestStreak == 42)
        #expect(got.earnedIds.contains("analyst") == (variant == "dashboards"))
        #expect(got.stats?.workoutDays == (variant == "workouts" ? 25 : 0))
    }

    /// check-preview-social: the social account is this one and one like.
    @Test func withALike() throws {
        var input = try Account("artboard").input
        input.likes = 1
        #expect(Self.leveling.derive(input, now: Self.now).xp == 2872)
    }

    /// The fixture has two areas; a group owner's descriptor is a line of its own.
    @Test func withAGroupNamed() throws {
        let account = try Account("artboard")
        #expect(Self.leveling.deriveStats(account.input, now: Self.now).groupNames == 0)
        var input = account.input
        let space = "at:space/\(account.did)/app.ethogram.group/3crew"
        input.folders.append(Self.folder("\(space)/\(account.did)/app.ethogram.folder/3crew", space: space))
        let got = Self.leveling.derive(input, now: Self.now)
        #expect(got.stats?.groupNames == 1 && got.stats?.folders == 3)
        #expect(got.xp == 2878)
        #expect(got.sources.first { $0.key == "folder" }?.count == 2)
        #expect(got.sources.first { $0.key == "groupFolder" }?.xp == 8)
    }
}
