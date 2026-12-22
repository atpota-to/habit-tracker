// Settings (docs/ios/port/13-screens-social-you.md §11;
// `src/screens/settings/Settings.jsx`): every setting there is, under
// headings. The rows are You's own (`SettingsRowsView`).

import SwiftUI
import TrackerKit

struct SettingsView: View {
    var body: some View {
        ScreenScaffold("Settings", isRoot: false) {
            SettingsRowsView(layout: .sections, full: true)
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}
