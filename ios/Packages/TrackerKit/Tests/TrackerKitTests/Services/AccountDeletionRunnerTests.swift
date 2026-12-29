// docs/design/account-deletion.md §16: the runner over a host that answers as
// the reference one does. What must never happen, at any request: something
// goes that isn't this account's or isn't this app's; it says done while
// something is left; it goes on after a Stop.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct AccountDeletionRunnerTests {
    private static let alex = DeletionHost.alex, blair = DeletionHost.blair
    private static let ns = DeletionHost.ns
    private static let personal = "at:space/did:plc:alex/app.ethogram.personal/self"
    private static let ownGroup = "at:space/did:plc:alex/app.ethogram.group/3lgroup2222222"
    private static let theirGroup = "at:space/did:plc:blair/app.ethogram.group/3lgroup3333333"
    private static let otherApp = "at:space/did:plc:alex/com.example.notes/self"

    /// Two accounts of the app on one host, each with other apps' records.
    private static func host(entries: Int, spaces: Bool = true) -> DeletionHost {
        var state = DeletionHost.State()
        for did in [alex, blair] {
            state.repos[did] = DeletionHost.account(entries: did == alex ? entries : 3)
            for other in ["app.bsky.feed.post", "app.bsky.graph.follow", "app.ethograms.entry", "app.ethogram"] {
                state.repos[did]?[other] = ["one", "two"]
            }
        }
        if spaces {
            state.spaces = [
                personal: [alex: [ns + "entry": ["p1", "p2"], ns + "number": ["t1"], ns + "entryPart": ["e0"]]],
                ownGroup: [alex: [ns + "folder": ["name"]], blair: [ns + "entry": ["b1"]]],
                theirGroup: [alex: [ns + "challengeParticipant": ["me"], ns + "entry": ["g1", "g2"]], blair: [ns + "entry": ["b2"]]],
                otherApp: [alex: ["com.example.note": ["n1"]]],
            ]
        }
        return DeletionHost(state)
    }

    /// Nothing of another app's, of another account's, was touched or named.
    private func isOthersWhole(_ host: DeletionHost, sourceLocation: SourceLocation = #_sourceLocation) {
        host.read { state in
            for did in [Self.alex, Self.blair] {
                for other in ["app.bsky.feed.post", "app.bsky.graph.follow", "app.ethograms.entry", "app.ethogram"] {
                    #expect(state.repos[did]?[other] == ["one", "two"], "\(did) \(other)", sourceLocation: sourceLocation)
                }
            }
            #expect(state.repos[Self.blair]?[Self.ns + "entry"]?.count == 3, sourceLocation: sourceLocation)
            if !state.spaces.isEmpty {
                #expect(state.spaces[Self.otherApp]?[Self.alex]?["com.example.note"] == ["n1"], sourceLocation: sourceLocation)
                #expect(state.spaces[Self.theirGroup]?[Self.blair]?[Self.ns + "entry"] == ["b2"], sourceLocation: sourceLocation)
            }
            for call in state.calls {
                #expect(call.did == Self.alex, sourceLocation: sourceLocation)
                #expect((call.repo ?? Self.alex) == Self.alex || call.method.contains("deleteSpace"), sourceLocation: sourceLocation)
                #expect(call.rows.allSatisfy { $0.hasPrefix(Self.ns) || call.method.contains("deleteSpace") }, sourceLocation: sourceLocation)
                #expect(call.collection.map { $0.hasPrefix(Self.ns) } ?? true, sourceLocation: sourceLocation)
            }
        }
    }

    private func isAllGone(_ host: DeletionHost, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(host.left() == [], sourceLocation: sourceLocation)
        host.read { state in
            #expect(state.spaces[Self.personal] == nil && state.spaces[Self.ownGroup] == nil, sourceLocation: sourceLocation)
            let added = (state.spaces[Self.theirGroup]?[Self.alex] ?? [:]).values.joined()
            #expect(added.isEmpty, sourceLocation: sourceLocation)
        }
    }

    // MARK: Every size

    @Test(arguments: [0, 1, 200, 201, 30000])
    func everythingGoes(entries: Int) async throws {
        let host = Self.host(entries: entries), rig = DeletionRig(host)
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false), "not done") }
        isAllGone(host)
        isOthersWhole(host)
        #expect(note.left.isNothing)
        #expect(note.handle == "b.example" && note.host == "bsky.social")
        #expect(host.read(\.served) == [Self.alex])
        // Its records, and never a wait nobody asked for.
        #expect(rig.stages.figures.last == entries + 22)
        #expect(rig.waits.seconds.isEmpty)
        // The note is in the flag before anything on the device goes.
        #expect(rig.flags.read(Self.alex).flag?.device == note)
        #expect(rig.flags.read(Self.alex).flag?.deleted == entries + 22)
        let writes = host.calls.filter { $0.method == "com.atproto.repo.applyWrites" }
        #expect(writes.allSatisfy { $0.rows.count <= 200 })
        #expect(writes.count <= entries / 200 + 2)
    }

    /// A page with nothing on it isn't the end of the list while it has a
    /// cursor: a host may page past what is gone already.
    @Test(arguments: [1, 201])
    func anEmptyPageIsNotTheEnd(entries: Int) async {
        let host = Self.host(entries: entries), rig = DeletionRig(host)
        host.edit { $0.startsEmpty = true }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false), "not done") }
        isAllGone(host)
        isOthersWhole(host)
        #expect(note.left.isNothing && rig.stages.figures.last == entries + 22 && rig.waits.seconds.isEmpty)
    }

    /// An account that has nothing in it, and no spaces, is still told so by
    /// the host first.
    @Test func anEmptyAccount() async {
        let host = DeletionHost(), rig = DeletionRig(host)
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        #expect(host.calls.first?.method == "com.atproto.repo.describeRepo")
        #expect(host.calls.last?.method == "account/delete")
    }

    /// §3.1: entries before the trackers they name, the block nearly last,
    /// `preferences` last of all; the spaces after them; the server last.
    @Test func inOrder() async {
        let host = Self.host(entries: 201), rig = DeletionRig(host)
        host.edit { $0.repos[Self.alex]?[Self.ns + "habit"] = ["old"] }
        _ = await rig.runner.run()
        let rows = host.calls.filter { $0.method.hasPrefix("com.atproto.repo.") }.flatMap(\.rows)
        func place(_ name: String) -> Int { rows.firstIndex { $0.hasPrefix(Self.ns + name + "/") } ?? -1 }
        #expect(place("entry") < place("number") && place("checkin") < place("checkins"))
        #expect(place("challenge") < place("habit") && place("habit") < place("block"))
        #expect(rows.last == Self.ns + "preferences/self")
        let kinds = host.calls.map { $0.method.contains("space") ? 1 : $0.method == "account/delete" ? 2 : 0 }
        #expect(kinds == kinds.sorted())
        // Entries first in a group, the groups before the personal space.
        let space = host.calls.filter { $0.method.contains("space") && !$0.rows.isEmpty }
        #expect(space.first?.rows == [Self.ns + "entry/g1"])
        #expect(space.suffix(2).map(\.space) == [Self.ownGroup, Self.personal])
    }

    // MARK: Every request

    private static let failures: [XRPCError] = [
        XRPCError(status: nil, code: nil, message: "The network connection was lost."),
        XRPCError(status: 429, code: "RateLimitExceeded", message: "Rate Limit Exceeded", retryAfter: 40),
        XRPCError(status: 500, code: "InternalServerError", message: "Internal Server Error"),
        XRPCError(status: 400, code: "InvalidRequest", message: "No"),
    ]

    private static func length(_ entries: Int) async -> Int {
        let host = host(entries: entries), rig = DeletionRig(host)
        _ = await rig.runner.run()
        return host.calls.count
    }

    /// Whichever request fails, however it does, the rest is done in the end,
    /// and "nothing is left" is never said while something is. The device knows
    /// nothing of their spaces: a host that refuses the question hasn't said it
    /// has none (`doesntKnowSpaces`).
    @Test(arguments: failures.indices)
    func oneFailureAtEachRequest(kind: Int) async {
        let total = await Self.length(201)
        for n in 1 ... total {
            let host = Self.host(entries: 201), rig = DeletionRig(host)
            host.onCall { i, _ in if i == n { throw Self.failures[kind] } }
            let outcome = await rig.finish()
            guard case .serverDone(let note) = outcome else {
                #expect(Bool(false), "request \(n): \(outcome)")
                continue
            }
            #expect(note.left.isNothing, "request \(n)")
            isAllGone(host)
            isOthersWhole(host)
        }
    }

    /// From some request on nothing answers: it never says done.
    @Test(arguments: failures.indices)
    func neverDoneWithoutAnAnswer(kind: Int) async {
        let total = await Self.length(1)
        for n in 1 ... total {
            let host = Self.host(entries: 1), rig = DeletionRig(host)
            host.onCall { i, _ in if i >= n { throw Self.failures[kind] } }
            // A host that limits for ever is waited for until Stop.
            let waits = Mutex(0)
            rig.waits.onWait { _ in
                if waits.withLock({ $0 += 1; return $0 }) == 40 { Task { await rig.runner.stop() } }
                await Task.yield()
            }
            let outcome = await rig.runner.run()
            if case .serverDone = outcome { #expect(Bool(false), "request \(n)") }
            #expect(host.read(\.served).isEmpty)
            #expect(rig.flags.read(Self.alex).flag?.device == nil)
            isOthersWhole(host)
        }
    }

    /// Whether the nth request is the one of a pair that leaves with the other:
    /// both listings of the spaces go out at once.
    private static func leavesWithTheNext(_ host: DeletionHost, _ n: Int) -> Bool {
        host.calls.count == n + 1 && host.calls[(n - 1)...].allSatisfy { $0.method.hasSuffix("listSpaces") }
    }

    /// Stop, and a switch of account, which stops it first: the request under
    /// way is waited for, and none follows it.
    @Test func stopAtEachRequest() async {
        let total = await Self.length(201)
        for n in 1 ... total {
            let host = Self.host(entries: 201), rig = DeletionRig(host)
            let after = Mutex<Int?>(nil)
            host.onCall { i, _ in
                guard i == n else { return }
                Task {
                    await rig.runner.stop()
                    // What the other account does from here on is its own.
                    after.withLock { $0 = host.calls.count }
                }
                while !(await rig.runner.isStopping) { await Task.yield() }
            }
            let outcome = await rig.runner.run()
            while after.withLock({ $0 }) == nil { await Task.yield() }
            let sent = Self.leavesWithTheNext(host, n) ? n + 1 : n
            #expect(host.calls.count == sent && after.withLock { $0 } == sent, "request \(n)")
            if n < total { #expect(outcome == .stopped, "request \(n)") } else if case .serverDone = outcome {} else { #expect(Bool(false)) }
            #expect(await rig.runner.run() == .stopped)
            #expect(host.calls.count == sent)
            isOthersWhole(host)
        }
    }

    /// The flag removed at each request: nothing is sent after it, and no late
    /// write brings it back.
    @Test func theFlagGoneAtEachRequest() async {
        let total = await Self.length(201)
        for n in 1 ..< total {
            let host = Self.host(entries: 201), rig = DeletionRig(host)
            host.onCall { i, _ in if i == n { rig.flags.remove(Self.alex) } }
            #expect(await rig.runner.run() == .stopped, "request \(n)")
            #expect(host.calls.count == n || Self.leavesWithTheNext(host, n), "request \(n)")
            #expect(!rig.flags.isFlagged(Self.alex), "request \(n)")
        }
    }

    @Test func nothingBeginsWithoutAFlag() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host, flag: nil)
        #expect(await rig.runner.run() == .stopped)
        #expect(host.calls.isEmpty)
    }

    // MARK: The host's answers (§5.4)

    /// What it halts on, at once, whichever request says so.
    @Test(arguments: [
        (XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: ""), DeletionHalt.signedOut(canLeave: false)),
        (XRPCError(status: 401, code: "OAUTH_SESSION_MISSING", message: ""), .signedOut(canLeave: true)),
        (XRPCError(status: nil, code: "ACCOUNT_CHANGED", message: ""), .signedOut(canLeave: false)),
        (XRPCError(status: 403, code: "SCOPE_MISSING", message: "", collection: DeletionHost.ns + "game", base: true), .scope),
        (XRPCError(status: 400, code: "RepoDeactivated", message: ""), .deactivated),
        (XRPCError(status: 400, code: "AccountDeactivated", message: ""), .deactivated),
        (XRPCError(status: 400, code: "RepoSuspended", message: ""), .barred),
        (XRPCError(status: 400, code: "RepoTakendown", message: ""), .barred),
        (XRPCError(status: 400, code: "RepoNotFound", message: ""), .barred),
        (XRPCError(status: 401, code: "AccountTakedown", message: ""), .barred),
    ])
    func haltsAtOnce(error: XRPCError, halt: DeletionHalt) async {
        for method in ["describeRepo", "listRecords", "applyWrites"] {
            let host = Self.host(entries: 1), rig = DeletionRig(host)
            host.onCall { _, call in if call.method.hasSuffix(method) { throw error } }
            #expect(await rig.runner.run() == .halted(halt))
            #expect(host.calls.last?.method.hasSuffix(method) == true)
            #expect(rig.waits.seconds.isEmpty)
        }
    }

    @Test func aSilentHostIsAskedThreeTimesMore() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host)
        host.onCall { _, _ in throw XRPCError(status: 502, code: nil, message: "") }
        #expect(await rig.runner.run() == .halted(.hostSilent))
        #expect(rig.waits.seconds == [2, 8, 30])
    }

    /// An answer that names no collections is no answer, and never "nothing left".
    @Test func anUnreadableAnswerIsNone() async {
        struct Blank: RepoAgent {
            func query(_: String, params _: QueryItems, atprotoProxy _: String?) async throws -> JSONValue { ["handle": "b.example"] }
            func queryOrdered(_: String, params _: QueryItems, atprotoProxy _: String?) async throws -> OrderedJSON { .null }
            func procedure(_: String, input _: JSONObject) async throws -> JSONValue { [:] }
            func uploadBlob(_: Data, encoding _: String?) async throws -> JSONValue { .null }
        }
        let host = DeletionHost(), rig = DeletionRig(host), flags = rig.flags, waits = rig.waits
        let device = BFFRig.Device(offline: false, now: BFFRig.now)
        let runner = AccountDeletionRunner(.init(
            did: Self.alex, agent: Blank(),
            spaces: SpaceService(agent: Blank(), client: BFFRig().client, cache: SpaceSupportCache(kv: MemoryKeyValueStore()) { device.now() },
                                 ids: SequenceIDSource(), clock: device),
            session: { DeletionSession(spaces: true) }, knownSpaces: { [] }, server: { try await host.server(Self.alex, recordsKept: $0) },
            host: { "" }, flags: flags, isOnline: { true }, sleep: { await waits.sleep($0) }
        )) { _, _ in }
        #expect(await runner.run() == .halted(.hostSilent))
        #expect(host.read(\.served).isEmpty)
    }

    /// One record the host won't let go of doesn't keep the others.
    @Test func whatTheHostRefusesIsLeftAndCounted() async {
        let host = Self.host(entries: 201), rig = DeletionRig(host)
        host.edit { $0.stuck = [Self.ns + "entry/e7", Self.ns + "entry/e150", Self.ns + "like/self"] }
        #expect(await rig.runner.run() == .halted(.refused(3)))
        host.read { state in
            #expect(state.repos[Self.alex]?[Self.ns + "entry"] == ["e7", "e150"])
            #expect(state.repos[Self.alex]?[Self.ns + "preferences"] == nil)
        }
        // Leave the rest: the server lets go, and the note says what is left.
        guard case .serverDone(let note) = await rig.runner.run(.leaving(.refused(3))) else { return #expect(Bool(false)) }
        #expect(note.left == .init(records: .refused, count: 3))
        #expect(host.read(\.servedKept))
        isOthersWhole(host)
    }

    /// Twenty in a row that the host won't let go of say enough of their
    /// collection: the rest isn't asked for one by one, but it is counted, and
    /// the other collections go.
    @Test func aCollectionTheHostWontLetGoOf() async {
        let host = Self.host(entries: 350), rig = DeletionRig(host)
        host.edit { state in state.stuck = Set((0 ..< 350).map { Self.ns + "entry/e\($0)" }) }
        #expect(await rig.runner.run() == .halted(.refused(350)))
        #expect(host.left() == [Self.ns + "entry"])
        #expect(host.calls.count { $0.method.hasSuffix("deleteRecord") && $0.collection == Self.ns + "entry" } == 20)
        // Tried again, it is asked again.
        host.edit { $0.stuck = [] }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        isAllGone(host)
    }

    /// One the host lets go of among the first keeps the rest being asked for.
    @Test func aFewRefusedAmongMany() async {
        let host = Self.host(entries: 150), rig = DeletionRig(host)
        host.edit { state in state.stuck = Set((0 ..< 40).filter { $0 != 3 }.map { Self.ns + "entry/e\($0)" }) }
        #expect(await rig.runner.run() == .halted(.refused(39)))
        #expect(host.read { $0.repos[Self.alex]?[Self.ns + "entry"]?.count } == 39)
    }

    /// A name of ours that no sign-in covers is tried once, left and named.
    @Test func aCollectionNoSignInCovers() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host)
        host.edit { state in
            state.repos[Self.alex]?[Self.ns + "habit"] = ["h1", "h2"]
            state.repos[Self.alex]?[Self.ns + "target"] = ["t1"]
        }
        host.onCall { _, call in
            if call.method.hasSuffix("applyWrites"), let row = call.rows.first(where: { $0.contains("habit") || $0.contains("target") }) {
                #expect(call.rows.allSatisfy { $0.split(separator: "/")[0] == row.split(separator: "/")[0] })
                throw XRPCError(status: 403, code: "SCOPE_MISSING", message: "", collection: String(row.split(separator: "/")[0]))
            }
        }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left == .init(other: ["habit", "target"]))
        #expect(host.calls.count { $0.rows.contains { $0.contains("habit") } } == 1)
        #expect(host.left() == [Self.ns + "habit", Self.ns + "target"])
    }

    @Test func aSignInThatCoversTooLittle() async {
        let host = Self.host(entries: 1)
        let rig = DeletionRig(host, session: DeletionSession(spaces: true, uncovered: [Self.ns + "game"]))
        #expect(await rig.runner.run() == .halted(.scope))
        #expect(host.calls.count == 1)
    }

    /// Something saves as fast as it goes: said after three rounds.
    @Test func somethingElseIsSaving() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host), saved = Mutex(0)
        host.onCall { _, call in
            if call.method.hasSuffix("describeRepo") {
                host.edit { $0.repos[Self.alex]?[Self.ns + "entry", default: []].append("new\(saved.withLock { $0 += 1; return $0 })") }
            }
        }
        #expect(await rig.runner.run() == .halted(.busy))
        #expect(saved.withLock { $0 } == 4)
        #expect(host.read(\.served).isEmpty)
    }

    /// A collection that is never empty when it is read again doesn't keep a
    /// round from ending: the next ones count it.
    @Test func aCollectionThatKeepsFilling() async {
        let host = Self.host(entries: 100), rig = DeletionRig(host), saved = Mutex(0)
        host.onCall { _, call in
            if call.method.hasSuffix("applyWrites"), call.rows.contains(where: { $0.contains(".entry/") }) {
                host.edit { state in
                    state.repos[Self.alex]?[Self.ns + "entry", default: []] += (0 ..< 100).map { "new\(saved.withLock { $0 += 1; return $0 })-\($0)" }
                }
            }
        }
        #expect(await rig.runner.run() == .halted(.busy))
        #expect(saved.withLock { $0 } < 2000 && host.read(\.served).isEmpty)
        #expect(host.left() == [Self.ns + "entry"], "the others went in the first round")
    }

    /// The same when only the server sees it.
    @Test func recordsLeftThreeTimes() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host)
        host.onCall { _, call in
            if call.method == "account/delete" { host.edit { $0.repos[Self.alex]?[Self.ns + "entry"] = ["late"] } }
        }
        #expect(await rig.runner.run() == .halted(.busy))
        #expect(host.calls.count { $0.method == "account/delete" } == 3)
    }

    @Test func recordsLeftOnceIsAnotherRound() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host), once = Mutex(true)
        host.onCall { _, call in
            if call.method == "account/delete", once.withLock({ let was = $0; $0 = false; return was }) {
                host.edit { $0.repos[Self.alex]?[Self.ns + "entry"] = ["late"] }
            }
        }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        isAllGone(host)
    }

    /// The server finds some at the host the account is at now; the one this
    /// sign-in reaches has none.
    @Test func theAccountHasMoved() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host)
        host.edit { $0.elsewhere = [Self.ns + "entry"] }
        #expect(await rig.runner.run() == .halted(.signedOut(canLeave: false)))
        #expect(host.read(\.served).isEmpty)
    }

    // MARK: The host's limit (§5.2)

    /// It leaves a tenth to the person's other apps, and trusts no clock.
    @Test(arguments: [0.0, 86400, -86400])
    func waitsWhileTheLimitIsLow(clockOff: TimeInterval) async {
        let host = Self.host(entries: 700), rig = DeletionRig(host, clockOff: clockOff)
        host.edit { $0.limits = [.init(limit: 5000, remaining: 500, resetIn: 900), .init(limit: 5000, remaining: 499, resetIn: 1840)] }
        guard case .serverDone = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(rig.waits.seconds == [1840])
        let until = DeletionRig.now + clockOff + 1840
        #expect(rig.stages.all.contains(.limit(until: until)))
        #expect(rig.stages.all.filter { $0 == .records }.count > 2)
    }

    @Test func doublesWhileItIsRefused() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host), left = Mutex(7)
        host.onCall { _, call in
            if call.method.hasSuffix("applyWrites"), left.withLock({ $0 -= 1; return $0 }) > 0 {
                throw XRPCError(status: 429, code: "RateLimitExceeded", message: "", retryAfter: 40)
            }
        }
        guard case .serverDone = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(rig.waits.seconds == [40, 80, 160, 320, 640, 900])
    }

    /// Never sooner than the host asks.
    @Test func theLongestWaitIsTheHosts() {
        #expect(AccountDeletion.limitWait(2000, times: 3) == 2000)
        #expect(AccountDeletion.limitWait(nil, times: 1) == 60)
        #expect(AccountDeletion.limitWait(1, times: 40) == 900)
    }

    // MARK: The connection

    @Test func waitsForTheConnection() async {
        let host = Self.host(entries: 201), rig = DeletionRig(host), away = Mutex(true)
        host.onCall { i, _ in
            if i == 4, away.withLock({ let was = $0; $0 = false; return was }) {
                rig.online.now = false
                throw URLError(.notConnectedToInternet)
            }
        }
        rig.waits.onWait { _ in if rig.waits.seconds.count == 3 { rig.online.now = true } }
        guard case .serverDone = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(rig.stages.all.contains(.offline))
        #expect(rig.waits.seconds == [5, 5, 5])
        isAllGone(host)
    }

    // MARK: The spaces (§6)

    @Test func onlyThisAccountsSpaces() async {
        let host = Self.host(entries: 0), rig = DeletionRig(host)
        _ = await rig.runner.run()
        #expect(Set(host.calls.filter { $0.method.hasSuffix("deleteSpace") }.map(\.space)) == [Self.personal, Self.ownGroup])
        #expect(host.read { $0.spaces.keys.sorted() } == [Self.otherApp, Self.theirGroup].sorted())
        isOthersWhole(host)
    }

    /// Each listing names a type, and the personal space's is this account's
    /// own: a host refuses one of every type.
    @Test func everyListingNamesItsType() async {
        let host = Self.host(entries: 0), rig = DeletionRig(host)
        host.onCall { _, call in
            guard call.method.hasSuffix("listSpaces") else { return }
            #expect(call.spaceType == SpaceType.group.nsid || call.spaceType == SpaceType.personal.nsid && call.spaceDid == Self.alex)
        }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        #expect(Set(host.calls.filter { $0.method.hasSuffix("listSpaces") }.map(\.spaceType)) == [SpaceType.group.nsid, SpaceType.personal.nsid])
    }

    /// An Atmosphere Group's space is the group's: what this account wrote in
    /// it goes, and the space stays for the others.
    @Test func aSpaceUnderAGroupsOwnAccount() async {
        let club = "at:space/did:plc:thegroup/\(SpaceType.group.nsid)/3kclub", entry = Self.ns + "entry"
        let host = Self.host(entries: 0), rig = DeletionRig(host)
        host.edit { $0.spaces[club] = [Self.alex: [entry: ["mine"]], "did:plc:blair": [entry: ["theirs"]]] }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        #expect(!host.calls.contains { $0.method.hasSuffix("deleteSpace") && $0.space == club })
        #expect(host.read { $0.spaces[club]?[Self.alex]?.isEmpty != false && $0.spaces[club]?["did:plc:blair"] == [entry: ["theirs"]] })
    }

    /// In one the entries go first, whatever the group's other apps keep there
    /// stays, and it is all done as the person: a session as the group, which
    /// could end the group, is nothing to it.
    @Test func whatTheyAddedToAnAtmosphereGroup() async {
        let club = "at:space/did:plc:thegroup/\(SpaceType.group.nsid)/3kclub"
        let host = Self.host(entries: 0, spaces: false), rig = DeletionRig(host, known: [club])
        let mine = ["entry": ["e1", "e2"], "challengeParticipant": ["p"], "challenge": ["c"], "number": ["n"]]
        let theirs = [Self.ns + "entry": ["x"], Self.ns + "challenge": ["y"]]
        host.edit {
            $0.spaces[club] = [Self.alex: Dictionary(uniqueKeysWithValues: mine.map { (Self.ns + $0, $1) }).merging(["com.example.note": ["n1"]]) { $1 },
                               Self.blair: theirs, "did:plc:thegroup": theirs]
        }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        #expect(host.read { $0.spaces } == [club: [Self.alex: ["com.example.note": ["n1"]], Self.blair: theirs, "did:plc:thegroup": theirs]])
        let writes = host.calls.filter { $0.space == club && $0.method.hasSuffix("deleteRecord") }
        #expect(writes.map(\.rows).prefix(2) == [[Self.ns + "entry/e1"], [Self.ns + "entry/e2"]] && writes.count == 5)
        #expect(!host.calls.contains { $0.method.hasSuffix("deleteSpace") } && host.calls.allSatisfy { $0.did == Self.alex })
    }

    /// The network's own spaces are no part of the app's data: their inbox of
    /// invites, and the list of a group they are in. One this device names, and
    /// one a host lists under the wrong type, are never read or written.
    @Test func theSpacesOfAtmosphereGroupsStay() async {
        let inbox = "at:space/\(Self.alex)/org.atgrp.inbox/self", members = "at:space/did:plc:thegroup/org.atgrp.members/self"
        let kept = [inbox: ["did:plc:thegroup": ["org.atgrp.invite": ["i"]]], members: [Self.alex: ["org.atgrp.confirmation": ["self"], Self.ns + "entry": ["odd"]]]]
        let host = Self.host(entries: 1, spaces: false), rig = DeletionRig(host, flag: DeletionFlag(spaces: [inbox]), known: [inbox, members])
        host.edit { $0.spaces = kept }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing && host.read(\.spaces) == kept)
        #expect(!host.calls.contains { $0.space != nil || $0.method.hasSuffix("deleteSpace") })
        let plan = AccountDeletion.SpacePlan(listed: [members, inbox], known: [inbox], did: Self.alex)
        #expect(plan.isEmpty && !AccountDeletion.mayDelete(space: inbox, did: Self.alex))
    }

    /// The guard the runner asks before the one call that takes others'
    /// records with it.
    @Test func mayDeleteOnlyItsOwn() {
        #expect(AccountDeletion.mayDelete(space: Self.personal, did: Self.alex))
        #expect(AccountDeletion.mayDelete(space: Self.ownGroup, did: Self.alex))
        #expect(!AccountDeletion.mayDelete(space: Self.theirGroup, did: Self.alex))
        #expect(!AccountDeletion.mayDelete(space: Self.otherApp, did: Self.alex))
        #expect(!AccountDeletion.mayDelete(space: Self.personal, did: Self.alex + "x"))
        #expect(!AccountDeletion.mayDelete(space: Self.personal + "/did:plc:alex/app.ethogram.entry/x", did: Self.alex))
        #expect(!AccountDeletion.mayDelete(space: "at://did:plc:alex/app.ethogram.entry/x", did: Self.alex))
        #expect(!AccountDeletion.mayDelete(space: "", did: ""))
    }

    /// One this device knows of and the host doesn't list is asked for by its
    /// own address.
    @Test func aKnownSpaceThatIsntListed() async {
        let host = Self.host(entries: 0), rig = DeletionRig(host, flag: DeletionFlag(spaces: [Self.personal]), known: [Self.ownGroup])
        host.edit { $0.unlisted = [Self.personal, Self.ownGroup] }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
        isAllGone(host)
    }

    /// The host has none any more, and this device knew of one: asked about.
    @Test func aNoWhileOneIsKnown() async {
        let host = Self.host(entries: 0, spaces: false), rig = DeletionRig(host, known: [Self.personal])
        host.edit { $0.servesSpaces = false }
        #expect(await rig.runner.run() == .halted(.spaces))
        #expect(host.read(\.served).isEmpty)
        guard case .serverDone(let note) = await rig.runner.run(.withoutSpaces) else { return #expect(Bool(false)) }
        #expect(note.left == .init(spaces: .known))
    }

    @Test func aHostWithNoSpaces() async {
        let host = Self.host(entries: 0, spaces: false), rig = DeletionRig(host)
        host.edit { $0.servesSpaces = false }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left.isNothing && !note.spacesOff)
    }

    @Test func ourServerHasThemOff() async {
        let host = Self.host(entries: 0, spaces: false)
        let off = DeletionRig(host, session: DeletionSession(spaces: false))
        guard case .serverDone(let note) = await off.runner.run() else { return #expect(Bool(false)) }
        #expect(note.spacesOff && note.left.isNothing)
        #expect(off.stages.all.contains(.spaces))
        let known = DeletionRig(Self.host(entries: 0, spaces: false), known: [Self.personal], session: DeletionSession(spaces: false))
        #expect(await known.runner.run() == .halted(.spaces))
    }

    /// A session nobody has confirmed says nothing of the spaces.
    @Test func noWordOfTheSession() async {
        let host = Self.host(entries: 0, spaces: false), rig = DeletionRig(host, session: nil)
        #expect(await rig.runner.run() == .halted(.spaces))
        guard case .serverDone(let note) = await rig.runner.run(.withoutSpaces) else { return #expect(Bool(false)) }
        #expect(note.left == .init(spaces: .perhaps))
    }

    /// "Go on without them" is answered once: stopped by something else after
    /// it, Try again doesn't come back to the question. What loads by then goes.
    @Test(arguments: [false, true])
    func goingOnWithoutThemIsRemembered(theyLoad: Bool) async {
        let host = Self.host(entries: 1), rig = DeletionRig(host, known: [Self.personal]), down = Mutex("space")
        host.onCall { _, call in
            if call.method.contains(down.withLock { $0 }) { throw XRPCError(status: 502, code: nil, message: "") }
        }
        #expect(await rig.runner.run() == .halted(.spaces))
        down.withLock { $0 = "describeRepo" }
        #expect(await rig.runner.run(.withoutSpaces) == .halted(.hostSilent))
        down.withLock { $0 = theyLoad ? "nothing" : "space" }
        let before = rig.waits.seconds.count, outcome = await rig.runner.run()
        guard case .serverDone(let note) = outcome else { return #expect(Bool(false), "\(outcome)") }
        #expect(note.left == .init(spaces: theyLoad ? nil : .known))
        // It asks for them once.
        #expect(rig.waits.seconds.count == before)
        if theyLoad { isAllGone(host) }
        isOthersWhole(host)
    }

    /// A group they made that won't go is never called gone, and doesn't keep
    /// what comes after it.
    @Test(arguments: [400, 500])
    func aSpaceThatWontGo(status: Int) async {
        let host = Self.host(entries: 0), rig = DeletionRig(host)
        host.onCall { _, call in
            if call.method.hasSuffix("deleteSpace"), call.space == Self.ownGroup { throw XRPCError(status: status, code: "Nope", message: "") }
        }
        #expect(await rig.runner.run() == .halted(.spaces))
        #expect(host.read { $0.spaces.keys.sorted() } == [Self.otherApp, Self.ownGroup, Self.theirGroup].sorted())
        guard case .serverDone(let note) = await rig.runner.run(.leaving(.hostSilent)) else { return #expect(Bool(false)) }
        #expect(note.left == .init(records: .silent, spaces: .known))
    }

    /// Someone else's group that refuses keeps none of this account's own, and
    /// one the host never listed isn't called gone by a refusal that is about
    /// something else.
    @Test(arguments: [(400, "SpaceNotFound", true), (429, "RateLimitExceeded", false), (403, "SCOPE_MISSING", false), (503, "", false)])
    func aSpaceNobodyListed(status: Int, code: String, isGone: Bool) async {
        let host = Self.host(entries: 0), rig = DeletionRig(host, known: [Self.theirGroup])
        host.edit { $0.unlisted = [Self.theirGroup] }
        host.onCall { _, call in
            if call.space == Self.theirGroup { throw XRPCError(status: status, code: code, message: "") }
        }
        let outcome = await rig.runner.run(.leaving(.refused(1)))
        guard case .serverDone(let note) = outcome else { return #expect(Bool(false), "\(outcome)") }
        #expect(note.left.spaces == (isGone ? nil : .known))
        #expect(host.read { $0.spaces[Self.personal] == nil && $0.spaces[Self.ownGroup] == nil })
        isOthersWhole(host)
    }

    // MARK: Leave the rest

    /// The host is gone: our own copy goes all the same (R7).
    @Test func aHostThatIsGoneKeepsNothingAlive() async {
        let host = Self.host(entries: 5), rig = DeletionRig(host)
        host.onCall { _, call in if call.method != "account/delete" { throw XRPCError(status: 502, code: nil, message: "") } }
        #expect(await rig.runner.run() == .halted(.hostSilent))
        let before = rig.waits.seconds.count
        guard case .serverDone(let note) = await rig.runner.run(.leaving(.hostSilent)) else { return #expect(Bool(false)) }
        #expect(note.left == .init(records: .silent, spaces: .perhaps))
        #expect(host.read(\.servedKept))
        // It tries the spaces once.
        #expect(rig.waits.seconds.count == before)
    }

    // MARK: The server (§9.1)

    @Test func theServersAnswers() async {
        func refused(_ reason: String) -> XRPCError {
            var error = XRPCError(status: 409, code: "HOST_REFUSES", message: "")
            error.reason = reason
            return error
        }
        let cases: [(XRPCError, DeletionOutcome, [Int])] = [
            (XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: ""), .halted(.signedOut(canLeave: false)), []),
            (XRPCError(status: 409, code: "WRONG_ACCOUNT", message: ""), .wrongAccount, []),
            (refused("deactivated"), .halted(.deactivated), []),
            (refused("barred"), .halted(.barred), []),
            (XRPCError(status: 503, code: "HOST_UNREACHABLE", message: ""), .halted(.hostSilent), [2, 8, 30]),
            (XRPCError(status: 503, code: "VALIDATION_TRANSIENT_ERROR", message: ""), .halted(.server), [2, 8, 30]),
            (XRPCError(status: 503, code: "not_configured", message: ""), .halted(.server), [2, 8, 30]),
            (XRPCError(status: 500, code: "SERVER_DELETE_FAILED", message: ""), .halted(.server), [2, 8, 30]),
            (XRPCError(status: nil, code: nil, message: "timed out"), .halted(.server), [2, 8, 30]),
            (XRPCError(status: 400, code: "BAD_REQUEST", message: ""), .halted(.server), []),
            (XRPCError(status: 405, code: nil, message: ""), .halted(.server), []),
            (XRPCError(status: 415, code: nil, message: ""), .halted(.server), []),
        ]
        for (error, outcome, waits) in cases {
            let host = Self.host(entries: 1), rig = DeletionRig(host)
            host.onCall { _, call in if call.method == "account/delete" { throw error } }
            #expect(await rig.runner.run() == outcome, "\(error.code ?? "none")")
            #expect(rig.waits.seconds == waits, "\(error.code ?? "none")")
            #expect(rig.flags.read(Self.alex).flag?.device == nil)
            // Kept only while the call may have worked with its answer lost.
            let isPerhaps = error.status.map { $0 >= 500 } ?? true
            #expect((rig.flags.read(Self.alex).flag?.plan != nil) == isPerhaps, "\(error.status ?? 0) \(error.code ?? "")")
        }
    }

    /// What the call is made with is kept before it goes out, never sooner,
    /// and taken away by whatever shows that no call has worked (§4.1).
    @Test func whatTheCallIsMadeWithIsKept() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host), plans = Mutex<[String: DeletionPlan?]>([:]), answers = Mutex(0)
        host.edit { $0.repos[Self.alex]?[Self.ns + "habit"] = ["h1"] }
        host.onCall { _, call in
            plans.withLock { $0[call.method] = rig.flags.read(Self.alex).flag?.plan }
            if call.rows.contains(where: { $0.contains("habit") }) {
                throw XRPCError(status: 403, code: "SCOPE_MISSING", message: "", collection: Self.ns + "habit")
            }
            guard call.method == "account/delete" else { return }
            switch answers.withLock({ $0 += 1; return $0 }) {
            case 1 ... 4: throw XRPCError(status: nil, code: nil, message: "timed out")
            // The answer that ended the session was one of those.
            case 5: throw XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "")
            default: return
            }
        }
        #expect(await rig.runner.run() == .halted(.server))
        let plan = DeletionPlan(host: "bsky.social", left: .init(other: ["habit"]))
        #expect(plans.withLock { $0["account/delete"] } == .some(plan) && plans.withLock { $0["com.atproto.space.listSpaces"] } == .some(nil))
        #expect(await rig.runner.run(.serverAgain) == .halted(.signedOut(canLeave: false)))
        #expect(rig.flags.read(Self.alex).flag?.plan == plan, "one before it may have worked")
        // The host answers: the session stands, so none of them had.
        host.onCall { _, call in
            if call.method.hasSuffix("listRecords") { throw XRPCError(status: 401, code: "OAUTH_SESSION_MISSING", message: "") }
        }
        host.edit { $0.repos[Self.alex]?[Self.ns + "entry"] = ["late"] }
        #expect(await rig.runner.run() == .halted(.signedOut(canLeave: true)))
        #expect(rig.flags.read(Self.alex).flag?.plan == nil)
    }

    /// Our server may have ended our way to the host before it failed, so
    /// trying again asks it and nobody else.
    @Test func tryingTheServerAgain() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host), down = Mutex(true)
        host.onCall { _, call in
            if call.method != "account/delete", host.calls.contains(where: { $0.method == "account/delete" }) {
                throw XRPCError(status: 401, code: "OAUTH_SESSION_MISSING", message: "")
            }
            if call.method == "account/delete", down.withLock({ $0 }) { throw XRPCError(status: 500, code: "SERVER_DELETE_FAILED", message: "") }
        }
        #expect(await rig.runner.run() == .halted(.server))
        down.withLock { $0 = false }
        guard case .serverDone(let note) = await rig.runner.run(.serverAgain) else { return #expect(Bool(false)) }
        #expect(note.left.isNothing)
    }

    /// Its answer was lost and the call had worked: the support isn't known, so
    /// a Stripe plan there was is not called cancelled.
    @Test func anAnswerToASecondCall() async {
        let bills = [SupportBill(provider: "stripe", renews: true), SupportBill(provider: "apple", renews: true)]
        let host = Self.host(entries: 0), rig = DeletionRig(host, flag: DeletionFlag(billing: bills))
        host.edit { $0.answer = DeletionAnswer(again: true) }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.stripe == .pending && note.billing == bills)
    }

    @Test func whatWasSavedWhileItFinished() async {
        let host = Self.host(entries: 0), rig = DeletionRig(host)
        host.edit { $0.answer = DeletionAnswer(recordsLeft: [Self.ns + "entry"], support: .init(stripe: .cancelled)) }
        guard case .serverDone(let note) = await rig.runner.run() else { return #expect(Bool(false)) }
        #expect(note.left == .init(records: .busy) && note.stripe == .cancelled)
    }

    /// The figure goes on from what earlier launches deleted.
    @Test func countsOverEveryLaunch() async {
        let host = Self.host(entries: 1), rig = DeletionRig(host, flag: DeletionFlag(deleted: 640, total: 1316))
        _ = await rig.runner.run()
        #expect(rig.stages.figures.first == 640 && rig.stages.figures.last == 640 + 23)
    }

    /// A batch that went with its answer lost counts as much as any other, once.
    @Test(arguments: [1, 201, 450], [1, 2, 9])
    func countsABatchWhoseAnswerWasLost(entries: Int, losing: Int) async {
        let host = Self.host(entries: entries), rig = DeletionRig(host)
        host.edit { $0.losing = losing }
        guard case .serverDone = await rig.finish() else { return #expect(Bool(false)) }
        isAllGone(host)
        #expect(rig.stages.figures.last == entries + 22 && rig.flags.read(Self.alex).flag?.deleted == entries + 22)
    }
}
