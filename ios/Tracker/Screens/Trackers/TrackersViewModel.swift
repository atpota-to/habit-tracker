// What the Trackers tab reads (docs/ios/port/12-screens-trackers.md §2, §4;
// `Trackers.jsx`, `Board.jsx`, `src/hooks/useTrackerGroups.js`): its groups, its
// list and its board, over the store and this device's check-in settings. It
// keeps nothing of its own: which view, which group and the search are the
// router's (`AppRouter.trackersView`), so a view that asks as it draws follows
// both.
//
//     @TrackersModel private var trackers
//     @State private var groups = KeptGroups()
//     MinuteClock { now in ListBody(trackers.list(now: now, in: groups)) }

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
    /// The account's session has ended.
    var isOver = false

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
                records: store.checkinRecords.map { OccurrenceRecord($0) }, entriesByTracker: store.effectiveEntriesByTracker,
                health: health?.state.trackers ?? [:], now: now, cal: clock.cal,
                device: { device.settings(for: $0) }, later: { device.later(for: $0, date: $1) })
        case .folder:
            let parts = store.areaPartsState
            return BoardGroups.folderGroups(
                store.trackers, store.folders, withEmpty: withEmpty, parts: store.folderParts, privateRead: parts.privateRead,
                partsLoading: parts.reachable && !parts.privateRead)
        }
    }

    /// What the groups are worked out from.
    enum GroupFacts: Equatable {
        case checkin(
            trackers: [TrackerRef], entries: [String: [EntryRef]], checkins: CheckinsRef?, records: [OccurrenceRef],
            device: [String: JSONObject], later: [String: [String]], health: [String: HealthDeviceEntry], minute: Int, cal: JSCalendar)
        case folder(trackers: [TrackerRef], folders: [FolderRef], parts: [FolderPartRef], state: AreaPartsState, withEmpty: Bool)
    }

    func groupFacts(withEmpty: Bool, now: Date) -> GroupFacts {
        switch view.grouping {
        case .checkin:
            .checkin(
                trackers: store.trackers, entries: store.effectiveEntriesByTracker, checkins: store.checkins, records: store.checkinRecords,
                device: device.checkins, later: device.later, health: health?.state.trackers ?? [:], minute: Self.minute(now), cal: clock.cal)
        case .folder:
            .folder(trackers: store.trackers, folders: store.folders, parts: store.folderParts, state: store.areaPartsState, withEmpty: withEmpty)
        }
    }

    func list(now: Date, in kept: KeptGroups = KeptGroups()) -> TrackersList {
        TrackersList(groups: kept.groups(of: self, withEmpty: true, now: now), trackers: store.trackers, query: view.query, facts: store.loadFacts,
                     online: sync.online, isOver: isOver)
    }

    func board(now: Date, in kept: KeptGroups = KeptGroups()) -> TrackersBoard {
        TrackersBoard(groups: kept.groups(of: self, withEmpty: false, now: now), trackers: store.trackers,
                      shown: view.shown(store.dashboards, facts: store.loadFacts, online: sync.online), query: view.query,
                      facts: store.loadFacts, online: sync.online, isOver: isOver)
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
        let cal: JSCalendar
        let locale: Locale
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
            tracker: t, entries: store.readEntries(for: t.uri), minute: Self.minute(now),
            running: runsHere ? reading?.running : nil, liveSeconds: runsHere ? reading?.liveSeconds ?? 0 : 0, parts: store.partsState,
            device: health?.entry(t.uri), viewer: store.unitsViewer, cal: clock.cal, locale: clock.locale, week: week,
            others: t.substrate == .project ? Facts.Others(trackers: store.trackers, entries: store.effectiveEntriesByTracker) : nil)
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
                viewer: f.viewer, cal: f.cal, locale: f.locale),
            details: BoardTiles.metricLines(
                t, f.entries, now: now, cal: f.cal, locale: f.locale, running: f.running, liveSeconds: f.liveSeconds,
                wait: waits ? { FieldPrivacy.metricReadsPrivate(t, $0) } : nil, viewer: f.viewer),
            tap: OneTap.action(for: t, entries: f.entries, running: f.running, device: f.device, now: now, cal: f.cal,
                               locale: f.locale))
    }

    func tile(_ f: Facts, now: Date) -> TileModel {
        BoardTiles.tileModel(
            f.tracker, f.entries, now: now, weekOffset: f.week.rawValue, ctx: context(f, now: now), liveSeconds: f.liveSeconds,
            device: f.device, viewer: f.viewer, cal: f.cal, locale: f.locale)
    }

    private static func minute(_ now: Date) -> Int { Int((now.timeIntervalSince1970 / 60).rounded(.down)) }

    private func context(_ f: Facts, now: Date) -> ProjectContext {
        ProjectContext(trackers: f.others?.trackers ?? [], entriesByTracker: f.others?.entries ?? [:], now: now, partsState: f.parts)
    }
}

/// The groups, kept while what they were worked out from stands: typing in the
/// search filters them and groups nothing again.
@MainActor final class KeptGroups {
    private var held: (facts: TrackersViewModel.GroupFacts, groups: [BoardGroup])?
    /// How many times they were worked out.
    private(set) var made = 0

    func groups(of trackers: TrackersViewModel, withEmpty: Bool, now: Date) -> [BoardGroup] {
        let facts = trackers.groupFacts(withEmpty: withEmpty, now: now)
        if let held, held.facts == facts { return held.groups }
        let groups = trackers.groups(withEmpty: withEmpty, now: now)
        held = (facts, groups)
        made += 1
        return groups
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
    @Environment(AuthSession.self) private var auth: AuthSession?
    @Environment(\.storeClock) private var clock

    var wrappedValue: TrackersViewModel {
        TrackersViewModel(store: store, sync: sync, device: device, router: router, clock: clock, health: health,
                          isOver: auth?.needsSignIn == true)
    }
}
