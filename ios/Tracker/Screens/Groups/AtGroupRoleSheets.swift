// Roles, over an Atmosphere Group's page (docs/ios/port/
// 13-screens-social-you.md §6.10; `GroupAdminSheets.jsx#RoleListSheet`): the
// list of them, and in its place the editor of one.

import SwiftUI
import TrackerKit

/// Its roles.
struct GroupRolesSheet: View {
    @State private var model: AtGroupRolesModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupRolesModel(social, group: group))
    }

    var body: some View {
        GroupSheetPages(model: model, page: model.page) {
            switch model.page {
            case .list: RoleList(model: model)
            case .editor: RoleEditor(model: model)
            }
        }
    }
}

private struct RoleList: View {
    let model: AtGroupRolesModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetScaffold(title: model.words.title) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptList(label: model.words.title) {
                    ForEach(model.rows) { row in
                        ListRow(title: row.title, subtitle: row.subtitle, value: ListRowValue(row.value),
                                target: row.isEditable ? .perform { model.open(row.id) } : nil)
                    }
                }
                if let note = model.note { AtGroupSmall(note) }
            }
        } footer: {
            Button(AtGroupAdmin.done) { dismiss() }.buttonStyle(.concept(.secondary))
            if model.canMake {
                Button(model.words.go) { model.open(nil) }.buttonStyle(.concept(.primary, full: true))
            }
        }
    }
}

/// A role's name, whom it goes to, what it can do and which roles it can give.
private struct RoleEditor: View {
    @Bindable var model: AtGroupRolesModel
    /// `AtGroupProblem.field`.
    @FocusState private var focus: String?
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        SheetScaffold(title: model.words.title, closeDisabled: model.isSaving) {
            GroupSheetBody {
                ConceptField(label: AtGroupAdmin.nameLabel, text: $model.name, hint: model.nameHint, error: model.nameError, maxLength: AtGrp.nameMax)
                    .focused($focus, equals: "name")
                ConceptTextArea(label: AtGroupAdmin.roleAboutLabel, text: $model.about, minLines: 2, maxLength: AtGrp.descriptionMax)
                Toggle(isOn: $model.isDefault) {
                    CheckboxLabel(AtGroupAdmin.defaultRole.label, description: AtGroupAdmin.defaultRole.sub)
                }
                .toggleStyle(.conceptCheckbox)
                capabilities
                if let others = model.others { AtGroupSmall(others) }
                if !model.gives.isEmpty {
                    RoleBoxes(legend: AtGroupAdmin.gives.legend, hint: AtGroupAdmin.gives.hint, model.gives) { model.setGives($0, on: $1) }
                }
                if model.hasRemove { remove }
            }
        } footer: {
            Button(AtGroupAdmin.back) { model.back() }.buttonStyle(.concept(.secondary))
            GroupSheetGo(words: model.words, isBusy: model.isSaving && !model.isRemoving) {
                Task { if case .fix(let field) = await model.save() { focus = field } }
            }
        }
    }

    @ViewBuilder private var capabilities: some View {
        let words = AtGroupAdmin.capabilities
        if model.isAsking {
            // Which of them are yours to give isn't known yet.
            ChoiceFieldset(legend: words.legend, hideLegend: false, hint: nil) {
                LoadingRegion(label: AtGroupAdmin.settingsLoading) { SkeletonText(lines: 2) }.padding(.horizontal, 6)
            }
        } else {
            CheckboxList(legend: words.legend, hint: words.hint) {
                ForEach(model.capabilities) { box in
                    Toggle(isOn: Binding { box.isOn } set: { model.set(box.id, on: $0) }) {
                        CheckboxLabel(box.label, description: box.note.isEmpty ? nil : box.note)
                    }
                    .toggleStyle(.conceptCheckbox(row: true))
                    .disabled(!box.isOpen)
                }
            }
        }
    }

    /// In reach where someone still has it, with why it can't go.
    private var remove: some View {
        let problem = model.removeProblem
        return VStack(alignment: .leading, spacing: Space.s3) {
            Button(AtGroupAdmin.removeRole.label) { Task { await model.remove() } }
                .buttonStyle(.concept(.secondary, size: .sm, busy: model.isRemoving, busyLabel: AtGroupAdmin.removeRole.busy,
                                      waits: problem != nil || !sync.online))
                .accessibilityHint(Text(verbatim: problem ?? (sync.online ? "" : AtGroupPage.needsConnection)))
                .padding(.horizontal, 6)
            if let problem { AtGroupSmall(problem) }
        }
    }
}
