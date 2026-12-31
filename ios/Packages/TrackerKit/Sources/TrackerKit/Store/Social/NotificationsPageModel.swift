// The Notifications page (docs/ios/port/13-screens-social-you.md §4;
// `src/screens/notifications/Notifications.jsx`): it reads the list as it
// opens and marks it seen a moment later, and what was new when it opened
// stays New until it is left. The rows are `NotificationStore`'s and the
// words of a line `YouNotifications`'.

import Foundation
import Observation

@MainActor @Observable public final class NotificationsPageModel {
    /// `SEEN_AFTER_MS`: how long the lines are up before they count as read.
    public nonisolated static let seenAfter: Duration = .milliseconds(800)

    /// What the page draws.
    public enum Body: Sendable, Hashable { case comingOnline, loading, offline, failed, nothing, days }

    @ObservationIgnored private let store: NotificationStore
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private var opening: Task<Void, Never>?
    @ObservationIgnored private let wait: @Sendable (Duration) async throws -> Void
    /// How far had been read when the page opened: later rows are New.
    private var seenAtOpen: Double?
    /// This page's first read has come back, so the next ones keep what is up.
    private var isSettled = false
    private let names: PeopleNamesModel

    public convenience init(_ cx: SocialContext, _ store: NotificationStore) {
        self.init(cx, store, wait: { try await Task.sleep(for: $0) })
    }

    init(_ cx: SocialContext, _ store: NotificationStore, wait: @escaping @Sendable (Duration) async throws -> Void) {
        self.cx = cx
        self.store = store
        self.wait = wait
        // A group's row says its name itself, and a group has no Bluesky profile.
        names = PeopleNamesModel(cx) {
            store.items.filter { !AtGroups.noticeTypes.contains($0["type"]?.stringValue ?? "") }
                .compactMap { $0["actor_did"]?.stringValue }.filter { !$0.isEmpty }
        }
    }

    /// The page came up, or is back in front after a line was opened.
    public func start() {
        guard opening == nil else { return }
        seenAtOpen = store.lastSeen
        names.start()
        // Back online after a read that failed: read it again.
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self, store.failed { retry() }
        }
        opening = Task { [weak self, store, wait] in
            await store.refresh()
            self?.isSettled = true
            guard !Task.isCancelled, (try? await wait(Self.seenAfter)) != nil, !Task.isCancelled else { return }
            store.markAllRead()
        }
    }

    /// The page went. One left within the moment has read nothing.
    public func stop() {
        opening?.cancel()
        opening = nil
        watch.stop()
        names.stop()
    }

    /// Try again, Check again.
    public func retry() { Task { await store.refresh() } }

    public var isLoading: Bool { store.loading }
    /// The rows are from earlier: the last read didn't answer.
    public var isStale: Bool { store.failed }

    public var body: Body {
        // The groups' rows are the app's own, and need no AppView.
        guard store.items.isEmpty else { return .days }
        guard cx.appView.configured else { return .comingOnline }
        // Before the read has begun, too: "Nothing yet" would be a guess.
        if !isSettled, store.loading || cx.sync.online && !store.failed { return .loading }
        return cx.sync.online ? store.failed ? .failed : .nothing : .offline
    }

    /// The list by day. `now` says which one is today.
    public func days(now: Date) -> [NotificationDay] {
        Notifications.groupByDay(store.items.map(NotificationRow.init(json:)), now: now, cal: cx.clock.cal,
                                words: DateWords(locale: cx.clock.locale, cal: cx.clock.cal))
    }

    public func isNew(_ n: NotificationRow) -> Bool { Notifications.time(n) > seenAtOpen ?? store.lastSeen }

    /// Who did it: blank until their profile is read.
    public func actor(_ n: NotificationRow) -> BskyProfile { names.person(n.actorDid ?? "") }

    /// Whose picture a row about a group wears; nil for one about a person. The
    /// row carries the group's name, and `cid` is nil for a group with none.
    public func group(_ n: NotificationRow) -> (did: String, name: String, cid: String?)? {
        guard let did = n.actorDid, AtGroups.noticeTypes.contains(n.type ?? "") else { return nil }
        return (did, n.groupName ?? AtGroupsList.nameless, cx.groups.groups[did]?.profile?.avatarCid)
    }
}
