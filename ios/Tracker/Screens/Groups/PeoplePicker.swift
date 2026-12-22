// Finding people on Bluesky by name or handle and gathering them
// (docs/ios/port/13-screens-social-you.md §6.8;
// `src/screens/groups/PeoplePicker.jsx`): who a challenge invites, who a group
// adds. TrackerKit's `PeoplePickerModel` searches and has the words; the page
// or the sheet holds it, and reads the people from it.
//
//     @State private var people: PeoplePickerModel   // PeoplePickerModel(social, verb: .invite)
//
//     PeoplePicker(label: "Invite people", model: people)
//     … people.state.chosen …

import SwiftUI
import TrackerKit

struct PeoplePicker: View {
    private let label: String
    private let hint: String?
    private let model: PeoplePickerModel
    private let focus: FocusState<Bool>.Binding?
    @FocusState private var isTyping: Bool
    /// The match a hardware keyboard is on, by its DID.
    @FocusState private var match: String?
    @AccessibilityFocusState private var read: Spot?
    @State private var retried = false

    private enum Spot: Hashable { case field, chosen(String) }

    /// - Parameters:
    ///   - hint: A line under the label, which also describes the field.
    ///   - focus: The sheet's hold on the search field: the first thing in it.
    init(label: String, hint: String? = nil, model: PeoplePickerModel, focus: FocusState<Bool>.Binding? = nil) {
        self.label = label
        self.hint = hint
        self.model = model
        self.focus = focus
    }

    var body: some View {
        let status = model.status, failed = model.searchFailed, matches = model.matches
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(label).accessibilityHidden(true)
            if let hint { line(hint) }
            if !model.state.chosen.isEmpty { chosen }
            field(status: status, matches: matches)
            if failed {
                HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                    ConceptIconView(.alert, size: 16, relativeTo: .footnote).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                    Text(verbatim: status).type(.caption, weight: .semibold)
                }
                .foregroundStyle(Palette.ink)
                .padding(.leading, Space.s1)
                Button("Try again") {
                    retried = true
                    model.retry()
                }
                .buttonStyle(.concept(.text, size: .sm, busy: model.state.search.loading, busyLabel: PeoplePickerState.searchingAgain))
                .padding(.top, -Space.s1)
            } else if !status.isEmpty {
                line(status)
            }
            if !matches.isEmpty { found(matches).padding(.top, -2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .saysOnAppear(status.isEmpty ? nil : status)
        // What the screen shows without words, out of the layout. A new add or
        // remove says its words even when they are the last one's.
        .background { Color.clear.saysOnAppear(model.heard.isEmpty ? nil : model.heard).id(model.state.said.n) }
        .onChange(of: failed) { _, failed in
            // Try again went with the failure it answered.
            if !failed, retried { (retried, read) = (false, .field) }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }

    private func line(_ words: String) -> some View {
        Text(verbatim: words).type(.caption).foregroundStyle(Palette.dim).padding(.leading, Space.s1)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The chosen

    private var chosen: some View {
        FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
            ForEach(model.state.chosen) { person in
                RemovableChip(person.name) {
                    read = model.remove(person.did).map(Spot.chosen) ?? .field
                }
                .accessibilityFocused($read, equals: .chosen(person.did))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: model.state.chosenLabel))
    }

    // MARK: The search

    private func field(status: String, matches: [ActorSummary]) -> some View {
        ConceptSearchField(
            label: label, text: Binding(get: { model.state.text }, set: model.type), prompt: PeoplePickerState.placeholder,
            hint: FieldHint.join(hint, status), focus: $isTyping, onClear: {}
        )
        .modifier(FocusedToo(focus: focus))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .accessibilityFocused($read, equals: .field)
        .disabled(model.state.isFull)
        .onKeyPress(.downArrow) {
            guard let first = matches.first else { return .ignored }
            match = first.did
            return .handled
        }
        // Return adds the first and stays; it never sends the page the picker
        // is in.
        .onSubmit {
            model.addTopMatch()
            isTyping = true
        }
        .submitScope()
    }

    private func found(_ matches: [ActorSummary]) -> some View {
        ConceptList(label: "Matches") {
            ForEach(matches, id: \.did) { person in
                let picked = PickedPerson(person)
                let handle = person.displayName.isEmpty ? "" : "@\(person.handle)"
                ListRow(
                    title: picked.name, subtitle: handle, chevron: false, target: .perform { add(person) }, size: .md
                ) {
                    Avatar(name: person.displayName.isEmpty ? person.handle : person.displayName, size: .s36)
                }
                // The verb first, so the name holds what the row shows.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(model.state.verb.rawValue) \(picked.name)"))
                .accessibilityValue(Text(verbatim: handle))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { add(person) }
                .focusable()
                .focused($match, equals: person.did)
                .onKeyPress(keys: [.upArrow, .downArrow, .return, .space]) { press in
                    keyed(press.key, on: person, in: matches)
                }
            }
        }
    }

    private func add(_ person: ActorSummary) {
        guard model.add(person) else { return }
        isTyping = true
    }

    /// Up and Down move between the matches, and Up from the first goes back
    /// to the search.
    private func keyed(_ key: KeyEquivalent, on person: ActorSummary, in matches: [ActorSummary]) -> KeyPress.Result {
        guard let i = matches.firstIndex(where: { $0.did == person.did }) else { return .ignored }
        switch key {
        case .downArrow: if matches.indices.contains(i + 1) { match = matches[i + 1].did }
        case .upArrow: if i > 0 { match = matches[i - 1].did } else { isTyping = true }
        default: add(person)
        }
        return .handled
    }
}
