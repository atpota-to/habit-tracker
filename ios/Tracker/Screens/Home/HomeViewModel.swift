// What Home holds between one drawing and the next (docs/ios/port/
// 11-screens-home-checkin.md §3): the rows pressed this visit, and what it
// reads of other people. The day itself is `HomeDay`'s, made from the store.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class HomeViewModel {
    let friends: HomeFriendsModel
    /// The challenge on the iPad's rail, and its standings.
    let joined: JoinedChallengeModel
    let board: ChallengeBoardModel
    let retry: LoadRetry

    @ObservationIgnored private let cx: SocialContext
    private var held = Pins()

    private struct Pins: Equatable {
        var day = ""
        var lists: [String: TodayList] = [:]
    }

    init(_ cx: SocialContext, loadErrors: LoadErrorCenter) {
        self.cx = cx
        friends = HomeFriendsModel(cx)
        joined = JoinedChallengeModel(cx)
        board = ChallengeBoardModel(cx)
        retry = LoadRetry(center: loadErrors, store: cx.store)
    }

    // MARK: Coming and going

    func appear() {
        beginVisit()
        friends.start()
    }

    func disappear() { friends.stop() }

    /// Home is opened again: each row goes where the day has it.
    func beginVisit() {
        if held != Pins() { held = Pins() }
    }

    func railAppeared() {
        joined.start()
        board.start()
    }

    func railDisappeared() {
        joined.stop()
        board.stop()
    }

    // MARK: Today's rows

    /// The rows pressed this visit, each kept in the list it was in, so a log
    /// or its Undo never moves one from under the finger.
    func pins(on day: String) -> [String: TodayList] { held.day == day ? held.lists : [:] }

    func pin(_ uri: String, in list: TodayList, on day: String) {
        if held.day != day { held = Pins(day: day) }
        if held.lists[uri] == nil { held.lists[uri] = list }
    }

    // MARK: Friends

    func friendsShown(now: Date, retrying: Bool = false) -> HomeFriendsShown {
        let people = HomeModel.friendsToday(friends.items, now: now, myDid: cx.store.did, cal: cx.clock.cal, locale: cx.clock.locale,
                                            viewer: cx.store.unitsViewer)
        return HomeFriendsShown(people, configured: friends.isConfigured, following: friends.followingCount, loading: friends.isLoading,
                                online: friends.isOnline, live: friends.isLive, failed: friends.hasFailed, retrying: retrying)
    }
}

extension ReminderCenter {
    /// The check-ins that will remind you here: notifications are allowed, and
    /// one of their own is waiting (C-12).
    var reminding: Set<String> {
        guard permission == .granted else { return [] }
        // "checkin.<id>.<date>.<n>"
        return Set(waiting.map { $0.dropFirst(Self.prefix.count).split(separator: ".").dropLast(2).joined(separator: ".") })
    }
}

extension HomeFacts {
    /// The account and this device, as Home reads them.
    ///
    /// - Parameter reminding: the check-ins whose reminder can reach this
    ///   device now.
    @MainActor init(store: TrackerStore, device: CheckinDeviceStore, reminding: Set<String> = [], health: HealthDeviceStore? = nil,
                    focus: FocusArea? = nil, now: Date, clock: any StoreClock) {
        self.init(
            config: store.checkins.map { CheckinsValue(raw: $0.value) }, records: store.checkinRecords.map { OccurrenceRecord($0) },
            trackers: store.trackers, entriesByTracker: store.effectiveEntriesByTracker,
            devices: Dictionary(uniqueKeysWithValues: device.checkins.keys.map { ($0, device.settings(for: $0)) }), later: device.later,
            letGo: device.letGoSet, reminding: reminding, health: health?.state.trackers ?? [:], running: store.runningTimer,
            partsState: store.partsState, now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer,
            shown: focus?.trackers(of: store))
    }
}
