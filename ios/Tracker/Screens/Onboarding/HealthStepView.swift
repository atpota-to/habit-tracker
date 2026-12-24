// First run's Apple Health step (docs/ios/port/25-health-opt-in.md §3.1):
// which picks fill in by themselves, none to start. It is there only where
// Apple Health can fill one in. Next asks Apple Health
// (`FirstRunViewModel.askHealth`).

import SwiftUI
import TrackerKit

struct HealthStepView: View {
    @Binding var state: FirstRunState
    let device: DeviceWord

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            CheckboxList(legend: HealthWords.firstRunLegend, hideLegend: true) {
                ForEach(state.healthIdeas, id: \.idea.id) { idea, preset in
                    let words = HealthWords.firstRunRow(preset)
                    Toggle(isOn: Binding { state.isFilled(idea) } set: { state.fill(idea, $0) }) {
                        CheckboxLabel(words.title, description: words.description)
                    }
                    .toggleStyle(.conceptCheckbox(row: true))
                }
            }
            if !state.filled.isEmpty { FirstRunNote(HealthWords.firstRunNote) }
        }
        PrivacyNote(kind: .device(device)) { Text(verbatim: HealthWords.firstRunPrivacy(device)) }
    }
}
