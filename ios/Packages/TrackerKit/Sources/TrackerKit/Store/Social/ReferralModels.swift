// The two halves of inviting (docs/ios/port/13-screens-social-you.md §14;
// `src/hooks/useReferralInvite.js`, `useReferralStats.js`): the one question
// "Did Mira invite you?", and how many you have invited.

import Foundation
import Observation

/// A pending invite and the one way to answer it. First run and the Settings
/// row both read it, and the answer holds for the session.
@MainActor @Observable public final class ReferralInviteModel {
    /// What an answer came to.
    public struct Said: Sendable, Hashable {
        /// nil when it couldn't be saved: the question stays.
        public var answer: InviteAnswer?
        public var words: String
    }

    /// Whose invite it is. A surface keeps the one it opened with, so the
    /// answer still has a name once the store has let go of it.
    public let referrer: PendingReferrer?
    /// "Also follow them".
    public var follow = false
    public private(set) var isBusy = false
    /// That it couldn't be saved.
    private var problem = ""

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext, referrer: PendingReferrer?) {
        self.cx = cx
        self.referrer = referrer
    }

    private var did: String? { referrer.flatMap { $0.did.isEmpty ? nil : $0.did } }

    private struct Ask: Equatable { var did: String?, online: Bool, me: String? }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.did, online: $0.cx.sync.online, me: $0.cx.store.did) } }) { [weak self] ask in
            guard let self, let did = ask?.did, ask?.online == true else { return }
            Task { [caches = cx.caches] in await caches.referralInvites.readProfile(of: did) }
        }
    }

    public func stop() { watch.stop() }

    // MARK: Who

    private var profile: BskyProfile? { did.flatMap { cx.caches.referralInvites.profile(of: $0) } }

    /// Their name, else their "@handle"; nil when only a DID is known.
    public var name: String? {
        did == nil ? nil : FirstRunProfile.inviterName(referrer, displayName: profile?.displayName, handle: profile?.handle)
    }

    /// Beside the name, when it isn't the name.
    public var handle: String? {
        guard did != nil, let handle = FirstRunProfile.inviterHandle(referrer, handle: profile?.handle), handle != name else { return nil }
        return handle
    }

    /// There is someone to name, and a follow would write something.
    public var canFollow: Bool {
        guard let did, name != nil else { return false }
        return !cx.store.isFollowing(did) && !cx.store.isBlocked(did)
    }

    // MARK: The answer

    private var given: ReferralInviteCache.Answer? { did.flatMap { cx.caches.referralInvites.answers[$0] } }
    public var answer: InviteAnswer? { given?.answer }
    public var words: String { given.map(said).map(\.words) ?? "" }
    public var error: String { given == nil ? problem : "" }

    private func said(_ given: ReferralInviteCache.Answer) -> Said {
        Said(answer: given.answer, words: Referrals.answerWords(given.answer, name: name, offline: given.offline, followed: given.followed))
    }

    private func keep(_ answer: ReferralInviteCache.Answer, _ did: String) -> Said {
        cx.caches.referralInvites.answers[did] = answer
        return said(answer)
    }

    /// Says yes: the public record of who invited you, once, then the follow
    /// when the box is ticked. Both wait for the connection if there is none.
    @discardableResult public func yes() async -> Said? {
        guard let did, !isBusy, given == nil else { return given.map(said) }
        isBusy = true
        defer { isBusy = false }
        problem = ""
        let ticket = cx.ticket, offline = !cx.sync.online
        let result = await cx.store.acceptReferral()
        guard cx.holds(ticket) else { return nil }
        if !result.ok, result.reason != .attributed, result.reason != .`self`, result.reason != .noPending {
            // Not saved and not settled: no answer yet.
            problem = Referrals.answerWords(.failed, name: name, offline: offline || !cx.sync.online)
            return Said(answer: nil, words: problem)
        }
        var followed = false
        if result.ok, follow, canFollow {
            cx.store.followUser(did)
            guard cx.holds(ticket) else { return nil }
            // Only a follow that was really written is said.
            followed = cx.store.isFollowing(did)
        }
        return keep(.init(answer: result.ok ? .yes : result.reason == .`self` ? .`self` : InviteAnswer.none, followed: followed, offline: offline),
                    did)
    }

    /// Says no: nothing is written, and it isn't asked again.
    @discardableResult public func no() -> Said? {
        guard let did, !isBusy, given == nil else { return given.map(said) }
        cx.store.declineReferral()
        return keep(.init(answer: .no), did)
    }
}

/// How many people you have invited. A 0 is nobody only once the AppView is
/// known to be up, so one is asked for proof.
@MainActor @Observable public final class ReferralStatsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held = Held()
    private var tries = 0

    private struct Held {
        var did: String?
        var count = 0, hasFailed = false, isLoading: Bool?, settled = 0
    }
    private struct Answer: Sendable { var count: Int?, isUp = false }
    private struct Ask: Equatable { var did: String?, online: Bool, tries: Int }

    public init(_ cx: SocialContext) { self.cx = cx }

    private var isMine: Bool { held.did == cx.store.did }
    public var hasFailed: Bool { cx.appView.configured && isMine && held.hasFailed }
    /// 0 while it isn't known; `state` says whether it is.
    public var count: Int { isMine && !held.hasFailed ? held.count : 0 }
    public var isLoading: Bool { isMine ? held.isLoading ?? cx.appView.configured : cx.appView.configured }
    /// `.unknown` after a read that failed, whatever else has answered.
    public var state: AppViewState { hasFailed ? .unknown : cx.appView.state }
    /// Up by one as each read lands, for saying the count aloud.
    public var settled: Int { held.settled }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, online: $0.cx.sync.online, tries: $0.tries) } }) { [weak self] ask in
            guard let self, let ask else { return }
            if held.did != ask.did { held = Held(did: ask.did) }
            guard cx.appView.configured, let did = ask.did, ask.online else {
                held.isLoading = false
                return reads.drop()
            }
            held.isLoading = true
            let isLive = cx.appView.live
            reads.run(cx, proof: { $0.isUp }, { [services = cx.services] in
                guard let count = await services.referrals.readReferralCount(did) else { return Answer() }
                if count > 0 || isLive { return Answer(count: count, isUp: count > 0) }
                return Answer(count: count, isUp: await services.levels.loadLevel(did) != nil)
            }) { [weak self] answer in
                guard let self else { return }
                held.isLoading = false
                held.settled += 1
                held.hasFailed = answer.count == nil
                if let count = answer.count { held.count = count }
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    public func refresh() { tries += 1 }
}
