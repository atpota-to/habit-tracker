// A project's steps as a draft (docs/ios/port/12-screens-trackers.md §8.3,
// §10.5.5, §13; `src/screens/tracker/settings/StepsEditor.jsx`), shared by
// New tracker's project step and a tracker's settings: the link sheet, the
// line that says where a moved step went, and where focus goes. The steps are
// the draft's own; `ProjectSteps` has the list edits. The page's own editor
// writes each edit at once and says the words here
// (`src/hooks/useProjectSteps.js`).

import Foundation

public struct ProjectStepsEditor: Sendable, Hashable {
    /// What the link sheet is open for.
    public enum Linking: Sendable, Hashable {
        /// "Add a step linked to a tracker".
        case adding
        /// "Link to a tracker" or "Change the link" on a step.
        case step(id: String, title: String, current: String?)
    }

    /// A step taken out, and what its Undo puts back.
    public struct Removed: Sendable, Hashable {
        public let step: StepDraft
        public let index: Int

        public init(step: StepDraft, index: Int) {
            self.step = step
            self.index = index
        }

        /// "Removed Pick a date".
        public var toast: String { ProjectStepsEditor.removedWords(JSText.trim(step.title)) }
    }

    /// The link sheet, nil while it is closed.
    public private(set) var linking: Linking?
    /// The live line after a move.
    public private(set) var said = ""

    public init() {}

    // MARK: Words

    public static let fullNote = "That's 100 steps, the most a project holds."
    /// The page's Add field with nothing typed.
    public static let nameFirst = "Name the step first."

    /// `Removed {title}`, or "Removed the step" for one without a name.
    public static func removedWords(_ title: String?) -> String {
        "Removed \(title.flatMap { $0.isEmpty ? nil : $0 } ?? "the step")"
    }

    /// A step's title, or "Step 2".
    public static func name(_ step: StepDraft, at i: Int) -> String {
        let title = JSText.trim(step.title)
        return title.isEmpty ? "Step \(i + 1)" : title
    }

    public static func placeholder(at i: Int) -> String { i == 0 ? "Plan it" : "Next step" }

    /// The line under a step: what its link reads now (`linked`,
    /// `ProjectSteps.stepNote` of the resolved step), "Done", or `""`.
    public static func note(_ step: StepDraft, linked: String?) -> String {
        guard step.link.uri == nil else {
            return linked.flatMap { $0.isEmpty ? nil : $0 } ?? "Linked to another tracker"
        }
        return step.done == true ? "Done" : ""
    }

    /// The menu's first item.
    public static func linkLabel(_ step: StepDraft) -> String {
        step.link.uri == nil ? "Link to a tracker" : "Change the link"
    }

    /// The title a step on the page is written with (`add`, `rename`): nil
    /// for a blank one, which is refused.
    public static func pageTitle(_ typed: String) -> String? {
        let title = ProjectSteps.clampStepTitle(typed)
        return title.isEmpty ? nil : title
    }

    /// `addLinked`: the same for a step made linked, never refused.
    public static func linkedPageTitle(_ title: String) -> String { pageTitle(title) ?? "Linked step" }

    // MARK: The edits

    /// A blank step at the end; the row to focus, nil when the project is
    /// full.
    public mutating func add(id: String, to steps: inout [StepDraft]) -> Int? {
        guard steps.count < ProjectSteps.maxSteps else { return nil }
        steps = ProjectSteps.addStep(steps, id: id)
        return steps.count - 1
    }

    /// Return in a row: on the last one, once named, it adds the next.
    public mutating func submit(_ i: Int, newID: String, in steps: inout [StepDraft]) -> Int? {
        guard i == steps.count - 1, !JSText.trim(steps[i].title).isEmpty else { return nil }
        return add(id: newID, to: &steps)
    }

    /// Takes a step out. Focus goes to `focus(after:in:)`.
    public mutating func remove(_ id: String, from steps: inout [StepDraft]) -> Removed? {
        let out = ProjectSteps.removeStep(steps, id: id)
        guard let step = out.removed else { return nil }
        steps = out.steps
        return Removed(step: step, index: out.index)
    }

    /// Undo: back at its old place in the steps as they stand.
    public mutating func restore(_ removed: Removed, into steps: inout [StepDraft]) {
        steps = ProjectSteps.restoreStep(steps, removed: removed.step, index: removed.index)
    }

    /// Up (-1) or down (+1); nothing at an end.
    public mutating func move(_ i: Int, by dir: Int, in steps: inout [StepDraft]) {
        let to = i + dir
        guard steps.indices.contains(i), steps.indices.contains(to) else { return }
        let name = Self.name(steps[i], at: i)
        steps = ProjectSteps.moveStep(steps, id: steps[i].id, dir: dir)
        said = "\(name) moved to \(to + 1) of \(steps.count)."
    }

    // MARK: Linking

    /// "Add a step linked to a tracker".
    public mutating func startAdding() { linking = .adding }

    public mutating func startLinking(_ step: StepDraft) {
        linking = .step(id: step.id, title: step.title, current: step.link.uri)
    }

    public mutating func stopLinking() { linking = nil }

    /// "Unlink it": a step you tick yourself, not done.
    public mutating func unlink(_ id: String, in steps: inout [StepDraft]) {
        steps = ProjectSteps.linkStep(steps, id: id, trackerUri: "")
    }

    /// A tracker picked in the sheet (`onLink`), which closes it: a new step
    /// named for its goal, or the step linked, a blank one taking the goal's
    /// words as its name. The row to focus for a new step.
    public mutating func link(_ candidate: LinkCandidate, newID: String, in steps: inout [StepDraft]) -> Int? {
        defer { linking = nil }
        switch linking {
        case nil: return nil
        case .adding:
            let count = steps.count
            steps = ProjectSteps.addStep(steps, id: newID, title: ProjectSteps.linkedTitle(candidate),
                                         trackerUri: candidate.uri)
            return steps.count > count ? count : nil
        case .step(let id, let title, _):
            steps = ProjectSteps.linkStep(steps, id: id, trackerUri: candidate.uri)
            if JSText.trim(title).isEmpty {
                steps = ProjectSteps.renameStep(steps, id: id, title: ProjectSteps.linkedTitle(candidate))
            }
            return nil
        }
    }

    /// The field to focus once row `i` went: the row now there, else the last
    /// one; nil when none is left (Add a step).
    public static func focus(after i: Int, in steps: [StepDraft]) -> Int? {
        steps.isEmpty ? nil : max(0, min(i, steps.count - 1))
    }
}
