// A board's post and a chart's (docs/ios/port/06-utils-social.md §5.17;
// scripts/check-sharing.mjs, en-GB at 20:20): the tile's own figures, and what
// a form's private columns hold back.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ShareBoardTests {
    typealias B = SharingBench
    typealias S = ShareBoard

    static let account = B.account
    static func line(_ w: WidgetRef, _ t: TrackerRef, _ rows: [EntryRef]) -> String {
        S.chartLine(w, tracker: t, entries: rows, now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
    }
    static func shareable(_ w: WidgetRef?, _ t: TrackerRef?, _ rows: [EntryRef]) -> Bool {
        S.chartShareable(w, tracker: t, entries: rows, now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
    }
    static func payload(_ w: WidgetRef?, _ t: TrackerRef?, _ rows: [EntryRef]) -> SharePayload? {
        S.chartSharePayload(widget: w, tracker: t, entries: rows, session: B.session, links: B.links, now: B.NOW, cal: B.cal, locale: B.gb,
                            viewer: B.metric)
    }
    static func board(_ d: DashboardRef?, _ widgets: [WidgetRef] = account.widgets, trackers: [TrackerRef] = account.trackers,
                      entries: [String: [EntryRef]] = account.entries) -> SharePayload? {
        S.boardSharePayload(board: d, widgets: widgets, trackers: trackers, entriesByTracker: entries, session: B.session, links: B.links,
                            now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
    }

    @Test("a chart's post is its tile's figure, linking to its tracker") func chart() throws {
        let run = try Self.account.tracker("Run"), runs = try Self.account.entries("Run"), w = try Self.account.chart("Run")
        let tile = Dashboard.widgetTile(w, tracker: run, entries: runs, viewer: B.metric, now: B.NOW, cal: B.cal, locale: B.gb)
        let p = try #require(Self.payload(w, run, runs))
        #expect(p.message.hasPrefix("\(tile.heading): \(tile.value)"))
        #expect(p.link == "/profile/\(B.ME)/app.ethogram.number/\(run.rkey)?ref=alexrivera.bsky.social")
        #expect(p.embed?.title == "Run · Ethogram" && p.embed?.description == "163.4 km · \(B.tagline)")
        #expect(p.subject == run.uri)
        #expect(Self.shareable(w, run, runs))
        #expect(Self.line(w, run, runs) == "Run: 163.4 km (total, the last 90 days)")
        let mood = try Self.account.tracker("Mood"), moods = try Self.account.entries("Mood"), m = try Self.account.chart("Mood")
        #expect(Self.payload(m, mood, moods) == nil && !Self.shareable(m, mood, moods))
        #expect(Self.payload(w, nil, []) == nil && Self.payload(nil, run, runs) == nil)
    }

    @Test("a board lists the charts that may be posted, and names the rest") func boards() throws {
        let weekly = Self.account.weekly, b = try #require(Self.board(weekly))
        #expect(b.message == "Weekly review:\nRun: 163.4 km (total, the last 90 days)\nWater: 393 glasses (total, the last 90 days)\n"
            + "Reading time: 28h 28m (total, all time)\nStrength volume: 47,287.5 kg (total, the last 90 days)")
        #expect(b.message.unicodeScalars.count <= RichText.postMaxGraphemes)
        #expect(b.embed?.title == "Weekly review · Ethogram")
        #expect(b.embed?.description == "Run, Water, Reading time, Strength volume. Track anything in your life, alone or with friends.")
        #expect(!B.words(b).contains("Mood"))
        #expect(b.omitted == ["Mood"] && b.subject == weekly.uri && b.kind == .log)
        #expect(ShareCompose.composerPrivacy(payload: b) == "Bluesky posts are public, so Mood is left out.")
        #expect(b.link == "/profile/alexrivera.bsky.social?ref=alexrivera.bsky.social")
        #expect(B.params(b.ogImageUrl)["subtitle"] == "Run · Water · Reading time · Strength volume")
        #expect(Self.board(nil) == nil)
        #expect(Self.board(weekly, [try Self.account.chart("Mood")]) == nil)
        var spaced = weekly
        spaced.space = B.SPACE
        #expect(Self.board(spaced) == nil)
        // A tracker that is gone is left out without a name.
        let without = Self.account.trackers.filter { $0.value["name"] != "Run" }
        #expect(Self.board(weekly, trackers: without)?.omitted == ["Mood"])
    }

    /// A chart of Strength.
    static func strengthChart(_ type: String, _ config: JSONObject, tracker: TrackerRef) -> WidgetRef {
        let id = [config["basis"], config["fieldKey"], config["stat"]].compactMap { $0?.stringValue }.joined(separator: "-")
        return FriendsBench.record("dashboard.widget", "w-\(type)-\(id)", ["dashboard": "at://x/d/1", "tracker": .string(tracker.uri),
                                                                          "type": .string(type), "config": .object(config)])
    }

    @Test("a chart that would read what isn't public is held back") func heldBack() throws {
        let strength = try Self.account.tracker("Strength"), all = try Self.account.entries("Strength")
        func chart(_ type: String, _ config: JSONObject) -> WidgetRef { Self.strengthChart(type, config, tracker: strength) }
        let reps = chart("bar", ["basis": "field", "fieldKey": "reps", "period": "week", "aggregation": "sum"])
        let weight = chart("stat", ["basis": "field", "fieldKey": "weight", "stat": "total"])
        let volume = chart("stat", ["basis": "rollup", "fieldKey": "volume", "stat": "total"])
        let rows = chart("bar", ["basis": "count", "period": "week", "aggregation": "sum"])
        let rate = chart("stat", ["basis": "count", "stat": "rate"])
        let goalLine = chart("line", ["basis": "field", "fieldKey": "reps", "showGoal": true, "rangeDays": 30])
        let plainLine = chart("line", ["basis": "field", "fieldKey": "reps", "rangeDays": 30])
        let byWeight: JSONObject = ["goal": ["type": "reach", "basis": "field", "key": "weight", "aggregation": "max", "period": "day",
                                             "scope": "current", "targetValue": 1000]]
        func held(_ w: WidgetRef, _ t: TrackerRef, _ e: [EntryRef]) -> Bool {
            let back = S.chartHeldBack(w, tracker: t, entries: e)
            if back { #expect(!Self.shareable(w, t, e) && Self.payload(w, t, e) == nil) }
            return back
        }
        for w in [reps, weight, volume, rows] {
            #expect(!held(w, strength, all) && Self.shareable(w, strength, all))
            #expect(Self.payload(w, strength, all)?.message == Self.line(w, strength, all))
        }
        for visibility in ["unlisted", "private"] {
            let t = B.columns(strength, ["weight": visibility])
            let e = visibility == "private" ? try all.map { try B.parted($0, t, ["weight"]) } : all
            #expect(held(weight, t, e) && held(volume, t, e))
            #expect(!held(reps, t, e) && Self.payload(reps, t, e) != nil)
            #expect(!held(rows, t, e) && Self.shareable(rows, t, e))
            #expect(Self.line(reps, t, e) == Self.line(reps, strength, all))
            let g = B.columns(strength, ["weight": visibility], byWeight)
            #expect(held(rate, g, e) && held(goalLine, g, e))
            #expect(!held(plainLine, g, e))
        }
        let open = B.columns(strength, [:], byWeight)
        #expect(!held(rate, open, all) && !held(goalLine, open, all))
        // Weight made public after its rows were written: the parts hold it.
        let parted = try all.map { try B.parted($0, strength, ["weight"]) }
        #expect(parted.contains { $0.part != nil })
        #expect(held(weight, strength, parted) && held(volume, strength, parted) && held(rate, open, parted))
        #expect(!held(reps, strength, parted) && Self.payload(reps, strength, parted) != nil)
        // Every chart the fixture draws posts as before.
        for w in Self.account.widgets {
            let t = Self.account.trackers.first { .string($0.uri) == w.value["tracker"] }
            #expect(!S.chartHeldBack(w, tracker: t, entries: Self.account.entries[t?.uri ?? ""] ?? []))
        }
        #expect(!S.chartHeldBack(nil, tracker: strength, entries: []) && !S.chartHeldBack(weight, tracker: nil, entries: []))
    }

    @Test("a board names a tracker whose chart is held back") func boardHeldBack() throws {
        let strength = try Self.account.tracker("Strength"), weekly = Self.account.weekly
        let t = B.columns(strength, ["weight": "private"]), e = try Self.account.entries("Strength").map { try B.parted($0, t, ["weight"]) }
        let extra = [Self.strengthChart("stat", ["basis": "field", "fieldKey": "weight", "stat": "total"], tracker: strength),
                     Self.strengthChart("stat", ["basis": "rollup", "fieldKey": "volume", "stat": "total"], tracker: strength)].map { w in
            var w = w
            w.value["dashboard"] = .string(weekly.uri)
            return w
        }
        var board = weekly
        board.value["widgets"] = .array((weekly.value["widgets"]?.arrayValue ?? []) + extra.map { .string($0.uri) })
        let trackers = Self.account.trackers.map { $0.uri == strength.uri ? t : $0 }
        var entries = Self.account.entries
        entries[strength.uri] = e
        let b = try #require(Self.board(board, Self.account.widgets + extra, trackers: trackers, entries: entries))
        #expect(b.omitted == ["Mood", "Strength"])
        #expect(ShareCompose.composerPrivacy(payload: b) == "Bluesky posts are public, so Mood and Strength are left out.")
        #expect(!namesASpace(B.everything(b)) && !b.message.contains("Strength"))
        let today = try #require(Self.board(board, Self.account.widgets + extra))
        #expect(today.message.components(separatedBy: "\n").count > b.message.components(separatedBy: "\n").count)
        var only = board
        only.uri = "at://x/d/only"
        only.value["widgets"] = .array(extra.map { .string($0.uri) })
        #expect(Self.board(only, extra, trackers: trackers, entries: entries) == nil)
    }
}
