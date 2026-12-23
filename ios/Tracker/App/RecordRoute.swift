// A record's page before its screen has it (docs/ios/port/11-screens-home-checkin.md
// §2.2; `src/hooks/useRecordUri.js`, `useResolvedDid.js`): a link may name the
// account by its handle, which is looked up first, and a handle nobody has is
// said rather than loading for ever. `RecordUriRule` holds what each answer
// means.

import Observation
import SwiftUI
import TrackerKit

/// The record a page is about, or why there is none yet.
struct RecordUriState {
    var uri: String?
    var status: RecordUriFacts.Status
    /// Looks the handle up again, after `.failed`.
    var retry: @MainActor () -> Void
}

/// The handles looked up this session, and the lookups still out, so a page and
/// what it draws ask once between them.
@MainActor final class ActorDirectory {
    private let resolve: @MainActor (String) async throws -> String?
    private var found: [String: String] = [:]
    private var asking: [String: Task<String?, any Error>] = [:]

    init(resolve: @escaping @MainActor (String) async throws -> String?) { self.resolve = resolve }

    /// - Parameter actor: as `RecordUriRule.actor` leaves it.
    func did(of actor: String) -> String? { found[RecordUriRule.cacheKey(actor)] }

    func look(up actor: String) async throws -> String? {
        let key = RecordUriRule.cacheKey(actor)
        if let task = asking[key] { return try await task.value }
        // A task of its own: the page that asked first may go before the others.
        let task = Task { [resolve] in try await resolve(actor) }
        asking[key] = task
        defer { asking[key] = nil }
        let did = try await task.value
        if let did, did.hasPrefix("did:") { found[key] = did }
        return did
    }
}

extension EnvironmentValues {
    /// The app's handles; nil in a drawing with no app round it.
    @Entry var actorDirectory: ActorDirectory?
}

/// Turns an account's name in an address, a DID or a handle, into its DID:
/// again when the connection is back, and when asked.
struct ActorReader<Content: View>: View {
    let actor: String
    @ViewBuilder let content: (ActorLookup, _ retry: @escaping @MainActor () -> Void) -> Content
    @Environment(\.actorDirectory) private var directory
    @Environment(SyncStatus.self) private var sync
    @State private var answer: (question: Question, lookup: ActorLookup)?
    @State private var tries = 0

    private struct Question: Hashable {
        var actor: String
        var online: Bool
        var tries: Int
    }

    var body: some View {
        let question = Question(actor: RecordUriRule.actor(actor), online: sync.online, tries: tries)
        content(lookup(question)) { tries += 1 }
            .task(id: question) { await ask(question) }
    }

    private func start(_ question: Question) -> ActorLookup {
        RecordUriRule.start(actor: question.actor, cachedDid: directory?.did(of: question.actor), online: question.online)
    }

    /// What is known now; an answer to an older question isn't one to this.
    private func lookup(_ question: Question) -> ActorLookup {
        let now = start(question)
        guard now == .resolving, let answer, answer.question == question else { return now }
        return answer.lookup
    }

    private func ask(_ question: Question) async {
        guard start(question) == .resolving, let directory else { return }
        let lookup: ActorLookup
        do {
            lookup = RecordUriRule.answered(try await directory.look(up: question.actor))
        } catch {
            lookup = RecordUriRule.threw(TrackerPage.remoteReadFailure(error), online: sync.online)
        }
        guard !Task.isCancelled else { return }
        answer = (question, lookup)
    }
}

/// Hands a record's screen its URI with the account's DID in it.
struct RecordPage<Content: View>: View {
    /// As the route holds it: the account may be a handle.
    let uri: String
    @ViewBuilder let content: (RecordUriState) -> Content

    var body: some View {
        let parts = Permalinks.splitAtUri(uri)
        ActorReader(actor: parts?.did ?? "") { lookup, retry in
            let facts = Self.facts(parts, lookup: lookup)
            content(RecordUriState(uri: facts.uri, status: facts.status, retry: retry))
                .preference(key: NamesNobody.self, value: facts.status == .missing)
        }
    }

    static func facts(_ parts: SplitURI?, lookup: ActorLookup) -> RecordUriFacts {
        guard let parts else { return RecordUriFacts(uri: nil, status: .missing) }
        // A space's address names its author's DID already.
        let key = parts.space == nil ? URIComponent.encode(parts.rkey) : parts.rkey
        return RecordUriRule.facts(.record(actor: parts.did, nsid: parts.collection, rkey: key, space: parts.space, suffix: nil),
                                   lookup: lookup)
    }
}
