// Metric or Imperial (docs/ios/port/13-screens-social-you.md §12.6; D-24;
// `SettingsRows.jsx#UnitsSheet`): `ChoiceSheet`'s look with one difference.
// Until the account chooses, the device's region is what shows chosen; a press
// on it is a choice too, so the device's default can become every device's.
// Opening and closing write nothing.

import SwiftUI
import TrackerKit

struct UnitsSheet: View {
    @Environment(TrackerStore.self) private var store
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let preferences = store.preferences?.preferences
        let shown = YouSettings.unitsOf(preferences, locale: locale)
        let hasChosen = preferences?.units != nil
        SheetScaffold(title: "Units") {
            ChoiceGroup(legend: "Units", hideLegend: true) {
                ForEach(YouSettings.unitsChoices()) { option in
                    ChoiceCard(title: option.title, description: option.description, isOn: option.value == shown) {
                        if option.value != shown || !hasChosen { Task { await store.setUnits(option.value) } }
                    }
                }
            }
        } footer: {
            Button("Done") { dismiss() }.buttonStyle(.concept(.primary, full: true))
        }
    }
}
