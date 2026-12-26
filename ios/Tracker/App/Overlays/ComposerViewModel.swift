// The Bluesky composer's work (docs/ios/port/11-screens-home-checkin.md §2.9;
// `src/hooks/useBskyCompose.js`): it looks up the handles of the people
// mentioned, posts, copies the link and says what came of each. What the draft
// holds, may do and says is TrackerKit's `ComposerState`.

import Foundation
import Observation
import TrackerKit
import UIKit

@MainActor @Observable final class ComposerViewModel {
    /// What it does outside the app's own stores.
    struct Work {
        /// `PostService.sendComposedPost`, as the account.
        var post: (_ did: String, _ post: ComposedPost) async throws -> PostResult
        /// The handle to show for a DID, or nil.
        var handle: (_ did: String) async -> String?
        /// Puts the link on the pasteboard. Whether it did.
        var copy: (_ link: String) -> Bool = { link in
            guard let url = URL(string: link) else { return false }
            UIPasteboard.general.url = url
            return true
        }
        /// Opens the post on Bluesky.
        var open: (_ url: URL) -> Void

        static func live(_ services: AppServices, open: @escaping (URL) -> Void) -> Work {
            Work(post: { try await services.posts(of: $0).sendComposedPost(did: $0, post: $1) },
                 handle: { await services.identity.resolveDidToHandle($0) }, open: open)
        }
    }

    private(set) var state: ComposerState
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let work: Work
    @ObservationIgnored private let close: () -> Void
    /// The account it opened as.
    @ObservationIgnored private let did: String?
    @ObservationIgnored private var isOver = false

    init(
        _ payload: SharePayload, store: TrackerStore, auth: AuthSession, sync: SyncStatus, toasts: ToastCenter, work: Work,
        close: @escaping () -> Void
    ) {
        state = ComposerState(payload)
        self.store = store
        self.auth = auth
        self.sync = sync
        self.toasts = toasts
        self.work = work
        self.close = close
        did = auth.session?.did
    }

    /// The tracker the post is about, the network and the account, as they are.
    var reading: ComposerState.Reading {
        // An auto-share's tracker, or a settings preview's `subject`.
        let about = [state.payload.trackerUri, state.payload.subject].lazy.compactMap { $0 }.first { !$0.isEmpty }
        return ComposerState.Reading(
            tracker: about.flatMap { uri in store.trackers.first { $0.uri == uri } },
            online: sync.online, signedIn: auth.session != nil && !auth.needsSignIn)
    }

    var message: String {
        get { state.message }
        set { state.message = newValue }
    }

    /// Another payload in the same sheet.
    func open(_ payload: SharePayload) { state.open(payload) }

    /// Looks up everyone given by DID alone, all at once.
    func findHandles() async {
        await withTaskGroup { group in
            for did in state.finding {
                group.addTask { await self.find(did) }
            }
        }
    }

    private func find(_ did: String) async {
        let handle = await work.handle(did)
        guard !Task.isCancelled else { return }
        state.found(did, handle: handle)
    }

    /// → what takes focus, the chip's button having gone with it.
    func remove(_ did: String) -> ComposerState.Focus { state.remove(did) }

    /// `copyLink`: "Challenge link copied".
    func copyLink() {
        guard !state.payload.link.isEmpty else { return }
        if work.copy(state.payload.link) {
            toasts.push(ShareCompose.copiedWords(state.payload), .success, ttl: .seconds(2))
        } else {
            toasts.push(ComposerState.copyFailedWords, .error)
        }
    }

    /// Post. It does nothing while the draft waits. Posted, the sheet closes
    /// and a toast says so; not posted, the draft stays and says why.
    /// → whether it went.
    @discardableResult
    func post() async -> Bool {
        guard let did, let post = state.post(reading) else { return false }
        do {
            let result = try await work.post(did, post)
            let handle = auth.session?.handle
            let posted = state.posted(result.uri, handle: handle)
            // Another account came in meanwhile: this one's news isn't theirs.
            guard store.did == did else { return true }
            if let tracker = posted.markShared { store.markTrackerShared(tracker) }
            let view = posted.url.flatMap { URL(string: $0) }.map { [work] url in
                ToastAction(label: "View") { work.open(url) }
            }
            toasts.push(ComposerState.sharedWords, .success, ttl: .seconds(ComposerState.sharedSeconds), action: view)
            isOver = true
            close()
            return true
        } catch {
            state.failed()
            return false
        }
    }

    /// The button beside Post, the ×, a swipe down and Esc: one answer, given
    /// once. Never while a post is on its way.
    func dismiss() {
        guard !state.isPosting, !isOver else { return }
        isOver = true
        if let skipped = state.close(reading) {
            let store = store, toasts = toasts
            toasts.push(skipped.words, ttl: .seconds(ComposerState.notNowSeconds), action: ToastAction(label: "Turn off") {
                guard let tracker = store.trackers.first(where: { $0.uri == skipped.trackerUri }) else { return }
                var share = tracker.tracker.share ?? ShareConfig(raw: [:])
                share.enabled = false
                store.saveShareConfig(tracker, share)
                toasts.push(skipped.turnedOff)
            })
        }
        close()
    }
}
