// The three steps of Start something together (docs/ios/port/
// 13-screens-social-you.md §8.2 to §8.4; `NewChallenge.jsx#WhatStep`,
// `#RulesStep`, `#WhoStep`): what it counts, how it's won and when, and where it
// runs with whom. The rules and the words are `NewChallengeState`'s.

import SwiftUI
import TrackerKit

struct NewChallengeStepView: View {
    let model: NewChallengeModel
    let now: Date
    let asked: NewChallengeAsk
    @FocusState private var typing: DraftField?
    /// The field VoiceOver goes to: a day and the cards have no keyboard.
    @AccessibilityFocusState private var heard: DraftField?
    @Environment(\.formScroll) private var scroll

    var body: some View {
        Group {
            switch model.state.step {
            case .what: WhatStep(model: model)
            case .rules: RulesStep(model: model, now: now, typing: $typing, heard: $heard)
            case .who: WhoStep(model: model, now: now, typing: $typing)
            }
        }
        .task(id: asked) {
            guard let field = asked.field else { return }
            // Its own step slides in first.
            if asked.turns { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            scroll?.reveal(field, anchor: nil)
            typing = field
            heard = field
        }
    }
}

// MARK: - What it counts

private struct WhatStep: View {
    let model: NewChallengeModel
    @AccessibilityFocusState private var isOnMeasures: Bool

    var body: some View {
        let draft = model.draft
        ChoiceGroup(legend: "Start from", hideLegend: true, selection: source) {
            ChoiceCard(
                value: DraftSource.tracker, title: "One of my trackers",
                description: "How it’s set up becomes everyone’s, so all count the same way.", disabled: model.sources.isEmpty)
            ChoiceCard(
                value: DraftSource.scratch, title: "Something new", description: "Pick what it counts. Everyone gets a tracker set up for it.")
        }
        switch draft.source {
        case .tracker:
            ChoiceGroup(legend: "Which tracker", selection: Binding { draft.trackerUri ?? "" } set: { model.edit(.tracker($0)) }) {
                ForEach(model.sources, id: \.uri) { tracker in
                    ChoiceCard(
                        value: tracker.uri, title: tracker.nameWord(or: "Untitled"),
                        description: model.words(for: tracker), emoji: TrackerGlyph.emoji(for: tracker),
                        color: TrackerLabels.colorIdOf(tracker))
                }
            }
        case .scratch: something(draft)
        case nil: EmptyView()
        }
    }

    private var source: Binding<DraftSource?> { Binding { model.draft.source } set: { if let source = $0 { model.edit(.source(source)) } } }

    @ViewBuilder private func something(_ draft: ChallengeDraft) -> some View {
        let asks = model.state.measure
        ChoiceGroup(legend: "It counts", layout: .grid, selection: Binding { draft.kind ?? "" } set: { model.edit(.kind($0)) }) {
            ForEach(Groups.scratchKinds) { kind in
                ChoiceCard(value: kind.id, layout: .tile, title: kind.title, description: kind.sub, icon: ConceptIcon(rawValue: kind.icon))
            }
        }
        if asks.measures {
            SelectMenu(
                label: "Measures", lead: "Measures", look: .outline,
                options: MeasureOptions.all.map { SelectItem(value: $0.value, title: $0.label) },
                selection: Binding { asks.dimension?.rawValue ?? "" } set: { model.edit(.measure($0)) }
            )
            .accessibilityFocused($isOnMeasures)
        }
        if asks.unit {
            FormPair {
                ConceptField(label: "Unit", text: Binding { model.draft.unit } set: { model.edit(.unit($0)) }, prompt: asks.placeholder, maxLength: 32)
                    .formShare(least: 150)
                    .accessibilitySortPriority(1)
                if asks.precision {
                    PrecisionField(scale: Int(draft.scale), note: nil) { model.edit(.scale(Double($0))) }.formShare(least: 180)
                }
            }
        }
        if let offer = asks.offer {
            Button(MeasureOptions.offerWords(offer)) {
                model.edit(.measure(offer.rawValue))
                isOnMeasures = true
            }
            .buttonStyle(.concept(.outline, size: .sm))
        }
    }
}

// MARK: - The rules

private struct RulesStep: View {
    let model: NewChallengeModel
    let now: Date
    let typing: FocusState<DraftField?>.Binding
    let heard: AccessibilityFocusState<DraftField?>.Binding
    @Environment(\.storeClock) private var clock

    var body: some View {
        let draft = model.draft, wins = model.wins
        if wins.isEmpty {
            ChallengeLede(NewChallengeState.onlyWay)
        } else {
            let problem = model.error(.win, now: now)
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "How it’s won").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink)
                    .padding(.horizontal, Space.s1)
                FieldMessages(error: problem)
                ChoiceGroup(legend: "How it’s won", hideLegend: true, selection: Binding { draft.win ?? "" } set: { model.edit(.win($0)) }) {
                    ForEach(wins) { win in
                        ChoiceCard(value: win.id, title: win.title, description: win.description) {
                            if win.id == "reach" { target(draft) }
                        }
                    }
                }
            }
            .id(DraftField.win)
            .accessibilityFocused(heard, equals: .win)
        }
        // The draft as it is now, not as it was drawn: on an iPad's keyboard the
        // letters after the second were lost, and Return went on without them.
        ConceptField(
            label: "Name", text: Binding { model.draft.name } set: { model.edit(.name($0)) }, prompt: "Autumn kilometres",
            error: model.error(.name, now: now), maxLength: 200
        )
        .focused(typing, equals: .name)
        .id(DraftField.name)
        FormPair {
            OptionalDateField(
                label: "Starts", day: Binding { draft.start } set: { model.edit(.start($0)) }, start: now, error: model.error(.start, now: now))
                .accessibilityFocused(heard, equals: .start)
                .formShare(least: 150)
            OptionalDateField(
                label: "Ends", day: Binding { draft.end } set: { model.edit(.end($0)) }, start: day(draft.start) ?? now,
                error: model.error(.end, now: now), range: day(draft.start).map { $0 ... Date.distantFuture })
                .accessibilityFocused(heard, equals: .end)
                .formShare(least: 150)
        }
        .id(DraftField.start)
    }

    private func target(_ draft: ChallengeDraft) -> some View {
        let field = model.target
        return ConceptField(
            label: field.label, text: Binding { model.draft.target } set: { model.edit(.target($0)) }, error: model.error(.target, now: now),
            unit: field.unit.isEmpty ? nil : field.unit, kind: .number
        )
        .focused(typing, equals: .target)
        .id(DraftField.target)
    }

    private func day(_ key: String) -> Date? {
        Dates(cal: clock.cal, words: DateWords(locale: clock.locale, cal: clock.cal)).parseDayKey(key)
    }
}

// MARK: - Who it's for

private struct WhoStep: View {
    let model: NewChallengeModel
    let now: Date
    let typing: FocusState<DraftField?>.Binding

    var body: some View {
        let draft = model.draft, who = model.who, inGroup = draft.where == .group
        if model.hasGroups {
            ChoiceGroup(legend: "Where it runs", selection: Binding { draft.where } set: { model.edit(.where($0)) }) {
                ChoiceCard(
                    value: DraftWhere.public, title: "A public challenge",
                    description: "Anyone with the link can join. Names and totals show on the board.")
                ChoiceCard(
                    value: DraftWhere.group, title: model.hasAtGroups ? "A group or circle" : "A circle",
                    description: model.hasAtGroups ? "Only its members can open it." : "Only the people you add can open it.") { group(draft) }
            }
        } else {
            Text(verbatim: "A public challenge").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink).padding(.horizontal, Space.s1)
        }
        PrivacyNote(kind: inGroup ? .space(notEncrypted: SpaceCopy.notEncrypted) : .public) { Text(verbatim: who.privacy) }
            .padding(.horizontal, Space.s1)
        if let everyone = who.everyone {
            Text(verbatim: everyone).type(.secondary, weight: .heavy).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.s1)
        } else {
            PeoplePicker(label: who.pickerLabel, hint: who.pickerHint, model: model.picker)
        }
        Toggle(isOn: Binding { draft.takePart && who.takePartRefusal == nil } set: { model.edit(.takePart($0)) }) {
            CheckboxLabel(who.takePart, description: who.takePartRefusal ?? (draft.takePart && !who.takePartLine.isEmpty ? who.takePartLine : nil))
        }
        .toggleStyle(.conceptCheckbox)
        .disabled(who.takePartRefusal != nil)
    }

    @ViewBuilder private func group(_ draft: ChallengeDraft) -> some View {
        let groups = model.groups
        VStack(alignment: .leading, spacing: Space.s3) {
            if !groups.isEmpty {
                FormGroup(label: "Which one") {
                    SelectMenu(
                        label: "Which one", look: .outline,
                        options: [SelectItem(value: "", title: "A new circle")] + groups.map { SelectItem(value: $0.value, title: $0.label) },
                        selection: Binding { draft.group ?? "" } set: { model.edit(.group($0)) })
                }
            }
            if draft.group == nil {
                ConceptField(
                    label: "Circle name", text: Binding { model.draft.groupName } set: { model.edit(.groupName($0)) },
                    error: model.error(.group, now: now), maxLength: 100
                )
                .focused(typing, equals: .group)
                .id(DraftField.group)
            }
            // The foot says that it stopped; what is missing is said here.
            if let stopped = model.stoppedGroup {
                Text(verbatim: stopped.line).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.s1)
            }
        }
    }
}
