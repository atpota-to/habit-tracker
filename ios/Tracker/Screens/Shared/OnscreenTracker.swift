// What "this" is, said to Siri while one of your trackers or check-ins is on
// screen (docs/ios/port/21-appintents-siri.md §9). Only your own are named:
// anyone else's, and a page read signed out, can't be found through your
// account. Handoff opens the same page on your other devices.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit

/// What is on screen, by the types `Tracker-Info.plist` names.
nonisolated enum OnscreenActivity: String, CaseIterable {
    case tracker = "app.ethogram.activity.viewTracker"
    case checkin = "app.ethogram.activity.checkin"

    static let idKey = "id"

    /// Where the app opens it, from another device; nil for one that says
    /// nothing.
    func address(_ activity: NSUserActivity) -> String? {
        guard let id = activity.userInfo?[Self.idKey] as? String, !id.isEmpty else { return nil }
        return switch self {
        case .tracker: Paths.trackerPath(id)
        case .checkin: Paths.checkinPath(id)
        }
    }

    func describe(_ activity: NSUserActivity, _ id: String, called name: String) {
        activity.title = name
        activity.userInfo = [Self.idKey: id]
        activity.requiredUserInfoKeys = [Self.idKey]
        activity.appEntityIdentifier = switch self {
        case .tracker: EntityIdentifier(for: TrackerEntity.self, identifier: id)
        case .checkin: EntityIdentifier(for: CheckinEntity.self, identifier: id)
        }
    }
}

extension View {
    /// A row or a card that shows one of your trackers.
    func showsTracker(_ tracker: TrackerRef) -> some View {
        appEntityIdentifier(EntityIdentifier(for: TrackerEntity.self, identifier: tracker.uri))
    }

    /// The page of one of your trackers.
    func isPage(of tracker: TrackerRef, called name: String) -> some View {
        userActivity(OnscreenActivity.tracker.rawValue, element: tracker.uri) { OnscreenActivity.tracker.describe($1, $0, called: name) }
    }

    /// One of your check-ins, under way.
    func isCheckin(_ id: String, called name: String) -> some View {
        userActivity(OnscreenActivity.checkin.rawValue, element: id) { OnscreenActivity.checkin.describe($1, $0, called: name) }
    }

    /// Opens what was on screen on another of your devices.
    func continuesOnscreen(_ router: AppRouter) -> some View {
        onContinueUserActivity(OnscreenActivity.tracker.rawValue) { if let to = OnscreenActivity.tracker.address($0) { router.open(address: to) } }
            .onContinueUserActivity(OnscreenActivity.checkin.rawValue) { if let to = OnscreenActivity.checkin.address($0) { router.open(address: to) } }
    }
}
