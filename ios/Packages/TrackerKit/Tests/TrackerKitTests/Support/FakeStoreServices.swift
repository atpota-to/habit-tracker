// The store's network under a test's hand (docs/ios/port/00-conventions.md
// §4.6; 02-store.md §5.18): TrackerKit's `PreviewStoreServices` answers, and
// a test says which calls fail and which wait. A helper, not a suite.
//
//     let host = FakeStoreServices(clock: clock)
//     host.fail { $0.kind == .put ? XRPCError(status: 503, code: nil, message: "down") : nil }
//     let entries = host.hold { $0.reads(.entry) }     // the next one waits…
//     entries.open()                                    // …until this

import Foundation
import Synchronization
@testable import TrackerKit

final class FakeStoreServices: StoreServices {
    enum Kind: Sendable { case read, put, delete }

    struct Call: Sendable, Hashable {
        var kind: Kind
        var did: String
        var collection: String
        var rkey: String?
        var space: String?
        var record: JSONObject?
        /// The version a put says it replaces.
        var swap: SwapRecord?

        func reads(_ c: TrackerCollection) -> Bool { kind == .read && collection == c.nsid }
        func puts(_ c: TrackerCollection) -> Bool { kind == .put && collection == c.nsid }
        var writes: Bool { kind != .read }
    }

    typealias Rule = @Sendable (Call) -> (any Error)?

    /// A call that waits for its answer.
    final class Gate: Sendable {
        private struct State {
            var answer: Result<Void, any Error>?
            var waiting: [CheckedContinuation<Result<Void, any Error>, Never>] = []
        }

        private let state = Mutex(State())

        /// A call reached it, and waits.
        var isWaiting: Bool { state.withLock { !$0.waiting.isEmpty } }

        /// Answers the call: from the host, or with `error`.
        func open(_ error: (any Error)? = nil) {
            let answer: Result<Void, any Error> = error.map { .failure($0) } ?? .success(())
            let waiting = state.withLock { state in
                state.answer = answer
                defer { state.waiting = [] }
                return state.waiting
            }
            for call in waiting { call.resume(returning: answer) }
        }

        /// For a call's side: waits until the gate opens.
        func wait() async throws {
            let answer = await withCheckedContinuation { call in
                let answer = state.withLock { state in
                    if state.answer == nil { state.waiting.append(call) }
                    return state.answer
                }
                if let answer { call.resume(returning: answer) }
            }
            try answer.get()
        }
    }

    private struct Script {
        var calls: [Call] = []
        var landed: [Call] = []
        var posts: [ComposedPost] = []
        var rule: Rule = { _ in nil }
        var lost: Rule = { _ in nil }
        var limit: @Sendable (Call) -> RateLimit? = { _ in nil }
        var holds: [(matches: @Sendable (Call) -> Bool, gate: Gate)] = []
        var stands: (@Sendable () async -> Bool)?
    }

    let host: PreviewStoreServices
    private let script = Mutex(Script())
    private let here = Here()

    private final class Here: Sendable {
        let dids = Mutex<Set<String>?>(nil)

        func answer(_ asked: [String]) -> [String]? { dids.withLock { $0?.intersection(asked).sorted() } }
    }

    init(clock: any StoreClock, handles: [String: String] = [:]) {
        host = PreviewStoreServices(clock: clock, handles: handles) { [here] in here.answer($0) }
    }

    // MARK: What a test says

    /// What each call is answered with from now on: nil lets the host answer.
    func fail(_ rule: @escaping Rule) {
        script.withLock { $0.rule = rule }
    }

    /// Every call answers again.
    func answer() {
        fail { _ in nil }
    }

    /// What a write is answered with once the host has taken it: it landed,
    /// and an error says it didn't.
    func loseAnswers(_ rule: @escaping Rule) {
        script.withLock { $0.lost = rule }
    }

    /// Where the host says the account's limit stands after a put it took.
    func sayLimit(_ limit: @escaping @Sendable (Call) -> RateLimit?) {
        script.withLock { $0.limit = limit }
    }

    /// Loads read the host itself from now on, and ask this whether the
    /// session still stands.
    func sayStands(_ stands: (@Sendable () async -> Bool)?) {
        script.withLock { $0.stands = stands }
    }

    /// Who the AppView says uses this app; nil: it can't say.
    func sayHere(_ dids: Set<String>?) {
        here.dids.withLock { $0 = dids }
    }

    /// The next call that matches waits until its gate opens.
    func hold(_ matches: @escaping @Sendable (Call) -> Bool) -> Gate {
        let gate = Gate()
        script.withLock { $0.holds.append((matches, gate)) }
        return gate
    }

    /// Every call so far, in the order made, those that failed too.
    var calls: [Call] { script.withLock { $0.calls } }
    var writes: [Call] { calls.filter(\.writes) }
    /// The writes the host took, in order.
    var landed: [Call] { script.withLock { $0.landed } }
    /// Every post asked for, in order, those that failed too.
    var posts: [ComposedPost] { script.withLock { $0.posts } }

    func forgetCalls() {
        script.withLock { $0.calls = []; $0.landed = [] }
    }

    private func ask(_ call: Call) async throws {
        let gate = script.withLock { script -> Gate? in
            script.calls.append(call)
            return script.holds.firstIndex { $0.matches(call) }.map { script.holds.remove(at: $0).gate }
        }
        if let gate { return try await gate.wait() }
        if let error = script.withLock({ $0.rule })(call) { throw error }
    }

    /// A write: asked, taken by the host, and its answer perhaps lost.
    @discardableResult
    private func write(_ call: Call, _ take: () async throws -> Void) async throws -> RateLimit? {
        try await ask(call)
        try await take()
        script.withLock { $0.landed.append(call) }
        if let error = script.withLock({ $0.lost })(call) { throw error }
        return script.withLock { $0.limit }(call)
    }

    private func read(_ did: String, _ collection: String, _ rkey: String? = nil, space: String? = nil) async throws {
        try await ask(Call(kind: .read, did: did, collection: collection, rkey: rkey, space: space))
    }

    // MARK: StoreServices

    func forOneLoad(of did: String) async -> OneLoad { OneLoad(services: self, stands: script.withLock { $0.stands }) }

    func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await read(did, substrate.collection.nsid)
        return try await host.loadTrackers(did: did, substrate: substrate)
    }

    func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        try await read(did, TrackerCollection.entry.nsid)
        return try await host.loadEntriesByTracker(did: did)
    }

    func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        try await read(did, collection.nsid)
        return try await host.loadOwnCollection(did: did, collection: collection)
    }

    func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        try await read(did, collection.nsid, "self")
        return try await host.loadSingleton(did: did, collection: collection)
    }

    func loadBskyProfileRecord(did: String) async throws -> JSONObject? {
        try await read(did, "app.bsky.actor.profile", "self")
        return try await host.loadBskyProfileRecord(did: did)
    }

    func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try await read(did, collection, rkey)
        return try await host.getRecord(did: did, collection: collection, rkey: rkey)
    }

    func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit? {
        try await write(Call(kind: .put, did: did, collection: collection, rkey: rkey, record: record, swap: swap)) {
            try await host.putRecord(did: did, collection: collection, rkey: rkey, record: record, swap: swap)
        }
    }

    func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try await write(Call(kind: .delete, did: did, collection: collection, rkey: rkey)) {
            try await host.deleteRecord(did: did, collection: collection, rkey: rkey)
        }
    }

    func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try await read(did, collection, rkey, space: space)
        return try await host.spaceGetRecord(space: space, did: did, collection: collection, rkey: rkey)
    }

    func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit? {
        try await write(Call(kind: .put, did: did, collection: collection, rkey: rkey, space: space, record: record)) {
            try await host.spacePutRecord(space: space, did: did, collection: collection, rkey: rkey, record: record)
        }
    }

    func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await write(Call(kind: .delete, did: did, collection: collection, rkey: rkey, space: space)) {
            try await host.spaceDeleteRecord(space: space, did: did, collection: collection, rkey: rkey)
        }
    }

    func listForeignRecords(did: String, collection: String, maxPages: Int) async throws
        -> (records: [JSONValue], capped: Bool) {
        try await read(did, collection)
        return try await host.listForeignRecords(did: did, collection: collection, maxPages: maxPages)
    }

    func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        try await read(did, connection.collection ?? "")
        return try await host.previewConnection(did: did, connection: connection, scale: scale)
    }

    func listRepoCollections(did: String) async -> [String]? {
        guard (try? await read(did, "")) != nil else { return nil }
        return await host.listRepoCollections(did: did)
    }

    func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        guard (try? await read(did, collection)) != nil else { return SampleFields() }
        return await host.fetchSampleFields(did: did, collection: collection)
    }

    /// Asked as one read of the space (its collection is `""`): a failure
    /// fails every collection in it, and a rule for one collection's reads in
    /// a space fails that one.
    func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        var bundle = await host.loadSpaceBundle(did: did, space: space)
        let all = Substrate.order.map(\.collection)
            + [.entry, .folder, .challenge, .challengeParticipant, .entryPart, .folderPart]
        guard (try? await read(did, "", space: space)) != nil else {
            return SpaceBundle(space: space, failed: all.map(\.nsid))
        }
        let rule = script.withLock { $0.rule }
        bundle.failed = all.map(\.nsid).filter {
            rule(Call(kind: .read, did: did, collection: $0, space: space)) != nil
        }
        bundle.trackers.removeAll { bundle.failed.contains($0.collection) }
        if bundle.failed.contains(TrackerCollection.entry.nsid) { bundle.entriesByTracker = [:] }
        if bundle.failed.contains(TrackerCollection.folder.nsid) { bundle.folders = [] }
        if bundle.failed.contains(TrackerCollection.challenge.nsid) { bundle.challenges = [] }
        if bundle.failed.contains(TrackerCollection.challengeParticipant.nsid) { bundle.participations = [] }
        if bundle.failed.contains(TrackerCollection.entryPart.nsid) { bundle.parts = [] }
        if bundle.failed.contains(TrackerCollection.folderPart.nsid) { bundle.folderParts = [] }
        return bundle
    }

    func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        let words = script.withLock { script in
            script.posts.append(post)
            return JSONValue.string(post.message)
        }
        try await ask(Call(kind: .put, did: did, collection: PostService.collection, record: ["text": words]))
        return try await host.sendComposedPost(did: did, post: post)
    }

    func readBskyList(did: String, kind: BskyGraph.Kind) async throws -> [String] {
        try await read(did, kind.nsid)
        return try await host.readBskyList(did: did, kind: kind)
    }

    /// Asked as a read of whom it asks about.
    func accountsHere(_ dids: [String]) async -> [String]? {
        guard (try? await read(dids.joined(separator: " "), Self.accountsHere)) != nil else { return nil }
        return await host.accountsHere(dids)
    }

    static let accountsHere = "trackerapp_accounts_here"

    func resolveHandleToDid(_ handle: String) async throws -> String? {
        try await read(handle, "")
        return try await host.resolveHandleToDid(handle)
    }
}
