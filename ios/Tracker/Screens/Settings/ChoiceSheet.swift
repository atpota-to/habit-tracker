// One setting's choices (docs/ios/port/13-screens-social-you.md §12.1;
// `src/screens/settings/ChoiceSheet.jsx`): choosing applies at once, and the
// row behind already reads the new value; Done closes it.
//
//     ChoiceSheet(title: "Theme", options: YouSettings.themeChoices(), selection: $theme)

import SwiftUI
import TrackerKit

struct ChoiceSheet<Value: Hashable & Sendable, Extra: View>: View {
    private let title: String
    private let description: String?
    private let options: [SettingChoice<Value>]
    @Binding private var selection: Value
    private let note: String?
    private let extra: Extra
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - note: Under the choices: what one of them does that its words can't
    ///     hold.
    ///   - extra: Anything more the setting needs.
    init(
        title: String, description: String? = nil, options: [SettingChoice<Value>], selection: Binding<Value>, note: String? = nil,
        @ViewBuilder extra: () -> Extra = { EmptyView() }
    ) {
        self.title = title
        self.description = description
        self.options = options
        _selection = selection
        self.note = note
        self.extra = extra()
    }

    var body: some View {
        SheetScaffold(title: title, description: description) {
            VStack(alignment: .leading, spacing: Space.s3) {
                ChoiceGroup(legend: title, hideLegend: true, selection: $selection) {
                    ForEach(options) { option in
                        ChoiceCard(
                            value: option.value, title: option.title,
                            description: option.description.isEmpty ? nil : option.description, badge: option.badge)
                    }
                }
                if let note { SheetNote(note) }
                extra
            }
        } footer: {
            Button("Done") { dismiss() }.buttonStyle(.concept(.primary, full: true))
        }
    }
}

#Preview("ChoiceSheet") {
    @Previewable @State var theme = ThemePreference.system
    Color.clear.sheet(isPresented: .constant(true)) {
        ChoiceSheet(title: "Theme", options: YouSettings.themeChoices(), selection: $theme)
    }
}
