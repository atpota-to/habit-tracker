// Keeps what this phone knows of the free limits fresh (D-43; docs/ios/port/
// 00-conventions.md §7, C-304; `src/app/effects/LimitsWatcher.jsx`). The
// server's answer is read at sign-in by `SupportModel`, which hands each one
// here, and again as the app comes back once the last is `recheck` old. While
// limits are in force it also says which challenges are over, so a tracker made
// to join one counts again.

import Foundation

@MainActor public final class LimitsWatcher {
    /// `RECHECK_MS`.
    static let recheck: Duration = .seconds(600)

    private let cx: SocialContext
    private let support: SupportModel
    private let list: ChallengeListModel
    private let watch = SocialWatch()

    public init(_ cx: SocialContext, support: SupportModel) {
        self.cx = cx
        self.support = support
        list = ChallengeListModel(cx)
        support.didAnswer = { [store = cx.store] did, answer in store.keepSupport(answer, for: did) }
    }

    public func start() {
        guard !watch.isRunning else { return }
        // This phone knows a purchase before the server counts it.
        watch.follow({ [support] in support.isSupporter }) { [store = cx.store] in store.keepSupportHere($0) }
        watch.follow({ [store = cx.store] in store.room.limits != nil }) { [list] isLimited in
            if isLimited { list.start() } else { list.stop() }
        }
        watch.follow({ [weak self] in self?.over ?? [] }) { [store = cx.store] in store.keepChallengesOver($0) }
    }

    public func stop() {
        watch.stop()
        list.stop()
    }

    /// The app is on screen again, perhaps days later.
    public func cameBack() {
        cx.store.keepChallengesOver(over)
        support.readStatus(ifOlderThan: Self.recheck)
    }

    private var over: Set<String> {
        cx.store.room.limits == nil ? [] : Groups.challengesOver(list.items, now: cx.clock.now(), cal: cx.clock.cal)
    }
}

extension Groups {
    /// `challengesOver`: those that have ended, or are gone.
    static func challengesOver(_ items: [ChallengeListItem], now: Date, cal: JSCalendar) -> Set<String> {
        Set(items.filter { item in
            item.state == .missing || item.challenge.map { phaseOf($0.challenge, now: now, cal: cal) == .ended } ?? false
        }.map(\.uri))
    }
}
