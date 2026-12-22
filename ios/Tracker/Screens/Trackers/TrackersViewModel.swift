// What the Trackers tab reads (docs/ios/port/12-screens-trackers.md §2, §4;
// `Trackers.jsx`, `Board.jsx`, `src/hooks/useTrackerGroups.js`): its groups, its
// list and its board, over the store and this device's check-in settings. It
// keeps nothing of its own: which view, which group and the search are the
// router's (`AppRouter.trackersView`), so a view that asks as it draws follows
// both.
//
//     @TrackersModel private var trackers
//     MinuteClock { now in ListBody(trackers.list(now: now)) }

import SwiftUI
import TrackerKit

@MainActor struct TrackersViewModel {
    let store: TrackerStore
    let sync: SyncStatus
    let device: CheckinDeviceStore
    let router: AppRouter
    let clock: any StoreClock
    /// This device's Apple Health links; nil without them.
    var health: HealthDeviceStore?

    var view: TrackersViewState { router.trackersView }

    /// By check-in or by area, as the list and the board share it.
    ///
    /// - Parameter withEmpty: by area, an area with nothing to draw stays: the
    ///   list, where areas are made.
    func groups(withEmpty: Bool, now: Date) -> [BoardGroup] {
        switch view.grouping {
        case .checkin:
            return BoardGroups.checkinGroups(
                store.trackers, checkins: store.checkins.map { CheckinsValue(raw: $0.value) },
                records: store.checkinRecords.map { OccurrenceRecord($0) }, entriesByTracker: store.entriesByTracker,
                health: health?.state.trackers ?? [:], now: now, cal: clock.cal,
                device: { device.settings(for: $0) }, later: { device.later(for: $0, date: $1) })
        case .folder:
            let parts = store.areaPartsState
            return BoardGroups.folderGroups(
                store.trackers, store.folders, withEmpty: withEmpty, parts: store.folderParts, privateRead: parts.privateRead,
                partsLoading: parts.reachable && !parts.privateRead)
        }
    }

    func list(now: Date) -> TrackersList {
        TrackersList(groups: groups(withEmpty: true, now: now), trackers: store.trackers, query: view.query, facts: store.loadFacts,
                     online: sync.online)
    }

    func board(now: Date) -> TrackersBoard {
        TrackersBoard(groups: groups(withEmpty: false, now: now), trackers: store.trackers,
                      shown: view.shown(store.dashboards, facts: store.loadFacts, online: sync.online), query: view.query,
                      facts: store.loadFacts, online: sync.online)
    }

    /// Back to Your trackers once the board shown is gone.
    func dropGoneBoard() { router.trackersView.dropGoneBoard(store.dashboards, facts: store.loadFacts, online: sync.online) }

    // MARK: One tracker

    /// What a tracker's row or tile is worked out from. Two that are equal read
    /// the same, so the words are kept while it stands (`KeptWords`).
    struct Facts: Equatable {
        let tracker: TrackerRef
        let entries: [EntryRef]
        /// The minute, since no word here counts seconds.
        let minute: Int
        /// The clock, only where it runs on this one.
        let running: RunningClock?
        let liveSeconds: Int
        let parts: PartsState
        let device: HealthDeviceEntry?
        let viewer: UnitsViewer
        let week: TrackersViewState.Week
        /// A project's linked steps are judged by every other tracker.
        let others: Others?

        struct Others: Equatable {
            let trackers: [TrackerRef]
            let entries: [String: [EntryRef]]
        }
    }

    func facts(_ t: TrackerRef, now: Date, clock reading: ClockReading? = nil, week: TrackersViewState.Week = .this) -> Facts {
        let runsHere = reading?.running?.trackerUri == t.uri
        return Facts(
            tracker: t, entries: store.entries(for: t.uri), minute: Int((now.timeIntervalSince1970 / 60).rounded(.down)),
            running: runsHere ? reading?.running : nil, liveSeconds: runsHere ? reading?.liveSeconds ?? 0 : 0, parts: store.partsState,
            device: health?.entry(t.uri), viewer: store.unitsViewer, week: week,
            others: t.substrate == .project ? Facts.Others(trackers: store.trackers, entries: store.entriesByTracker) : nil)
    }

    /// A row's words: the reading under its name, its metrics, and its one tap.
    struct RowWords: Equatable {
        let reading: String
        let details: TrackerRowDetails?
        let tap: OneTapAction?
    }

    func words(_ f: Facts, now: Date) -> RowWords {
        let t = f.tracker
        // A line that reads a private column is left out until it can be read.
        let waits = store.privatePartsHold(for: t, entries: f.entries) != nil
        return RowWords(
            reading: BoardTiles.rowReading(
                t, f.entries, now: now, ctx: context(f, now: now), running: f.running, liveSeconds: f.liveSeconds, device: f.device,
                viewer: f.viewer, cal: clock.cal, locale: clock.locale),
            details: BoardTiles.metricLines(
                t, f.entries, now: now, cal: clock.cal, locale: clock.locale, running: f.running, liveSeconds: f.liveSeconds,
                wait: waits ? { FieldPrivacy.metricReadsPrivate(t, $0) } : nil, viewer: f.viewer),
            tap: OneTap.action(for: t, entries: f.entries, running: f.running, device: f.device, now: now, cal: clock.cal))
    }

    func tile(_ f: Facts, now: Date) -> TileModel {
        BoardTiles.tileModel(
            f.tracker, f.entries, now: now, weekOffset: f.week.rawValue, ctx: context(f, now: now), liveSeconds: f.liveSeconds,
            device: f.device, viewer: f.viewer, cal: clock.cal, locale: clock.locale)
    }

    private func context(_ f: Facts, now: Date) -> ProjectContext {
        ProjectContext(trackers: f.others?.trackers ?? [], entriesByTracker: f.others?.entries ?? [:], now: now, partsState: f.parts)
    }
}

/// Each tracker's words, kept while what they were worked out from stands: a
/// keystroke in the search or another tracker's log works out nothing again.
@MainActor final class KeptWords<Words> {
    private var kept: [String: (facts: TrackersViewModel.Facts, words: Words)] = [:]

    func words(for facts: TrackersViewModel.Facts, _ make: (TrackersViewModel.Facts) -> Words) -> Words {
        if let held = kept[facts.tracker.uri], held.facts == facts { return held.words }
        let words = make(facts)
        kept[facts.tracker.uri] = (facts, words)
        return words
    }
}

/// `TrackersViewModel` over what the app put in the environment.
@propertyWrapper struct TrackersModel: DynamicProperty {
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(AppRouter.self) private var router
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(\.storeClock) private var clock

    var wrappedValue: TrackersViewModel {
        TrackersViewModel(store: store, sync: sync, device: device, router: router, clock: clock, health: health)
    }
}
