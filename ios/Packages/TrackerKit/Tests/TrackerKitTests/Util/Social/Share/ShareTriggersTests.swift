import Foundation
import Testing
import TrackerKit

/// 06 §5.17's trigger rows (check-social-models "shareTriggers · pinned"),
/// then every row of `js-sharing-triggers.json`.
@Suite struct ShareTriggersTests {
    typealias X = JSSharingFixture

    /// A tracker of `substrate` with `value`; its URI and collection are
    /// named for the substrate, as the fixture's are.
    private func tracker(_ substrate: String, _ value: JSONObject = [:]) -> TrackerRef {
        RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.\(substrate)/x", rkey: "x", collection: "to.atpota.tracker.\(substrate)", value: value)
    }

    @Test func pinnedRows() {
        #expect(ShareTriggers.triggersFor(tracker("number", ["goal": ["type": "reach"]])).map(\.value) == [.cadence, .goal, .record])
        #expect(ShareTriggers.triggersFor(tracker("time", ["goal": ["type": "reach"]])).map(\.value) == [.cadence, .goal])
        #expect(ShareTriggers.triggersFor(tracker("dataset")).map(\.label) == ["As you write"])
        #expect(ShareTriggers.triggerFor(tracker("number", ["goal": ["type": "streak"], "share": ["trigger": "streak"]])) == .streak)
        #expect(ShareTriggers.triggerFor(tracker("number", ["goal": ["type": "limit"], "share": ["trigger": "streak"]])) == .cadence)
        #expect(ShareTriggers.triggerFor(nil) == .cadence)
        // clampEvery of [0, -5, 1.9, "12", 400, NaN, nil, "x", 365]: a string is read with jsNumber (06 §5.0).
        let inputs: [Double?] = [0, -5, 1.9, jsNumber("12"), 400, .nan, nil, jsNumber("x"), 365]
        #expect(inputs.map(ShareTriggers.clampEvery) == [1, 1, 1, 12, 365, 1, 1, 1, 365])
        #expect(ShareTriggers.shareUnitWords("list") == ("entry", "entries"))
        #expect(ShareTriggers.shareUnitWords("dataset") == ("log", "logs"))
        #expect(ShareTriggers.shareUnitWords("time") == ("session", "sessions"))
        #expect(ShareTriggers.everyText(1, substrate: "project") == "1 milestone")
        #expect(ShareTriggers.everyText(3, substrate: "number") == "3 logs")
        let all = [ShareTriggers.streak, ShareTriggers.reach, ShareTriggers.number, ShareTriggers.list, ShareTriggers.project, ShareTriggers.time,
                   ShareTriggers.timeStreak, ShareTriggers.timeReach].flatMap { $0 }
        for option in all {
            let first = option.label.unicodeScalars.first.map { $0.value >= 0x41 && $0.value <= 0x5A } ?? false
            let rest = option.label.unicodeScalars.dropFirst().allSatisfy { ($0.value >= 0x61 && $0.value <= 0x7A) || $0 == " " }
            #expect(first && rest, "sentence case: \(option.label)")
        }
        #expect(ShareTriggers.streakMilestonesNote == "At 7, 30, 100 days…")
    }

    @Test func eachSubstrateOffersItsOwn() {
        #expect(ShareTriggers.triggersFor(tracker("project", ["goal": ["type": "streak"]])) == ShareTriggers.project)
        #expect(ShareTriggers.triggersFor(tracker("list", ["goal": ["type": "reach"]])) == ShareTriggers.list)
        #expect(ShareTriggers.triggersFor(tracker("time", ["goal": ["type": "streak"]])) == ShareTriggers.timeStreak)
        #expect(ShareTriggers.triggersFor(tracker("time")) == ShareTriggers.time)
        // A game offers by its goal, as a number does.
        #expect(ShareTriggers.triggersFor(tracker("game", ["goal": ["type": "streak"]])) == ShareTriggers.streak)
        #expect(ShareTriggers.triggersFor(nil) == ShareTriggers.number)
    }

    // MARK: Every row of js-sharing-triggers.json

    @Test func matchesTheJS() throws {
        let fixture = try X.load("js-sharing-triggers")
        var rows = Mismatches()
        func record(_ value: JSONValue?) -> TrackerRef? {
            guard let o = value?.objectValue, let substrate = o["substrate"]?.stringValue else { return nil }
            return tracker(substrate, o["value"]?.objectValue ?? [:])
        }
        func check(_ name: String, _ got: JSONValue, _ want: JSONValue?, _ row: @autoclosure () -> String) {
            rows.checkText(X.text(got), X.text(want ?? .null), "\(name) \(row())")
        }

        let lists = try X.F.object(fixture["TRIGGERS"])
        let ours: [(String, [TriggerOption])] = [("streak", ShareTriggers.streak), ("reach", ShareTriggers.reach), ("number", ShareTriggers.number),
                                                 ("list", ShareTriggers.list), ("project", ShareTriggers.project), ("time", ShareTriggers.time),
                                                 ("timeStreak", ShareTriggers.timeStreak), ("timeReach", ShareTriggers.timeReach)]
        rows.check(lists.count, ours.count, "TRIGGERS has eight lists")
        for (name, options) in ours {
            let got = JSONValue.array(options.map { .object(["value": .string($0.value.rawValue), "label": .string($0.label)]) })
            check("TRIGGERS", got, lists[name], name)
        }
        rows.checkText(ShareTriggers.streakMilestonesNote, fixture["STREAK_MILESTONES_NOTE"]?.stringValue, "STREAK_MILESTONES_NOTE")

        for row in try X.F.rows(fixture["triggersFor"]) {
            let got = JSONValue.array(ShareTriggers.triggersFor(record(row["tracker"])).map { .string($0.value.rawValue) })
            check("triggersFor", got, row["result"], X.label(row, "tracker"))
        }
        for row in try X.F.rows(fixture["triggerFor"]) {
            check("triggerFor", .string(ShareTriggers.triggerFor(record(row["tracker"])).rawValue), row["result"], X.label(row, "tracker"))
        }
        for row in try X.F.rows(fixture["clampEvery"]) {
            let n = try X.F.object(row["n"])
            let input: Double?
            if let bits = n["number"] {
                input = try X.F.num(bits)
            } else if let text = n["text"] {
                input = jsNumber(text)
            } else if let flag = n["bool"] {
                input = jsNumber(flag)
            } else if n["null"] != nil {
                input = jsNumber(.null)
            } else {
                input = nil
            }
            check("clampEvery", .int(ShareTriggers.clampEvery(input)), row["result"], X.label(row, "n"))
        }
        for row in try X.F.rows(fixture["shareUnitWords"]) {
            let words = ShareTriggers.shareUnitWords(row["substrate"]?.stringValue)
            check("shareUnitWords", .object(["one": .string(words.one), "many": .string(words.many)]), row["result"], X.label(row, "substrate"))
        }
        for row in try X.F.rows(fixture["everyText"]) {
            let n = try X.F.int(row["n"])
            check("everyText", .string(ShareTriggers.everyText(n, substrate: row["substrate"]?.stringValue)), row["result"], "\(n) \(X.label(row, "substrate"))")
        }
        rows.report("js-sharing-triggers.json")
        X.note("shareTriggers", rows)
    }
}
