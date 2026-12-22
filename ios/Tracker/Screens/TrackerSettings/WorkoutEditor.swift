// A workout's columns (docs/ios/port/12-screens-trackers.md §10.5.6; the web's
// `WorkoutEditor.jsx`): the known workout fields turned on and off, never
// retyped or renamed, then who can see each and, in settings, its unit and
// where the workout's routes go.

import SwiftUI
import TrackerKit

struct WorkoutEditor: View {
    let form: DraftForm
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let viewer = store.unitsViewer
        let choices = TrackerForm.workoutColumnChoices(form.draft, storedKeys: form.standing?.storedKeys)
        let units = SettingsWords.unitsByKey(form.draft, viewer: viewer)
        FormStack {
            CheckboxList(legend: "Columns") {
                ForEach(choices) { choice in
                    let isOn = Binding { choice.on } set: { toggle(choice.key, on: $0, system: viewer.system) }
                    if let unit = units[choice.key], !unit.isEmpty {
                        Toggle(isOn: isOn) { CheckboxLabel(choice.label) }
                            .toggleStyle(.conceptCheckbox(row: true, trailing: unit))
                    } else {
                        Toggle(isOn: isOn) { CheckboxLabel(choice.label) }.toggleStyle(.conceptCheckbox(row: true))
                    }
                }
            }
            cards(choices.filter(\.on), units: units, viewer: viewer)
            routes(viewer)
        }
    }

    private func toggle(_ key: String, on: Bool, system: UnitSystem) {
        form.edit {
            TrackerForm.setWorkoutColumn(
                $0, key, on: on, create: !form.isSettings, storedVisibility: form.standing?.storedVisibility ?? [:],
                storedFields: form.standing?.storedFields ?? [], locks: form.locks, system: system)
        }
    }

    // MARK: - Each column's own

    private struct Card: Identifiable {
        let choice: WorkoutColumnChoice
        let row: FieldDraftRow
        /// A measured column's unit, in settings only.
        let unit: SettingsWords.UnitChoice?
        let asksWho: Bool
        var id: String { choice.key }
    }

    @ViewBuilder private func cards(_ on: [WorkoutColumnChoice], units: [String: String], viewer: UnitsViewer) -> some View {
        let sport = Workout.sportEntry(TrackerForm.shapeOf(form.draft, system: viewer.system).sport)
        let cards = on.compactMap { choice -> Card? in
            guard let row = form.draft.config.fields?.first(where: { $0.key == choice.key }) else { return nil }
            let unit = form.isSettings
                ? SettingsWords.unitChoice(row, sport: sport, current: units[choice.key], system: viewer.system) : nil
            let who = form.columnChoice(row) != nil
            return unit != nil || who ? Card(choice: choice, row: row, unit: unit, asksWho: who) : nil
        }
        if !cards.isEmpty {
            VStack(spacing: 10) {
                ForEach(cards) { card in
                    ItemCard(title: card.choice.label) {
                        if let unit = card.unit {
                            UnitSelect(unit: unit.value, options: unit.options) { picked in
                                form.edit {
                                    TrackerForm.setColumnMeasure(
                                        $0, rowId: card.row.id, card.row.dimension ?? "", unit: unit.pick(picked), system: viewer.system)
                                }
                            }
                        }
                        ColumnVisibility(
                            form: form, row: card.row, isLocked: form.locks?.fieldKeys.contains(card.id) == true
                        ) { next in
                            form.edit { draft in
                                TrackerForm.setColumns(
                                    draft, (draft.config.fields ?? []).map { $0.key == card.id ? next : $0 }, system: viewer.system)
                            }
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: SettingsWords.columnCardsName(
                units: cards.contains { $0.unit != nil }, who: cards.contains(where: \.asksWho))))
        }
    }

    // MARK: - Its routes

    /// In settings only; none is offered on a workout in a space.
    @ViewBuilder private func routes(_ viewer: UnitsViewer) -> some View {
        if let standing = form.standing,
           let choice = TrackerForm.routeChoice(
               form.draft, inSpace: form.isInSpace, privateOffered: form.privateOffered, stored: standing.storedRoutes, viewer: viewer) {
            let moved = TrackerForm.routesMovedNote(
                from: standing.storedRoutes?.rawValue ?? "off", to: choice.value, routed: standing.routedCount)
            RoutesChoice(choice: choice, note: WhoWords.routesNote(unavailable: choice.unavailable, moved: moved)) { value in
                form.edit { TrackerForm.setRoutes($0, value) }
            }
        }
    }
}
