// src/constants/kinds.js (docs/ios/port/01-model.md §3.14, §4.9; vectors
// §6.8). Every expected value was printed by Node 22 at web HEAD
// (`goalsForInput`, `hasActiveGoal`, `substrateOf`, `PRESET_CATALOG`, the
// tracker lexicons' keys). The TrackerCollection rows of §6.8 are in
// CollectionsTests.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct KindsTests {
    @Test func predicates() {
        // substrate: day, tid, connectable, challenge, images
        let rows: [(Substrate, Bool, Bool, Bool, Bool, Bool)] = [
            (.number, true, false, true, true, false),
            (.time, false, true, false, true, false),
            (.list, false, true, false, true, true),
            (.dataset, false, true, false, true, true),
            (.game, false, true, false, true, false),
            (.project, false, false, false, true, false),
        ]
        for (s, day, tid, connectable, challenge, images) in rows {
            #expect(s.usesDayRkey == day, "\(s)")
            #expect(s.usesTidRkey == tid, "\(s)")
            #expect(s.isConnectable == connectable, "\(s)")
            #expect(s.isChallengeEligible == challenge, "\(s)")
            #expect(s.canAttachImages == images, "\(s)")
        }
        // An unknown substrate ("bogus" or nil) answers false to every one.
        let unknown = Substrate(rawValue: "bogus")
        #expect(unknown?.usesDayRkey != true)
        #expect(unknown?.usesTidRkey != true)
        #expect(unknown?.isConnectable != true)
        #expect(unknown?.isChallengeEligible != true)
        #expect(unknown?.canAttachImages != true)
    }

    @Test func goalsForInputNodeRows() {
        let rows: [(String?, String?, [GoalChoice])] = [
            ("number", "toggle", [.none, .streak, .reach, .limit]),
            ("number", "timer", [.none]),
            ("time", "clock", [.none, .streak, .reach, .limit]),
            ("list", "choice", [.none, .streak, .reach]),
            ("dataset", "form", [.none, .streak, .reach, .range, .limit]),
            ("game", "scorecard", [.none, .streak, .reach]),
            ("project", nil, []),
            ("project", "x", []),
            ("bogus", "x", [.none]),
            ("number", nil, [.none]),
            ("number", "hologram", [.none]),
            (nil, nil, [.none]),
            ("list", "note", [.none, .streak, .reach]),
            ("number", "rating", [.none, .streak, .reach, .range, .limit]),
            ("time", "timer", [.none]),
            ("dataset", "note", [.none]),
        ]
        for (s, i, want) in rows {
            #expect(Kinds.goalsForInput(substrate: s, inputMethod: i) == want, "goalsForInput(\(s ?? "nil"), \(i ?? "nil"))")
            if let s, let i, let sub = Substrate(rawValue: s), let input = InputMethod(rawValue: i) {
                #expect(Kinds.goalsForInput(sub, input) == want)
            }
        }
        #expect(Kinds.goalsForInput(.project, nil) == [])
        #expect(Kinds.goalsForInput(nil, .toggle) == [.none])
        #expect(Kinds.goalsForInput(.number, nil) == [.none])
    }

    @Test func tables() {
        #expect(Kinds.presetCatalog.map(\.id)
            == ["yesno", "counter", "measurement", "rating", "stopwatch", "choice", "textlog", "multifield", "game", "project"])
        #expect(Kinds.inputMethods[.number] == [.toggle, .counter, .value, .rating])
        #expect(Kinds.inputMethods[.project] == [])
        #expect(Kinds.substrateMeta[.game]?.label == "Games")
        #expect(Kinds.substrateMeta[.number]?.blurb == "A number per day")
        #expect(Kinds.inputMethodMeta[.rating]?.blurb == "1\u{2013}5 / mood")
        #expect(Kinds.inputMethodMeta[.timer] == nil)
        #expect(Kinds.inputMethodMeta.count == 10)
        #expect(Kinds.inputMethodMeta[.composer] == InputMethodMeta(substrate: .list, label: "Text log", blurb: "A journal"))
        #expect(Kinds.goalsForInputTable.count == 11)
        #expect(Kinds.reachAggForInput["number:rating"] == [.latest, .mean])
        #expect(Kinds.reachAggForInput["time"] == [.sum, .mean])
        #expect(Kinds.reachAggForInput["game"] == [.count])
        #expect(Kinds.reachAggForInput.count == 8)
        // Every input method's meta names its substrate's list.
        for (method, meta) in Kinds.inputMethodMeta {
            #expect(Kinds.inputMethods[meta.substrate]?.contains(method) == true, "\(method)")
        }
    }

    @Test func presetDefaultsNodeRows() throws {
        // Node: JSON.stringify(p.defaults) for each tile.
        let rows: [(String, String)] = [
            ("yesno", #"{"polarity":"good"}"#), ("counter", #"{"step":1,"scale":0}"#),
            ("measurement", #"{"scale":0}"#), ("rating", #"{"rating":{"min":1,"max":5}}"#),
            ("stopwatch", #"{"categories":[]}"#), ("choice", #"{"vocabulary":[]}"#), ("textlog", "{}"),
            ("multifield", #"{"fields":[],"rollups":[]}"#),
            ("game", #"{"format":"versus","roundFields":[{"key":"score","label":"Score","type":"number","scale":0}],"scoring":{"key":"score","aggregation":"sum","direction":"high"},"resultMode":"derived","rollups":[]}"#),
            ("project", #"{"milestones":[]}"#),
        ]
        for (id, json) in rows {
            let tile = try #require(Kinds.presetCatalog.first { $0.id == id })
            #expect(JSONValue.object(tile.defaults) == (try TrackerJSON.decode(Data(json.utf8))), "\(id)")
        }
        let game = try #require(Kinds.presetCatalog.first { $0.id == "game" })
        #expect(game.label == "Game / score")
        #expect(game.blurb == "Darts, tennis, golf\u{2026}")
        let project = try #require(Kinds.presetCatalog.last)
        #expect(project.inputMethod == nil)
        #expect(project.blurb == "Tasks & goals")
        #expect(Kinds.presetCatalog[4].label == "Timer")
        #expect(Kinds.presetCatalog[7].label == "Multi-field")
    }

    @Test func allowedKeysEqualTheLexicons() {
        // Node: ["$type", ...Object.keys(defs.main.record.properties)] of each
        // lexicons/app.ethogram.<substrate>.json, sorted.
        let rows: [(Substrate, [String])] = [
            (.number, ["$type", "archivedAt", "color", "connection", "createdAt", "description", "dimension",
                       "engagement", "entry", "goal", "icon", "inputMethod", "metrics", "name", "position", "precision",
                       "presets", "prompt", "rating", "reached", "reminders", "scale", "source", "tile", "unit",
                       "unitOverride", "updatedAt", "visibility"]),
            (.time, ["$type", "archivedAt", "categories", "color", "createdAt", "description", "engagement", "goal",
                     "icon", "inputMethod", "metrics", "name", "position", "prompt", "reached", "reminders", "share", "source", "tile",
                     "updatedAt", "visibility"]),
            (.list, ["$type", "archivedAt", "color", "createdAt", "description", "engagement", "goal", "icon",
                     "inputMethod", "name", "position", "prompt", "reached", "source", "tile", "updatedAt", "visibility",
                     "vocabulary"]),
            (.dataset, ["$type", "archivedAt", "color", "createdAt", "description", "engagement", "entryMode",
                        "fields", "goal", "icon", "inputMethod", "metrics", "name", "position", "prompt", "reached", "rollups", "routes",
                        "source", "sport", "tile", "updatedAt", "visibility"]),
            (.game, ["$type", "archivedAt", "color", "createdAt", "description", "engagement", "entryMode", "format",
                     "goal", "icon", "inputMethod", "name", "position", "prompt", "reached", "reminders", "resultMode", "rollups",
                     "roundFields", "scoring", "share", "source", "tile", "updatedAt", "visibility"]),
            (.project, ["$type", "archivedAt", "color", "createdAt", "description", "engagement", "icon",
                        "milestones", "name", "position", "prompt", "reached", "share", "source", "startDate", "targetDate", "tile",
                        "updatedAt", "visibility"]),
        ]
        for (s, keys) in rows {
            #expect(Kinds.allowedKeys[s]?.sorted() == keys, "\(s)")
        }
    }

    private func record(_ json: String) throws -> TrackerRef {
        try TrackerJSON.decoder.decode(RepoRecord.self, from: Data(json.utf8))
    }

    @Test func substrateOfLegacy() throws {
        // Node: substrateOf({kind:"list"}) list; ({substrate:"time",kind:"list"}) time; (null) undefined.
        let legacy = try record(#"{"kind":"list","uri":"at://did/r","rkey":"r","value":{"name":"x"}}"#)
        #expect(legacy.substrate == .list)
        let both = try record(#"{"substrate":"time","kind":"list","uri":"at://did/r","rkey":"r","value":{}}"#)
        #expect(both.substrate == .time)
        let none: TrackerRef? = nil
        #expect(none?.substrate == nil)
    }

    @Test func hasActiveGoalNodeRows() {
        func tracker(_ value: JSONObject) -> TrackerRef {
            RepoRecord(uri: "at://did:plc:x/app.ethogram.number/r", rkey: "r",
                       collection: "app.ethogram.number", value: value)
        }
        let rows: [(JSONObject, Bool)] = [
            (["goal": ["type": "streak"]], true),
            (["goal": [:]], false),
            ([:], false),
            (["goal": ["type": .null]], false),
            (["goal": ["type": "frobnicate"]], true),
            (["goal": "x"], false),
            (["goal": ["type": 0]], true),
            (["goal": ["type": false]], true),
        ]
        for (value, want) in rows {
            #expect(tracker(value).hasActiveGoal == want, "\(value)")
        }
        let missing: TrackerRef? = nil
        #expect((missing?.hasActiveGoal ?? false) == false)
        // inputMethodOf and goalOf, typed.
        let t = tracker(["inputMethod": "value", "goal": ["type": "reach", "targetValue": 4000]])
        #expect(t.inputMethod == .value)
        #expect(t.goal?.type == .reach)
        #expect(t.goal?.targetValue == 4000)
        #expect(tracker(["inputMethod": "hologram"]).inputMethod == nil)
    }
}
