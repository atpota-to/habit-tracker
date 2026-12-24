// New tracker's From Apple Health (docs/ios/port/25-health-opt-in.md §3.2):
// what it reads, whether what is logged is saved there too, and how it is
// measured. The rest of the step is any tracker's own. Nothing is asked of
// Apple Health until Create.

import SwiftUI
import TrackerKit

/// The types by heading, one of them the tracker's.
struct HealthPresetPicker: View {
    let form: DraftForm
    /// Counts the presses that stopped for want of an answer here.
    let asked: Int
    @Environment(TrackerStore.self) private var store
    @Environment(\.formScroll) private var scroll
    @AccessibilityFocusState private var isAtFirst: Bool

    var body: some View {
        ChoiceGroup(legend: HealthWords.presetLegend, selection: preset) {
            VStack(alignment: .leading, spacing: Space.s5) {
                ForEach(HealthPresetGroup.allCases, id: \.self) { group in
                    VStack(alignment: .leading, spacing: Space.s2) {
                        Text(verbatim: HealthWords.groupHeading(group, store.healthDeviceWord)).type(.caption, weight: .heavy)
                            .foregroundStyle(Palette.dim)
                            .heading(3)
                            .padding(.horizontal, Space.s1)
                        ChoiceGrid {
                            ForEach(TrackerForm.healthCards(group, reader: store.healthReaderName)) { card in
                                if group == HealthPresetGroup.allCases.first, card.id == HealthPresets.all.first?.id {
                                    tile(card).accessibilityFocused($isAtFirst)
                                } else {
                                    tile(card)
                                }
                            }
                        }
                        if group == .keptHere { FormNote(HealthWords.keptHereNote) }
                    }
                }
            }
        }
        .id(Self.place)
        .onChange(of: asked) {
            guard asked > 0 else { return }
            scroll?.reveal(Self.place, anchor: .top)
            isAtFirst = true
        }
    }

    private static var place: String { "health-presets" }

    private var preset: Binding<String?> {
        Binding { form.draft.health?.preset } set: { id in
            if let id { form.edit { TrackerForm.pickHealth($0, id, viewer: store.unitsViewer) } }
        }
    }

    private func tile(_ card: TrackerForm.HealthCard) -> some View {
        ChoiceCard(
            value: String?.some(card.id), layout: .tile, title: card.title, description: card.description, icon: ConceptIcon(card.glyph),
            disabled: card.isTaken)
    }
}

/// Save what is logged here too, for a type the person logs.
struct HealthSaveField: View {
    let form: DraftForm

    var body: some View {
        if let line = TrackerForm.healthPreset(form.draft).flatMap(HealthWords.saveLine) {
            Toggle(isOn: Binding { form.draft.health?.save == true } set: { on in form.edit { $0.with(\.health, saving(on, $0.health)) } }) {
                CheckboxLabel(HealthWords.saveTitle, description: line)
            }
            .toggleStyle(.conceptCheckbox(top: true))
        }
    }

    private func saving(_ on: Bool, _ health: DraftHealth?) -> DraftHealth? {
        var health = health
        health?.save = on
        return health
    }
}

/// How it is measured, or a workout's sport: settled by what it reads, but for
/// the unit a measure is shown in.
struct HealthMeasureField: View {
    let form: DraftForm

    var body: some View {
        if let preset = TrackerForm.healthPreset(form.draft) {
            if preset.sport != nil {
                SportField(form: form)
            } else if form.kind == .amount, !(form.draft.config.dimension ?? "").isEmpty {
                UnitPrecision(form: form)
            } else if let unit = form.draft.config.unit, !unit.isEmpty {
                FormTight {
                    ReadRow(title: "Unit", value: unit)
                    LockLine(HealthWords.filledInLock)
                }
            }
        }
    }
}

/// Where its figures go, on the step that says who sees it.
struct HealthDraftDestination: View {
    let form: DraftForm
    let repo: HealthRepo
    @Environment(TrackerStore.self) private var store

    var body: some View {
        if let preset = TrackerForm.healthPreset(form.draft) {
            HealthDestination(
                preset: preset, repo: repo, device: store.healthDeviceWord,
                mayCopy: HealthPolicy.mayCopy(preset.metric, flags: store.healthFlags),
                choice: Binding { form.draft.health?.destination ?? .device } set: { place in
                    form.edit { draft in
                        var health = draft.health
                        health?.destination = place
                        return draft.with(\.health, health)
                    }
                })
        }
    }
}
