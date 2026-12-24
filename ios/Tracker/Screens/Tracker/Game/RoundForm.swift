// One round's form (docs/ios/port/12-screens-trackers.md §8.4;
// `src/screens/tracker/game/Scorecard.jsx#RoundForm`): the game's own columns,
// for you and, against someone, for them beside you. The page's adds the next
// round, clears and keeps the keyboard; `RoundSheet`'s corrects one.

import SwiftUI
import TrackerKit

struct RoundForm: View {
    let tracker: TrackerRef
    let session: EntryRef
    let label: String
    /// Whether the round was written.
    let onAdd: (GameRound) -> Bool
    @State private var state: RoundFormState
    @FocusState private var focus: RoundFormState.Input?
    @Environment(MatchActions.self) private var matches
    @Environment(\.pageScroller) private var scroller

    private static let foot = "round-form-foot"

    init(tracker: TrackerRef, session: EntryRef, label: String, onAdd: @escaping (GameRound) -> Bool) {
        self.tracker = tracker
        self.session = session
        self.label = label
        self.onAdd = onAdd
        _state = State(initialValue: RoundFormState(tracker))
    }

    var body: some View {
        if Scorecard.roundFields(tracker).isEmpty {
            PageNote(RoundFormState.noFields)
        } else {
            VStack(alignment: .leading, spacing: Space.s3) {
                RoundInputs(tracker: tracker, opponent: Scorecard.oppName(session.entry), state: $state, focus: $focus, onSubmit: add)
                Button(label, action: add).buttonStyle(.concept(.secondary, size: .md, icon: .plus))
                    // Its room over the keyboard, out of the layout.
                    .padding(.bottom, Space.s3).id(Self.foot).padding(.bottom, -Space.s3)
            }
            .accessibilityElement(children: .contain)
            .task(id: session.rkey) {
                guard matches.takeStarted(session.rkey) else { return }
                // Once the sheet that started it has gone.
                try? await Task.sleep(for: .milliseconds(320))
                if !Task.isCancelled { focus = RoundInputs.first(of: tracker) }
            }
            // A number pad has no Return: the button that adds the round comes
            // up over it, and does again when a round added moves it down.
            .task(id: Typing(isTyping: focus != nil, label: label)) {
                guard focus != nil else { return }
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                withAnimation(Motion.quick) { scroller?.scrollTo(Self.foot, anchor: UserDefaults.standard.bool(forKey: "zzBottom") ? .bottom : nil) }
            }
        }
    }

    private struct Typing: Equatable {
        var isTyping: Bool
        var label: String
    }

    private func add() {
        guard let round = state.submit(tracker), onAdd(round) else { return }
        state = RoundFormState(tracker)
        focus = RoundInputs.first(of: tracker)
    }
}

/// A round changed in a sheet.
struct RoundSheet: View {
    let tracker: TrackerRef
    let session: EntryRef
    let row: RoundRow
    let onClose: () -> Void
    let onSave: (GameRound) -> Void
    @State private var state: RoundFormState
    @FocusState private var focus: RoundFormState.Input?

    init(tracker: TrackerRef, session: EntryRef, row: RoundRow, onClose: @escaping () -> Void, onSave: @escaping (GameRound) -> Void) {
        self.tracker = tracker
        self.session = session
        self.row = row
        self.onClose = onClose
        self.onSave = onSave
        _state = State(initialValue: RoundFormState(tracker, correcting: row.round))
    }

    var body: some View {
        SheetScaffold(title: "Round \(row.n)", escapeCloses: false, onClose: onClose) {
            RoundInputs(tracker: tracker, opponent: Scorecard.oppName(session.entry), state: $state, focus: $focus, onSubmit: save)
        } footer: {
            Button("Cancel", action: onClose).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
            Button("Save the round", action: save).buttonStyle(.concept(.label, full: true))
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }

    private func save() {
        if let round = state.submit(tracker) { onSave(round) }
    }
}

// MARK: - The inputs

private struct RoundInputs: View {
    let tracker: TrackerRef
    let opponent: String
    @Binding var state: RoundFormState
    let focus: FocusState<RoundFormState.Input?>.Binding
    let onSubmit: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .callout) private var least: CGFloat = 120

    /// Where typing starts: the first column that is typed.
    static func first(of tracker: TrackerRef) -> RoundFormState.Input? {
        Scorecard.roundFields(tracker).first { ![.toggle, .choice].contains($0.effectiveType) }
            .map { RoundFormState.Input(side: .mine, key: DatasetSchema.keyText($0)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            if Scorecard.isVersus(tracker) {
                let layout = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s4)) : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s3))
                layout {
                    side(.mine, named: "You")
                    side(.opp, named: opponent)
                }
            } else {
                inputs(.mine, named: nil)
            }
            if state.isBlank {
                HStack(spacing: 6) {
                    ConceptIconView(.alert, size: 16, relativeTo: .subheadline)
                    Text(verbatim: RoundFormState.typeAScore).type(.secondary, weight: .bold)
                }
                .foregroundStyle(Palette.ink)
                .accessibilityElement(children: .combine)
            }
        }
        .onSubmit(onSubmit)
        .announces(state.isBlank ? RoundFormState.typeAScore : "")
    }

    private func side(_ side: MatchSide, named name: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: name).type(.secondary, weight: .heavy).lineLimit(1).foregroundStyle(Palette.ink)
            inputs(side, named: name)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inputs(_ side: MatchSide, named name: String?) -> some View {
        let fields = Scorecard.roundFields(tracker)
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: fields.count == 1 ? 10_000 : least), spacing: Space.s3, alignment: .top)],
                         alignment: .leading, spacing: Space.s3) {
            ForEach(Array(fields.enumerated()), id: \.offset) { _, field in
                input(field, RoundFormState.Input(side: side, key: DatasetSchema.keyText(field)), side: name, isAlone: fields.count == 1 && name != nil)
            }
        }
    }

    /// - Parameter isAlone: The side's name stands for its label.
    @ViewBuilder private func input(_ field: FieldDef, _ input: RoundFormState.Input, side: String?, isAlone: Bool) -> some View {
        let label = DatasetSchema.nameText(field), name = side.map { "\($0), \(label)" } ?? label
        switch field.effectiveType {
        case .toggle:
            Toggle(isOn: Binding { state.isOn(input) } set: { state.set(input, .flag($0)) }) { CheckboxLabel(label) }
                .toggleStyle(.conceptCheckbox)
                .accessibilityLabel(Text(verbatim: name))
        case .choice:
            SelectMenu(label: name, lead: isAlone ? nil : label, look: .outline,
                       options: [SelectItem(value: "", title: "Pick one")] + (field.vocabulary ?? []).map { SelectItem(value: $0, title: $0) },
                       selection: text(input))
        case .text:
            ConceptField(label: label, name: name, hideLabel: isAlone, text: text(input), maxLength: 300)
                .focused(focus, equals: input)
        case .number, .rating, .duration:
            ConceptField(label: label, name: name, hideLabel: isAlone, text: text(input), error: state.error(input, of: tracker),
                         unit: field.unit.flatMap { $0.isEmpty ? nil : $0 }, kind: .number, maxLength: 16)
                .focused(focus, equals: input)
        }
    }

    private func text(_ input: RoundFormState.Input) -> Binding<String> {
        Binding { state.text(input) } set: { state.set(input, .text($0)) }
    }
}
