// Where an intent that opens the app goes (docs/ios/port/
// 21-appintents-siri.md §7.6, §7.10): through the router, as a link does, so
// one that launches the app waits for the gate.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit

extension View {
    /// Opens the page of each intent that opens the app.
    func opensForIntents(_ router: AppRouter, _ service: any TrackerIntentService) -> some View {
        onAppIntentExecution(StartCheckinIntent.self) { intent in
            if let checkin = intent.checkin { return router.open(address: Paths.checkinPath(checkin.id)) }
            Task {
                // With none to do it is where they are set up.
                let next = try? await service.nextCheckin(now: .now)
                router.open(address: next.map { Paths.checkinPath($0.id) } ?? Paths.checkinsPath)
            }
        }
        .onAppIntentExecution(OpenTrackerIntent.self) { router.open(address: Paths.trackerPath($0.target.id)) }
        .onAppIntentExecution(OpenChallengeIntent.self) { router.open(address: Paths.challengePath($0.target.id)) }
        .onAppIntentExecution(OpenFriendsIntent.self) { _ in router.open(address: Paths.friendsPath) }
        .onAppIntentExecution(OpenNotificationsIntent.self) { _ in router.open(address: Paths.notificationsPath) }
        .onAppIntentExecution(SearchTrackersIntent.self) { intent in
            router.open(address: Paths.trackersPath)
            router.trackersView.query = intent.criteria.term
        }
    }
}
