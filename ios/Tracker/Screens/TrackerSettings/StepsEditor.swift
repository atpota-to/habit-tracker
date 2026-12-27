// A project's steps as a draft (docs/ios/port/12-screens-trackers.md §10.5.4;
// the web's `StepsEditor.jsx`): one field each, in order, with Move up, Move
// down and a menu to link it to a tracker with a goal, unlink it or remove it.
// New tracker's project step and a tracker's settings share it; the page's one
// Save writes them.

import SwiftUI
import TrackerKit

struct StepsEditor: View {
    @Binding var steps: [StepDraft]
    /// Where the project is kept: a step links only to a tracker kept there.
    var space: String?
    @State private var editor = ProjectStepsEditor()
    @FocusState private var focused: String?
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .footnote) private var labelHeight: CGFloat = 18

    var body: some View {
        MinuteClock { now in
            let project = projectSteps, trackers = store.trackers
            let candidates = project.linkCandidates(trackers, projectUri: nil, space: space, now: now)
            let notes = linkNotes(project, trackers, now: now)
            FormTight {
                if !steps.isEmpty {
                    VStack(spacing: 10) {
                        ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                            row(step, at: index, note: ProjectStepsEditor.note(step, linked: notes[step.id]))
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: "Steps"))
                }
                if steps.count < ProjectSteps.maxSteps {
                    FlowLayout {
                        AddRowButton(label: "Add a step") { focus(editor.add(id: generateRkey(), to: &steps)) }
                        if !candidates.isEmpty {
                            Button("Add a step linked to a tracker") { editor.startAdding() }
                                .buttonStyle(.concept(.text, size: .sm, icon: .plug))
                        }
                    }
                } else {
                    FormNote(ProjectStepsEditor.fullNote)
                }
            }
            .sheet(item: Binding { editor.linking.map(OpenLink.init) } set: { if $0 == nil { editor.stopLinking() } }) { open in
                LinkStepSheet(linking: open.linking, candidates: candidates, onClose: { editor.stopLinking() }) { uri in
                    link(uri, open.linking, candidates)
                }
            }
        }
        .announces(editor.said)
    }

    private struct OpenLink: Identifiable, Equatable {
        let linking: ProjectStepsEditor.Linking
        var id: ProjectStepsEditor.Linking { linking }
    }

    private var projectSteps: ProjectSteps {
        let words = DateWords(locale: clock.locale, cal: clock.cal)
        return ProjectSteps(
            project: ProjectModel(engine: GoalEngine(cal: clock.cal, viewer: store.unitsViewer), log: .silent),
            words: words, dates: Dates(cal: clock.cal, words: words))
    }

    /// Each linked step's line, as the project's page reads it: "Linked to Run,
    /// 14.1 of 20 km".
    private func linkNotes(_ project: ProjectSteps, _ trackers: [TrackerRef], now: Date) -> [String: String] {
        guard steps.contains(where: { $0.link.uri != nil }) else { return [:] }
        let holder = TrackerRef(
            uri: "", rkey: "", collection: Substrate.project.collection.nsid,
            value: ["milestones": .array(steps.map { step in
                .object(["id": .string(step.id), "title": .string(step.title), "trackerUri": step.link.uri.map(JSONValue.string) ?? .null])
            })])
        let resolved = project.project.resolveMilestones(
            holder, trackers: trackers, entriesByTracker: store.effectiveEntriesByTracker, now: now,
            partsState: store.partsState)
        return resolved.reduce(into: [:]) { notes, step in
            if step.linked, let id = step.milestone.id { notes[id] = project.stepNote(step, trackers: trackers) }
        }
    }

    // MARK: - A step

    private func row(_ step: StepDraft, at index: Int, note: String) -> some View {
        let name = ProjectStepsEditor.name(step, at: index), stacks = textSize.isAccessibilitySize
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: 0)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s1))
        return layout {
            ConceptField(
                label: "Step \(index + 1)", text: title(step.id), prompt: ProjectStepsEditor.placeholder(at: index),
                hint: note.isEmpty ? nil : note, maxLength: ProjectSteps.titleMax
            )
            .focused($focused, equals: step.id)
            .submitLabel(index == steps.count - 1 ? .next : .done)
            .onSubmit { focus(editor.submit(index, newID: generateRkey(), in: &steps)) }
            .submitScope()
            HStack(spacing: Space.s1) {
                IconButton(label: "Move \(name) up", icon: .chevronDown, variant: .bare) { move(index, by: -1) }
                    .rotationEffect(.degrees(180))
                    .disabled(index == 0)
                IconButton(label: "Move \(name) down", icon: .chevronDown, variant: .bare) { move(index, by: 1) }
                    .disabled(index == steps.count - 1)
                MoreMenu(label: "More for \(name)", items: menu(step))
            }
            .padding(.top, stacks ? 0 : labelHeight + 6 + (Size.fieldH - Size.target) / 2)
        }
        .accessibilityElement(children: .contain)
    }

    private func menu(_ step: StepDraft) -> [MenuItem] {
        var items = [MenuItem(title: ProjectStepsEditor.linkLabel(step)) { editor.startLinking(step) }]
        if step.link.uri != nil { items.append(MenuItem(title: "Unlink it") { editor.unlink(step.id, in: &steps) }) }
        items.append(MenuItem(title: "Remove", separated: true) { remove(step.id) })
        return items
    }

    private func title(_ id: String) -> Binding<String> {
        Binding { steps.first { $0.id == id }?.title ?? "" } set: { steps = ProjectSteps.renameStep(steps, id: id, title: $0) }
    }

    // MARK: - The edits

    private func focus(_ index: Int?) {
        if let index, steps.indices.contains(index) { focused = steps[index].id }
    }

    private func move(_ index: Int, by dir: Int) {
        withAnimation(Motion.quick.unless(reduceMotion)) { editor.move(index, by: dir, in: &steps) }
    }

    private func remove(_ id: String) {
        let wasTyping = focused != nil
        guard let removed = editor.remove(id, from: &steps) else { return }
        if wasTyping { focus(ProjectStepsEditor.focus(after: removed.index, in: steps)) }
        toasts.push(removed.toast, ttl: .seconds(6), action: ToastAction(label: "Undo") { editor.restore(removed, into: &steps) })
    }

    private func link(_ uri: String, _ linking: ProjectStepsEditor.Linking, _ candidates: [LinkCandidate]) {
        if let candidate = candidates.first(where: { $0.uri == uri }) {
            focus(editor.link(candidate, newID: generateRkey(), in: &steps))
        } else if case .step(let id, _, _) = linking, uri.isEmpty {
            editor.unlink(id, in: &steps)
        }
        editor.stopLinking()
    }
}
