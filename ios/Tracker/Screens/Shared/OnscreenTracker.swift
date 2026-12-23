// What "this" is, said to Siri while one of your trackers is on screen
// (docs/ios/port/21-appintents-siri.md §9). Only your own are named: anyone
// else's, and a page read signed out, can't be found through your account.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit

extension View {
    /// A row or a card that shows one of your trackers.
    func showsTracker(_ tracker: TrackerRef) -> some View {
        appEntityIdentifier(EntityIdentifier(for: TrackerEntity.self, identifier: tracker.uri))
    }

    /// The page of one of your trackers.
    func isPage(of tracker: TrackerRef, called name: String) -> some View {
        userActivity("to.atpota.tracker.viewTracker", element: tracker.uri) { uri, activity in
            activity.title = name
            activity.appEntityIdentifier = EntityIdentifier(for: TrackerEntity.self, identifier: uri)
        }
    }
}
