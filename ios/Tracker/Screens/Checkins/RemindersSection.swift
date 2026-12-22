// The Reminders section of a check-in's setup (docs/ios/port/
// 11-screens-home-checkin.md §7.4; `Reminders.jsx`): one switch for this device,
// its state under it and, while it can be used, the one sentence on where the
// times are kept. What it says is TrackerKit's `Reminders.deviceRow`.

import SwiftUI
import TrackerKit
import UIKit

struct RemindersSection: View {
    let model: CheckinSetupViewModel
    /// A press whose outcome hasn't been said yet.
    @State private var isAnswering = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        let row = model.reminder.row
        let lines = [row.description, row.showPrivacy ? Reminders.devicePrivacy : ""].filter { !$0.isEmpty }
        CheckinsPanel(title: "Reminders") {
            VStack(alignment: .leading, spacing: Space.s3) {
                Toggle(isOn: Binding { row.checked } set: { on in
                    isAnswering = true
                    model.remind(on)
                }) {
                    VStack(alignment: .leading, spacing: Space.s1) {
                        CheckboxLabel(Reminders.label, description: lines.first)
                        ForEach(lines.dropFirst(), id: \.self) { line in
                            Text(verbatim: line).type(.caption).foregroundStyle(Palette.dim).multilineTextAlignment(.leading)
                        }
                    }
                }
                .toggleStyle(.conceptCheckbox(top: true))
                .disabled(row.disabled)
                if row.state == "blocked" {
                    Button("Open Settings") {
                        if let settings = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(settings) }
                    }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .padding(.leading, Size.checkbox + Space.s3)
                }
            }
            .padding(.horizontal, 6)
        }
        // What a press led to is said once: the line changes without focus moving.
        .onChange(of: row) {
            guard isAnswering, row.state != "turning-on" else { return }
            isAnswering = false
            AccessibilityNotification.Announcement(Reminders.said(row)).post()
        }
    }
}
