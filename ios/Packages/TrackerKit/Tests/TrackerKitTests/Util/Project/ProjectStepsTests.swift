// ProjectSteps: `src/utils/projectSteps.js` (docs/ios/port/04-utils-core.md
// §2.18.2, §3.8, vectors §5.17; check-timeprojgame's project groups).
// Europe/London, en_US, Sunday 18 October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ProjectStepsTests {
    typealias B = BenchFixtures
    typealias P = ProjectFixtures
    static let now = B.D(2026, 9, 18, 20, 20)

    static func steps(_ viewer: UnitsViewer = B.metric) -> ProjectSteps {
        ProjectSteps(project: ProjectModel(engine: GoalEngine(cal: B.london, viewer: viewer), log: .silent),
                     words: B.words, dates: Dates(cal: B.london, words: B.words))
    }
    static let s = steps()
    static func iso(_ m0: Int, _ d: Int) -> JSONValue { .string(ISOTime.string(B.D(2026, m0, d))) }

    static let run = P.record("at://me/app.ethogram.number/run", [
        "name": "Run", "unit": "km", "scale": 1, "inputMethod": "value",
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                 "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
    ])
    static let mood = P.record("at://me/app.ethogram.number/mood", ["name": "Mood", "inputMethod": "rating"])
    static let streak: JSONValue = ["type": "streak", "cadence": ["frequency": "daily"]]
    static let old = P.record("at://me/app.ethogram.number/old", ["name": "Old", "archivedAt": "x", "goal": streak])
    static let space = "at:space/did:plc:me/app.ethogram.personal/self"
    static let inSpace = P.record("\(space)/did:plc:me/app.ethogram.number/p", ["name": "Pulse", "goal": streak])
    static let project = P.record("at://me/app.ethogram.project/k", [
        "name": "Kitchen", "startDate": iso(6, 11), "targetDate": iso(10, 28),
        "milestones": [
            ["id": "b", "title": "Electrics", "order": 1, "done": false, "dueDate": iso(9, 27)],
            ["id": "a", "title": "Demo", "order": 0, "done": true, "doneAt": iso(6, 13)],
            ["id": "c", "title": "Run it", "order": 2, "trackerUri": .string(run.uri)],
            ["id": "d", "title": "Gone", "order": 3, "trackerUri": "at://me/app.ethogram.number/gone"],
        ],
    ])
    static let ctx = ProjectContext(trackers: [run], entriesByTracker: [run.uri: []])

    // MARK: The trackers a step can link to

    @Test func linkCandidates() {
        let c = Self.s.linkCandidates([Self.run, Self.mood, Self.old, Self.inSpace, Self.project],
                                      projectUri: Self.project.uri, space: nil, now: Self.now)
        #expect(c.map(\.name) == ["Run"])
        #expect(c.first?.goal == "20 km a week")
        #expect(ProjectSteps.linkedTitle(c.first) == "Run 20 km a week")
        #expect(ProjectSteps.linkedTitle(nil) == "")
        #expect(Self.s.linkCandidates([Self.run, Self.inSpace], projectUri: nil, space: Self.space, now: Self.now).map(\.name)
            == ["Pulse", "Run"])
        #expect(ProjectSteps.canLinkFrom(nil, Self.run.uri))
        #expect(!ProjectSteps.canLinkFrom(nil, Self.inSpace.uri), "a public project never names a space record")
        #expect(ProjectSteps.canLinkFrom(Self.space, Self.inSpace.uri))
    }

    // MARK: The steps in order, with their state

    @Test func theModel() {
        let m = Self.s.stepsModel(Self.project, ctx: Self.ctx, now: Self.now)
        #expect(m.rows.map(\.resolved.milestone.id) == ["a", "b", "c", "d"])
        #expect(m.rows.map(\.state) == [.done, .todo, .linked, .broken])
        #expect(m.rows.map(\.note) == ["Done Jul 13", "Due Oct 27", "Linked to Run · 0 of 20 km",
                                       "Linked, but that tracker is gone"])
        #expect(m.done == 1 && m.total == 4)
        #expect(ProjectSteps.stepsMeta(m) == "1 of 4")
        #expect(ProjectSteps.stepsMeta(nil) == "" && ProjectSteps.stepsMeta(StepsModel(rows: [], done: 0, total: 0)) == "")
    }

    @Test func drawnByOrder() {
        func step(_ id: String, _ order: Int) -> JSONValue { ["id": .string(id), "title": .string(id), "order": .int(order)] }
        let p = P.record("at://did:plc:x/app.ethogram.project/p",
                         ["name": "P", "milestones": [step("A", 2), step("B", 0), step("C", 1)]])
        let m = Self.s.stepsModel(p, ctx: ProjectContext(trackers: [], entriesByTracker: [:]), now: Self.now)
        #expect(m.rows.map(\.resolved.milestone.id) == ["B", "C", "A"])
    }

    @Test func finishBy() {
        let words = Self.s.finishByWords(Self.project, now: Self.now)
        #expect(words == ("Nov 28 · 6 weeks left", true))
        #expect(Self.s.finishByWords(P.record("", [:]), now: Self.now) == ("Not set", false))
    }

    @Test func thePace() {
        #expect(Self.s.paceLine(Self.project, ctx: Self.ctx, now: Self.now) == "Behind the pace for Nov 28.")
        var open = Self.project
        open.value["startDate"] = nil
        #expect(Self.s.paceLine(open, ctx: Self.ctx, now: Self.now) == "")
        #expect(Self.s.paceLine(Self.project, ctx: Self.ctx, now: B.D(2026, 6, 20)) == "On pace for Nov 28.")
        #expect(Self.s.paceLine(Self.project, ctx: Self.ctx, now: B.D(2026, 11, 1)) == "Past Nov 28, with steps to go.")
    }

    // MARK: The draft

    @Test func theDraftsEdits() {
        var steps = [StepDraft(id: "a", title: "A", done: true, doneAt: "x"), StepDraft(id: "b", title: "B", done: false)]
        steps = ProjectSteps.addStep(steps, id: "c")
        #expect(steps.count == 3 && steps[2].done == false && ProjectSteps.untitled(steps[2]))
        steps = ProjectSteps.renameStep(steps, id: "c", title: "C")
        #expect(steps[2].title == "C")
        let r = ProjectSteps.removeStep(steps, id: "b")
        #expect(r.steps.map(\.id) == ["a", "c"] && r.index == 1 && r.removed?.id == "b")
        #expect(ProjectSteps.restoreStep(r.steps, removed: r.removed, index: r.index).map(\.id) == ["a", "b", "c"])
        #expect(ProjectSteps.restoreStep(steps, removed: steps[0], index: 0) == steps, "not twice")
        #expect(ProjectSteps.moveStep(steps, id: "a", to: 1).map(\.id) == ["b", "a", "c"])
        #expect(ProjectSteps.moveStep(steps, id: "a", to: 2).map(\.id) == ["b", "c", "a"])
        #expect(ProjectSteps.moveStep(steps, id: "a", to: -1) == steps && ProjectSteps.moveStep(steps, id: "z", to: 0) == steps)
        let linked = ProjectSteps.linkStep(steps, id: "a", trackerUri: Self.run.uri)
        #expect(linked[0].link == .linked(Self.run.uri) && linked[0].done == nil && linked[0].doneAt == nil)
        let unlinked = ProjectSteps.linkStep(linked, id: "a", trackerUri: "")
        #expect(unlinked[0].link == .unlinked && unlinked[0].done == false)
        let full = (0 ..< 100).map { StepDraft(id: "x\($0)") }
        #expect(ProjectSteps.addStep(full, id: "y").count == 100)
        #expect(ProjectSteps.addStep([], id: "l", trackerUri: Self.run.uri)
            == [StepDraft(id: "l", link: .linked(Self.run.uri))], "a linked one carries no done")
    }

    @Test func aTitleKeepsBothLimits() {
        let cjk = String(repeating: "漢", count: 200)
        let clamped = ProjectSteps.clampStepTitle(cjk)
        #expect(clamped.count == 133 && clamped.utf8.count <= 400)
        #expect(ProjectSteps.clampStepTitle("  Paint  ") == "Paint")
        #expect(ProjectSteps.clampStepTitle(String(repeating: "a", count: 250)).count == 200)
        #expect(ProjectSteps.clampStepTitle(nil) == "")
        #expect(ProjectSteps.renameStep([StepDraft(id: "a")], id: "a", title: cjk)[0].title.utf8.count <= 400)
    }

    // MARK: A linked step's line

    @Test func aLinkedStepReadsItsState() {
        let run = P.record("u1", ["name": "Run"]), med = P.record("u2", ["name": "Meditate"])
        func line(_ uri: String, _ label: String?, done: Bool = false, broken: Bool = false, _ t: TrackerRef) -> String {
            var status = GoalStatus()
            status.label = label ?? ""
            let m = ResolvedMilestone(milestone: Milestone(raw: ["trackerUri": .string(uri)]), done: done, linked: true,
                                      goalStatus: label == nil ? nil : status, broken: broken)
            return ProjectSteps.linkedLine(m, trackers: [t])
        }
        #expect(line("u1", "14.1 / 20 km", run) == "Linked to Run · 14.1 of 20 km")
        #expect(line("u2", "13 day streak", done: true, med) == "Done · linked to Meditate · 13-day streak")
        #expect(line("u9", nil, broken: true, run) == "Linked, but that tracker is gone")
        #expect(line("u1", nil, run) == "Linked to Run")
    }

    @Test func aHeldStepsLine() {
        func model(_ state: PartsState) -> StepsModel {
            Self.s.stepsModel(P.linked(P.ride.uri),
                              ctx: ProjectContext(trackers: [P.ride], entriesByTracker: [P.ride.uri: P.rows], partsState: state),
                              now: P.now)
        }
        #expect(model(P.off).rows[0].note == "Linked to Ride, kept in your private space, which isn’t available here")
        #expect(model(P.off).done == 0)
        #expect(model(P.read).done == 1)
    }

    /// Distance in metres at scale 3: the goal's label converts, and the line
    /// reads it as before (P8.1).
    @Test func aMeasuredLinkedStep() {
        let run = ReadingsTests.mRun()
        let entries = [run.uri: [GoalEngineTests.e("2026-10-15", 8_000_000), GoalEngineTests.e("2026-10-17", 6_100_000)]]
        let ctx = ProjectContext(trackers: [run], entriesByTracker: entries, now: Self.now)
        func line(_ system: UnitSystem) -> String {
            Self.steps(UnitsViewer(system: system, did: "did:plc:me")).stepsModel(P.linked(run.uri), ctx: ctx, now: Self.now).rows[0].note
        }
        #expect(line(.metric) == "Linked to Run · 14.10 of 20 km")
        #expect(line(.imperial) == "Linked to Run · 8.76 of 12.43 mi")
        let free = ProjectContext(trackers: [Self.run], entriesByTracker: [
            Self.run.uri: [GoalEngineTests.e("2026-10-15", 80), GoalEngineTests.e("2026-10-17", 61)],
        ])
        #expect(Self.s.stepsModel(Self.project, ctx: free, now: Self.now).rows[2].note == "Linked to Run · 14.1 of 20 km")
    }
}
