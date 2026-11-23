import Foundation
import Testing
import TrackerKit

/// `Model/Kinds.swift` (01 §3.14, §4.9) against `constants/kinds.js` itself
/// (`js-model-kinds.json`: every table whole, and every predicate and reader
/// over substrates and whole trackers), and 01 §6.8's vectors.
@Suite struct KindsTests {
    // MARK: The fixture

    struct Fixture: Decodable {
        var substrates: [String: String]
        var substrateOrder: [String]
        var substrateMeta: [String: Words]
        var inputMethods: [String: [String]]
        var inputMethodMeta: [String: Words]
        var goalTypes: [String: String]
        var goalsForInput: [String: [String]]
        var reachAggForInput: [String: [String]]
        var presetCatalog: [Preset]
        var bySubstrate: [SubstrateRow]
        var trackers: [TrackerRow]
        var coerced: [TrackerRow]
        var lenient: [TrackerRow]
        var goalsFor: [GoalsRow]

        /// A row of `SUBSTRATE_META`, or of `INPUT_METHOD_META`, which also
        /// names a substrate.
        struct Words: Decodable {
            var substrate: String?
            var label: String
            var blurb: String
        }

        struct Preset: Decodable {
            var id: String
            var label: String
            var blurb: String
            var substrate: String
            var inputMethod: String?
            var defaults: JSONObject
        }

        /// The five predicates of `{ substrate: s }`. No `s` is `undefined`
        /// or `null`; `none` is the call with no tracker at all.
        struct SubstrateRow: Decodable {
            var s: String?
            var none: Bool?
            var day: Bool
            var tid: Bool
            var connectable: Bool
            var challenge: Bool
            var images: Bool
        }

        /// Every reader of a whole tracker `t`, as the store holds one. A
        /// `t` of null is no tracker. No `substrate` is `undefined`.
        struct TrackerRow: Decodable {
            var t: JSONValue
            var substrate: JSONValue?
            var inputMethod: JSONValue
            var goal: JSONValue
            var active: Bool
            var day: Bool
            var tid: Bool
            var connectable: Bool
            var challenge: Bool
            var images: Bool
            var goals: [String]
        }

        /// `goalsForInput(s, i)`. No `s` or `i` is `undefined` or `null`.
        struct GoalsRow: Decodable {
            var s: String?
            var i: String?
            var goals: [String]
        }

        static func load() throws -> Fixture {
            try JSCoreFixture.load("js-model-kinds")
        }
    }

    /// A row's tracker as this app holds one: the envelope the store keeps,
    /// read as a snapshot's is. A slice that names no collection gives one
    /// that is no tracker's, so only what the envelope itself says counts.
    private static func record(_ t: JSONValue) throws -> RepoRecord? {
        guard let envelope = t.objectValue else { return nil }
        return try RepoRecord(persisted: envelope, defaultCollection: "app.example.other", did: "did:plc:me")
    }

    private static func text(_ value: JSONValue) -> String {
        (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "\(value)"
    }

    private static func raws(_ goals: [GoalChoice]) -> [String] {
        goals.map(\.rawValue)
    }

    /// Checks a row's readings against the JS's. The typed readers know
    /// only what their enums name, so a string that is none of an enum's,
    /// and a value that is no string, read as nil here.
    private static func check(_ row: Fixture.TrackerRow, goals: Bool, _ found: inout Mismatches) throws {
        let record = try record(row.t)
        let substrate: Substrate? = record?.substrate
        let label = text(row.t)

        found.check(substrate, row.substrate?.stringValue.flatMap(Substrate.init(rawValue:)), "substrateOf \(label)")
        found.check(record?.inputMethod, row.inputMethod.stringValue.flatMap(InputMethod.init(rawValue:)), "inputMethodOf \(label)")
        found.check(record?.goal?.raw, row.goal.objectValue, "goalOf \(label)")
        found.check(record?.hasActiveGoal ?? false, row.active, "hasActiveGoal \(label)")
        found.check(substrate.usesDayRkey, row.day, "usesDayRkey \(label)")
        found.check(substrate.usesTidRkey, row.tid, "usesTidRkey \(label)")
        found.check(substrate.isConnectable, row.connectable, "isConnectable \(label)")
        found.check(substrate.isChallengeEligible, row.challenge, "isChallengeEligible \(label)")
        found.check(substrate.canAttachImages, row.images, "canAttachImages \(label)")
        if goals {
            found.check(raws(Kinds.goalsForInput(substrate, record?.inputMethod)), row.goals, "goalsForInput \(label)")
            found.check(
                raws(Kinds.goalsForInput(substrate: row.substrate?.stringValue, inputMethod: row.inputMethod.stringValue)), row.goals,
                "goalsForInput, by the strings, \(label)")
        }
    }

    // MARK: The tables

    /// Every table of `kinds.js`, whole.
    @Test func theTablesAreKindsJS() throws {
        let web = try Fixture.load()

        // SUBSTRATES and SUBSTRATE_ORDER are the enum.
        #expect(Substrate.allCases.map(\.rawValue) == web.substrateOrder)
        #expect(Substrate.order == Substrate.allCases)
        #expect(web.substrates == Dictionary(uniqueKeysWithValues: Substrate.allCases.map { ($0.rawValue.uppercased(), $0.rawValue) }))

        // SUBSTRATE_META
        #expect(Set(web.substrateMeta.keys) == Set(web.substrateOrder))
        #expect(Kinds.substrateMeta.count == web.substrateMeta.count)
        for (name, words) in web.substrateMeta {
            let ours = try #require(Substrate(rawValue: name).flatMap { Kinds.substrateMeta[$0] }, "SUBSTRATE_META.\(name)")
            #expect(JSText.utf8Equal(ours.label, words.label) && JSText.utf8Equal(ours.blurb, words.blurb), "SUBSTRATE_META.\(name)")
            #expect(words.substrate == nil)
        }

        // INPUT_METHODS
        #expect(Dictionary(uniqueKeysWithValues: Kinds.inputMethods.map { ($0.key.rawValue, $0.value.map(\.rawValue)) }) == web.inputMethods)

        // INPUT_METHOD_META
        #expect(Kinds.inputMethodMeta.count == web.inputMethodMeta.count)
        for (name, words) in web.inputMethodMeta {
            let ours = try #require(InputMethod(rawValue: name).flatMap { Kinds.inputMethodMeta[$0] }, "INPUT_METHOD_META.\(name)")
            #expect(ours.substrate.rawValue == words.substrate, "INPUT_METHOD_META.\(name)")
            #expect(JSText.utf8Equal(ours.label, words.label) && JSText.utf8Equal(ours.blurb, words.blurb), "INPUT_METHOD_META.\(name)")
        }

        // GOAL_TYPES is the enum.
        #expect(web.goalTypes == Dictionary(uniqueKeysWithValues: GoalChoice.allCases.map { ($0.rawValue.uppercased(), $0.rawValue) }))

        // GOALS_FOR_INPUT and REACH_AGG_FOR_INPUT, by the JS's own keys.
        #expect(Kinds.goalsForInputTable.mapValues { $0.map(\.rawValue) } == web.goalsForInput)
        #expect(Kinds.reachAggForInput.mapValues { $0.map(\.rawValue) } == web.reachAggForInput)

        // PRESET_CATALOG, in its order.
        #expect(Kinds.presetCatalog.count == web.presetCatalog.count)
        for (ours, theirs) in zip(Kinds.presetCatalog, web.presetCatalog) {
            #expect(ours.id == theirs.id)
            #expect(JSText.utf8Equal(ours.label, theirs.label) && JSText.utf8Equal(ours.blurb, theirs.blurb), "\(theirs.id)")
            #expect(ours.substrate.rawValue == theirs.substrate, "\(theirs.id)")
            #expect(ours.inputMethod?.rawValue == theirs.inputMethod, "\(theirs.id)")
            #expect(ours.defaults == theirs.defaults, "\(theirs.id)")
        }
    }

    /// What the tables have to say of each other, whatever their words.
    @Test func theTablesAgree() throws {
        // Every substrate has its words and its list of input methods.
        #expect(Set(Kinds.substrateMeta.keys) == Set(Substrate.allCases))
        #expect(Set(Kinds.inputMethods.keys) == Set(Substrate.allCases))

        // Every input method but the retired one belongs to one substrate,
        // and its words name that substrate.
        let offered = Substrate.order.flatMap { Kinds.inputMethods[$0] ?? [] }
        #expect(offered == InputMethod.allCases.filter { $0 != .timer })
        #expect(Set(Kinds.inputMethodMeta.keys) == Set(offered))
        #expect(Kinds.inputMethodMeta[.timer] == nil)
        var goalKeys: Set<String> = ["project"]
        for substrate in Substrate.order {
            for method in Kinds.inputMethods[substrate] ?? [] {
                #expect(Kinds.inputMethodMeta[method]?.substrate == substrate, "\(method)")
                goalKeys.insert("\(substrate.rawValue):\(method.rawValue)")
            }
            // The method a lexicon gives a tracker that names none is one
            // the substrate offers.
            if let fallback = substrate.lexiconDefaultInputMethod {
                #expect(Kinds.inputMethods[substrate] == [fallback], "\(substrate)")
            }
        }

        // A row of goals for every pair a form can make, and for a project.
        #expect(Set(Kinds.goalsForInputTable.keys) == goalKeys)
        for (key, goals) in Kinds.goalsForInputTable where key != "project" {
            #expect(goals.first == GoalChoice.none, "\(key)")
            #expect(Set(goals).count == goals.count, "\(key)")
        }
        #expect(Kinds.goalsForInputTable["project"] == [])

        // The reach aggregations: by input method for a number tracker, by
        // substrate for the others, and none for a project.
        let aggKeys = (Kinds.inputMethods[.number] ?? []).map { "number:\($0.rawValue)" } + ["time", "list", "dataset", "game"]
        #expect(Set(Kinds.reachAggForInput.keys) == Set(aggKeys))
        // Only what counts its entries offers `count`, and nothing else.
        for (key, aggs) in Kinds.reachAggForInput {
            #expect(aggs.contains(.count) == (key == "list" || key == "game"), "\(key)")
            #expect(!aggs.isEmpty)
        }

        // A preset is a substrate with one of its input methods.
        #expect(Set(Kinds.presetCatalog.map(\.id)).count == Kinds.presetCatalog.count)
        for preset in Kinds.presetCatalog {
            if let method = preset.inputMethod {
                #expect(Kinds.inputMethods[preset.substrate]?.contains(method) == true, "\(preset.id)")
            } else {
                #expect(preset.substrate == .project, "\(preset.id)")
            }
        }
    }

    // MARK: 01 §6.8

    /// The predicates per substrate, as the spec's table has them.
    @Test func theSpecsPredicateTable() {
        let table: [(substrate: String?, day: Bool, tid: Bool, connectable: Bool, challenge: Bool, images: Bool)] = [
            ("number", true, false, true, true, false),
            ("time", false, true, false, true, false),
            ("list", false, true, false, true, true),
            ("dataset", false, true, false, true, true),
            ("game", false, true, false, true, false),
            ("project", false, false, false, true, false),
            ("bogus", false, false, false, false, false),
            (nil, false, false, false, false, false),
        ]
        for row in table {
            let substrate = row.substrate.flatMap(Substrate.init(rawValue:))
            let name = row.substrate ?? "nil"
            #expect(substrate.usesDayRkey == row.day, "\(name)")
            #expect(substrate.usesTidRkey == row.tid, "\(name)")
            #expect(substrate.isConnectable == row.connectable, "\(name)")
            #expect(substrate.isChallengeEligible == row.challenge, "\(name)")
            #expect(substrate.canAttachImages == row.images, "\(name)")
            // The same asked of the substrate itself, where there is one.
            if let substrate {
                #expect(substrate.usesDayRkey == row.day && substrate.usesTidRkey == row.tid, "\(name)")
                #expect(substrate.isConnectable == row.connectable && substrate.isChallengeEligible == row.challenge, "\(name)")
                #expect(substrate.canAttachImages == row.images, "\(name)")
            }
        }
        #expect(table.compactMap { $0.substrate.flatMap(Substrate.init(rawValue:)) } == Substrate.allCases)
        // A project is neither kind of entry key: it has no entries.
        #expect(!Substrate.project.usesDayRkey && !Substrate.project.usesTidRkey)
    }

    /// `substrateOf` reads the older `kind` when there is no `substrate`.
    /// Here that is how a cached tracker is read.
    @Test func theSpecsLegacyKind() throws {
        func cached(_ envelope: JSONObject) throws -> RepoRecord {
            try RepoRecord(persisted: envelope, defaultCollection: "app.example.other", did: "did:plc:me")
        }
        #expect(try cached(["kind": "list", "rkey": "r"]).substrate == .list)
        #expect(try cached(["substrate": "time", "kind": "list", "rkey": "r"]).substrate == .time)
        let none: RepoRecord? = nil
        #expect(none?.substrate == nil)
    }

    private static func tracker(_ value: JSONObject) -> RepoRecord {
        let collection = TrackerCollection.number.nsid
        return RepoRecord(uri: buildAtUri(did: "did:plc:me", collection: collection, rkey: "3kabc"), rkey: "3kabc", collection: collection, value: value)
    }

    @Test func theSpecsActiveGoals() {
        #expect(Self.tracker(["goal": ["type": "streak"]]).hasActiveGoal)
        #expect(!Self.tracker(["goal": [:]]).hasActiveGoal)
        #expect(!Self.tracker([:]).hasActiveGoal)
        let none: RepoRecord? = nil
        #expect(none?.hasActiveGoal != true)
        #expect(!Self.tracker(["goal": ["type": .null]]).hasActiveGoal)
        #expect(Self.tracker(["goal": ["type": "frobnicate"]]).hasActiveGoal)

        // `goalOf` and `inputMethodOf` beside it.
        #expect(Self.tracker(["goal": ["type": "streak"]]).goal?.type == .streak)
        #expect(Self.tracker(["goal": [:]]).goal == Goal())
        #expect(Self.tracker([:]).goal == nil)
        #expect(Self.tracker(["goal": "streak"]).goal == nil)
        #expect(Self.tracker(["inputMethod": "toggle"]).inputMethod == .toggle)
        #expect(Self.tracker(["inputMethod": "hologram"]).inputMethod == nil)
        #expect(Self.tracker([:]).inputMethod == nil)
    }

    @Test func theSpecsGoalsForInput() {
        #expect(Kinds.goalsForInput(.number, .toggle) == [.none, .streak, .reach, .limit])
        #expect(Kinds.goalsForInput(.number, .timer) == [.none])
        #expect(Kinds.goalsForInput(.time, .clock) == [.none, .streak, .reach, .limit])
        #expect(Kinds.goalsForInput(.list, .choice) == [.none, .streak, .reach])
        #expect(Kinds.goalsForInput(.dataset, .form) == [.none, .streak, .reach, .range, .limit])
        #expect(Kinds.goalsForInput(.game, .scorecard) == [.none, .streak, .reach])
        #expect(Kinds.goalsForInput(.project, nil) == [])
        #expect(Kinds.goalsForInput(substrate: "project", inputMethod: "x") == [])
        #expect(Kinds.goalsForInput(substrate: "bogus", inputMethod: "x") == [.none])
        #expect(Kinds.goalsForInput(.number, nil) == [.none])
        // 01 §6.13 test 3: an input method this app does not know.
        #expect(Kinds.goalsForInput(substrate: "number", inputMethod: "hologram") == [.none])
        // 01 §2.11 item 3: a list cloned with a number's input method.
        #expect(Kinds.goalsForInput(.list, .value) == [.none])
    }

    @Test func theSpecsTableVectors() {
        #expect(Kinds.presetCatalog.map(\.id) == [
            "yesno", "counter", "measurement", "rating", "stopwatch", "choice", "textlog", "multifield", "game", "project",
        ])
        #expect(Kinds.inputMethods[.number] == [.toggle, .counter, .value, .rating])
        #expect(Kinds.substrateMeta[.game]?.label == "Games")
        // An en dash, U+2013, not a hyphen.
        let blurb = Kinds.inputMethodMeta[.rating]?.blurb
        #expect(blurb == "1\u{2013}5 / mood")
        #expect(blurb?.unicodeScalars.contains("\u{2013}") == true)
        #expect(blurb?.contains("-") == false)
        // The registry's rows of §6.8 are in `CollectionsTests.theSpecsVectors`.
    }

    // MARK: Against kinds.js, row by row

    /// The five predicates for every substrate, for strings that are none
    /// (the kinds the recut deleted, near misses, the names every JS object
    /// answers to), and for no substrate.
    @Test func thePredicatesMatchJS() throws {
        let rows = try Fixture.load().bySubstrate
        var found = Mismatches()
        var real = 0
        for row in rows {
            let substrate = row.s.flatMap(Substrate.init(rawValue:))
            if substrate != nil { real += 1 }
            let label = row.s.map { "{ substrate: \($0.debugDescription) }" } ?? (row.none == true ? "no tracker" : "no substrate")
            found.check(substrate.usesDayRkey, row.day, "usesDayRkey \(label)")
            found.check(substrate.usesTidRkey, row.tid, "usesTidRkey \(label)")
            found.check(substrate.isConnectable, row.connectable, "isConnectable \(label)")
            found.check(substrate.isChallengeEligible, row.challenge, "isChallengeEligible \(label)")
            found.check(substrate.canAttachImages, row.images, "canAttachImages \(label)")
        }
        found.report("kinds.js predicates by substrate")
        #expect(real == Substrate.allCases.count)
        #expect(rows.count > 30)
    }

    /// Every reader of a whole tracker: `substrateOf`, `inputMethodOf`,
    /// `goalOf`, `hasActiveGoal`, the five predicates, and `goalsForInput`
    /// of what the first two read.
    @Test func theReadersOfATrackerMatchJS() throws {
        let rows = try Fixture.load().trackers
        var found = Mismatches()
        for row in rows {
            try Self.check(row, goals: true, &found)
        }
        found.report("kinds.js readers of a tracker")
        #expect(rows.count > 250)
        // The table has each kind of row it says it has.
        #expect(rows.contains { $0.t.isNull })
        #expect(rows.contains { $0.t.objectValue?["kind"] != nil && $0.t.objectValue?["substrate"] == nil })
        #expect(rows.contains { $0.active } && rows.contains { !$0.active && $0.goal.objectValue != nil })
        let named = Set(rows.compactMap { $0.substrate?.stringValue })
        #expect(named.isSuperset(of: Substrate.allCases.map(\.rawValue)))
    }

    /// A list where a string belongs. The JS joins it into the key of
    /// `GOALS_FOR_INPUT`, so `['toggle']` finds the goals of `toggle`. The
    /// typed readers know no such value, so here it offers no goal, as
    /// every other value that is not a known string does. Everything else
    /// about such a tracker reads as in JS.
    @Test func aListWhereAStringBelongs() throws {
        let rows = try Fixture.load().coerced
        var found = Mismatches()
        var differing = 0
        for row in rows {
            try Self.check(row, goals: false, &found)
            let record = try Self.record(row.t)
            #expect(record?.inputMethod == nil || record?.substrate == nil, "\(Self.text(row.t))")
            let ours = Self.raws(Kinds.goalsForInput(record?.substrate, record?.inputMethod))
            #expect(ours == (record?.substrate == .project ? [] : ["none"]), "\(Self.text(row.t))")
            if ours != row.goals { differing += 1 }
        }
        found.report("kinds.js readers of a tracker that holds a list")
        #expect(differing > 0, "no row shows the difference this test is for")
    }

    /// A `substrate` that is there and names none, beside a `kind` that
    /// names one. The JS reads `substrate` as it is and so knows no
    /// substrate; `RepoRecord` reads on to the `kind`. No snapshot holds
    /// such a tracker: the web writes `substrate` from its own six.
    @Test func aSubstrateThatIsNoneBesideAKind() throws {
        let rows = try Fixture.load().lenient
        #expect(!rows.isEmpty)
        for row in rows {
            let label = Self.text(row.t)
            let record = try #require(try Self.record(row.t), "\(label)")
            let kind = try #require(row.t.objectValue?["kind"]?.stringValue.flatMap(Substrate.init(rawValue:)), "\(label)")
            #expect(row.substrate?.stringValue.flatMap(Substrate.init(rawValue:)) == nil, "\(label)")
            #expect(!row.day && !row.tid && !row.connectable && !row.challenge && !row.images, "\(label)")
            #expect(record.substrate == kind, "\(label)")
        }
    }

    /// `goalsForInput` over strings: every substrate with every input
    /// method, the pairs that do not go together, strings that are neither,
    /// and none.
    @Test func goalsForInputMatchesJS() throws {
        let rows = try Fixture.load().goalsFor
        var found = Mismatches()
        var typed = 0
        for row in rows {
            let label = "(\(row.s?.debugDescription ?? "none"), \(row.i?.debugDescription ?? "none"))"
            found.check(Self.raws(Kinds.goalsForInput(substrate: row.s, inputMethod: row.i)), row.goals, "goalsForInput\(label)")
            // The same through the enums, where both are an enum's string
            // or missing.
            let substrate = row.s.flatMap(Substrate.init(rawValue:))
            let method = row.i.flatMap(InputMethod.init(rawValue:))
            if (row.s == nil || substrate != nil) && (row.i == nil || method != nil) {
                typed += 1
                found.check(Self.raws(Kinds.goalsForInput(substrate, method)), row.goals, "goalsForInput\(label), typed")
            }
        }
        found.report("kinds.js#goalsForInput")
        #expect(rows.count > 200 && typed > 80)
        // Every row of the table is reached by some pair.
        let reached = Set(rows.map(\.goals))
        #expect(reached.isSuperset(of: Kinds.goalsForInputTable.values.map { $0.map(\.rawValue) }))
    }
}
