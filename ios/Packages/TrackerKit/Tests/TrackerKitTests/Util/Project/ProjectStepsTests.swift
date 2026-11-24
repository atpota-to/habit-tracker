import Foundation
import Testing
import TrackerKit

/// `ProjectSteps` (04 §2.18.2, §3.8): projectSteps.js's steps model, the
/// trackers a step can link to, the finish and the pace, and the draft
/// edits, with 04 §5.17's steps rows (check-timeprojgame's projects groups)
/// and the web's answers for drawn inputs (`js-project-steps-*.json`).
@Suite struct ProjectStepsTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSProjectsFixture
    private static let cal = X.london
    private static let en = Locale(identifier: "en_US")
    private static let steps = ProjectSteps(cal: cal, locale: en)

    // MARK: - check-timeprojgame's records

    private static let runGoal: JSONObject = [
        "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200, "period": "week",
        "scope": "current", "cadence": ["frequency": "weekly"],
    ]
    private static let streak: JSONObject = ["type": "streak", "cadence": ["frequency": "daily"]]
    private static let run = record("number", "at://me/to.atpota.tracker.number/run",
                                    ["name": "Run", "unit": "km", "scale": 1, "inputMethod": "value", "goal": .object(runGoal)])
    private static let mood = record("number", "at://me/to.atpota.tracker.number/mood", ["name": "Mood", "inputMethod": "rating"])
    private static let old = record("number", "at://me/to.atpota.tracker.number/old",
                                    ["name": "Old", "archivedAt": "x", "goal": .object(streak)])
    private static let spaceUri = "at://me/space/to.atpota.tracker.personal/self"
    private static let spaceT = record("number", "\(spaceUri)/me/to.atpota.tracker.number/p", ["name": "Pulse", "goal": .object(streak)],
                                       space: spaceUri)
    /// NOW, Sunday 18 October 2026 20:20 in London.
    private static let now = cal.make(2026, 9, 18, 20, 20)
    private static func iso(_ y: Int, _ m0: Int, _ d: Int) -> JSONValue {
        .string(ISOTime.string(cal.make(y, m0, d)))
    }

    private static let projectValue: JSONObject = [
        "name": "Kitchen",
        "startDate": iso(2026, 6, 11),
        "targetDate": iso(2026, 10, 28),
        "milestones": [
            ["id": "b", "title": "Electrics", "order": 1, "done": false, "dueDate": iso(2026, 9, 27)],
            ["id": "a", "title": "Demo", "order": 0, "done": true, "doneAt": iso(2026, 6, 13)],
            ["id": "c", "title": "Run it", "order": 2, "trackerUri": .string(run.uri)],
            ["id": "d", "title": "Gone", "order": 3, "trackerUri": "at://me/to.atpota.tracker.number/gone"],
        ],
    ]
    private static let project = record("project", "at://me/to.atpota.tracker.project/k", projectValue)

    private static func record(_ substrate: String, _ uri: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: "to.atpota.tracker.\(substrate)", space: space, value: value)
    }

    private static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - 04 §5.17: the trackers a step can link to

    @Test func aStepLinksToAGoalNotArchivedNotAProjectInTheSameRepo() {
        let c = Self.steps.linkCandidates([Self.run, Self.mood, Self.old, Self.spaceT, Self.project], projectUri: Self.project.uri)
        #expect(c.map(\.name) == ["Run"])
        #expect(c.first?.goal == "20 km a week")
        let fromSpace = Self.steps.linkCandidates([Self.run, Self.spaceT], space: Self.spaceUri)
        #expect(fromSpace.map(\.name) == ["Pulse", "Run"])
        #expect(ProjectSteps.canLinkFrom(nil, Self.run.uri) && !ProjectSteps.canLinkFrom(nil, Self.spaceT.uri))
        #expect(ProjectSteps.linkedTitle(c.first) == "Run 20 km a week")
        #expect(ProjectSteps.linkedTitle(nil) == "")
    }

    // MARK: - 04 §5.17: the steps in order with their state

    @Test func theStepsReadInOrderWithTheirState() {
        let ctx = ProjectContext(trackers: [Self.run], entriesByTracker: [Self.run.uri: []])
        let m = Self.steps.stepsModel(Self.project, ctx: ctx, now: Self.now)
        #expect(m.rows.map(\.resolved.id) == ["a", "b", "c", "d"])
        #expect(m.rows.map(\.state) == [.done, .todo, .linked, .broken])
        #expect(Self.matches(m.rows[0].note, "^Done (13 Jul|Jul 13)$"))
        #expect(Self.matches(m.rows[1].note, "^Due (27 Oct|Oct 27)$"))
        #expect(m.rows[2].note.hasPrefix("Linked to Run"))
        #expect(m.rows[3].note.contains("gone"))
        #expect(m.done == 1 && m.total == 4 && ProjectSteps.stepsMeta(m) == "1 of 4")
        #expect(ProjectSteps.stepsMeta(nil) == "" && ProjectSteps.stepsMeta(StepsModel(rows: [], done: 0, total: 0)) == "")

        let finish = Self.steps.finishByWords(Self.project, now: Self.now)
        #expect(Self.matches(finish.value, "^(28 Nov|Nov 28) · 6 weeks left$") && finish.set)
        let none = Self.steps.finishByWords(Self.record("project", "at://me/to.atpota.tracker.project/e", [:]), now: Self.now)
        #expect(none.value == "Not set" && !none.set)

        #expect(Self.matches(Self.steps.paceLine(Self.project, ctx: ctx, now: Self.now), "^Behind the pace for (28 Nov|Nov 28)\\.$"))
        var noStart = Self.project
        noStart.value["startDate"] = nil
        #expect(Self.steps.paceLine(noStart, ctx: ctx, now: Self.now) == "")
    }

    /// check-timeprojgame's "one order": written out of order by another
    /// client, the page draws by `order`.
    @Test func thePageDrawsTheStepsByOrder() {
        let p = Self.record("project", "at://did:plc:x/to.atpota.tracker.project/p", [
            "name": "P",
            "milestones": [["id": "A", "title": "A", "order": 2], ["id": "B", "title": "B", "order": 0], ["id": "C", "title": "C", "order": 1]],
        ])
        let drawn = Self.steps.stepsModel(p, ctx: ProjectContext(), now: Self.now).rows.compactMap(\.resolved.id).joined()
        #expect(drawn == "BCA")
    }

    /// A ctx.now decides a linked goal; without one, `now` does (the JS's
    /// own clock). Node, with this record: done at NOW, linked the next
    /// morning.
    @Test func aLinkedGoalIsJudgedAtTheContextsMomentElseAtNow() throws {
        let water = Self.record("number", "at://me/to.atpota.tracker.number/water", [
            "name": "Water", "inputMethod": "counter", "scale": 0,
            "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 8, "period": "day",
                     "scope": "current", "cadence": ["frequency": "daily"]],
        ])
        let entry = RepoRecord(uri: "at://me/to.atpota.tracker.entry/e1", rkey: "e1", collection: TrackerCollection.entry.nsid,
                               value: ["tracker": .string(water.uri), "trackerKind": "number", "date": "2026-10-18", "value": 9])
        let p = Self.record("project", "at://me/to.atpota.tracker.project/w", ["milestones": [["id": "a", "trackerUri": .string(water.uri)]]])
        let entries = [water.uri: [entry]]
        let today = Self.steps.stepsModel(p, ctx: ProjectContext(trackers: [water], entriesByTracker: entries), now: Self.now)
        #expect(today.rows.first?.state == .done)
        let nextDay = Self.cal.make(2026, 9, 19, 9)
        let later = Self.steps.stepsModel(p, ctx: ProjectContext(trackers: [water], entriesByTracker: entries), now: nextDay)
        #expect(later.rows.first?.state == .linked)
        let pinned = Self.steps.stepsModel(p, ctx: ProjectContext(trackers: [water], entriesByTracker: entries, now: Self.now), now: nextDay)
        #expect(pinned.rows.first?.state == .done)
    }

    // MARK: - 04 §5.17: the draft edits

    @Test func theDraftEditsAsCheckTimeprojgameMakesThem() {
        var s = [StepDraft(id: "a", title: "A", done: true, doneAt: "x"), StepDraft(id: "b", title: "B", done: false)]
        s = ProjectSteps.addStep(s, id: "c", title: "")
        #expect(s.count == 3 && s[2].done == false && ProjectSteps.untitled(s[2]))
        s = ProjectSteps.renameStep(s, id: "c", title: "C")
        #expect(s[2].title == "C")
        let r = ProjectSteps.removeStep(s, id: "b")
        #expect(r.steps.map(\.id) == ["a", "c"] && r.index == 1 && r.removed?.id == "b")
        #expect(ProjectSteps.restoreStep(r.steps, removed: r.removed, index: r.index).map(\.id) == ["a", "b", "c"])
        #expect(ProjectSteps.restoreStep(s, removed: s[0], index: 0) == s)
        #expect(ProjectSteps.moveStep(s, id: "a", dir: 1).map(\.id) == ["b", "a", "c"])
        let linked = ProjectSteps.linkStep(s, id: "a", trackerUri: Self.run.uri)
        #expect(linked[0].link == .linked(Self.run.uri) && linked[0].done == nil && linked[0].doneAt == nil)
        #expect(linked[0].row["done"] == nil && linked[0].row["doneAt"] == nil)
        let unlinked = ProjectSteps.linkStep(linked, id: "a", trackerUri: "")
        #expect(unlinked[0].link == .unlinked && unlinked[0].done == false && unlinked[0].row["trackerUri"] == .null)
        let full = Array(repeating: StepDraft(id: "x"), count: 100)
        #expect(ProjectSteps.addStep(full, id: "y").count == 100)
        #expect(ProjectSteps.removeStep(s, id: "nope").index == -1 && ProjectSteps.removeStep(s, id: "nope").removed == nil)
        #expect(ProjectSteps.moveStep(s, id: "a", dir: .min) == s && ProjectSteps.moveStep(s, id: "c", dir: .max) == s)
    }

    // MARK: - 04 §5.17: a linked step's line, the title's limits

    @Test func aLinkedStepReadsItsState() {
        let run = Self.record("number", "u1", ["name": "Run"])
        let med = Self.record("number", "u2", ["name": "Meditate"])
        func linked(_ uri: String, _ label: String?, done: Bool = false, broken: Bool = false) -> ResolvedMilestone {
            ResolvedMilestone(milestone: Milestone(raw: ["trackerUri": .string(uri)]), done: done, linked: true,
                              goalStatus: GoalStatus(label: label), broken: broken)
        }
        #expect(ProjectSteps.linkedLine(linked("u1", "14.1 / 20 km"), trackers: [run]) == "Linked to Run · 14.1 of 20 km")
        #expect(ProjectSteps.linkedLine(linked("u2", "13 day streak", done: true), trackers: [med])
            == "Done · linked to Meditate · 13-day streak")
        #expect(ProjectSteps.linkedLine(linked("u9", nil, broken: true), trackers: [run]).contains("gone"))
    }

    @Test func titlesKeepBothLexiconLimits() {
        let cjk = String(repeating: "漢", count: 200)
        let t = ProjectSteps.clampStepTitle(cjk)
        #expect(t.utf8.count <= 400 && t.utf16.count == 133)
        #expect(ProjectSteps.clampStepTitle("  Paint  ") == "Paint")
        #expect(ProjectSteps.clampStepTitle(String(repeating: "a", count: 250)).utf16.count == 200)
        #expect(ProjectSteps.clampStepTitle(nil) == "")
        let renamed = ProjectSteps.renameStep([StepDraft(id: "a")], id: "a", title: cjk)
        #expect(renamed[0].title.utf8.count <= 400)
    }

    // MARK: - The draft row's JSON form

    /// The three states of a link, a `done` that is no bool and what the
    /// app does not know all survive a draft row's round trip.
    @Test func aDraftRowKeepsWhatItHolds() throws {
        let row: JSONObject = ["id": "a", "title": "T", "done": "yes", "doneAt": 5, "order": 2, "x": ["y": true]]
        let draft = StepDraft(row: row)
        #expect(draft.done == nil && draft.doneAt == nil && draft.link == .unchanged)
        #expect(draft.row == row)
        #expect(StepDraft(row: ["id": "a", "trackerUri": .null]).link == .unlinked)
        #expect(StepDraft(row: ["id": "a", "trackerUri": "at://u"]).link == .linked("at://u"))
        let odd = StepDraft(row: ["id": "a", "trackerUri": 5])
        #expect(odd.link == .unchanged && odd.row["trackerUri"] == 5 && !ProjectSteps.untitled(odd))
        #expect(StepDraft(row: ["id": "a"]).row == ["id": "a", "title": ""])
        #expect(StepDraft(json: .string("x")) == nil)
        let linked = ProjectSteps.linkStep([StepDraft(row: row)], id: "a", trackerUri: "at://u")[0]
        #expect(linked.row == ["id": "a", "title": "T", "order": 2, "x": ["y": true], "trackerUri": "at://u"])
    }

    // MARK: - The web's answers

    private struct Bench {
        let pool: [TrackerRef]
        let entries: [String: [EntryRef]]
    }

    private static func bench(_ fixture: JSONObject) throws -> Bench {
        Bench(pool: try X.records(fixture["pool"]), entries: try X.entriesByTracker(fixture["entries"]))
    }

    @Test func titlesAndLabelsAsTheWebCutsThem() throws {
        let fixture = try Fixture.load("js-project-steps-titles")
        var rows = Mismatches()
        for c in try F.lists(fixture["titles"]) {
            let s = c[0].stringValue
            rows.checkText(ProjectSteps.clampStepTitle(s), c[1].stringValue, "clampStepTitle(\(String(reflecting: s)))")
            let renamed = ProjectSteps.renameStep([StepDraft(id: "a")], id: "a", title: s)[0].title
            rows.checkText(renamed, c[2].stringValue, "renameStep(\(String(reflecting: s)))")
        }
        let run = Self.record("number", "u1", ["name": "Run"])
        for c in try F.lists(fixture["labels"]) {
            let label = c[0].stringValue
            for (k, done) in [false, true].enumerated() {
                let m = ResolvedMilestone(milestone: Milestone(raw: ["trackerUri": "u1"]), done: done, linked: true,
                                          goalStatus: GoalStatus(label: label))
                rows.checkText(ProjectSteps.linkedLine(m, trackers: [run]), c[k + 1].stringValue, "linkedLine(\(String(reflecting: label)), done \(done))")
            }
        }
        Fixture.note("titles", rows)
        if Fixture.committed { #expect(rows.checked == 2 * 123 + 2 * 120) }
        rows.report("js-project-steps-titles")
    }

    @Test func stepsTheFinishAndThePaceAsTheWebReadsThem() throws {
        let fixture = try Fixture.load("js-project-steps-model")
        let b = try Self.bench(fixture)
                var rows = Mismatches()
        for c in try F.rows(fixture["cases"]) {
            let name = try F.string(c["name"])
            let drop = Set(try F.list(c["drop"]).map { try F.int($0) })
            let unloaded = Set(try F.list(c["unloaded"]).map { try F.string($0) })
            let trackers = b.pool.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
            let entries = b.entries.filter { !unloaded.contains($0.key) }
            let now = try #require(F.instant(c["now"]))
            let ctx = ProjectContext(trackers: trackers, entriesByTracker: entries, now: F.instant(c["ctxNow"]))
            let p = X.project(try F.object(c["value"]))
            let model = Self.steps.stepsModel(p, ctx: ctx, now: now)
            let got = model.rows.map { row -> String in
                "\(row.resolved.milestone.raw["id"]?.stringValue ?? "null")|\(row.state.rawValue)|\(row.note)|\(row.resolved.done)"
            }
            let want = try F.lists(c["rows"]).map { r -> String in
                "\(r[0].stringValue ?? "null")|\(try F.string(r[1]))|\(try F.string(r[2]))|\(try F.bool(r[3]))"
            }
            rows.checkLines(got, want, "\(name): rows")
            let counts = try F.list(c["counts"])
            rows.check("\(model.done) \(model.total) \(ProjectSteps.stepsMeta(model))",
                       "\(try F.int(counts[0])) \(try F.int(counts[1])) \(try F.string(counts[2]))", "\(name): counts")
            let finish = Self.steps.finishByWords(p, now: now)
            let wantFinish = try F.list(c["finish"])
            rows.checkText(finish.value, wantFinish[0].stringValue, "\(name): finishByWords")
            rows.check(finish.set, try F.bool(wantFinish[1]), "\(name): finishByWords set")
            rows.checkText(Self.steps.paceLine(p, ctx: ctx, now: now), c["pace"]?.stringValue, "\(name): paceLine")
        }
        Fixture.note("model", rows)
        if Fixture.committed { #expect(rows.checked == 128 * 5) }
        rows.report("js-project-steps-model")
    }

    @Test func linkCandidatesAsTheWebListsThem() throws {
        let fixture = try Fixture.load("js-project-steps-links")
        let pools = try F.list(fixture["pools"]).map { try X.records($0) }
        var rows = Mismatches()
        for c in try F.rows(fixture["cases"]) {
            let pool = pools[try F.int(c["pool"])]
            let projectUri = c["projectUri"]?.stringValue
            let space = c["space"]?.stringValue
            let got = Self.steps.linkCandidates(pool, projectUri: projectUri, space: space).map {
                "\($0.uri)|\($0.name)|\($0.goal)|\($0.color ?? "null")|\(ProjectSteps.linkedTitle($0))"
            }
            let want = try F.lists(c["candidates"]).map {
                "\(try F.string($0[0]))|\(try F.string($0[1]))|\(try F.string($0[2]))|\($0[3].stringValue ?? "null")|\(try F.string($0[4]))"
            }
            let index = try F.int(c["pool"])
            rows.checkLines(got, want, "pool \(index), projectUri \(projectUri ?? "null"), space \(space ?? "null")")
        }
        for pair in try F.lists(fixture["pairs"]) {
            let dest = pair[0].stringValue
            let uri = try F.string(pair[1])
            rows.check(ProjectSteps.canLinkFrom(dest, uri), try F.bool(pair[2]), "canLinkFrom(\(dest ?? "null"), \(uri))")
        }
        Fixture.note("links", rows)
        if Fixture.committed { #expect(rows.checked == 228 + 48) }
        rows.report("js-project-steps-links")
    }

    @Test func theDraftEditsAsTheWebMakesThem() throws {
        let fixture = try Fixture.load("js-project-steps-drafts")
        var rows = Mismatches()
        /// A JS draft row as the port writes it: a missing title is `""`.
        func normal(_ value: JSONValue?) throws -> JSONObject {
            var row = try F.object(value)
            if row["title"] == nil { row["title"] = "" }
            return row
        }
        func drafts(_ value: JSONValue?) throws -> [StepDraft] {
            try F.rows(value).map(StepDraft.init(row:))
        }
        for (n, sequence) in try F.rows(fixture["sequences"]).enumerated() {
            var s = try drafts(sequence["start"])
            for (k, op) in try F.rows(sequence["ops"]).enumerated() {
                let args = try F.list(op["op"])
                let what = "sequence \(n), op \(k) \(args.map { jsString($0) })"
                switch try F.string(args[0]) {
                case "add":
                    s = ProjectSteps.addStep(s, id: try F.string(args[1]), title: try F.string(args[2]), trackerUri: args[3].stringValue)
                case "rename":
                    s = ProjectSteps.renameStep(s, id: try F.string(args[1]), title: args[2].stringValue)
                case "remove":
                    let got = ProjectSteps.removeStep(s, id: try F.string(args[1]))
                    s = got.steps
                    rows.check(got.index, try F.int(op["index"]), "\(what): index")
                    rows.check(got.removed?.row, try op["removed"].flatMap { $0.isNull ? nil : try normal($0) }, "\(what): removed")
                case "restore":
                    let removed = try op["with"].flatMap { $0.isNull ? nil : StepDraft(row: try normal($0)) }
                    s = ProjectSteps.restoreStep(s, removed: removed, index: args[1].intValue)
                case "move":
                    s = ProjectSteps.moveStep(s, id: try F.string(args[1]), dir: try F.int(args[2]))
                case "link":
                    s = ProjectSteps.linkStep(s, id: try F.string(args[1]), trackerUri: args[2].stringValue)
                default:
                    Issue.record("\(what): an edit this suite does not know")
                }
                rows.check(s.map(\.row), try F.list(op["steps"]).map(normal), "\(what): steps")
                if let untitled = op["untitled"], !untitled.isNull {
                    rows.check(s.map(ProjectSteps.untitled), try F.list(untitled).map { try F.bool($0) }, "\(what): untitled")
                }
            }
        }
        Fixture.note("drafts", rows)
        rows.report("js-project-steps-drafts")
    }

    /// Reads the `js-project-steps-*.json` fixtures, written by
    /// `ios/Tools/trackerkit-data/project-steps.mjs` (Fixtures/README.md).
    /// A folder named in `TRACKERKIT_PROJECT_STEPS_FIXTURES` that holds the
    /// file is read instead: a larger run of the same exporter.
    private enum Fixture {
        static func load(_ name: String) throws -> JSONObject {
            var url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
            if let folder = larger {
                let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
                if FileManager.default.fileExists(atPath: other.path) { url = other }
            }
            return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
        }

        static var larger: String? {
            guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_PROJECT_STEPS_FIXTURES"], !folder.isEmpty else { return nil }
            return folder
        }

        static var committed: Bool { larger == nil }

        static func note(_ what: String, _ rows: Mismatches) {
            guard larger != nil else { return }
            print("larger run: project steps \(what): \(rows.checked) comparisons")
        }
    }
}
