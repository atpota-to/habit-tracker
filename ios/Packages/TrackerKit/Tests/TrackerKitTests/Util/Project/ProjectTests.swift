import Foundation
import Testing
import TrackerKit

/// `ProjectModel` (04 §2.18.1, §3.8): project.js's steps, progress, linked
/// notes and span, with 04 §5.17's vectors (check-tracker-models' "project
/// and kept" group, check-timeprojgame's orders) and the web's answers for
/// drawn projects (`js-projects-steps.json`, `js-projects-order.json`).
@Suite struct ProjectTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSProjectsFixture
    private static let cal = X.london
    private static let model = ProjectModel(cal: cal)

    /// check-tracker-models' account, with its kitchen and its water.
    private struct Bench {
        let trackers: [TrackerRef]
        let entries: [String: [EntryRef]]
        let now: Date
        let kitchen: TrackerRef
        let water: TrackerRef

        init() throws {
            (trackers, entries, now) = try X.models()
            kitchen = try #require(trackers.first { $0.rkey == "kitchen" })
            water = try #require(trackers.first { $0.rkey == "water" })
        }

        /// The bench's `at(n, h)`: `n` days from NOW at `h` o'clock, local.
        func at(_ n: Int, _ h: Int) -> String {
            let p = cal.parts(of: cal.addingDays(n, to: now))
            return ISOTime.string(cal.make(p.year, p.month0, p.day, h))
        }

        var waterMet: Bool {
            GoalEngine(cal: cal).deriveGoalStatus(water, entries: entries[water.uri], now: now).met == true
        }
    }

    private static func iso(_ date: Date?) -> String? {
        date.map(ISOTime.string)
    }

    // MARK: - 04 §5.17: resolveMilestones

    @Test func manualStepsReadTheirOwnDoneAndALinkedStepItsGoal() throws {
        let b = try Bench()
        let ms = Self.model.resolveMilestones(b.kitchen, trackers: b.trackers, entriesByTracker: b.entries, now: b.now)
        #expect(ms.count == 4)
        #expect(ms.map(\.title) == ["Demo", "Worktop", "Splashback", "Paint"])
        #expect(ms[0].done && ms[1].done && !ms[2].done)
        #expect(!ms[0].linked && ms[0].goalStatus == nil && !ms[0].broken && !ms[0].indeterminate)
        // Water's goal (a daily 8, summed over everything) is met: the linked step is done.
        #expect(b.waterMet)
        #expect(ms[3].linked && ms[3].done == b.waterMet && !ms[3].broken && !ms[3].indeterminate)
        #expect(ms[3].goalStatus?.met == true && ms[3].trackerUri == b.water.uri)
    }

    @Test func aLinkedStepWithItsTrackerGoneIsBroken() throws {
        let b = try Bench()
        let ms = Self.model.resolveMilestones(b.kitchen, trackers: [], entriesByTracker: [:], now: b.now)
        #expect(ms[3].broken && ms[3].linked && !ms[3].done && ms[3].goalStatus == nil)
    }

    @Test func aLinkedStepWhoseTrackerHasNoGoalIsBroken() throws {
        let b = try Bench()
        let noGoal = X.tracker("number", "ng", ["name": "Open", "inputMethod": "value", "scale": 0])
        var kitchen2 = b.kitchen
        kitchen2.value["milestones"] = [["id": "x", "title": "X", "order": 0, "trackerUri": .string(noGoal.uri)]]
        let ms = Self.model.resolveMilestones(kitchen2, trackers: [noGoal], entriesByTracker: [:], now: b.now)
        #expect(ms[0].broken && !ms[0].indeterminate && !ms[0].done)
        #expect(ms[0].goalStatus?.met == nil && ms[0].goalStatus?.type == "none")
    }

    /// A goal-carrying tracker whose entries are not loaded cannot be told:
    /// indeterminate, not broken, not done.
    @Test func aLinkedStepWhoseEntriesAreNotLoadedIsIndeterminate() throws {
        let b = try Bench()
        var entries = b.entries
        entries[b.water.uri] = nil
        let ms = Self.model.resolveMilestones(b.kitchen, trackers: b.trackers, entriesByTracker: entries, now: b.now)
        #expect(ms[3].indeterminate && !ms[3].broken && !ms[3].done)
        let p = Self.model.projectProgress(b.kitchen, trackers: b.trackers, entriesByTracker: entries, now: b.now)
        #expect(p == ProjectProgress(percent: 0.5, indeterminate: true, done: 2, total: 4))
        #expect(ProjectModel.linkedNote(ms[3], trackers: b.trackers) == "Linked, still loading")
    }

    // MARK: - 04 §5.17: projectProgress

    @Test func projectProgressWeighsTheSteps() throws {
        let b = try Bench()
        let pr = Self.model.projectProgress(b.kitchen, trackers: b.trackers, entriesByTracker: b.entries, now: b.now)
        #expect(pr.total == 4 && pr.done == (b.waterMet ? 3 : 2) && !pr.indeterminate)
        #expect(pr.percent == 0.75)
        #expect(Self.model.projectProgress(X.project([:]), now: b.now) == ProjectProgress(percent: 0, indeterminate: false, done: 0, total: 0))
    }

    @Test func aStepWeighsItsWeightAboveZeroElseOne() {
        let p = X.project(["milestones": [
            ["id": "a", "weight": 3, "done": true], ["id": "b", "weight": 0], ["id": "c", "weight": "2", "done": true],
            ["id": "d", "weight": -1], ["id": "e", "weight": 0.5, "done": true],
        ]])
        let pr = Self.model.projectProgress(p, now: Date(timeIntervalSince1970: 0))
        // 3 + 1 + 2 + 1 + 0.5 in all; 3 + 2 + 0.5 done.
        #expect(pr == ProjectProgress(percent: 5.5 / 7.5, indeterminate: false, done: 5.5, total: 7.5))
    }

    // MARK: - 04 §5.17: linkedNote

    @Test func linkedNotes() throws {
        let b = try Bench()
        let ms = Self.model.resolveMilestones(b.kitchen, trackers: b.trackers, entriesByTracker: b.entries, now: b.now)
        #expect(ProjectModel.linkedNote(ms[0], trackers: b.trackers) == "")
        let note = ProjectModel.linkedNote(ms[3], trackers: b.trackers)
        #expect(note.hasPrefix("Linked to Water"), "the linked note: \(note)")
        #expect(note == "Linked to Water, \(ms[3].goalStatus?.label ?? "?")")
        #expect(ProjectModel.linkedNote(ms[3], trackers: []) == "Linked, but that tracker is gone")
        var broken = ms[3]
        broken.broken = true
        #expect(ProjectModel.linkedNote(broken, trackers: b.trackers) == "Linked, but that tracker has no goal")
        // A tracker with no name is "a tracker"; a status with no label adds nothing.
        let unnamed = X.tracker("number", "un", ["inputMethod": "value"])
        let step = ResolvedMilestone(milestone: Milestone(raw: ["trackerUri": .string(unnamed.uri)]), done: false, linked: true,
                                     goalStatus: GoalStatus(type: "reach", met: false))
        #expect(ProjectModel.linkedNote(step, trackers: [unnamed]) == "Linked to a tracker")
    }

    // MARK: - 04 §5.17: projectSpan

    @Test func theSpanRunsStartToTarget() throws {
        let b = try Bench()
        let span = Self.model.projectSpan(b.kitchen, now: b.now)
        #expect(Self.iso(span.start) == b.kitchen.value["startDate"]?.stringValue)
        #expect(Self.iso(span.end) == b.kitchen.value["targetDate"]?.stringValue)
    }

    @Test func withoutDatesTheSpanRunsFirstStepToLast() throws {
        let b = try Bench()
        let loose = X.project(["milestones": [["dueDate": .string(b.at(5, 9))], ["doneAt": .string(b.at(-5, 9))]]])
        let span = Self.model.projectSpan(loose, now: b.now)
        #expect(Self.iso(span.start) == b.at(-5, 9) && Self.iso(span.end) == b.at(5, 9))
    }

    @Test func withNothingTheSpanRunsFromNowTo30DaysOn() throws {
        let b = try Bench()
        let span = Self.model.projectSpan(X.project([:]), now: b.now)
        #expect(span.start == b.now)
        #expect(span.end?.timeIntervalSince1970 == b.now.timeIntervalSince1970 + 30 * 86_400)
    }

    /// A stored date that is no date is the JS's Invalid Date.
    @Test func aDateThatIsNoDateIsNil() {
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let span = Self.model.projectSpan(X.project(["startDate": "soon", "targetDate": "2026-11-28T00:00:00.000Z"]), now: now)
        #expect(span.start == nil && Self.iso(span.end) == "2026-11-28T00:00:00.000Z")
        // A number is milliseconds, as `new Date(5)` reads it; text sorts as text.
        let steps = Self.model.projectSpan(X.project(["milestones": [["doneAt": 5], ["dueDate": "2026-10-01T09:00:00.000Z"]]]), now: now)
        #expect(Self.iso(steps.start) == "2026-10-01T09:00:00.000Z" && steps.end == Date(timeIntervalSince1970: 0.005))
    }

    // MARK: - 04 §5.17: stepsInOrder

    private static func step(_ id: String, _ order: JSONValue? = nil) -> Milestone {
        var m = Milestone(raw: ["id": .string(id), "title": .string(id)])
        if let order { m.raw["order"] = order }
        return m
    }

    private static func ids(_ ms: [Milestone]) -> String {
        ProjectModel.stepsInOrder(ms).compactMap(\.id).joined()
    }

    @Test func stepsInOrder() {
        #expect(Self.ids([Self.step("A", 2), Self.step("B", 0), Self.step("C", 1)]) == "BCA")
        // No order: its array place (x at 0 ties y at 0, the array first).
        #expect(Self.ids([Self.step("x"), Self.step("y", 0), Self.step("z")]) == "xyz")
        // A null order is no order.
        #expect(Self.ids([Self.step("x", 5), Self.step("y"), Self.step("z", .null)]) == "yzx")
        // Ties by the array.
        #expect(Self.ids([Self.step("x", 1), Self.step("y", 1), Self.step("z", 0)]) == "zxy")
    }

    @Test func anOrderIsReadAsNumberReadsIt() {
        // "2" ranks 2, true 1, "" and "x" their index, [4] 4, " 3 " 3.
        #expect(Self.ids([Self.step("a", "2"), Self.step("b", true), Self.step("c", ""), Self.step("d", "x")]) == "bacd")
        #expect(Self.ids([Self.step("a", [4]), Self.step("b", " 3 "), Self.step("c", "Infinity"), Self.step("d", 1.5)]) == "dcba")
    }

    /// The store's raw lists: an item that is not an object keeps its place.
    @Test func stepsInOrderOfARawList() {
        let list: [JSONValue] = [.null, ["id": "a", "order": 3], 5, "str", ["id": "b", "order": -1]]
        #expect(ProjectModel.stepsInOrder(list) == [["id": "b", "order": -1], .null, 5, ["id": "a", "order": 3], "str"])
    }

    // MARK: - missingLinkCtx and projectSteps

    @Test func withoutTheTrackersALinkedStepReadsNotDoneAndWarnsOncePerCaller() throws {
        let b = try Bench()
        let lines = X.Lines()
        let model = ProjectModel(cal: Self.cal, log: lines.sink)
        let ctx = ProjectContext(trackers: b.trackers, entriesByTracker: b.entries)
        let with = model.projectSteps(b.kitchen, ctx: ctx, where: "kept.keptOnDate", now: b.now)
        #expect(with.done == 3 && with.total == 4 && lines.all.isEmpty)
        let bare = model.projectSteps(b.kitchen, ctx: nil, where: "kept.keptOnDate", now: b.now)
        #expect(bare.done == 2 && bare.total == 4)
        #expect(lines.all == [
            "warning: kept.keptOnDate: a project with linked steps needs { trackers, entriesByTracker }; its linked steps read as not done",
        ])
        _ = model.projectSteps(b.kitchen, ctx: nil, where: "kept.keptOnDate", now: b.now)
        #expect(lines.all.count == 1, "once for each caller")
        _ = model.projectSteps(b.kitchen, ctx: nil, where: "kept.weekSummary", now: b.now)
        #expect(lines.all.count == 2 && lines.all[1].hasPrefix("warning: kept.weekSummary: "))
        // The JS's defaults name the caller.
        #expect(model.missingLinkCtx(b.kitchen, ctx: nil))
        _ = model.projectSteps(b.kitchen, ctx: nil, now: b.now)
        #expect(lines.all.count == 4 && lines.all[2].hasPrefix("warning: project: ") && lines.all[3].hasPrefix("warning: projectSteps: "))
        // A project with no linked step needs nothing.
        #expect(!model.missingLinkCtx(X.project(["milestones": [["id": "a", "trackerUri": ""]]]), ctx: nil, where: "other"))
        #expect(lines.all.count == 4)
    }

    /// Copies of one model share its warnings, as the JS's module does.
    @Test func copiesOfAModelShareTheirWarnings() throws {
        let b = try Bench()
        let lines = X.Lines()
        let model = ProjectModel(cal: Self.cal, log: lines.sink)
        let copy = model
        _ = model.missingLinkCtx(b.kitchen, ctx: nil, where: "a")
        _ = copy.missingLinkCtx(b.kitchen, ctx: nil, where: "a")
        #expect(lines.all.count == 1)
        // Another model has its own.
        _ = ProjectModel(cal: Self.cal, log: lines.sink).missingLinkCtx(b.kitchen, ctx: nil, where: "a")
        #expect(lines.all.count == 2)
    }

    /// `projectSteps` judges a linked goal at `now`, not at `ctx.now`, as the
    /// JS (which hands the engine no moment) never reads `ctx.now` there.
    @Test func projectStepsJudgesAtNow() throws {
        let cal = Self.cal
        let now = cal.make(2026, 9, 18, 20, 20)
        let water = X.tracker("number", "w", ["name": "Water", "inputMethod": "counter", "scale": 0, "goal": [
            "type": "reach", "aggregation": "sum", "targetValue": 8, "period": "day", "scope": "current", "cadence": ["frequency": "daily"],
        ]])
        let entries = [water.uri: [JSSmallFixture.record(.entry, rkey: "e", value: ["tracker": .string(water.uri), "date": "2026-10-18", "value": 9])]]
        let p = X.project(["milestones": [["id": "a", "trackerUri": .string(water.uri)]]])
        let ctx = ProjectContext(trackers: [water], entriesByTracker: entries, now: cal.addingDays(1, to: now))
        #expect(Self.model.projectSteps(p, ctx: ctx, now: now).done == 1)
        #expect(Self.model.projectSteps(p, ctx: ctx, now: cal.addingDays(1, to: now)).done == 0)
    }

    // MARK: - What the JS throws on

    /// A `null` step is passed over (the JS throws a TypeError), any other
    /// item that is no object is a step with nothing in it, and a
    /// `milestones` that is no list is no steps (the JS throws on one that
    /// is truthy).
    @Test func whatTheJSThrowsOnIsPassedOver() {
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let p = X.project(["milestones": [.null, ["id": "a", "done": true], 5, "ab", .null]])
        let rows = Self.model.resolveMilestones(p, now: now)
        #expect(rows.count == 3 && rows[0].done && !rows[1].done && !rows[2].done && rows[1].milestone.raw.isEmpty)
        #expect(Self.model.projectProgress(p, now: now) == ProjectProgress(percent: 1 / 3, indeterminate: false, done: 1, total: 3))
        #expect(Self.model.projectSpan(p, now: now).start == now)
        for list: JSONValue in [["id": "a", "trackerUri": "x"], "abc", 5, true] {
            let odd = X.project(["milestones": list])
            #expect(Self.model.resolveMilestones(odd, now: now).isEmpty)
            #expect(!Self.model.missingLinkCtx(odd, ctx: nil, where: "odd"))
        }
    }

    /// A progress whose figures are NaN (weights past what a double holds)
    /// is equal to itself, and hashes once.
    @Test func aProgressOfNaNIsEqualToItself() {
        let p = X.project(["milestones": [["id": "a", "weight": 1e308, "done": true], ["id": "b", "weight": 1e308, "done": true]]])
        let pr = Self.model.projectProgress(p, now: Date(timeIntervalSince1970: 0))
        #expect(pr.percent.isNaN && pr.total == .infinity)
        #expect(pr == pr && Set([pr, pr]).count == 1)
    }

    // MARK: - The web's answers

    private static func cells(_ s: GoalStatus?) -> String {
        guard let s else { return "-" }
        return "\(s.type) \(s.met.map { "\($0)" } ?? "-") \(s.indeterminate) \(s.label ?? "-")"
    }

    private static func cells(_ value: JSONValue) throws -> String {
        guard let c = value.arrayValue else { return "-" }
        return "\(try F.string(c[0])) \(c[1].boolValue.map { "\($0)" } ?? "-") \(try F.bool(c[2])) \(c[3].stringValue ?? "-")"
    }

    private static func progress(_ p: ProjectProgress) -> [String] {
        [F.text(p.percent), "\(p.indeterminate)", F.text(p.done), F.text(p.total)]
    }

    private static func progress(_ value: JSONValue?) throws -> [String] {
        let c = try F.list(value)
        return [F.text(try F.num(c[0])), "\(try F.bool(c[1]))", F.text(try F.num(c[2])), F.text(try F.num(c[3]))]
    }

    @Test func theWebsAnswersForDrawnProjects() throws {
        let fixture = try X.load("js-projects-steps")
        let now = JSCoreFixture.date(ms: try F.int(fixture["now"]))
        let pool = try X.records(fixture["pool"])
        let allEntries = try X.entriesByTracker(fixture["entries"])
        var m = Mismatches()
        var cases = 0
        for row in try F.rows(fixture["cases"]) {
            cases += 1
            let name = try F.string(row["name"])
            let p = X.project(try F.object(row["value"]))
            let drop = Set(try F.list(row["drop"]).map { try F.int($0) })
            let unloaded = Set(try F.list(row["unloaded"]).map { try F.string($0) })
            let trackers = pool.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
            let entries = allEntries.filter { !unloaded.contains($0.key) }
            let ctx = ProjectContext(trackers: trackers, entriesByTracker: entries)
            let lines = X.Lines()
            let model = ProjectModel(cal: Self.cal, log: lines.sink)

            // resolveMilestones, with linkedNote of each row.
            let rows = model.resolveMilestones(p, trackers: trackers, entriesByTracker: entries, now: now)
            let got = rows.map {
                "\($0.done) \($0.linked) \($0.broken) \($0.indeterminate) | \(Self.cells($0.goalStatus)) | "
                    + "\(ProjectModel.linkedNote($0, trackers: trackers)) | \(ProjectModel.linkedNote($0))"
            }
            let want = try F.lists(row["rows"]).map {
                "\(try F.bool($0[0])) \(try F.bool($0[1])) \(try F.bool($0[2])) \(try F.bool($0[3])) | \(try Self.cells($0[4])) | "
                    + "\(try F.string($0[5])) | \(try F.string($0[6]))"
            }
            m.checkLines(got, want, "\(name): resolveMilestones")

            // stepsInOrder of the resolved rows, each marked with its index.
            let marked = rows.enumerated().map { index, row -> ResolvedMilestone in
                var row = row
                row.milestone.raw["__index"] = .int(index)
                return row
            }
            let resolvedOrder = ProjectModel.stepsInOrder(marked).map { $0.milestone.raw["__index"]?.intValue ?? -1 }
            m.check(resolvedOrder, try F.list(row["resolvedOrder"]).map { try F.int($0) }, "\(name): stepsInOrder of the rows")

            // stepsInOrder of the stored list, raw.
            let stored = p.value["milestones"]?.arrayValue ?? []
            let storedOrder = try F.list(row["storedOrder"]).map { try F.int($0) }
            let ordered = ProjectModel.stepsInOrder(Array(stored.enumerated())) { $0.element.objectValue?["order"] }.map(\.offset)
            m.check(ordered, storedOrder, "\(name): stepsInOrder of the stored list")
            m.check(ProjectModel.stepsInOrder(stored), storedOrder.map { stored[$0] }, "\(name): stepsInOrder of the raw items")

            // missingLinkCtx: the answer, its one warning, and none with a
            // context. The exporter names its caller `case-<n>`, from 1.
            let missing = try F.list(row["missing"])
            let caller = "case-\(cases)"
            m.check(model.missingLinkCtx(p, ctx: nil, where: caller), try F.bool(missing[0]), "\(name): missingLinkCtx")
            m.check(lines.all, missing[1].stringValue.map { ["warning: \($0)"] } ?? [], "\(name): its warning")
            m.check(model.missingLinkCtx(p, ctx: nil, where: caller), try F.bool(missing[0]), "\(name): missingLinkCtx again")
            m.check(lines.all.count, missing[1].isNull ? 0 : 1, "\(name): warned once")
            m.check(model.missingLinkCtx(p, ctx: ctx, where: caller), try F.bool(missing[2]), "\(name): missingLinkCtx with the context")

            // projectSteps with the context and without.
            let said = lines.all.count
            let steps = try F.list(row["steps"]).map { try F.int($0) }
            let with = model.projectSteps(p, ctx: ctx, where: "steps", now: now)
            let without = model.projectSteps(p, ctx: nil, where: "steps", now: now)
            m.check([with.done, with.total, without.done, without.total, lines.all.count - said], steps, "\(name): projectSteps")

            // projectProgress, with the pool and with nothing.
            m.check(Self.progress(model.projectProgress(p, trackers: trackers, entriesByTracker: entries, now: now)),
                    try Self.progress(row["progress"]), "\(name): projectProgress")
            m.check(Self.progress(model.projectProgress(p, now: now)), try Self.progress(row["bare"]), "\(name): projectProgress bare")

            // projectSpan.
            let span = model.projectSpan(p, now: now)
            let want2 = try F.list(row["span"]).map(\.intValue)
            m.check([F.ms(span.start), F.ms(span.end)], want2, "\(name): projectSpan")
        }
        m.report("project.js over drawn projects")
        X.note("project.js over drawn projects", m)
        if X.committed { #expect(cases == 119, "the steps fixture has lost cases (\(cases))") }
    }

    @Test func theWebsOrderOfRawLists() throws {
        let fixture = try X.load("js-projects-order")
        var m = Mismatches()
        for (index, row) in try F.rows(fixture["cases"]).enumerated() {
            let list = try F.list(row["list"])
            let order = try F.list(row["order"]).map { try F.int($0) }
            m.check(ProjectModel.stepsInOrder(list), order.map { list[$0] }, "case \(index): raw")
            // The same through stored steps: the objects among them, each marked.
            let objects = list.enumerated().compactMap { index, item -> Milestone? in
                guard var o = item.objectValue else { return nil }
                o["__index"] = .int(index)
                return Milestone(raw: o)
            }
            if objects.count == list.count {
                m.check(ProjectModel.stepsInOrder(objects).map { $0.raw["__index"]?.intValue ?? -1 }, order, "case \(index): stored steps")
            }
        }
        m.report("project.js#stepsInOrder of raw lists")
        X.note("project.js#stepsInOrder of raw lists", m)
    }
}
