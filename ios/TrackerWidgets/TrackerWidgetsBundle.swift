// The widget extension's entry point (docs/ios/port/00-conventions.md §4.4,
// owner 21): five widgets, three controls and the running clock's Live
// Activity. The extension opens no store and has no network: it draws what the
// app last wrote (`WidgetSnapshot`), and its buttons run in the app.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

@main
struct TrackerWidgets: WidgetBundle {
    init() {
        // The lists a widget is set up from are read here, not in the app.
        if let service = InboxIntentService() {
            AppDependencyManager.shared.add(dependency: TrackerBackend(service: service))
        }
    }

    var body: some Widget {
        TrackerWidget()
        QuickLogWidget()
        TodayHabitsWidget()
        NextCheckinWidget()
        ChallengeStandingWidget()
        TimerLiveActivity()
        TimerControl()
        MarkDoneControl()
        StartCheckinControl()
    }
}
