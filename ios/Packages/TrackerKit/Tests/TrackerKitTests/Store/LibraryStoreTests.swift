// The library store (docs/ios/port/14-books-and-films.md §5.4, every row;
// `src/state/libraryStore.js`): a read held until the test answers it, so who
// lands first is the test's to say. 02 §5.37's rows, where a sign-out and a
// switch reset it, are `StoreSignOutTests`'.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct LibraryStoreTests {
    typealias Records = [String: [LibraryRecord]]

    static let film = Library.films.collections
    static let net = XRPCError(status: nil, code: nil, message: "net")
    static let boom = XRPCError(status: nil, code: "X", message: "boom")
    static let op = LibraryOp(op: .delete, collection: Library.bookhiveBook, rkey: "x")
    nonisolated static let readAt = Date(timeIntervalSince1970: 1_792_351_200)

    nonisolated static func book(_ rkey: String) -> LibraryRecord {
        LibraryRecord(uri: "at://did:plc:a/buzz.bookhive.book/\(rkey)", cid: "c",
                      value: ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-01T12:00:00Z"])
    }
    static let a = book("a"), b = book("b"), old = book("old")

    static func tracker(_ library: String, _ rkey: String, _ more: JSONObject = [:], space: String? = nil) -> TrackerRef {
        var t = LibraryTests.tracker(library, more)
        t.uri = "at://did:plc:a/app.ethogram.number/\(rkey)"
        t.rkey = rkey
        t.space = space
        return t
    }

    /// The account, the network and the reads, all the test's.
    @MainActor final class Rig {
        struct Count: Equatable {
            var rkey: String, records: [JSONValue], capped: Bool
            var before: [JSONValue]?
            var began: Date? = LibraryStoreTests.readAt
        }

        var did: String? = "did:plc:a"
        var online = true
        var trackers = [
            LibraryStoreTests.tracker("books", "b1"),
            LibraryStoreTests.tracker("books", "b2", ["archivedAt": "2026-11-01T00:00:00Z"]),
            LibraryStoreTests.tracker("books", "b3", space: "at:space/did:plc:a/app.ethogram.personal/self"),
            LibraryStoreTests.tracker("films", "f1"),
        ]
        /// What a count does before it returns.
        var counting: @MainActor () -> Void = {}
        /// What a plan comes to.
        var outcome = LibraryRunResult.ok(written: [])
        /// What happens while a plan runs.
        var running: @MainActor () -> Void = {}
        private(set) var counts: [Count] = []
        private(set) var ran: [[LibraryOp]] = []
        /// The collections each read asked for, in the order they began.
        private(set) var listed: [[String]] = []
        private var held: [Int: CheckedContinuation<[String: LibraryList], any Error>] = [:]
        private(set) var store: LibraryStore!

        init() {
            store = LibraryStore(environment: LibraryStoreEnvironment(
                account: { [weak self] in
                    self?.did.map { LibraryAccount(did: $0, agent: ScriptedRepoAgent { _ in .null }) }
                },
                online: { [weak self] in self?.online ?? false },
                list: { [weak self] _, collections in try await self?.list(collections) ?? [:] },
                run: { [weak self] _, ops in
                    await self?.run(ops) ?? .ok(written: [])
                },
                trackers: { [weak self] in self?.trackers ?? [] },
                count: { [weak self] tracker, count in
                    self?.counts.append(Count(rkey: tracker.rkey, records: count.records, capped: count.capped, before: count.before,
                                              began: count.began))
                    self?.counting()
                },
                now: { LibraryStoreTests.readAt }))
        }

        private func run(_ ops: [LibraryOp]) -> LibraryRunResult {
            ran.append(ops)
            running()
            return outcome
        }

        private func list(_ collections: [String]) async throws -> [String: LibraryList] {
            let n = listed.count
            listed.append(collections)
            return try await withCheckedThrowingContinuation { held[n] = $0 }
        }

        /// Lets everything that can run do so.
        func settle() async {
            for _ in 0 ..< 100 { await Task.yield() }
        }

        /// Answers the nth read, and lets what follows happen.
        func answer(_ n: Int, _ result: Result<Records, any Error>, capped: Bool = false) async {
            held.removeValue(forKey: n)?.resume(with: result.map { $0.mapValues { LibraryList(records: $0, capped: capped) } })
            await settle()
        }

        /// Begins a load and leaves it running.
        func begin(_ id: LibraryID = .books, force: Bool = false) async -> Task<LibraryEntry?, Never> {
            let load = Task { await store.load(id, force: force) }
            await settle()
            return load
        }

        /// A whole load, its one read answered with `result`.
        @discardableResult
        func load(_ id: LibraryID = .books, force: Bool = false, landing result: Result<Records, any Error>, capped: Bool = false) async -> LibraryEntry? {
            let load = await begin(id, force: force)
            await answer(listed.count - 1, result, capped: capped)
            return await load.value
        }
    }

    private static func shelf(_ records: LibraryRecord...) -> Result<Records, any Error> {
        .success([Library.bookhiveBook: records])
    }

    /// The Books read and counted: where most rows begin.
    private static func read() async -> Rig {
        let rig = Rig()
        await rig.load(landing: shelf(a, b))
        return rig
    }

    @Test func aRead() async {                                                                                  // 1
        let rig = Rig()
        #expect(rig.store.entry(.books) == .empty)
        let load = await rig.begin()
        #expect(rig.listed == [["buzz.bookhive.book"]])
        #expect(rig.store.entry(.books) == LibraryEntry(status: .loading, refreshing: true))
        await rig.answer(0, Self.shelf(Self.a, Self.b))
        let ready = LibraryEntry(status: .ready, records: ["buzz.bookhive.book": [Self.a, Self.b]], loadedAt: Self.readAt, refreshing: false)
        #expect(await load.value == ready)
        #expect(rig.store.entries == ["did:plc:a::books": ready])
        #expect(ready.records(Library.bookhiveBook) == [Self.a, Self.b] && ready.records("x") == nil)
        #expect(LibraryEntry.empty.records(Library.bookhiveBook) == nil)
    }

    @Test func whatIsCounted() async {                                                                          // 2, 3
        let rig = await Self.read()
        func row(_ rkey: String) -> JSONValue {
            ["uri": .string("at://did:plc:a/buzz.bookhive.book/\(rkey)"), "cid": "c",
             "value": ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-01T12:00:00Z"]]
        }
        #expect(rig.counts == [Rig.Count(rkey: "b1", records: [row("a"), row("b")], capped: false)])
        // Films are counted by the diary, whichever collection stopped short.
        let log = LibraryTests.rec(Library.Popfeed.log, "l", [:])
        let load = await rig.begin(.films)
        await rig.answer(1, .success([Library.Popfeed.log: [log], Library.Popfeed.list: [LibraryTests.watchlist]]), capped: true)
        #expect(rig.counts.last == Rig.Count(rkey: "f1", records: [log.json], capped: true))
        #expect(await load.value?.records == [Library.Popfeed.log: [log], Library.Popfeed.review: [], Library.Popfeed.listItem: [],
                                              Library.Popfeed.list: [LibraryTests.watchlist]])
    }

    @Test func readAgain() async {                                                                              // 4, 5, 6
        let rig = await Self.read()
        let ready = rig.store.entry(.books)
        #expect(await rig.store.load(.books) == ready && rig.listed.count == 1)
        await rig.load(force: true, landing: Self.shelf(Self.a), capped: true)
        #expect(rig.store.entry(.books).status == .ready && rig.store.entry(.books).capped)
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [Self.a]])
        // A refresh that failed keeps what was read.
        let again = await rig.begin(force: true)
        #expect(rig.store.entry(.books).status == .ready && rig.store.entry(.books).refreshing == true)
        await rig.answer(2, .failure(Self.boom))
        #expect(await again.value == LibraryEntry(status: .ready, records: [Library.bookhiveBook: [Self.a]], capped: true, error: Self.boom,
                                                  loadedAt: Self.readAt, refreshing: false))
        #expect(rig.counts.count == 2)
        rig.online = false                                                                                      // 9
        let offline = await rig.store.load(.books, force: true)
        #expect(offline?.status == .ready && offline?.error == Self.boom && rig.listed.count == 3)
    }

    /// A failed read is never none.
    @Test func aReadThatFails() async {                                                                         // 7, 8, 10
        let rig = Rig()
        #expect(await rig.load(.films, landing: .failure(Self.net)) == LibraryEntry(status: .error, error: Self.net, refreshing: false))
        #expect(rig.listed == [["social.popfeed.feed.log", "social.popfeed.feed.review", "social.popfeed.feed.listItem",
                                "social.popfeed.feed.list"]])
        rig.online = false
        #expect(await rig.store.load(.films) == LibraryEntry(status: .offline, error: Self.net, refreshing: false))
        #expect(rig.listed.count == 1)
        // The network went while it was read.
        rig.online = true
        let load = await rig.begin(.films)
        #expect(rig.store.entry(.films) == LibraryEntry(status: .loading, refreshing: true))
        rig.online = false
        await rig.answer(1, .failure(URLError(.notConnectedToInternet)))
        let entry = await load.value
        #expect(entry?.status == .offline && entry?.error?.code == nil && entry?.error != nil)
        #expect(rig.counts.isEmpty)
    }

    @Test func signedOut() async {                                                                              // 11
        let rig = await Self.read()
        rig.did = nil
        let failure = LibraryRunFailure(error: XRPCError(status: nil, code: "OAUTH_SESSION_MISSING", message: "Signed out"), done: 0)
        #expect(await rig.store.save(.books, as: "did:plc:a", ops: [Self.op]) == .failed(failure))
        #expect(await rig.store.load(.books) == nil)
        #expect(rig.store.entry(.books) == .empty)
        #expect(rig.ran.isEmpty && rig.listed.count == 1)
        rig.did = "did:plc:b"
        #expect(rig.store.entry(.books) == .empty)
    }

    @Test func aSave() async {                                                                                  // 12
        let rig = await Self.read()
        #expect(await rig.store.save(.books, as: "did:plc:a", ops: []) == .ok(written: []))
        #expect(rig.ran.isEmpty && rig.listed.count == 1)
        let save = Task { await rig.store.save(.books, as: "did:plc:a", ops: [Self.op]) }
        await rig.settle()
        #expect(rig.ran == [[Self.op]] && rig.listed.count == 2)
        await rig.answer(1, Self.shelf(Self.a))
        #expect(await save.value == .ok(written: []))
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [Self.a]] && rig.counts.count == 2)
    }

    /// What a save wrote is on the shelf and counted whatever the read after it
    /// comes to (`check-library`, "what a save wrote is on the shelf though the
    /// read after it fails").
    @Test func whatASaveWroteStays() async {
        let rig = await Self.read()
        let new = LibraryRecord(uri: Self.book("new").uri, cid: "c1", value: ["title": "Piranesi"])
        func save(_ kind: LibraryOp.Kind, _ record: LibraryRecord, cid: String?, failing: Bool = false) async {
            let op = LibraryOp(op: kind, collection: Library.bookhiveBook, rkey: record.rkey, record: kind == .delete ? nil : record.value)
            let written = [LibraryWritten(op: op, uri: record.uri, cid: cid)]
            rig.outcome = failing ? .failed(LibraryRunFailure(error: Self.boom, done: 1, written: written)) : .ok(written: written)
            let save = Task { await rig.store.save(.books, as: "did:plc:a", ops: [op]) }
            await rig.settle()
            await rig.answer(rig.listed.count - 1, .failure(Self.net))
            _ = await save.value
        }
        await save(.create, new, cid: "c1")
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [new, Self.a, Self.b]])
        #expect(rig.store.entry(.books).status == .ready && rig.store.entry(.books).error == Self.net)
        #expect(rig.counts.last?.records == [new, Self.a, Self.b].map(\.json) && rig.counts.count == 2)
        #expect(rig.counts.last?.before == [Self.a, Self.b].map(\.json) && rig.counts.last?.began == nil, "only what it changed is counted")
        // An edit that landed before a failure stays too.
        let edited = LibraryRecord(uri: Self.a.uri, cid: "c2", value: ["title": "Edited"])
        await save(.put, edited, cid: "c2", failing: true)
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [new, edited, Self.b]])
        await save(.delete, new, cid: nil)
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [edited, Self.b]])
    }

    /// A shelf that was never read isn't said to hold one book.
    @Test func aSaveOntoAShelfNeverRead() async {
        let rig = Rig()
        await rig.load(landing: .failure(Self.net))
        let op = LibraryOp(op: .create, collection: Library.bookhiveBook, rkey: "new", record: [:])
        rig.outcome = .ok(written: [LibraryWritten(op: op, uri: Self.book("new").uri, cid: "c1")])
        let save = Task { await rig.store.save(.books, as: "did:plc:a", ops: [op]) }
        await rig.settle()
        await rig.answer(1, .failure(Self.net))
        _ = await save.value
        #expect(rig.store.entry(.books).records == nil && rig.store.entry(.books).status == .error && rig.counts.isEmpty)
    }

    /// A read begun before a save never lands on top of what it wrote.
    @Test func anOlderReadLandsOnNothingASaveWrote() async {
        let rig = await Self.read()
        let older = await rig.begin(force: true)
        let op = LibraryOp(op: .delete, collection: Library.bookhiveBook, rkey: "a")
        rig.outcome = .ok(written: [LibraryWritten(op: op, uri: Self.a.uri, cid: nil)])
        let save = Task { await rig.store.save(.books, as: "did:plc:a", ops: [op]) }
        await rig.settle()
        await rig.answer(1, Self.shelf(Self.a, Self.b))
        await rig.answer(2, .failure(Self.net))
        _ = await (save.value, older.value)
        #expect(rig.store.entry(.books).records == [Library.bookhiveBook: [Self.b]])
    }

    /// A plan names its account's own records: whoever is signed in by the time
    /// it is ready gets none of it, nor a read of their library for a save that
    /// began as somebody else.
    @Test func aSaveIsItsOwnAccounts() async {
        let rig = await Self.read()
        rig.did = "did:plc:b"
        let failure = LibraryRunFailure(error: XRPCError(status: nil, code: "OAUTH_SESSION_MISSING", message: "Signed out"), done: 0)
        #expect(await rig.store.save(.books, as: "did:plc:a", ops: [Self.op]) == .failed(failure))
        #expect(rig.ran.isEmpty && rig.listed.count == 1)

        rig.did = "did:plc:a"
        rig.running = { rig.did = "did:plc:b" }
        #expect(await rig.store.save(.books, as: "did:plc:a", ops: [Self.op]) == .ok(written: []))
        #expect(rig.ran == [[Self.op]] && rig.listed.count == 1 && rig.store.entry(.books) == .empty)
    }

    /// A read begun before a save could miss it, so the save's own always runs.
    @Test func aForcedReadNeverJoins() async {                                                                  // 13
        for firstFails in [false, true] {
            let rig = Rig()
            let first = await rig.begin(), second = await rig.begin(force: true)
            #expect(rig.listed.count == 2)
            await rig.answer(1, Self.shelf(Self.a))
            let ready = rig.store.entry(.books)
            #expect(ready.status == .ready && ready.records == [Library.bookhiveBook: [Self.a]])
            await rig.answer(0, firstFails ? .failure(Self.net) : Self.shelf(Self.old))
            #expect(await second.value == ready)
            #expect(await first.value == ready)
            #expect(rig.store.entry(.books) == ready && rig.counts.count == 1)
        }
        // Landing first, it still isn't the newest: nothing is ready yet.
        let rig = Rig()
        let first = await rig.begin(), second = await rig.begin(force: true)
        await rig.answer(0, Self.shelf(Self.old))
        #expect(await first.value?.status == .loading)
        #expect(rig.counts.isEmpty)
        let third = await rig.begin()
        #expect(rig.listed.count == 2)
        await rig.answer(1, Self.shelf(Self.a))
        #expect(await second.value?.status == .ready)
        #expect(await third.value == rig.store.entry(.books))
    }

    @Test func oneReadForAllWhoAsk() async {                                                                    // 14
        let rig = Rig()
        let first = await rig.begin(), second = await rig.begin()
        #expect(rig.listed.count == 1)
        await rig.answer(0, Self.shelf(Self.a))
        let ready = rig.store.entry(.books)
        #expect(ready.status == .ready)
        #expect(await first.value == ready)
        #expect(await second.value == ready)
        #expect(rig.counts.count == 1)
    }

    @Test func aReadLandingAfterAReset() async {                                                                // 15
        let rig = Rig()
        let load = await rig.begin()
        rig.store.reset()
        #expect(rig.store.entry(.books) == .empty)
        await rig.answer(0, Self.shelf(Self.old))
        #expect(await load.value == .empty)
        #expect(rig.store.entries.isEmpty && rig.counts.isEmpty)
    }

    @Test func aResetsNextRead() async {                                                                        // 16
        let rig = Rig()
        let first = await rig.begin()
        rig.store.reset()
        let second = await rig.begin()
        #expect(rig.listed.count == 2)
        await rig.answer(0, Self.shelf(Self.old))
        #expect(rig.store.entry(.books) == LibraryEntry(status: .loading, refreshing: true) && rig.counts.isEmpty)
        let third = await rig.begin()
        #expect(rig.listed.count == 2)
        await rig.answer(1, Self.shelf(Self.a, Self.b))
        let ready = rig.store.entry(.books)
        #expect(ready.records == [Library.bookhiveBook: [Self.a, Self.b]])
        #expect(await second.value == ready)
        #expect(await third.value == ready)
        #expect(await first.value?.status == .loading)
        #expect(rig.counts.map(\.records.count) == [2])
    }

    @Test func anotherAccountMeanwhile() async {                                                                // 17
        for answer in [Self.shelf(Self.old), .failure(Self.net)] {
            let rig = Rig()
            let load = await rig.begin()
            rig.did = "did:plc:b"
            await rig.answer(0, answer)
            #expect(await load.value == .empty)
            #expect(rig.store.entries.keys.sorted() == ["did:plc:a::books"])
            #expect(rig.store.entries["did:plc:a::books"]?.records == nil && rig.counts.isEmpty)
        }
    }

    @Test func aResetWhileCounting() async {                                                                    // 18
        let rig = Rig()
        rig.trackers = [Self.tracker("books", "one"), Self.tracker("books", "two")]
        rig.counting = { [weak rig] in rig?.store.reset() }
        #expect(await rig.load(landing: Self.shelf(Self.a)) == .empty)
        #expect(rig.counts.map(\.rkey) == ["one"])
        rig.counting = {}
        await rig.load(landing: Self.shelf(Self.a))
        #expect(rig.counts.map(\.rkey) == ["one", "one", "two"])
    }

    /// Whoever asked first giving up doesn't stop the read others wait for.
    @Test func aCallerThatWentAway() async {
        let rig = Rig()
        let first = await rig.begin(), second = await rig.begin()
        first.cancel()
        await rig.answer(0, Self.shelf(Self.a))
        #expect(await second.value?.status == .ready)
        #expect(await first.value?.status == .ready)
    }

    /// The app's own environment: read and written as the account, and counted
    /// in the tracker store.
    @Test func live() async throws {
        let me = StoreWorld.me
        let shelf = Mutex(["a", "b"])
        let rig = BFFRig(tokens: [me: "tok"], active: me) { request in
            guard request.path == "/oauth/proxy" else { return try MockTransport.Answer.json(BFFRig.session(me)).get() }
            var data: JSONObject = [:]
            if request.headers["X-XRPC-Method"] == "com.atproto.repo.listRecords" {
                data["records"] = .array(shelf.withLock { $0 }.map { Self.book($0).json })
            } else {
                shelf.withLock { $0.removeAll { $0 == request.bodyJSON?.objectValue?["rkey"]?.stringValue } }
            }
            return try MockTransport.Answer.json(["success": true, "data": .object(data)]).get()
        }
        _ = await rig.client.initialize()
        let world = StoreWorld(now: "2026-12-17T12:00:00.000Z")
        let store = LibraryStore(environment: .live(store: world.store, client: rig.client))
        #expect(await store.load(.books) == nil)
        await world.signInThenOffline()
        var books = Self.tracker("books", "b1")
        books.uri = "at://\(me)/app.ethogram.number/b1"
        world.store.trackers = [books]
        #expect(await store.load(.books)?.status == .offline && rig.net.requests.count == 1)

        world.network.isOnline = true
        let entry = await store.load(.books)
        #expect(entry?.status == .ready && entry?.loadedAt == world.clock.now())
        #expect(entry?.records == [Library.bookhiveBook: [Self.book("a"), Self.book("b")]])
        func counted() -> [Int?] { world.store.entries(for: books.uri).map { $0.value["value"]?.intValue } }
        #expect(counted() == [2])
        #expect(rig.net.requests.last?.bearer == "tok")

        #expect(await store.save(.books, as: me, ops: [LibraryOp(op: .delete, collection: Library.bookhiveBook, rkey: "b", swap: "c")])
            == .ok(written: [LibraryWritten(op: LibraryOp(op: .delete, collection: Library.bookhiveBook, rkey: "b", swap: "c"),
                                            uri: "at://did:plc:me/buzz.bookhive.book/b", cid: nil)]))
        #expect(counted() == [1])
    }
}
