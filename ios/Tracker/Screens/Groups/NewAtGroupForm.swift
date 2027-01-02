// New group's form for a group of its own (docs/ios/port/
// 13-screens-social-you.md §6.7; `src/screens/groups/NewAtGroupForm.jsx`,
// `NewGroup.jsx`): which kind of group, then its name, its address, what it is
// about, who can join and who can see it. `NewGroupFlow` has the page round it.

import SwiftUI
import TrackerKit

/// The two kinds, where there is a host to start a group of its own on.
struct NewGroupKinds: View {
    let model: NewAtGroupModel
    let kind: AtGroupKind

    var body: some View {
        ChoiceGroup(legend: AtGroupKind.legend, hideLegend: true, selection: Binding { kind } set: { model.pick($0) }) {
            ForEach(AtGroupKind.allCases, id: \.self) { ChoiceCard(value: $0, title: $0.title, description: $0.subtitle) }
        }
    }
}

struct NewAtGroupFields: View {
    @Bindable var model: NewAtGroupModel
    let focus: FocusState<NewAtGroupState.Field?>.Binding

    var body: some View {
        let state = model.state
        // Return goes from its name to its address, and stops there: more is
        // asked under them.
        ConceptField(label: NewAtGroupState.nameLabel, text: $model.name, prompt: "", error: state.nameError, maxLength: AtGrp.nameMax)
            .focused(focus, equals: .name)
            .keptOverFoot(while: focus.wrappedValue == .name, saying: state.nameError)
            .submitLabel(.next)
            .onSubmit { focus.wrappedValue = .address }
        ConceptField(label: NewAtGroupState.addressLabel, text: $model.address, prompt: "", hint: model.addressHint, error: state.addressError,
                     kind: .url, maxLength: NewAtGroupState.addressMax)
            .focused(focus, equals: .address)
            .keptOverFoot(while: focus.wrappedValue == .address, saying: state.addressError)
            .submitLabel(.done)
        ConceptTextArea(label: NewAtGroupState.aboutLabel, text: $model.about, minLines: 3, maxLength: AtGrp.descriptionMax)
        ChoiceGroup(legend: NewAtGroupState.joinLegend, selection: Binding { state.joinPolicy } set: { model.pick($0) }) {
            ForEach(AtGroupJoinPolicy.allCases, id: \.self) { ChoiceCard(value: $0, title: $0.label) }
        }
        Toggle(isOn: $model.isPublic) { CheckboxLabel(NewAtGroupState.publicLabel, description: state.publicNote) }
            .toggleStyle(.conceptCheckbox)
        PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: model.note) }
            .padding(.horizontal, Space.s1)
    }
}
