// A project's steps (docs/ios/port/12-screens-trackers.md §8.3;
// `src/screens/tracker/project/ProjectSteps.jsx`): a checkbox for each, in
// order. One linked to a tracker ticks itself when that tracker's goal is met,
// so a press on it does nothing; one whose tracker has gone, or has no goal
// now, says so with Relink. Under them the pace, and Add a step. Edit steps
// turns the list into its editor in place, and Change the order that into rows
// that move (`OrderList`), each edit written at once.
//
// The count is the head's ("6 of 12"), so no line here repeats it.

import SwiftUI
import TrackerKit

struct ProjectStepsView: View {
    let tracker: TrackerRef
    let context: ProjectContext
    let now: Date
    var headingLevel = 2
    /// False on someone else's.
    var editable = true
    /// In the board's inspector.
    var compact = false
    @TrackerPageModel private var page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isEditing = false
    @State private var isOrdering = false
    @State private var linking: ProjectStepsEditor.Linking?
    /// The name being typed under Add a step, which outlasts Change the order.
    @State private var newStep = ""

    var body: some View {
        let model = page.steps(of: tracker, context, now: now)
        let canChange = editable && !compact && !page.isArchived(tracker)
        let candidates = canChange ? page.linkCandidates(for: tracker, context, now: now) : []
        let edits = isEditing && canChange, orders = edits && isOrdering && model.total > 1
        // While the order is being changed its own Done is the way out.
        SectionBlock(title: "Steps", headingLevel: headingLevel, action: canChange && model.total > 0 && !orders ? editAction : nil) {
            VStack(alignment: .leading, spacing: Space.s3) {
                if model.total > 0 {
                    if orders {
                        order(model.rows).transition(.opacity)
                    } else if edits {
                        StepsEditList(rows: model.rows, actions: page.stepActions(on: tracker)) { linking = $0 }
                            .transition(.opacity)
                    } else {
                        checklist(model.rows, canChange: canChange).transition(.opacity)
                    }
                } else if !canChange {
                    // Where they can be added, the head says there are none.
                    PageNote("No steps yet.")
                }
                if edits, model.total > 1 { OrderButton(isOrdering: $isOrdering) }
                let pace = compact ? "" : page.pace(of: tracker, context, now: now)
                if !pace.isEmpty { PageNote(pace) }
                if canChange, !orders {
                    if model.total < ProjectSteps.maxSteps {
                        AddStepField(text: $newStep, actions: page.stepActions(on: tracker), count: model.rows.count, onLinked: candidates.isEmpty ? nil : { linking = .adding })
                            .padding(.top, Space.s1)
                    } else {
                        PageNote(ProjectStepsEditor.fullNote)
                    }
                }
            }
        }
        .sheet(item: Binding { linking.map(OpenLink.init) } set: { if $0 == nil { linking = nil } }) { open in
            LinkStepSheet(linking: open.linking, candidates: candidates, onClose: { linking = nil }) { uri in
                link(open.linking, to: uri, candidates)
            }
        }
        .onChange(of: model.total == 0) { if model.total == 0 { isEditing = false } }
        // Removed on another device: with one left there is no order to change.
        .onChange(of: orders) { if !orders { isOrdering = false } }
    }

    private struct OpenLink: Identifiable {
        let linking: ProjectStepsEditor.Linking
        var id: ProjectStepsEditor.Linking { linking }
    }

    private var editAction: SectionAction {
        SectionAction(label: isEditing ? "Done" : "Edit steps", target: .perform {
            withAnimation(Motion.quick.unless(reduceMotion)) { isEditing.toggle() }
        })
    }

    private func order(_ rows: [StepRow]) -> some View {
        OrderList(
            label: "Steps, in order",
            rows: rows.enumerated().map { OrderListRow(id: $1.editID, title: $1.name(at: $0), subtitle: $1.note.isEmpty ? nil : $1.note) }
        ) { page.stepActions(on: tracker).move($0, to: $1) }
    }

    // MARK: - The checklist

    private func checklist(_ rows: [StepRow], canChange: Bool) -> some View {
        CheckboxList(legend: "Steps", hideLegend: true) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                let step = row.resolved
                CheckboxRow(row.title.isEmpty ? "A step" : row.title, description: row.note.isEmpty ? nil : row.note, isOn: ticked(step)) {
                    if canChange, step.broken {
                        Button("Relink") { linking = .step(row) }
                            .buttonStyle(.concept(.text, size: .sm))
                            .foregroundStyle(Palette.dim)
                            .accessibilityLabel(Text(verbatim: "Relink \(row.title.isEmpty ? "this step" : row.title)"))
                    }
                }
                .disabled(!editable || page.isArchived(tracker))
                .accessibilityHint(Text(verbatim: step.linked && !step.broken && editable && !page.isArchived(tracker)
                        ? page.whyLinked(step, context) : ""))
            }
        }
    }

    /// A linked step ticks itself: a press leaves it as it is.
    private func ticked(_ step: ResolvedMilestone) -> Binding<Bool> {
        Binding { step.done } set: { _ in
            if !step.linked, let id = step.milestone.id { page.stepActions(on: tracker).toggle(id) }
        }
    }

    private func link(_ linking: ProjectStepsEditor.Linking, to uri: String, _ candidates: [LinkCandidate]) {
        self.linking = nil
        let actions = page.stepActions(on: tracker)
        switch linking {
        case .adding:
            if let candidate = candidates.first(where: { $0.uri == uri }) { actions.add(linkedTo: candidate) }
        case .step(let id, _, _):
            actions.link(id, to: uri)
        }
    }
}

extension ProjectStepsEditor.Linking {
    /// The link sheet for a step on the page.
    fileprivate static func step(_ row: StepRow) -> Self {
        .step(id: row.editID, title: row.title, current: row.resolved.milestone.trackerUri)
    }
}

// MARK: - Add a step

private struct AddStepField: View {
    @Binding var text: String
    let actions: ProjectStepActions
    /// How many steps are over it.
    let count: Int
    /// Opens the link sheet; nil with no tracker to link to.
    let onLinked: (() -> Void)?
    @State private var error: String?
    @FocusState private var hasFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            ConceptField(
                label: "Add a step", text: $text, prompt: "Next step", error: error,
                trailing: { InFieldButton(label: "Add", icon: .plus, waits: JSText.trim(text).isEmpty, action: add) },
                maxLength: ProjectSteps.titleMax
            )
            .focused($hasFocus)
            .submitLabel(.next)
            .onSubmit(add)
            .onChange(of: text) { error = nil }
            .keptOverKeyboard(while: hasFocus, at: count)
            if let onLinked {
                Button("Add a step linked to a tracker", action: onLinked)
                    .buttonStyle(.concept(.outline, size: .sm, icon: .plug))
            }
        }
    }

    /// Keeps the field, for the step after this one.
    private func add() {
        if actions.add(text) { text = "" } else { error = ProjectStepsEditor.nameFirst }
        hasFocus = true
    }
}

// MARK: - Edit steps

private struct StepsEditList: View {
    let rows: [StepRow]
    let actions: ProjectStepActions
    let onLink: (ProjectStepsEditor.Linking) -> Void
    @FocusState private var focused: String?
    @AccessibilityFocusState private var read: String?
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(rows.enumerated()), id: \.element.editID) { index, row in
                StepEditRow(row: row, index: index, actions: actions, focused: $focused, onLink: onLink) {
                    remove(row, at: index)
                }
                .accessibilityFocused($read, equals: row.editID)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Steps, in order"))
    }

    /// The step now in its place takes focus, else the one before. Its field
    /// does with a hardware keyboard only: on a screen the keys would come up,
    /// over the Undo.
    private func remove(_ row: StepRow, at index: Int) {
        guard let id = row.resolved.milestone.id, actions.remove(id) != nil else { return }
        let left = rows.filter { $0.editID != row.editID }
        guard !left.isEmpty else { return }
        let next = left[min(index, left.count - 1)].editID
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            if hasKeyboard { focused = next } else { read = next }
        }
    }
}

extension StepRow {
    fileprivate var editID: String { resolved.milestone.id ?? "" }
    fileprivate var title: String { resolved.milestone.title ?? "" }

    /// Its title, or "Step 2".
    fileprivate func name(at index: Int) -> String {
        let title = JSText.trim(title)
        return title.isEmpty ? "Step \(index + 1)" : title
    }
}

private struct StepEditRow: View {
    let row: StepRow
    let index: Int
    let actions: ProjectStepActions
    let focused: FocusState<String?>.Binding
    let onLink: (ProjectStepsEditor.Linking) -> Void
    let onRemove: () -> Void
    @State private var text: String
    @Environment(\.dynamicTypeSize) private var textSize
    /// The label over the box, and the 6 between them.
    @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 18

    init(
        row: StepRow, index: Int, actions: ProjectStepActions, focused: FocusState<String?>.Binding,
        onLink: @escaping (ProjectStepsEditor.Linking) -> Void, onRemove: @escaping () -> Void
    ) {
        self.row = row
        self.index = index
        self.actions = actions
        self.focused = focused
        self.onLink = onLink
        self.onRemove = onRemove
        _text = State(initialValue: row.title)
    }

    private var id: String { row.editID }
    private var title: String { row.title }

    var body: some View {
        let stacks = textSize.isAccessibilitySize
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s1))
        layout {
            ConceptField(label: "Step \(index + 1)", text: $text, hint: row.note.isEmpty ? nil : row.note, maxLength: ProjectSteps.titleMax)
                .focused(focused, equals: id)
                .submitLabel(.done)
                .onSubmit(save)
                .onKeyPress(.escape) {
                    guard text != title else { return .ignored }
                    text = title
                    return .handled
                }
            MoreMenu(label: "More for \(row.name(at: index))", items: menu)
                .padding(.top, stacks ? 0 : labelHeight + 6 + (Size.fieldH - Size.target) / 2)
        }
        .accessibilityElement(children: .contain)
        .keptOverKeyboard(while: focused.wrappedValue == id)
        // Leaving the field saves it, and so does leaving the editor with the
        // keyboard still up.
        .onChange(of: focused.wrappedValue == id) { _, isTyping in if !isTyping { save() } }
        .onDisappear(perform: save)
        // Renamed on another device, or put back by an Undo.
        .onChange(of: title) { if focused.wrappedValue != id { text = title } }
    }

    private var menu: [MenuItem] {
        let linked = row.resolved.linked
        var items = [MenuItem(title: linked ? "Change the link" : "Link to a tracker") {
            save()
            onLink(.step(row))
        }]
        if linked { items.append(MenuItem(title: "Unlink it") { actions.link(id, to: nil) }) }
        items.append(MenuItem(title: "Remove", role: .destructive, separated: true) {
            save()
            onRemove()
        })
        return items
    }

    /// A blank name isn't taken: the step keeps the one it had.
    private func save() {
        guard !JSText.utf8Equal(JSText.trim(text), JSText.trim(title)) else { return }
        if !actions.rename(id, text) { text = title }
    }
}
