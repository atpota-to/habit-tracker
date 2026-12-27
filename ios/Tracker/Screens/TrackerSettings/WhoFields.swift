// When a tracker is asked and who can see it (docs/ios/port/
// 12-screens-trackers.md §10.5.3, §10.7, §10.8; the web's `WhoFields.jsx`):
// which check-ins ask about it, its visibility in the three words with what
// each means, who can like and reply, and the areas it is in. A form column's
// Who can see it and a workout's Routes are the same cards.

import SwiftUI
import TrackerKit

// MARK: - Ask me in

struct CheckinChoice: View {
    let checkins: [CheckinDef]
    /// Why no check-in can ask about it, said in the choices' place: a tracker
    /// in a space, one that logs itself, an archived one.
    var blocked: String?
    @Binding var picked: PickedIDs
    @Environment(CheckinDeviceStore.self) private var device

    var body: some View {
        if let note = blocked ?? (checkins.isEmpty ? WhoWords.noCheckins : nil) {
            InsteadOfChoices(legend: WhoWords.checkins, note: note)
        } else {
            CheckboxList(legend: WhoWords.checkins) {
                ForEach(checkins, id: \.id) { checkin in
                    let id = checkin.id ?? ""
                    Toggle(isOn: Binding { picked.contains(id) } set: { picked.set(id, $0) }) {
                        CheckboxLabel(TrackerForm.checkinTitle(checkin))
                    }
                    .toggleStyle(.conceptCheckbox(
                        row: true, trailing: TrackerForm.checkinWhen(checkin, device: device.settings(for: id))))
                }
                Toggle(isOn: Binding { picked.ids.isEmpty } set: { picked.setNone($0) }) {
                    CheckboxLabel(WhoWords.notInOne, description: WhoWords.logItYourself)
                }
                .toggleStyle(.conceptCheckbox(row: true))
            }
        }
    }
}

/// A question with no choice to make: its legend, and why.
private struct InsteadOfChoices: View {
    let legend: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            LegendLine(legend)
            FormNote(note)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Who can see it

/// Public, off your profile, or in one of your private spaces.
struct WhoCanSeeIt: View {
    /// `public`, `unlisted` or `space`; nil with nothing chosen: a health
    /// tracker nobody has picked for yet (D-34).
    let value: CreateTrackerState.Audience?
    /// Where VoiceOver goes when it is this that is missing: the first card.
    var focus: AccessibilityFocusState<Bool>.Binding?
    /// The account's default, which carries the badge; `nil` in a tracker's
    /// settings, where it says nothing.
    var usual: TrackerVisibility?
    /// The spaces it could go in; none where spaces don't work, and in
    /// settings, since where a tracker is kept is fixed when it is made.
    var spaces: [SelectOption] = []
    var space = ""
    var hideLegend = false
    let onChange: (CreateTrackerState.Audience) -> Void
    var onSpace: (String) -> Void = { _ in }

    var body: some View {
        let selection = Binding<CreateTrackerState.Audience?> { value } set: { if let next = $0 { onChange(next) } }
        ChoiceGroup(legend: WhoWords.visibility, hideLegend: hideLegend, selection: selection) {
            first
            card(.unlisted, words: TrackerVisibilityWords.unlisted, usual: .unlisted)
            if !spaces.isEmpty {
                ChoiceCard(
                    value: CreateTrackerState.Audience.space, title: TrackerVisibilityWords.space.title,
                    description: WhoWords.space(choices: spaces.count)
                ) {
                    if spaces.count > 1 {
                        SelectMenu(
                            label: "In which space", lead: "In", look: .outline, options: spaces,
                            selection: Binding { space } set: { onSpace($0) })
                    }
                }
            }
        }
    }

    @ViewBuilder private var first: some View {
        let card = card(.public, words: TrackerVisibilityWords.public, usual: .public)
        if let focus { card.accessibilityFocused(focus) } else { card }
    }

    private func card(_ audience: CreateTrackerState.Audience, words: TrackerVisibilityWords, usual own: TrackerVisibility) -> some View {
        ChoiceCard(value: audience, title: words.title, description: words.description, badge: usual == own ? "Default" : nil)
    }
}

/// A form column's own, outlined on the column's card; the chosen one says what
/// it means there. Nothing on a tracker in a space, where all of it is private.
/// A workout's heart rate starts with nothing chosen, and Next or Save waits
/// until it is (D-34).
struct ColumnVisibility: View {
    let form: DraftForm
    let row: FieldDraftRow
    /// It holds rows, so a change says where theirs stay.
    let isLocked: Bool
    let onChange: (FieldDraftRow) -> Void
    @AccessibilityFocusState private var isAsked: Bool
    @Environment(\.formScroll) private var scroll

    private struct Place: Hashable { let column: String }

    var body: some View {
        if let choice = form.columnChoice(row) {
            let stored = form.storedVisibility(row), was = stored ?? .public, first = choice.options.first?.id
            let moved = choice.value.flatMap { value in
                isLocked && value != form.storedReading(row)
                    ? TrackerForm.columnMovedNote(from: was, to: value, rows: form.locks?.count ?? 0, name: row.label) : nil
            }
            let note = WhoWords.columnNote(unavailable: choice.unavailable, moved: moved)
            let selection = Binding<FieldVisibility?> { choice.value } set: { pick in
                guard let pick else { return }
                let at = form.privacy(of: row)
                onChange(TrackerForm.pickColumnVisibility(
                    row, pick, visibility: at.visibility, inSpace: at.inSpace, privateOffered: at.privateOffered, stored: stored))
            }
            ChoiceGroup(legend: WhoWords.visibility, hint: note.isEmpty ? nil : note, selection: selection) {
                ForEach(choice.options, id: \.id) { option in
                    let words = TrackerForm.columnChoiceWords(option.id, chosen: option.id == choice.value)
                    let card = ChoiceCard(
                        value: option.id, title: TrackerForm.columnVisibility[option.id]?.title ?? "",
                        description: words.isEmpty ? nil : words, outline: true, align: words.isEmpty ? .center : .start)
                    if option.id == first { card.accessibilityFocused($isAsked) } else { card }
                }
            }
            .id(Place(column: row.key))
            .onChange(of: form.askedColumn) { _, asked in
                guard let asked, asked.key == row.key else { return }
                scroll?.reveal(Place(column: row.key))
                isAsked = true
            }
        }
    }
}

extension DraftForm {
    /// The column's own, as saved; `nil` for one not saved yet.
    func storedVisibility(_ row: FieldDraftRow) -> FieldVisibility? {
        row.key.isEmpty ? nil : standing?.storedVisibility[row.key]
    }

    /// Who can see the column as it is drafted; `nil` where that isn't asked.
    func columnChoice(_ row: FieldDraftRow) -> ColumnChoice? {
        let at = privacy(of: row)
        return TrackerForm.columnVisibilityChoice(
            row, visibility: at.visibility, inSpace: at.inSpace, privateOffered: at.privateOffered, stored: storedVisibility(row))
    }

    /// What the stored column reads now, on this tracker.
    func storedReading(_ row: FieldDraftRow) -> FieldVisibility? {
        guard let stored = storedVisibility(row) else { return nil }
        return columnChoice(TrackerForm.withColumnVisibility(row, stored))?.value
    }
}

/// Where a workout's routes go: off, public, or in your private space.
struct RoutesChoice: View {
    let choice: RouteChoice
    /// Under the cards: none is saved here, or where those already saved stay.
    var note = ""
    let onChange: (String) -> Void

    var body: some View {
        ChoiceGroup(legend: "Routes", hint: note.isEmpty ? nil : note, selection: Binding { choice.value } set: { onChange($0) }) {
            ForEach(choice.options) { option in
                ChoiceCard(
                    value: option.id, title: option.title, description: option.description,
                    align: option.description == nil ? .center : .start)
            }
        }
    }
}

/// A space tracker's, in its settings: fixed where it was made.
struct SpaceVisibility: View {
    /// The space's name, or whose it is; `nil` while that isn't known.
    let label: String?

    var body: some View {
        FormTight {
            ReadRow(title: WhoWords.visibility, value: WhoWords.inSpace(label: label))
            PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: WhoWords.inSpaceNote) }
                .padding(.horizontal, Space.s1)
        }
    }
}

// MARK: - Who can like and reply

struct EngagementChoice: View {
    /// The draft's own mode, or `""` for none.
    let value: String
    /// What stands for none: in New tracker the account's default, in settings
    /// what viewers apply to a tracker without one.
    var unset: String?
    /// The account's default, marked in the list.
    let usual: String
    /// The mode it has now, in settings.
    var saved: Engagement?
    /// Why there is no choice: a tracker in a space.
    var blocked: String?
    let onChange: (Engagement) -> Void

    var body: some View {
        if let blocked {
            InsteadOfChoices(legend: WhoWords.engagement, note: blocked)
        } else {
            let shown = WhoWords.engagementShown(value, unset: unset, fallback: usual)
            FormTight {
                LegendLine(WhoWords.engagement).accessibilityHidden(true)
                SelectMenu(
                    label: WhoWords.engagement, look: .outline,
                    options: Engagement.pickerOptions(default: usual).map { SelectOption($0.value.rawValue, $0.label) },
                    selection: Binding { shown.rawValue } set: { raw in
                        if let mode = Engagement(rawValue: raw) { onChange(mode) }
                    })
                if let note = WhoWords.narrowerNote(shown: shown, saved: saved) { FormNote(note) }
            }
        }
    }
}

// MARK: - Areas

/// The areas it is in, a checkbox each, and one to make with it inside.
struct FolderChoice: View {
    /// Only those it can be in (`TrackerForm.folderChoices`).
    let areas: [FolderRef]
    @Binding var picked: PickedIDs
    @Binding var newArea: String
    /// The space it is kept in; `nil` in the public repo.
    var space: AreaSpaceKind?
    /// For one in your private space: whether its place in an area can be kept
    /// there from here.
    var partWritable = false

    var body: some View {
        if let why = WhoWords.areasBlocked(space, partWritable: partWritable) {
            InsteadOfChoices(legend: WhoWords.areas, note: why)
        } else {
            FormTight {
                if areas.isEmpty {
                    LegendLine(WhoWords.areas)
                } else {
                    CheckboxList(legend: WhoWords.areas) {
                        ForEach(areas, id: \.uri) { area in
                            Toggle(isOn: Binding { picked.contains(area.uri) } set: { picked.set(area.uri, $0) }) {
                                CheckboxLabel(WhoWords.areaName(area.folder.name))
                            }
                            .toggleStyle(.conceptCheckbox(row: true))
                        }
                    }
                }
                ConceptField(
                    label: WhoWords.newArea, note: "optional", text: $newArea, prompt: areas.isEmpty ? WhoWords.areaExample : nil,
                    maxLength: WhoWords.areaNameMax
                )
                .submitLabel(.done)
                if space == .personal { FormNote(WhoWords.areaNamePublic) }
            }
        }
    }
}
