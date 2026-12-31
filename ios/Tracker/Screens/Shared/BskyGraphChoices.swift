// The two switches that count your Bluesky follows and blocks here (D-36;
// docs/ios/port/27-bluesky-graph.md §4;
// `src/screens/shared/BskyGraphChoice.jsx`), which first run's profile step
// and Settings' sheet both draw: each with how many there are and how many of
// them use the app, and under them what a change does from then on.
//
//     BskyGraphChoices(choices: graph.offers, hint: graph.hint, isOn: graph.isOn, set: graph.pick)

import SwiftUI
import TrackerKit

struct BskyGraphChoices: View {
    let choices: [BskyGraph.Choice]
    var hint: String?
    let isOn: @MainActor (BskyGraph.Kind) -> Bool
    let set: @MainActor (BskyGraph.Kind, Bool) -> Void

    var body: some View {
        CheckboxList(legend: BskyGraph.title, hideLegend: true, hint: hint) {
            ForEach(choices) { choice in
                Toggle(isOn: Binding { isOn(choice.kind) } set: { set(choice.kind, $0) }) {
                    CheckboxLabel(choice.label, description: choice.note.isEmpty ? nil : choice.note)
                }
                .toggleStyle(.conceptCheckbox(row: true))
            }
        }
    }
}

#Preview("BskyGraphChoices") {
    @Previewable @State var on: Set<BskyGraph.Kind> = [.follow]
    BskyGraphChoices(
        choices: BskyGraph.choices(
            BskyGraph.Held(follows: ["did:plc:mira", "did:plc:sam"], blocks: ["did:plc:rowan"], here: ["did:plc:mira"]),
            BskyGraph.Settings(follows: true), locale: Locale(identifier: "en_GB")),
        hint: BskyGraph.hint(follows: true), isOn: on.contains
    ) { kind, isOn in
        if isOn { on.insert(kind) } else { on.remove(kind) }
    }
    .padding()
    .background(Palette.page)
}
