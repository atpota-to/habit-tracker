// One page's question to the index: has a moderator taken this down?
// (docs/ios/port/28-moderation.md §5; `src/hooks/useModerated.js`; web D-64.)
// It asks once what it shows is known, again when the device comes back
// online after a failure, at `retry()`, once a moderator acted on its owner,
// and when whoever reads it finds an answer has aged out (the ten minutes
// pass by the clock, which nothing observes: the web's hook finds it at its
// next render, this at its next read). `ModeratedReads` keeps the answers,
// for every page.

import Foundation
import Observation

@MainActor @Observable public final class TakenDownModel {
    /// What a page asks about: the account, and the records it shows.
    public struct Asked: Sendable, Hashable {
        public var did: String?
        public var uris: [String]

        public init(did: String? = nil, uris: [String] = []) {
            self.did = did
            self.uris = uris
        }

        public static let nothing = Asked()
    }

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let asked: @MainActor () -> Asked
    @ObservationIgnored private let watch = SocialWatch()
    private var tries = 0

    /// - Parameter asked: what the page shows now; nothing for your own, or
    ///   for what is in a space, which the index never sees.
    public init(_ cx: SocialContext, asked: @escaping @MainActor () -> Asked) {
        self.cx = cx
        self.asked = asked
    }

    private struct Ask: Equatable {
        var viewer: String?, asked: Asked, known: Bool, online: Bool, tries: Int
    }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            let viewer = cx.store.did, what = asked()
            // A moderator's own action makes what was known of that account
            // unknown again (`touched`), and so asks again.
            let known = cx.caches.moderated.state(viewerDid: viewer, did: what.did, uris: what.uris, moderator: cx.staff).known
            return Ask(viewer: viewer, asked: what, known: known, online: cx.sync.online, tries: tries)
        }) { [weak self] ask in
            guard let self, let ask, !ask.known else { return }
            Task { [reads = cx.caches.moderated, staff = cx.staff] in
                await reads.ask(viewerDid: ask.viewer, did: ask.asked.did, uris: ask.asked.uris, moderator: staff)
            }
        }
    }

    public func stop() { watch.stop() }

    /// Reads it again, after a failure.
    public func retry() { tries += 1 }

    @ObservationIgnored private var isKicked = false

    /// What is known now. A moderator's own actions are laid over it.
    public var state: TakenDown {
        let what = asked()
        let state = cx.caches.moderated.state(viewerDid: cx.store.did, did: what.did, uris: what.uris, moderator: cx.staff)
        // An answer that aged out since the page opened: asked again, once.
        // Never after a failure (that waits for Try again or the connection),
        // nor for a handle, which is never asked.
        if !state.known, !state.failed, !state.busy, watch.isRunning, cx.sync.online, !isKicked {
            isKicked = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                isKicked = false
                guard watch.isRunning else { return }
                let what = asked()
                await cx.caches.moderated.ask(viewerDid: cx.store.did, did: what.did, uris: what.uris, moderator: cx.staff)
            }
        }
        return state
    }
}

public extension SocialContext {
    /// The viewer's own queue, when the app holds one for them: a moderator's
    /// (`AuthSession.moderator`). Nil for everyone else.
    var staff: ModeratorStore? {
        let held = caches.moderator
        return held.holds(store.did) ? held : nil
    }

    /// What stands, as this moderator's queue has it; nothing for anyone else.
    var staffIndex: StandingIndex { staff?.index ?? .empty }
}

/// `useTakenDown`: which of a list of other people's records, read from their
/// hosts, a moderator took down (the challenges you joined, on Home, Friends
/// and Groups). What it can't say about is not in `down`, so the list keeps it.
@MainActor @Observable public final class TakenDownList {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let uris: @MainActor () -> [String]
    @ObservationIgnored private let watch = SocialWatch()

    public init(_ cx: SocialContext, uris: @escaping @MainActor () -> [String]) {
        self.cx = cx
        self.uris = uris
    }

    private struct Ask: Equatable {
        var viewer: String?, uris: [String], known: Bool, online: Bool
    }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            let viewer = cx.store.did, listed = ModeratedReads.listed(viewerDid: viewer, uris: uris())
            let known = cx.caches.moderated.knowsList(viewerDid: viewer, uris: listed, moderator: cx.staff)
            return Ask(viewer: viewer, uris: listed, known: known, online: cx.sync.online)
        }) { [weak self] ask in
            guard let self, let ask, !ask.known, !ask.uris.isEmpty else { return }
            Task { [reads = cx.caches.moderated, staff = cx.staff] in await reads.askList(viewerDid: ask.viewer, uris: ask.uris, moderator: staff) }
        }
    }

    public func stop() { watch.stop() }

    @ObservationIgnored private var isKicked = false

    /// The addresses taken down, of those the list holds now.
    public var down: Set<String> {
        let reads = cx.caches.moderated, viewer = cx.store.did, listed = uris()
        // An answer that aged out since the list opened: asked again, once.
        if watch.isRunning, cx.sync.online, !isKicked, !reads.knowsList(viewerDid: viewer, uris: listed, moderator: cx.staff),
           !reads.listWaits(viewerDid: viewer, uris: listed) {
            isKicked = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                isKicked = false
                guard watch.isRunning else { return }
                await cx.caches.moderated.askList(viewerDid: cx.store.did, uris: uris(), moderator: cx.staff)
            }
        }
        return reads.takenDown(viewerDid: viewer, uris: listed, moderator: cx.staff)
    }
}
