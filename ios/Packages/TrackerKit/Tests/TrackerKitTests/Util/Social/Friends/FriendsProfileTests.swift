// Someone's profile: its tabs, counts, streak and tiles, and Discover's kinds
// (docs/ios/port/06-utils-social.md §5.5, §5.10; scripts/check-friends.mjs and
// check-preview-social.mjs). 20:20 on Sunday 18 October 2026 in London. Rows
// marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsProfileTests {
    typealias B = FriendsBench
    typealias P = FriendsProfile

    static func tile(_ row: DiscoveryRow, _ entries: [EntryRef], partial: Bool = false, _ viewer: UnitsViewer = B.metric) -> TrackerTile {
        P.trackerTile(row, entries: entries, now: B.NOW, partial: partial, dates: B.dates, locale: B.us, viewer: viewer)
    }

    static func tile(_ name: String, partial: Bool = false, _ viewer: UnitsViewer = B.metric) throws -> TrackerTile {
        tile(try B.preview.row(name), try B.preview.entries(name), partial: partial, viewer)
    }

    static func row(_ kind: String, _ record: JSONObject) -> DiscoveryRow {
        DiscoveryRow(uri: "at://x/\(B.NS).\(kind)/y", did: "x", kind: kind, record: record)
    }

    static func entry(_ rkey: String, _ date: String, _ value: JSONObject) -> EntryRef {
        B.record("entry", rkey, did: "x", ["date": .string(date)].merging(value) { $1 })
    }

    static func goal(_ row: DiscoveryRow, _ viewer: UnitsViewer = B.metric) -> String { P.goalPhrase(row, locale: B.us, viewer: viewer) }
    static func line(_ row: DiscoveryRow, _ viewer: UnitsViewer = B.metric) -> String { P.discoverLine(row, locale: B.us, viewer: viewer) }

    // MARK: The head

    @Test func tabs() {
        #expect(P.profileTab(nil) == .trackers)
        #expect(P.profileTab("") == .trackers)
        for tab in ProfileTab.allCases { #expect(P.profileTab(tab.rawValue) == tab) }
        #expect(P.profileTab("activity") == .checkIns)
        #expect(P.profileTab("checkins") == .checkIns)
        #expect(P.profileTab("People") == .followers)
        #expect(P.profileTab("CHECK-INS") == .checkIns)
        #expect(P.profileTab("nonsense") == nil)
        #expect(P.profileTabs.map(\.label) == ["Trackers", "Check-ins", "Badges"])
        #expect(P.profileTabs.map(\.value) == [.trackers, .checkIns, .badges])
        #expect(P.peopleTabs == [.followers, .following])
        #expect(P.isPeopleTab(.followers) && P.isPeopleTab(.following))
        #expect(!P.isPeopleTab(.badges) && !P.isPeopleTab(nil))
    }

    /// Every tab the profile draws is a route, and an older link's tab maps to one.
    @Test func routedTabs() {
        for tab in P.profileTabs.map(\.value) + P.peopleTabs {
            #expect(Permalinks.profileTabs.contains(tab.rawValue))
            #expect(Permalinks.parseRecordRoute("/profile/\(B.mira.did)/\(tab.rawValue)")
                == .profile(actor: B.mira.did, tab: tab.rawValue))
        }
        for tab in ["activity", "people", "checkins"] {
            #expect(Permalinks.parseRecordRoute("/profile/\(B.mira.did)/\(tab)") == .profile(actor: B.mira.did, tab: tab))
            #expect(P.profileTab(tab) != nil)
        }
    }

    /// A figure when it is known, a plain word when it isn't.
    @Test func counts() {
        let rows: [(Double, Bool, String, String, String)] = [
            (212, true, "followers", "212", "followers"), (1, true, "followers", "1", "follower"),
            (180, true, "following", "180", "following"), (1, true, "following", "1", "following"),
            (1234, true, "followers", "1,234", "followers"), (-3, true, "followers", "0", "followers"),
            (0, false, "followers", "", "Followers"), (0, false, "following", "", "Following"),
        ]
        for (n, known, noun, figure, word) in rows {
            #expect(P.countWords(n, known: known, noun: noun, locale: B.us) == CountWords(figure: figure, noun: word))
        }
    }

    @Test func level() {
        for (xp, words) in [(9000, "Level 13 · Dedicated"), (9100, "Level 14 · Dedicated"), (50, "Level 1 · Sprout"),
                            (100, "Level 2 · Sprout"), (0, "")] as [(Double, String)] {
            #expect(P.levelChip(xp: xp) == words)
        }
        #expect(P.levelChip(xp: nil) == "" && P.levelChip(xp: .nan) == "")
    }

    @Test func streak() throws {
        #expect(P.streakWords(length: 23, unit: .day) == "23-day streak" && P.streakWords(length: 6, unit: .week) == "6-week streak")
        #expect(P.streakWords(length: 1, unit: .day) == "1-day streak")
        #expect(P.streakWords(nil) == "")
        // Shown only when its owner chose to (D-10, D-16).
        func best(_ show: Bool?) -> (length: Int, unit: SchedulePeriod)? {
            P.bestStreak(showStreak: show, config: B.preview.checkins, records: B.preview.records, now: B.NOW, model: B.model)
        }
        #expect(best(false) == nil)
        #expect(best(nil) == nil)
        let streak = try #require(best(true))
        #expect(streak.length >= 23 && streak.unit == .day)
    }

    // MARK: Tiles

    @Test func tiles() throws {
        let run = try Self.tile("Run")
        #expect(run.title == "Run" && run.value == "14.1" && run.unit == "km" && run.note == "this week" && run.color == "brick")
        #expect(P.tileLabel(run) == "Run, 14.1 km this week")
        let reading = try Self.tile("Reading")
        #expect(reading.value == "4h 31m" && reading.note == "this week")
        #expect(try Self.tile("Garden log").quote?.text.contains("Garlic in") == true)
        let stretch = try Self.tile("Stretch")
        #expect(stretch.value == "5" && stretch.unit == "days")
        let reno = Self.tile(try B.preview.row("Kitchen reno"), [])
        #expect(reno.value == "5" && reno.unit == "of 9 steps")
        let weight = try Self.tile("Weight")
        #expect(weight.value == "71.4" && weight.unit == "kg" && weight.note == "today" && weight.color == "grey")
        let earlier = try B.preview.entries("Water").filter { ($0.entry.date ?? "") < "2026-10-18" }
        let water = Self.tile(try B.preview.row("Water"), earlier)
        #expect(water.value == "8" && water.note == "last logged")
        // Entries that may not reach Monday say "lately".
        let lately = try Self.tile("Run", partial: true)
        #expect(lately.value == "14.1" && lately.note == "lately")
        #expect(try Self.tile("Stretch", partial: true).note == "lately")
    }

    /// The store lists the oldest first, the AppView the newest.
    @Test func latest() throws {
        let garden = try B.preview.row("Garden log"), entries = try B.preview.entries("Garden log")
        #expect(Self.tile(garden, entries).quote == Self.tile(garden, entries.reversed()).quote)
        let day = [Self.entry("a", "2026-10-18", ["createdAt": "2026-10-18T09:00:00", "note": "Morning"]),
                   Self.entry("b", "2026-10-18", ["createdAt": "2026-10-18T18:00:00", "note": "Evening"])]
        #expect(P.latestEntry(day, cal: B.cal)?.rkey == "b" && P.latestEntry(day.reversed(), cal: B.cal)?.rkey == "b")
        #expect(P.latestEntry([], cal: B.cal) == nil)
    }

    /// Nothing public this week: what it says of itself.
    @Test func emptyTile() {
        var steps = Self.row("number", ["name": "Steps", "description": "Ten thousand a day.", "inputMethod": "counter", "color": "moss"])
        steps.name = "Steps"
        let tile = Self.tile(steps, [])
        #expect(tile.value == nil && tile.note == "Ten thousand a day." && tile.color == "moss")
        // An entry from before Monday says nothing of this week.
        let old = Self.tile(Self.row("time", ["name": "Reading"]), [Self.entry("a", "2026-10-11", ["value": 600])])
        #expect(old.value == nil && old.note == "")
        #expect(P.tileLabel(nil) == "")
    }

    @Test func tileKinds() {
        func ratings(_ rating: JSONObject) -> TrackerTile {
            Self.tile(Self.row("number", ["inputMethod": "rating", "rating": .object(rating)]),
                      [3, 4, 4].enumerated().map { Self.entry("\($0)", "2026-10-1\(3 + $0)", ["value": .int($1)]) })
        }
        let mood = ratings(["min": 1, "max": 5])
        #expect(mood.value == "3.7" && mood.unit == "of 5" && mood.note == "average this week")
        // A rating that names no top says no "of".
        let bare = Self.tile(Self.row("number", ["inputMethod": "rating", "rating": ["min": 1]]),
                             [Self.entry("a", "2026-10-13", ["value": 3]), Self.entry("b", "2026-10-14", ["value": 3])])
        #expect(bare.value == "3.0" && bare.unit.isEmpty && bare.note == "average this week")
        let mean = Self.tile(Self.row("number", ["inputMethod": "value", "unit": "km", "scale": 1,
                                                 "goal": ["type": "reach", "aggregation": "mean", "targetValue": 60]]),
                             [Self.entry("a", "2026-10-13", ["value": 50]), Self.entry("b", "2026-10-14", ["value": 55])])
        #expect(mean.value == "5.3" && mean.unit == "km" && mean.note == "average this week")
        let rows = Self.tile(Self.row("dataset", [:]), [Self.entry("a", "2026-10-13", [:]), Self.entry("b", "2026-10-14", [:])])
        #expect(rows.value == "2" && rows.unit == "rows")
        let match = Self.tile(Self.row("game", [:]), [Self.entry("a", "2026-10-13", [:])])
        #expect(match.value == "1" && match.unit == "match")
        // Seconds average over the days they were logged.
        let sleep = Self.row("time", ["name": "Sleep", "goal": ["type": "reach", "aggregation": "mean", "targetValue": 28800]])
        let nights = Self.tile(sleep, [Self.entry("a", "2026-10-13", ["value": 25200]), Self.entry("b", "2026-10-13", ["value": 1800]),
                                       Self.entry("c", "2026-10-14", ["value": 27000])])
        #expect(nights.value == "7h 30m" && nights.note == "average this week")
        // Mira's five nights.
        let five = [25200, 27600, 26400, 25800, 27000].enumerated().map { Self.entry("\($0)", "2026-10-1\(2 + $0)", ["value": .int($1)]) }
        #expect(Self.tile(sleep, five).value == "7h 20m")
        let steps = Self.tile(Self.row("project", ["milestones": [["id": "a", "done": true], ["id": "b", "done": true, "trackerUri": "at://x/y/z"],
                                                                  ["id": "c"]]]), [])
        #expect(steps.value == "1" && steps.unit == "of 3 steps")
        let titled = Self.tile(Self.row("list", [:]), [Self.entry("a", "2026-10-01", ["title": " T "])])
        #expect(titled.quote == TileQuoteModel(text: "T", date: "2026-10-01"))
    }

    // MARK: Units and workouts

    static func miraRow(_ extra: JSONObject = [:],
                        goal: JSONObject? = ["type": "reach", "aggregation": "sum", "period": "week", "scope": "current",
                                             "targetValue": 20_000_000]) -> DiscoveryRow {
        var record: JSONObject = ["name": "Run", "color": "brick", "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"]
        if let goal { record["goal"] = .object(goal) }
        return DiscoveryRow(uri: "at://\(B.mira.did)/\(B.NS).number/run", did: B.mira.did, kind: "number", name: "Run",
                            record: record.merging(extra) { $1 })
    }

    static let miraWeek = [entry("a", "2026-10-13", ["value": 5_230_000]), entry("b", "2026-10-16", ["value": 8_870_000])]

    @Test func measuredTile() throws {
        func words(_ row: DiscoveryRow, _ viewer: UnitsViewer) -> [String?] {
            let t = Self.tile(row, Self.miraWeek, viewer)
            return [t.value, t.unit, t.note]
        }
        let row = Self.miraRow()
        #expect(words(row, B.metric) == ["14.10", "km", "this week"] && words(row, B.imperial) == ["8.76", "mi", "this week"])
        #expect(P.tileLabel(Self.tile(row, Self.miraWeek)) == "Run, 14.10 km this week")
        #expect(Self.goal(row) == "20 km a week" && Self.goal(row, B.imperial) == "12.43 mi a week")
        #expect(Self.line(row) == "An amount · 20 km a week")
        #expect(words(Self.miraRow(goal: nil), B.imperial) == ["5.51", "mi", "last logged"])
        let mean = Self.miraRow(goal: ["type": "reach", "aggregation": "mean", "targetValue": 7_000_000])
        #expect(words(mean, B.imperial) == ["4.38", "mi", "average this week"])
        let goals: [(JSONObject, String)] = [
            (["type": "range", "min": 5_000_000, "max": 10_000_000], "3.11 mi to 6.21 mi"),
            (["type": "limit", "targetValue": 3_000_000, "cadence": ["frequency": "daily"]], "under 1.86 mi a day"),
            (["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]], "3 times a week"),
        ]
        for (goal, phrase) in goals { #expect(Self.goal(Self.miraRow(goal: goal), B.imperial) == phrase) }
        // Mira pinned miles: she reads miles; a friend on metric reads km.
        let pinned = Self.miraRow(["unitOverride": "mi"])
        #expect(words(pinned, B.asMira)[1] == "mi" && Self.goal(pinned, B.asMira) == "12.43 mi a week")
        #expect(words(pinned, B.metric)[1] == "km" && Self.goal(pinned) == "20 km a week")
        // A free-text unit is never converted.
        let run = try Self.tile("Run", B.imperial)
        #expect(run.value == "14.1" && run.unit == "km")
        #expect(Self.line(try B.preview.row("Run"), B.imperial) == "An amount · 20 km a week")
        #expect(Self.line(try B.preview.row("Water"), B.imperial) == "A count · 8 glasses a day")
    }

    /// A workout's tile: the week's distance off a public column, else its
    /// count in its sport's nouns.
    @Test func workoutTile() throws {
        func row(_ t: TrackerRef) -> DiscoveryRow {
            DiscoveryRow(uri: t.uri, did: B.mira.did, kind: "dataset", name: t.tracker.name, record: t.value)
        }
        let run = try B.workout(B.mira.did, "run", "Running")
        let week = [B.workoutRow(run, "3kwp1", at: "2026-10-13T07:40:00"),
                    B.workoutRow(run, "3kwp2", [["key": "distance", "value": 7_100_000], ["key": "moving", "value": 2220]],
                                 at: "2026-10-15T07:40:00"),
                    B.workoutRow(run, "3kwp3", at: "2026-10-17T07:40:00")]
        let tile = Self.tile(row(run), week)
        #expect(tile.value == "27.5" && tile.unit == "km" && tile.note == "this week" && P.tileLabel(tile) == "Running, 27.5 km this week")
        #expect(Self.tile(row(run), week, partial: true).note == "lately" && Self.tile(row(run), week, B.imperial).unit == "mi")
        for word in ["unlisted", "private"] {
            let t = Self.tile(row(try B.workout(B.mira.did, "run", "Running", ["distance": word])), week)
            #expect(t.value == "3" && t.unit == "runs" && t.note == "this week")
        }
        var ride = try B.workout(B.mira.did, "ride", "Cycling")
        ride.value["fields"] = .array((ride.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"] != "distance" })
        #expect(Self.tile(row(ride), Array(week.prefix(1))).unit == "ride")
        let bare = week.map { e in B.workoutRow(run, e.rkey, [B.RUN_FIELDS[1]], at: e.entry.createdAt ?? "") }
        #expect(Self.tile(row(run), bare).unit == "runs")

        #expect(P.kindWords(row(run)) == "A workout" && Self.line(row(run)) == "A workout")
        #expect(!P.matchesKind(row(run), kind: "dataset") && P.matchesKind(row(run), kind: "workout"))
    }

    // MARK: Discover

    @Test func discoverLines() throws {
        let rows = [("Run", "An amount · 20 km a week"), ("Water", "A count · 8 glasses a day"), ("Meditate", "Yes or no · every day"),
                    ("Mood", "A rating"), ("Reading", "Time spent"), ("Garden log", "Notes"), ("Kitchen reno", "A project · 9 steps")]
        for (name, line) in rows { #expect(Self.line(try B.preview.row(name)) == line) }
        #expect(Self.line(try B.preview.row("Strength")).hasPrefix("A form"))
    }

    /// The phrases apart (a tile breaks the line between them), the line their
    /// join (check-friends.mjs, "Discover": `discoverParts`).
    @Test func discoverPhrases() throws {
        func parts(_ row: DiscoveryRow) -> [String] { P.discoverParts(row, locale: B.us, viewer: B.metric) }
        #expect(parts(try B.preview.row("Run")) == ["An amount", "20 km a week"])
        #expect(parts(try B.preview.row("Garden log")) == ["Notes"])
        for t in B.preview.trackers {
            let row = try B.preview.row(t.tracker.name)
            #expect(parts(row).joined(separator: " · ") == Self.line(row), "\(t.tracker.name)")
        }
        #expect(DiscoverPage.words(try B.preview.row("Run"), locale: B.us, viewer: B.metric).phrases == ["An amount", "20 km a week"])
    }

    /// A tile wears the emoji its tracker wears everywhere (D-37): its own, else
    /// its stand-in. check-friends.mjs's rows, and its answers.
    @Test func aTileWearsItsTrackersEmoji() throws {
        func emoji(_ kind: String, _ name: String, _ record: JSONObject) -> String {
            Self.tile(DiscoveryRow(uri: "at://x/\(kind)/y", did: "x", kind: kind, name: name, record: record), []).emoji
        }
        // Its own, as picked (a skin tone and a ZWJ sequence kept whole).
        #expect(emoji("number", "Steps", ["name": "Steps", "icon": "🥾", "inputMethod": "counter"]) == "🥾")
        #expect(emoji("number", "Morning", ["name": "Morning", "icon": "🏃🏽‍♀️", "inputMethod": "value"]) == "🏃🏽‍♀️")
        // None of its own: a word in its name, else how it is logged, else what it is.
        #expect(emoji("number", "Evening jog", ["name": "Evening jog", "inputMethod": "value"]) == "🏃")
        #expect(emoji("number", "Pages", ["name": "Pages", "inputMethod": "counter"]) == "🔢")
        #expect(emoji("list", "Ideas", ["name": "Ideas"]) == "📝")
        // The discovery row's name stands in for a record without one.
        #expect(emoji("number", "Sleep", [:]) == "😴")
        // The same answer the owner's own screens give.
        for t in B.preview.trackers {
            #expect(Self.tile(try B.preview.row(t.tracker.name), []).emoji == TrackerGlyph.emoji(for: t), "\(t.tracker.name)")
        }
    }

    @Test func kinds() throws {
        func words(_ kind: String?, _ record: JSONObject) -> String {
            P.kindWords(DiscoveryRow(uri: "at://x/y/z", did: "x", kind: kind, record: record))
        }
        let rows: [(String?, JSONObject, String)] = [
            (nil, [:], "An amount"), (nil, ["inputMethod": "toggle"], "Yes or no"), (nil, ["inputMethod": "counter"], "A count"),
            (nil, ["inputMethod": "rating"], "A rating"), (nil, ["inputMethod": "timer"], "An amount"), ("time", [:], "Time spent"),
            ("game", [:], "A game"), (nil, ["substrate": "list"], "Notes"), (nil, ["categories": []], "An amount"),
            ("dataset", ["fields": []], "A form"), ("dataset", ["entryMode": "generic"], "A form"),
        ]
        for (kind, record, answer) in rows { #expect(words(kind, record) == answer, "\(record)") }
        #expect(P.discoverKinds.count == 11 && P.discoverKinds.map(\.label)[7 ... 8] == ["A form", "A workout"])
        for kind in P.discoverKinds {
            for word in ["number", "dataset", "substrate", "toggle", "counter"] { #expect(!kind.label.lowercased().contains(word)) }
        }

        let water = try B.preview.row("Water"), run = try B.preview.row("Run"), reading = try B.preview.row("Reading")
        #expect(P.matchesKind(water, kind: "counter") && !P.matchesKind(water, kind: "value") && P.matchesKind(run, kind: "value"))
        #expect(P.matchesKind(reading, kind: "time") && P.matchesKind(reading, kind: "all"))
        func matches(_ kind: String?, _ record: JSONObject, _ wanted: String) -> Bool {
            P.matchesKind(DiscoveryRow(uri: "at://x/y/z", did: "x", kind: kind, record: record), kind: wanted)
        }
        #expect(matches(nil, ["inputMethod": "timer"], "value") && matches(nil, [:], "value") && matches(nil, [:], "nope"))
        #expect(!matches("time", [:], "counter") && !matches("dataset", ["fields": []], "workout"))
        #expect(matches("dataset", ["entryMode": "generic"], "dataset"))
    }

    @Test func goalPhrases() {
        let rows: [(String, JSONObject, JSONObject, String)] = [
            ("number", ["unit": "km", "scale": 1], ["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week"], "20 km a week"),
            ("number", ["unit": "glasses"], ["type": "reach", "targetValue": 8], "8 glasses a day"),
            ("number", [:], ["type": "reach", "targetValue": 8, "period": "week"], "8"),
            ("number", ["unit": "h"], ["type": "reach", "aggregation": "mean", "targetValue": 7], "7 h on average"),
            ("number", [:], ["type": "reach", "aggregation": "sum", "period": "rolling", "targetValue": 7], "7 over 7 days"),
            ("number", [:], ["type": "reach", "aggregation": "sum", "period": "rolling", "rollingWindowDays": 14, "targetValue": 7], "7 over 14 days"),
            ("number", [:], ["type": "reach", "aggregation": "sum", "targetValue": 7], "7 in all"),
            ("number", [:], ["type": "reach", "aggregation": "sum", "period": "decade", "targetValue": 7], "7 in all"),
            ("number", [:], ["type": "streak"], "every day"),
            ("number", [:], ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]], "3 times a week"),
            ("number", [:], ["type": "streak", "cadence": ["frequency": "monthly"]], "every month"),
            ("number", ["unit": "coffees"], ["type": "limit", "targetValue": 2], "under 2 coffees a day"),
            ("number", ["unit": "coffees"], ["type": "limit", "targetValue": 2, "cadence": ["frequency": "weekly"]], "under 2 coffees a week"),
            ("time", [:], ["type": "range", "min": 25200, "max": 32400], "7h to 9h"),
            ("time", [:], ["type": "reach", "targetValue": 3600, "aggregation": "sum", "period": "day"], "1h a day"),
            ("list", [:], ["type": "reach", "targetValue": 30, "basis": "count"], "30 entries a day"),
            ("dataset", [:], ["type": "reach", "targetValue": 1, "basis": "count"], "1 entry a day"),
            ("dataset", [:], ["type": "reach", "targetValue": 1, "basis": "field"], ""),
            ("number", ["unit": "km", "scale": 2], ["type": "reach", "targetValue": 1050], "10.50 km a day"),
            ("number", ["unit": "km", "scale": 1], ["type": "reach", "targetValue": 123_456], "12,345.6 km a day"),
        ]
        for (kind, record, goal, phrase) in rows {
            #expect(Self.goal(Self.row(kind, record.merging(["goal": .object(goal)]) { $1 })) == phrase, "\(goal)")
        }
        #expect(Self.goal(Self.row("number", [:])) == "")
        for (n, phrase) in [(2, "2 steps"), (1, "1 step"), (0, "")] {
            let steps = JSONValue.array((0 ..< n).map { ["id": .string("\($0)")] })
            #expect(Self.goal(Self.row("project", ["milestones": steps])) == phrase)
        }
    }

    /// I-28: zeros after the locale's own decimal mark go, its grouping stays
    /// (the web reads these as "1 km a day", "20,0 km a week", "2 entries a day").
    @Test func goalPhrasesInGerman() {
        let rows: [(String, JSONObject, JSONObject, String)] = [
            ("number", ["unit": "km"], ["type": "reach", "targetValue": 1000], "1.000 km a day"),
            ("number", ["unit": "km", "scale": 1], ["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week"], "20 km a week"),
            ("number", ["unit": "km", "scale": 1], ["type": "reach", "targetValue": 100_000], "10.000 km a day"),
            ("number", ["unit": "km", "scale": 1], ["type": "reach", "targetValue": 123_456], "12.345,6 km a day"),
            ("number", ["unit": "km", "scale": 2], ["type": "reach", "targetValue": 1050], "10,50 km a day"),
            ("list", [:], ["type": "reach", "targetValue": 2000, "basis": "count"], "2.000 entries a day"),
        ]
        for (kind, record, goal, phrase) in rows {
            let row = Self.row(kind, record.merging(["goal": .object(goal)]) { $1 })
            #expect(P.goalPhrase(row, locale: Locale(identifier: "de_DE"), viewer: B.metric) == phrase)
        }
    }

    /// Four people's Run, told apart.
    @Test func tileNames() {
        func row(_ name: String, _ handle: String? = nil, top: Bool = false) -> DiscoveryRow {
            DiscoveryRow(uri: "at://x/y/z", did: "x", handle: handle, name: top ? name : nil, record: top ? nil : ["name": .string(name)])
        }
        let rows = [row("Run", "jonas.bsky.social"), row("Run", "ana.bsky.social"), row("Reading", "sam.bsky.social"),
                    row("Run", "jonas.bsky.social")]
        #expect(P.tileNames(rows, ownerOf: { "@\($0.handle ?? "")" })
            == ["Run by @jonas.bsky.social", "Run by @ana.bsky.social", "Reading by @sam.bsky.social", "Run by @jonas.bsky.social (2)"])
        #expect(P.tileNames([row("Run"), row("Run"), row("Sleep", top: true)]) == ["Run", "Run (2)", "Sleep"])
        #expect(P.tileNames([row("  ", top: true), row("A"), row("A"), row("A")]) == ["A tracker", "A", "A (2)", "A (3)"])
    }
}
