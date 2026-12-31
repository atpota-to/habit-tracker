// What leaves the app for the places read without opening it (docs/ios/port/
// 00-conventions.md §3.17, C-85; 21-appintents-siri.md §10.3): the widgets'
// snapshot, and one tracker of it.

import Foundation

public extension TrackerStore {
    /// The account as the widgets and controls show it at `now`. Signed out,
    /// or before anything of the account is here, it holds nothing.
    ///
    /// - Parameter challenge: the one you are in that ends soonest, in the
    ///   words of who ranks it.
    func widgetSnapshot(now: Date, challenge: ChallengeStandingSnapshot? = nil) -> WidgetSnapshot {
        guard let did, trackersReady else {
            glance.keep([])
            return WidgetSnapshot(did: did, writtenAt: ISOTime.string(now))
        }
        let links = health.device.state.trackers, known = Areas.Known(trackers: trackers, challenges: challenges)
        defer { glance.keep(trackers) }
        return WidgetSnapshot.build(WidgetSnapshot.Reading(
            did: did, isRead: !trackers.isEmpty || loadedAt != nil || settledAt != nil, checkinsRead: checkins != nil || checkinsKnown,
            trackers: trackers, entriesByTracker: glanceEntriesByTracker,
            areas: folders.filter { Areas.isAreaFolder($0, did: did) }.map { ($0, areaMembers(of: $0, known)) },
            checkins: checkins?.checkins, moments: checkinMoments(now: now, health: links), health: links,
            challenge: challenge, partsState: partsState, viewer: unitsViewer, now: now, cal: clock.cal, locale: locale), glance)
    }

    /// A tracker as an intent names it.
    func trackerSnapshot(_ tracker: RepoRecord) -> TrackerSnapshot {
        TrackerSnapshot(tracker, device: health.device.entry(tracker.uri),
                        isMood: WidgetSnapshot.moodTracker(trackers.filter { !$0.tracker.isArchived })?.uri == tracker.uri, viewer: unitsViewer)
    }
}
