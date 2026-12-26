// The notes under a challenge (docs/ios/port/13-screens-social-you.md §7.12;
// `src/hooks/useChallengeNotes.js`): a note is a `…comment` with the challenge
// as its subject. A public challenge's are everyone's off the AppView with your
// own off your repo, so yours show on any device today; a group's are read
// across its members.

import Foundation
import Observation

@MainActor @Observable public final class ChallengeNotesModel {
    public let uri: String

    /// Pages of your own comments looked through, a hundred each.
    nonisolated static let ownPages = 3

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held = Held()
    private var tries = 0

    private struct Held {
        /// Whose read it is; nil before the first.
        var did: String??
        var notes: [ChallengeNoteInput] = []
        var loading = true, partial = false, failed = false
    }

    private struct Answer: Sendable {
        var notes: [ChallengeNoteInput]?
        var partial = false, failed = false
    }

    public init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
    }

    private var isRead: Bool { held.did.map { $0 == cx.store.did } ?? false }

    /// Oldest first, yours among them from the moment you post.
    public var notes: [ChallengeNote] {
        let did = cx.store.did, blocked = Set(cx.store.blockedDids)
        // Someone you block from here goes at once, before any read again.
        let read = isRead ? held.notes.filter { $0.did == did || !blocked.contains($0.did ?? "") } : []
        let kept = cx.caches.challengeNotesKept.notes(did: did, uri: uri)
            .map { ChallengeNoteInput(uri: $0.uri, did: $0.did, text: $0.text, createdAt: $0.createdAt) }
        return GroupsNotes.mergeNotes(read: read, kept: kept, myDid: did)
    }

    /// Until this challenge's first read answers.
    public var isLoading: Bool { !isRead || held.loading && !held.failed }
    /// A member's host didn't answer, so one may be missing.
    public var isPartial: Bool { isRead && held.partial }
    /// The read didn't come back, which isn't nobody having left a note.
    public var hasFailed: Bool { isRead && held.failed }
    /// Try again is reading; what it showed stays.
    public var isRetrying: Bool { isRead && held.failed && held.loading }

    private struct Ask: Equatable { var did: String?, tries: Int }

    public func start() {
        guard !watch.isRunning, !uri.isEmpty else { return }
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, tries: $0.tries) } }) { [weak self] ask in
            if let ask { self?.read(as: ask.did) }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if let self, hasFailed, !held.loading { retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    public func retry() { tries += 1 }

    private func read(as did: String?) {
        // Reading again keeps the notes it showed until it lands.
        if isRead { held.loading = true } else { held = Held(did: .some(did)) }
        let own = cx.store.ownBlockRead(), blocked = Set(own.blockedDids)
        let space = SpaceURI.spaceOf(uri)
        reads.run(cx, { [cx, uri] in
            if let space {
                // A group is only its members' to read, once signed in.
                guard did != nil else { return Answer(notes: []) }
                return await Self.group(uri, in: space, cx.services.spaces.of(did))
            }
            let failure = HeardError()
            async let theirs = cx.services.feed.loadEngagement(subjectUri: uri, viewerDid: did, blockedDids: own.blockedDids,
                                                               localOutgoing: own.localOutgoing, onError: failure.note)
            async let mine = Self.own(uri, did: did, cx.services)
            let (counts, yours) = (await theirs, await mine)
            let notes = counts.comments.map { ChallengeNoteInput(uri: $0.uri, did: $0.did, text: $0.text, createdAt: $0.createdAt) }
            return Answer(notes: notes + (yours ?? []), failed: failure.failed || yours == nil)
        }) { [weak self] answer in
            self?.land(answer, as: did, blocked: blocked)
        }
    }

    private func land(_ answer: Answer, as did: String?, blocked: Set<String>) {
        held.loading = false
        held.partial = answer.partial
        held.failed = answer.failed
        guard let notes = answer.notes else { return }
        held.notes = notes.filter { $0.did == did || !blocked.contains($0.did ?? "") }
        // One this device kept that the read returns needs keeping no longer.
        let known = Set(held.notes.compactMap(\.uri))
        let kept = cx.caches.challengeNotesKept.notes(did: did, uri: uri)
        let left = kept.filter { $0.uri.map { !known.contains($0) } ?? true }
        if left != kept { cx.caches.challengeNotesKept.set(left, did: did, uri: uri) }
    }

    /// `readGroup`; nil notes when the read failed.
    private static func group(_ uri: String, in space: String, _ spaces: SpaceService) async -> Answer {
        let collection = TrackerCollection.comment.nsid
        guard let read = try? await spaces.readAcrossMembers(space: space, collections: [collection]) else { return Answer(failed: true) }
        let notes = read.records.compactMap { row -> ChallengeNoteInput? in
            guard row.collection == collection, let value = row.value?.objectValue, value["subject"]?.stringValue == uri else { return nil }
            let did = row.did.isEmpty ? Permalinks.splitAtUri(row.uri)?.did : row.did
            return ChallengeNoteInput(uri: row.uri, did: did, text: value["text"]?.stringValue, createdAt: value["createdAt"]?.stringValue)
        }
        return Answer(notes: notes, partial: read.partial)
    }

    /// `readOwn`: yours off your own repo; nil when it couldn't be read.
    private static func own(_ uri: String, did: String?, _ services: SocialServices) async -> [ChallengeNoteInput]? {
        guard let did else { return [] }
        let agent = services.agent(did)
        var notes: [ChallengeNoteInput] = [], cursor: String?
        for _ in 0 ..< ownPages {
            guard let page = try? await agent.listRecords(repo: did, collection: TrackerCollection.comment.nsid, limit: 100, cursor: cursor) else {
                return nil
            }
            notes += page.records.compactMap { row in
                guard row.value["subject"]?.stringValue == uri else { return nil }
                let value = row.value
                return ChallengeNoteInput(uri: row.uri, did: did, text: value["text"]?.stringValue, createdAt: value["createdAt"]?.stringValue)
            }
            cursor = page.cursor
            if cursor?.isEmpty != false { break }
        }
        return notes
    }

    /// Posts a note, which rides the outbox and shows at once; in a group it is
    /// written there.
    ///
    /// - Returns: false when nothing was posted.
    @discardableResult public func post(_ raw: String) -> Bool {
        let text = JSText.trim(raw)
        guard !text.isEmpty, !uri.isEmpty, let did = cx.store.did else { return false }
        let clipped = String(String.UnicodeScalarView(text.unicodeScalars.prefix(GroupsNotes.noteMax)))
        guard let posted = cx.store.postComment(subjectUri: uri, subjectDid: Permalinks.splitAtUri(uri)?.did,
                                                subjectCollection: TrackerCollection.challenge.nsid, text: clipped) else { return false }
        let note = KeptNote(uri: posted.uri, did: did, text: Analytics.truthyString(posted.value["text"]) ?? text,
                            createdAt: Analytics.truthyString(posted.value["createdAt"]) ?? ISOTime.string(cx.clock.now()))
        let kept = cx.caches.challengeNotesKept
        kept.set(kept.notes(did: did, uri: uri) + [note], did: did, uri: uri)
        return true
    }
}
