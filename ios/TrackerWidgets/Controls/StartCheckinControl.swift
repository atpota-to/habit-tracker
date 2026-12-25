// Opens the check-in there is to start, or where check-ins are set up
// (docs/ios/port/11-screens-home-checkin.md §3.9). It says nothing of the
// account, so there is nothing to hide while the phone is locked.

import AppIntents
import SwiftUI
import TrackerIntents
import WidgetKit

struct StartCheckinControl: ControlWidget {
    static let kind = WidgetKinds.startCheckinControl

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: StartCheckinIntent(checkin: nil)) {
                Label("Start check-in", systemImage: "checklist")
            }
        }
        .displayName("Start check-in")
        .description("Open your next check-in.")
    }
}
