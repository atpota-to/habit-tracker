// Finding people from Friends' header (docs/ios/port/13-screens-social-you.md
// §2.9; `src/screens/friends/PeopleSearch.jsx`; D11, DD5): a field and, under
// it, who matches, each a tap from their profile. On iPad the list floats over
// the page; on a phone the page makes room for it.

import SwiftUI
import TrackerKit

struct PeopleSearchField: View {
    let search: ActorSearchModel
    /// The list drops over what is under the field.
    var floats = false
    /// The key that comes here, shown while the field waits.
    var kbd: String?
    @Binding var text: String
    let focus: FocusState<Bool>.Binding
    /// Esc in an empty field: the way out of a phone's search row.
    var onLeave: () -> Void = {}
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync
    /// Esc and a choice close the list; typing opens it again.
    @State private var isOpen = true
    @State private var active: Int?
    @State private var room = Room()

    /// The field's height, and the page's.
    private nonisolated struct Room: Equatable {
        var field: CGFloat = 44
        var page: CGFloat = 700
    }

    var body: some View {
        let rows = PeopleSearch.rows(search.search, online: sync.online)
        let shown = isOpen && focus.wrappedValue && !rows.isEmpty
        VStack(alignment: .leading, spacing: 6) {
            ConceptSearchField(
                label: PeopleSearch.label, text: $text, prompt: PeopleSearch.prompt, size: floats ? .sm : .md, kbd: kbd,
                onClear: {})
                .textInputAutocapitalization(.never)
                .focused(focus)
                .onGeometryChange(for: Room.self) { Room(field: $0.size.height, page: $0.bounds(of: .scrollView)?.height ?? 700) } action: { room = $0 }
                .onSubmit { if shown { choose(rows, at: active ?? 0) } }
                .onKeyPress(.downArrow) { move(1, rows) }
                .onKeyPress(.upArrow) { move(-1, rows) }
                .onKeyPress(.escape) { leave(shown) }
            if shown, !floats { list(rows) }
        }
        .overlay(alignment: .topTrailing) {
            if shown, floats {
                Floating(maxHeight: min(420, room.page * 0.6)) { list(rows).background { shadow } }.offset(y: room.field + 6)
            }
        }
        // One opened again starts with nothing found.
        .onAppear { search.type(text) }
        .onChange(of: text) { _, typed in
            search.type(typed)
            isOpen = true
            active = nil
        }
        .onChange(of: focus.wrappedValue) { _, focused in if focused { isOpen = true } }
        .onChange(of: isOpen ? rows.spoken : nil) { _, words in
            if let words { AccessibilityNotification.Announcement(words).post() }
        }
    }

    private var shadow: some View { RoundedRectangle.rounded(Radius.field).fill(Palette.surface).depth(.dialog) }

    private func list(_ rows: PeopleSearch.Rows) -> some View {
        Group {
            if floats {
                ViewThatFits(in: .vertical) {
                    options(rows)
                    ScrollView { options(rows) }.scrollEdges()
                }
            } else {
                options(rows)
            }
        }
        .padding(Space.s1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: .rounded(Radius.field))
        .innerRing(Palette.line, in: .rounded(Radius.field))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: PeopleSearch.list))
    }

    private func options(_ rows: PeopleSearch.Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.people.enumerated()), id: \.element.did) { at, person in
                PersonOption(person: person, isActive: at == active) { choose(rows, at: at) }
            }
            if let note = rows.note {
                Text(verbatim: note).type(.secondary).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(Space.s3)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Keys

    private func move(_ step: Int, _ rows: PeopleSearch.Rows) -> KeyPress.Result {
        guard !rows.people.isEmpty else { return .ignored }
        isOpen = true
        active = PeopleSearch.moved(active, by: step, count: rows.people.count)
        return .handled
    }

    private func leave(_ isListOpen: Bool) -> KeyPress.Result {
        switch PeopleSearch.escape(isListOpen: isListOpen, text: text) {
        case .closesList: isOpen = false
        case .clears: text = ""
        case .leaves:
            focus.wrappedValue = false
            onLeave()
        }
        return .handled
    }

    private func choose(_ rows: PeopleSearch.Rows, at index: Int) {
        guard rows.people.indices.contains(index) else { return }
        let person = rows.people[index]
        isOpen = false
        focus.wrappedValue = false
        router.openProfile(person.did, hint: PeopleSearch.hint(person))
    }
}

private struct PersonOption: View {
    let person: ActorSummary
    let isActive: Bool
    let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let named = PeopleSearch.named(person)
        Button(action: choose) {
            HStack(spacing: 10) {
                Avatar(name: person.displayName.isEmpty ? person.handle : person.displayName, size: .s36, imageURL: person.avatarURL)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: named.title).type(.rowSm).foregroundStyle(Palette.ink)
                    if let handle = named.handle { Text(verbatim: handle).type(.caption).foregroundStyle(Palette.dim) }
                }
                // At the largest text a cut handle would leave two people alike.
                .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                .multilineTextAlignment(.leading)
            }
            .padding(EdgeInsets(top: 6, leading: Space.s2, bottom: 6, trailing: Space.s3))
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(OptionStyle(isActive: isActive))
        .accessibilityLabel(Text(verbatim: named.title))
        .accessibilityValue(Text(verbatim: named.handle ?? ""))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// The row the keys are on, and the one under a pointer.
private struct OptionStyle: ButtonStyle {
    let isActive: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .background(isActive ? Palette.fillOn : .clear, in: shape)
            .innerRing(isActive ? Palette.ink : .clear, width: 2, in: shape)
            .pressState(configuration.isPressed, in: shape)
            .foregroundStyle(Palette.ink)
    }
}

/// `width: max(100%, 340px)`, 420 at the most, over what is under the field.
private nonisolated struct Floating: Layout {
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: proposal.width ?? 340, height: 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = min(max(bounds.width, 340), 420)
        subviews.first?.place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing, proposal: ProposedViewSize(width: width, height: maxHeight))
    }
}

extension ActorSummary {
    var avatarURL: URL? { avatar.isEmpty ? nil : URL(string: avatar) }
}
