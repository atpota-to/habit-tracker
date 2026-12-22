// A project's steps as a draft: `src/screens/tracker/settings/StepsEditor.jsx`
// and the words of `src/hooks/useProjectSteps.js`
// (docs/ios/port/12-screens-trackers.md §8.3, §10.5.5, §13).

import Testing
@testable import TrackerKit

@Suite struct ProjectStepsEditorTests {
    static func candidate(_ name: String, _ goal: String) -> LinkCandidate {
        LinkCandidate(uri: DashboardTests.run.uri, name: name, goal: goal, color: nil, tracker: DashboardTests.run)
    }

    @Test func addingAndReturn() {
        var steps: [StepDraft] = []
        var editor = ProjectStepsEditor()
        let first = editor.add(id: "a", to: &steps)
        #expect(first == 0 && steps.map(\.id) == ["a"])
        let blank = editor.submit(0, newID: "b", in: &steps)
        #expect(blank == nil && steps.count == 1)
        steps[0].title = "Pick a date"
        let next = editor.submit(0, newID: "b", in: &steps)
        #expect(next == 1 && steps.map(\.id) == ["a", "b"])
        let middle = editor.submit(0, newID: "c", in: &steps)
        #expect(middle == nil)
        var full = (0 ..< 100).map { StepDraft(id: "x\($0)") }
        let none = editor.add(id: "y", to: &full)
        #expect(none == nil && full.count == 100)
    }

    @Test func theWords() {
        #expect(ProjectStepsEditor.name(StepDraft(id: "a", title: " Tiles "), at: 0) == "Tiles")
        #expect(ProjectStepsEditor.name(StepDraft(id: "a", title: " "), at: 1) == "Step 2")
        #expect(ProjectStepsEditor.placeholder(at: 0) == "Plan it" && ProjectStepsEditor.placeholder(at: 3) == "Next step")
        #expect(ProjectStepsEditor.removedWords("Tiles") == "Removed Tiles")
        #expect(ProjectStepsEditor.removedWords("") == "Removed the step" && ProjectStepsEditor.removedWords(nil) == "Removed the step")
        let linked = StepDraft(id: "a", title: "Run", link: .linked("at://x"))
        #expect(ProjectStepsEditor.note(linked, linked: "Links to Run") == "Links to Run")
        #expect(ProjectStepsEditor.note(linked, linked: nil) == "Linked to another tracker")
        #expect(ProjectStepsEditor.note(linked, linked: "") == "Linked to another tracker")
        #expect(ProjectStepsEditor.note(StepDraft(id: "a", done: true), linked: nil) == "Done")
        #expect(ProjectStepsEditor.note(StepDraft(id: "a", done: false, link: .unlinked), linked: "x") == "")
        #expect(ProjectStepsEditor.linkLabel(linked) == "Change the link")
        #expect(ProjectStepsEditor.linkLabel(StepDraft(id: "a", link: .unlinked)) == "Link to a tracker")
        #expect(ProjectStepsEditor.pageTitle("  Tiles ") == "Tiles" && ProjectStepsEditor.pageTitle(" ") == nil)
        #expect(ProjectStepsEditor.linkedPageTitle("Run 20 km") == "Run 20 km")
        #expect(ProjectStepsEditor.linkedPageTitle(" ") == "Linked step")
        #expect(ProjectStepsEditor.fullNote == "That's 100 steps, the most a project holds.")
    }

    @Test func movingSaysWhere() {
        var steps = [StepDraft(id: "a", title: "Plan"), StepDraft(id: "b"), StepDraft(id: "c", title: "Tiles")]
        var editor = ProjectStepsEditor()
        editor.move(0, by: -1, in: &steps)
        editor.move(2, by: 1, in: &steps)
        #expect(steps.map(\.id) == ["a", "b", "c"] && editor.said.isEmpty)
        editor.move(2, by: -1, in: &steps)
        #expect(steps.map(\.id) == ["a", "c", "b"] && editor.said == "Tiles moved to 2 of 3.")
        editor.move(2, by: -1, in: &steps)
        #expect(editor.said == "Step 3 moved to 2 of 3.")
    }

    @Test func removingAndItsUndo() throws {
        var steps = [StepDraft(id: "a", title: "Plan", done: true, doneAt: "x"), StepDraft(id: "b", title: "Tiles")]
        var editor = ProjectStepsEditor()
        let before = steps
        let removedResult = editor.remove("a", from: &steps)
        let removed = try #require(removedResult)
        #expect(removed.toast == "Removed Plan" && removed.index == 0 && steps.map(\.id) == ["b"])
        #expect(ProjectStepsEditor.focus(after: 0, in: steps) == 0)
        editor.restore(removed, into: &steps)
        #expect(steps == before)
        let gone = editor.remove("z", from: &steps)
        #expect(gone == nil)
        _ = editor.remove("a", from: &steps)
        _ = editor.remove("b", from: &steps)
        #expect(ProjectStepsEditor.focus(after: 0, in: steps) == nil)
        #expect(ProjectStepsEditor.Removed(step: StepDraft(id: "a", title: " "), index: 0).toast == "Removed the step")
    }

    @Test func linkingFromTheSheet() {
        var steps = [StepDraft(id: "a", title: "Plan", done: true), StepDraft(id: "b")]
        var editor = ProjectStepsEditor()
        let run = Self.candidate("Run", "20 km a week")

        // Nothing open: nothing linked.
        let closed = editor.link(run, newID: "z", in: &steps)
        #expect(closed == nil && steps.count == 2)

        editor.startAdding()
        let row = editor.link(run, newID: "c", in: &steps)
        #expect(row == 2 && editor.linking == nil)
        #expect(steps[2] == StepDraft(id: "c", title: "Run 20 km a week", link: .linked(run.uri)))

        // A named step keeps its name and drops its tick; a blank one takes
        // the goal's words.
        editor.startLinking(steps[0])
        #expect(editor.linking == .step(id: "a", title: "Plan", current: nil))
        let named = editor.link(run, newID: "z", in: &steps)
        #expect(named == nil && steps[0].title == "Plan" && steps[0].done == nil && steps[0].link == .linked(run.uri))
        editor.startLinking(steps[1])
        _ = editor.link(run, newID: "z", in: &steps)
        #expect(steps[1].title == "Run 20 km a week")

        editor.startLinking(steps[1])
        #expect(editor.linking == .step(id: "b", title: "Run 20 km a week", current: run.uri))
        editor.stopLinking()
        #expect(editor.linking == nil)
        editor.unlink("b", in: &steps)
        #expect(steps[1].link == .unlinked && steps[1].done == false)

        // A full project takes no step from the sheet.
        var full = (0 ..< 100).map { StepDraft(id: "x\($0)") }
        editor.startAdding()
        let none = editor.link(run, newID: "z", in: &full)
        #expect(none == nil && full.count == 100 && editor.linking == nil)
    }
}
