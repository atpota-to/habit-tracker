// Deletes what the app keeps in one account (docs/design/account-deletion.md
// §5, §6, §9.1; `src/services/accountDeletionService.js`): the records at its
// host, its private spaces, and last what our server keeps. This device's own
// part is `AccountDeletionModel`'s.
//
// It is made for one account and reaches nothing of another's: every call goes
// out as that DID, with its own token, whichever account the app is in by then.
// Before each request it asks again whether it is still wanted and whether the
// flag is still there; a request that has gone out is always waited for, never
// cancelled, so nothing is under way once `stop` has returned.
//
// It asks what is left before every step and again after it, so it can stop
// anywhere and start over, and says a part is done only when it was told that
// nothing is there.

import Foundation

/// What the account's session says of it, asked for before anything goes.
public struct DeletionSession: Sendable, Hashable {
    /// Our server asked for the `space:` grants.
    public var spaces: Bool
    /// Collections of the app's own that the sign-in doesn't cover.
    public var uncovered: [String]

    public init(spaces: Bool = false, uncovered: [String] = []) {
        self.spaces = spaces
        self.uncovered = uncovered
    }
}

/// What a run comes to.
public enum DeletionOutcome: Sendable, Hashable {
    /// The server holds nothing under this account; the note is in the flag.
    case serverDone(DeletionNote)
    case halted(DeletionHalt)
    /// Stop, a switch of account, or a flag that is gone.
    case stopped
    /// The session is another account's: everything is asked again.
    case wrongAccount
}

/// How a run begins. Every one of them asks what is left first.
public enum DeletionStart: Sendable, Hashable {
    case everything
    /// "Go on without them": spaces that still don't load are left, and named at the end.
    case withoutSpaces
    /// "Delete what our server keeps and leave the rest", from the row it stood in.
    case leaving(DeletionHalt)
    /// "Try again" after our server didn't answer: it looks at the host itself
    /// before it deletes anything, and may have ended our own way there.
    case serverAgain
}

public actor AccountDeletionRunner {
    /// Everything it reaches outside itself.
    public struct Needs: Sendable {
        /// The one account it is for.
        public var did: String
        /// Its calls, as that account.
        public var agent: any RepoAgent
        /// Its own, over the same agent and a cache of its own: never the
        /// app's, which follows the account in use.
        public var spaces: SpaceService
        /// What the session says; nil while nobody has confirmed it.
        public var session: @Sendable () async -> DeletionSession?
        /// The spaces this device knows of, beside the flag's.
        public var knownSpaces: @Sendable () async -> [String]
        /// `POST /account/delete`.
        public var server: @Sendable (_ recordsKept: Bool) async throws -> DeletionAnswer
        /// The host's name, for the done page; "" when nobody says.
        public var host: @Sendable () async -> String
        public var flags: DeletionFlags
        public var isOnline: @Sendable () async -> Bool
        /// Runs a request that must be let finish when the app is put away.
        public var held: @Sendable (_ request: @Sendable () async -> Void) async -> Void
        /// A steady clock's sleep; throws when it is woken early.
        public var sleep: @Sendable (Duration) async throws -> Void
        /// The day's clock, only to print when it goes on.
        public var now: @Sendable () -> Date

        public init(did: String, agent: any RepoAgent, spaces: SpaceService, session: @escaping @Sendable () async -> DeletionSession?,
                    knownSpaces: @escaping @Sendable () async -> [String],
                    server: @escaping @Sendable (_ recordsKept: Bool) async throws -> DeletionAnswer,
                    host: @escaping @Sendable () async -> String, flags: DeletionFlags, isOnline: @escaping @Sendable () async -> Bool,
                    held: @escaping @Sendable (_ request: @Sendable () async -> Void) async -> Void = { await $0() },
                    sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0, clock: .continuous) },
                    now: @escaping @Sendable () -> Date = { Date() }) {
            self.did = did
            self.agent = agent
            self.spaces = spaces
            self.session = session
            self.knownSpaces = knownSpaces
            self.server = server
            self.host = host
            self.flags = flags
            self.isOnline = isOnline
            self.held = held
            self.sleep = sleep
            self.now = now
        }
    }

    /// Where it stands and how many records are gone, over every launch.
    public typealias Report = @Sendable (DeletionStage, _ deleted: Int) async -> Void

    private typealias Row = (collection: String, rkey: String)

    /// Why a run ends before its end.
    private enum Exit: Error {
        case stopped, wrongAccount
        case halt(DeletionHalt)
        /// The connection was away: what is left is asked for again.
        case newRound
    }

    private let parts: Needs
    private let report: Report

    private var running: Task<DeletionOutcome, Never>?
    private var pausing: Task<Void, Never>?
    /// Stop was pressed, or the account left.
    var isStopping: Bool { stopping }
    private var stopping = false

    private var stage: DeletionStage = .records
    private var deleted = 0
    /// 429s in a row.
    private var limited = 0
    /// Rounds that came to their end and found something saved since.
    private var newRounds = 0
    /// What the server said the host still lists.
    private var named: [String] = []

    /// Leave the rest: a request about the spaces isn't asked again.
    private var once = false
    /// The host has listed some of this account's: what is left of them is
    /// theirs, whether this device knew of any or not.
    private var hasListed = false

    /// "Go on without them" is answered once, for as long as the screen is up:
    /// every run after it asks for the spaces once and goes on.
    private var leavesSpaces = false

    /// Kept from one run to the next, so Leave the rest can say what is left:
    /// the collections no sign-in of ours may delete from, and the records the
    /// host won't let go of (`collection/rkey`).
    private var without: Set<String> = []
    private var refused: Set<String> = []
    /// Collections the host let nothing go of, twenty asked for: the rest of
    /// them isn't asked for one by one.
    private var closed: Set<String> = []
    /// Records whose deletion got no answer, or a no: gone, and counted, once a
    /// whole list of their collection hasn't them.
    private var unsure: [String: Set<String>] = [:]
    /// What the server was last asked with: everything before it was done.
    private var closing: Closing?

    private struct Closing {
        var left = DeletionNote.Left()
        var spacesOff = false
        var recordsKept = false
    }

    public init(_ parts: Needs, report: @escaping Report) {
        self.parts = parts
        self.report = report
    }

    // MARK: Running and stopping

    /// Goes from the start to the server's answer, or to where it can't go on.
    /// One run at a time: asked again meanwhile, it answers as the first.
    public func run(_ start: DeletionStart = .everything) async -> DeletionOutcome {
        if let running { return await running.value }
        guard !stopping else { return .stopped }
        let task = Task { await self.go(start) }
        running = task
        let outcome = await task.value
        running = nil
        return outcome
    }

    /// Nothing more is sent; returns once the request under way is answered.
    /// A runner that was stopped stays so.
    public func stop() async {
        stopping = true
        pausing?.cancel()
        _ = await running?.value
    }

    /// The connection, or the app, is back: a wait for it ends now.
    public func wake() {
        if stage == .offline { pausing?.cancel() }
    }

    private func go(_ start: DeletionStart) async -> DeletionOutcome {
        (limited, newRounds, named) = (0, 0, [])
        if start != .serverAgain { closing = nil }
        if start == .withoutSpaces { leavesSpaces = true }
        deleted = parts.flags.read(parts.did).flag?.deleted ?? 0
        do {
            return .serverDone(try await everything(start))
        } catch Exit.halt(let halt) {
            return stopping ? .stopped : .halted(halt)
        } catch Exit.wrongAccount {
            return .wrongAccount
        } catch Exit.stopped {
            return .stopped
        } catch {
            return stopping ? .stopped : .halted(.hostSilent)
        }
    }

    private func everything(_ start: DeletionStart) async throws -> DeletionNote {
        var next: Closing
        switch start {
        case .serverAgain where closing != nil: next = closing ?? Closing()
        case .leaving(let halt):
            next = Closing(recordsKept: true)
            next.left.records = halt.leftRecords
            if case .refused(let count) = halt { next.left.count = count }
            (next.left.spaces, next.spacesOff) = try await spacesOnce()
        case .everything, .withoutSpaces, .serverAgain:
            (refused, closed) = ([], [])
            try await records()
            next = try await afterRecords()
        }
        let host = await parts.host()
        while true {
            closing = next
            let plan = plan(next, host: host)
            switch try await server(plan, recordsKept: next.recordsKept) {
            case .done(let answer): return done(answer, plan)
            case .recordsLeft(let collections):
                closing = nil
                named = AccountDeletion.ours(collections)
                try await records()
                next = try await afterRecords()
            }
        }
    }

    private func afterRecords() async throws -> Closing {
        guard leavesSpaces else { return Closing(spacesOff: try await spaces()) }
        let (left, off) = try await spacesOnce()
        return Closing(left: .init(spaces: left), spacesOff: off)
    }

    private func plan(_ closing: Closing, host: String) -> DeletionPlan {
        var left = closing.left
        left.other = without.map(AccountDeletion.shortName).sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        return DeletionPlan(host: host, spacesOff: closing.spacesOff, left: left)
    }

    /// The server has let go of everything, and nothing undoes that: what the
    /// done page says is kept before anything on this device goes.
    private func done(_ answer: DeletionAnswer, _ plan: DeletionPlan) -> DeletionNote {
        let note = DeletionNote(parts.flags.read(parts.did).flag ?? DeletionFlag(), plan: plan, answer: answer)
        parts.flags.update(parts.did) { $0.device = note }
        return note
    }

    // MARK: The records (§5)

    /// Until the host names nothing of ours but what may be left.
    private func records() async throws {
        await say(.records)
        /// The round before this one came to its end.
        var whole = !named.isEmpty
        while true {
            do {
                if try await round(afterWhole: whole) { return }
                whole = true
            } catch Exit.newRound {
                whole = false
            }
        }
    }

    /// One round (§5.1). True when nothing is left.
    private func round(afterWhole: Bool) async throws -> Bool {
        let agent = parts.agent, did = parts.did
        let listed = try await ask { () async throws -> [String] in
            guard let all = try await agent.describeRepo(repo: did) else { throw JSONValue.unanswered("describeRepo") }
            return AccountDeletion.ours(all)
        }
        // The session stood, so no call to our server had gone through.
        keepPlan(nil)
        for collection in unsure.keys where !listed.contains(collection) { await countGone(from: collection, listed: []) }
        if !named.isEmpty {
            // The server's look found some at the host the account is at now.
            // The one we ask holds none of them: the account has moved since.
            let moved = Set(named).isDisjoint(with: listed)
            named = []
            if moved { throw Exit.halt(.signedOut(canLeave: false)) }
        }
        let present = listed.filter { !without.contains($0) }
        guard !present.isEmpty else { return true }
        if let session = await parts.session(), session.uncovered.contains(where: AccountDeletion.isKnown) { throw Exit.halt(.scope) }

        let held = Set(refused.map { String($0.prefix { $0 != "/" }) })
        if afterWhole {
            if held.isSuperset(of: present) {
                var fresh = false, count = 0
                for collection in present {
                    let rows = try await rows(of: collection, all: true)
                    let kept = closed.contains(collection) ? rows.count : rows.count { refused.contains(Self.id($0)) }
                    count += kept
                    fresh = fresh || kept < rows.count
                }
                if !fresh, count > 0 { throw Exit.halt(.refused(count)) }
            }
            newRounds += 1
            if newRounds >= 3 { throw Exit.halt(.busy) }
        }
        let before = deleted
        try await empty(present)
        // A host whose answer lags behind what it did is given a moment.
        if deleted == before { try await pause(AccountDeletion.pauses[0]) }
        return false
    }

    /// Deletes everything in these collections, in their order. Those that are
    /// small share a batch. One that keeps getting new records is left to the
    /// next round, which counts it.
    private func empty(_ collections: [String]) async throws {
        var shared: [Row] = []
        for collection in collections where !closed.contains(collection) {
            var ends = 0
            while ends < 3 {
                let rows = try await rows(of: collection, all: false)
                if rows.isEmpty { break }
                // No more than a page of them: the list was read to its end.
                if rows.count <= AccountDeletion.page { ends += 1 }
                if AccountDeletion.isKnown(collection), rows.count < AccountDeletion.page {
                    // All of them, in one page: they go with the next ones.
                    if shared.count + rows.count > AccountDeletion.batch {
                        try await delete(shared)
                        shared = []
                    }
                    shared += rows
                    break
                }
                // What came before goes first: an entry before its tracker.
                try await delete(shared)
                shared = []
                try await delete(rows)
                if without.contains(collection) || closed.contains(collection) { break }
            }
        }
        try await delete(shared)
    }

    /// Up to one batch of a collection's records, read from its start: a cursor
    /// over a list that is being deleted from skips. Those the host refused are
    /// passed over, or read too with `all`.
    private func rows(of collection: String, all: Bool) async throws -> [Row] {
        let agent = parts.agent, did = parts.did
        var out: [Row] = [], cursor: String?, seen: Set<String> = [], listed: Set<String> = []
        repeat {
            let from = cursor
            let page = try await ask { () async throws -> ListRecordsOutput in
                try await agent.listRecords(repo: did, collection: collection, limit: AccountDeletion.page, cursor: from)
            }
            for record in page.records {
                // Only what is this account's, and of this collection.
                guard let rkey = SpaceURI.rkeyOf(record.uri), !rkey.isEmpty,
                      JSText.utf8Equal(record.uri, "at://\(did)/\(collection)/\(rkey)") else { throw Exit.halt(.hostSilent) }
                listed.insert(rkey)
                if all || !refused.contains(Self.id((collection, rkey))) { out.append((collection, rkey)) }
            }
            cursor = page.records.isEmpty ? nil : page.cursor
            if let cursor, !seen.insert(cursor).inserted { break }
        } while cursor != nil && (all || out.count + AccountDeletion.page <= AccountDeletion.batch)
        if cursor == nil { await countGone(from: collection, listed: listed) }
        return out
    }

    private static func id(_ row: Row) -> String { "\(row.collection)/\(row.rkey)" }

    /// One batch, all of it or none; one record at a time when the host won't
    /// have it whole.
    private func delete(_ rows: [Row]) async throws {
        guard !rows.isEmpty else { return }
        // Whatever led here, nothing outside the app's own name is sent.
        guard rows.count <= AccountDeletion.batch, rows.allSatisfy({ AccountDeletion.isOurs($0.collection) }) else { throw Exit.stopped }
        let agent = parts.agent, did = parts.did
        var tries = 0, rows = rows
        while !rows.isEmpty {
            do {
                let batch = rows
                let limit = try await send { try await agent.applyDeletes(repo: did, batch) }
                await count(rows)
                try await leaveRoom(limit)
                return
            } catch let error where !(error is Exit) {
                tries += 1
                for row in rows { unsure[row.collection, default: []].insert(row.rkey) }
                switch await after(error, of: .batch, tries: tries) {
                case .waitForConnection: try await waitForConnection()
                case .wait(let seconds): try await waitForLimit(seconds)
                case .again(let seconds): try await pause(seconds)
                case .oneByOne, .refused, .unanswered: return try await oneByOne(rows)
                case .without: return leaveOut(error, rows)
                case .halt(let halt): throw Exit.halt(halt)
                }
                // Some may be gone by now, and one that is fails the batch.
                rows = try await still(rows)
            }
        }
    }

    /// Those of `rows` the host still lists.
    private func still(_ rows: [Row]) async throws -> [Row] {
        var out: [Row] = []
        for collection in AccountDeletion.ours(rows.map(\.collection)) {
            let listed = Set(try await self.rows(of: collection, all: false).map(\.rkey))
            out += rows.filter { $0.collection == collection && listed.contains($0.rkey) }
        }
        return out
    }

    /// The sign-in doesn't cover this collection, and no sign-in of ours can.
    private func leaveOut(_ error: any Error, _ rows: [Row]) {
        let collections = Set(rows.map(\.collection))
        if let named = XRPCError(error).collection, collections.contains(named) {
            without.insert(named)
        } else {
            without.formUnion(collections)
        }
    }

    /// `deleteRecord` doesn't mind one that is gone. What the host won't let go
    /// of is remembered, and the others go on.
    private func oneByOne(_ rows: [Row]) async throws {
        let agent = parts.agent, did = parts.did
        /// Records in a row the host said nothing of, with none let go of.
        var silent = 0, any = false
        /// How many of a collection it refused, before it let one go.
        var inRow: [String: Int] = [:]
        for row in rows where !without.contains(row.collection) && !closed.contains(row.collection) {
            var tries = 0
            record: while true {
                do {
                    let limit = try await send {
                        try await agent.limited("com.atproto.repo.deleteRecord", input: [
                            "repo": .string(did), "collection": .string(row.collection), "rkey": .string(row.rkey),
                        ]).limit
                    }
                    (silent, any) = (0, true)
                    inRow[row.collection] = .min
                    await count([row])
                    try await leaveRoom(limit)
                    break record
                } catch let error where !(error is Exit) {
                    tries += 1
                    switch await after(error, of: .single, tries: tries) {
                    case .waitForConnection: try await waitForConnection()
                    case .wait(let seconds): try await waitForLimit(seconds)
                    case .again(let seconds): try await pause(seconds)
                    case .without:
                        leaveOut(error, [row])
                        break record
                    case .refused, .oneByOne:
                        refused.insert(Self.id(row))
                        inRow[row.collection, default: 0] += 1
                        if inRow[row.collection] == 20 { closed.insert(row.collection) }
                        break record
                    case .unanswered:
                        silent += 1
                        if !any, silent >= 3 { throw Exit.halt(.hostSilent) }
                        refused.insert(Self.id(row))
                        break record
                    case .halt(let halt): throw Exit.halt(halt)
                    }
                }
            }
        }
    }

    private func count(_ gone: [Row]) async {
        for row in gone { unsure[row.collection]?.remove(row.rkey) }
        limited = 0
        await count(gone.count)
    }

    /// The host's whole list of a collection: those that were unsure and aren't
    /// on it are gone, the others are still there.
    private func countGone(from collection: String, listed: Set<String>) async {
        let gone = unsure.removeValue(forKey: collection)?.subtracting(listed) ?? []
        if !gone.isEmpty { await count(gone.count) }
    }

    private func count(_ gone: Int) async {
        deleted += gone
        parts.flags.update(parts.did) { $0.deleted += gone }
        await report(stage, deleted)
    }

    // MARK: Private spaces (§6)

    /// What was heard now, never what a cache says.
    private func hear() async throws -> AccountDeletion.SpaceHearing {
        guard let session = await parts.session() else { return .nothing }
        try check()
        let spaces = parts.spaces
        let probe = await spaces.probeSupport(capabilities: BFFCapabilities(spaces: session.spaces), hasAgent: true, force: true)
        if let error = probe.error { throw error }
        switch probe.reason {
        case .backend: return .off
        case .pds: return .unserved
        case nil:
            guard probe.supported else { return .nothing }
            try check()
            return .listed(try await spaces.listSpaces())
        }
    }

    private func known() async -> [String] {
        let flagged = parts.flags.read(parts.did).flag?.spaces ?? []
        var seen: Set<String> = []
        let all = (flagged + (await parts.knownSpaces())).filter { seen.insert($0).inserted }
        let plan = AccountDeletion.SpacePlan(listed: [], known: all, did: parts.did)
        return plan.joined + plan.own
    }

    private func spacesLeft(_ known: [String]) -> DeletionNote.Spaces { hasListed || !known.isEmpty ? .known : .perhaps }

    /// True when our server has them switched off and none was known.
    private func spaces() async throws -> Bool {
        do {
            return try await everySpace()
        } catch let error where !(error is Exit) {
            throw Exit.halt(.spaces)
        }
    }

    /// Not where they are off: none is looked for, so none is being deleted (C-283).
    private func saySpaces() async {
        if await parts.session()?.spaces != false { await say(.spaces) }
    }

    private func everySpace() async throws -> Bool {
        await saySpaces()
        let known = await known()
        // A space made while this went on is met by asking again.
        for _ in 0 ..< 3 {
            let hearing = try await spaceAsk { try await self.hear() }
            switch AccountDeletion.afterSpaces(hearing, known: known, did: parts.did) {
            case .done: return false
            case .doneOff: return true
            case .ask: throw Exit.halt(.spaces)
            case .delete(let plan) where plan.isEmpty: return false
            case .delete(let plan):
                guard try await delete(plan) else { throw Exit.halt(.spaces) }
                let spaces = parts.spaces
                let listed = try await spaceAsk { try await spaces.listSpaces() }
                if AccountDeletion.SpacePlan(listed: listed, known: [], did: parts.did).own.isEmpty { return false }
            }
        }
        throw Exit.halt(.spaces)
    }

    /// Leave the rest, and Go on without them: once, going on whatever it hears.
    private func spacesOnce() async throws -> (left: DeletionNote.Spaces?, off: Bool) {
        await saySpaces()
        once = true
        defer { once = false }
        let known = await known()
        do {
            switch AccountDeletion.afterSpaces(try await hear(), known: known, did: parts.did) {
            case .done: return (nil, false)
            case .doneOff: return (nil, true)
            case .ask: return (spacesLeft(known), false)
            case .delete(let plan):
                let gone = try await delete(plan)
                try check()
                let after = AccountDeletion.SpacePlan(listed: try await parts.spaces.listSpaces(), known: [], did: parts.did)
                return (gone && after.own.isEmpty ? nil : .known, false)
            }
        } catch Exit.stopped {
            throw Exit.stopped
        } catch {
            return (spacesLeft(known), false)
        }
    }

    /// Whether all of it went. One that doesn't go keeps none of the others,
    /// which are asked for once each from then on.
    private func delete(_ plan: AccountDeletion.SpacePlan) async throws -> Bool {
        let spaces = parts.spaces, did = parts.did
        hasListed = hasListed || !plan.unlisted.isSuperset(of: plan.joined + plan.own)
        let before = once
        defer { once = before }
        var gone = true
        for space in plan.joined {
            let went = try await goes(space, plan) {
                for collection in AccountDeletion.groupCollections {
                    var passes = 0
                    while true {
                        let rows = try await self.spaceAsk { try await spaces.listSpaceRecords(space: space, did: did, collection: collection) }
                        if rows.isEmpty { break }
                        passes += 1
                        if passes > 3 { throw Exit.halt(.spaces) }
                        for row in rows where JSText.utf8Equal(row.did, did) {
                            try await self.spaceAsk {
                                try await spaces.deleteSpaceRecord(space: space, did: did, collection: row.collection, rkey: row.rkey)
                            }
                        }
                    }
                }
            }
            if !went { (gone, once) = (false, true) }
        }
        for space in plan.own {
            // The one call here that takes others' things with it.
            guard AccountDeletion.mayDelete(space: space, did: did) else { throw Exit.halt(.spaces) }
            let went = try await goes(space, plan) { try await self.spaceAsk { try await spaces.deleteSpace(space) } }
            if !went { (gone, once) = (false, true) }
        }
        return gone
    }

    /// Whether what `delete` is about is gone. One the host never listed may
    /// have been gone before.
    private func goes(_ space: String, _ plan: AccountDeletion.SpacePlan, _ delete: () async throws -> Void) async throws -> Bool {
        do {
            try await delete()
            return true
        } catch Exit.halt(.spaces) {
            return false
        } catch let error where !(error is Exit) {
            return plan.unlisted.contains(space) && AccountDeletion.saysGone(error)
        }
    }

    /// One request about the spaces, asked again as the host's limit and the
    /// connection have it. A space the host didn't list answers for itself.
    private func spaceAsk<T: Sendable>(_ request: @escaping @Sendable () async throws -> T) async throws -> T {
        var tries = 0
        while true {
            do {
                return try await send(request)
            } catch let error where !(error is Exit) {
                if once { throw error }
                tries += 1
                let error = XRPCError(error)
                switch await after(error, of: .read, tries: tries) {
                case .waitForConnection: try await waitForConnection()
                case .wait(let seconds): try await waitForLimit(seconds)
                case .again(let seconds):
                    // It said no, and will again.
                    if let status = error.status, !isTransientStatus(status) { throw error }
                    try await pause(seconds)
                case .halt(.scope): throw Exit.halt(.scope)
                case .halt(.signedOut(let canLeave)): throw Exit.halt(.signedOut(canLeave: canLeave))
                case .halt, .oneByOne, .refused, .unanswered, .without: throw error
                }
            }
        }
    }

    // MARK: The server (§9.1)

    private enum Served {
        case done(DeletionAnswer)
        case recordsLeft([String])
    }

    /// What the call is made with is kept before it goes out, since its answer
    /// may never come; and taken away once it is known not to have worked.
    private func keepPlan(_ plan: DeletionPlan?) {
        guard parts.flags.read(parts.did).flag?.plan != plan else { return }
        parts.flags.update(parts.did) { $0.plan = plan }
    }

    private func server(_ plan: DeletionPlan, recordsKept: Bool) async throws -> Served {
        await say(.server)
        var tries = 0
        let call = parts.server
        /// An earlier one may have worked: it had no answer that says.
        var mayBeDone = parts.flags.read(parts.did).flag?.plan != nil
        while true {
            do {
                try check()
                keepPlan(plan)
                return .done(try await send { try await call(recordsKept) })
            } catch let error where !(error is Exit) {
                let error = XRPCError(error), code = error.code ?? ""
                switch AccountDeletion.serverSaid(error) {
                case .no: mayBeDone = false
                case .notThisTime: break
                case .perhaps: mayBeDone = true
                }
                if !mayBeDone { keepPlan(nil) }
                switch (error.status, code) {
                case (409, "RECORDS_LEFT") where !error.collections.isEmpty && !recordsKept: return .recordsLeft(error.collections)
                case (409, "WRONG_ACCOUNT"): throw Exit.wrongAccount
                case (409, "HOST_REFUSES"): throw Exit.halt(error.reason == "deactivated" ? .deactivated : .barred)
                case (401, "FRONTEND_SESSION_INVALID"), (nil, "ACCOUNT_CHANGED"): throw Exit.halt(.signedOut(canLeave: false))
                case (400, _), (405, _), (415, _): throw Exit.halt(.server)
                case (429, _):
                    limited += 1
                    try await waitForLimit(AccountDeletion.limitWait(error.retryAfter, times: limited))
                case (nil, _) where !(await parts.isOnline()): try await waitForConnection()
                default:
                    tries += 1
                    guard tries <= AccountDeletion.pauses.count else {
                        throw Exit.halt(code == "HOST_UNREACHABLE" ? .hostSilent : .server)
                    }
                    try await pause(AccountDeletion.pauses[tries - 1])
                }
            }
        }
    }

    // MARK: One request

    /// Whether it is still wanted: asked before every request.
    private func check() throws {
        guard !stopping, parts.flags.isFlagged(parts.did) else { throw Exit.stopped }
    }

    /// Sends one request to its answer, whatever is pressed meanwhile.
    private func send<T: Sendable>(_ request: @escaping @Sendable () async throws -> T) async throws -> T {
        try check()
        let answer = Answer<T>()
        await parts.held { await answer.keep { try await request() } }
        return try await answer.value()
    }

    /// One reading, asked again until it is answered or can't be.
    private func ask<T: Sendable>(_ request: @escaping @Sendable () async throws -> T) async throws -> T {
        var tries = 0
        while true {
            do {
                return try await send(request)
            } catch let error where !(error is Exit) {
                tries += 1
                switch await after(error, of: .read, tries: tries) {
                case .waitForConnection:
                    try await waitForConnection()
                    throw Exit.newRound
                case .wait(let seconds): try await waitForLimit(seconds)
                case .again(let seconds): try await pause(seconds)
                case .halt(let halt): throw Exit.halt(halt)
                case .oneByOne, .refused, .unanswered, .without: throw Exit.halt(.hostSilent)
                }
            }
        }
    }

    private func after(_ error: any Error, of ask: AccountDeletion.Ask, tries: Int) async -> AccountDeletion.AfterFailure {
        if XRPCError(error).status == 429 { limited += 1 }
        return AccountDeletion.afterFailure(error, of: ask, tries: tries, limited: limited, online: await parts.isOnline())
    }

    // MARK: Waiting

    private func say(_ stage: DeletionStage) async {
        self.stage = stage
        await report(stage, deleted)
    }

    /// Until it is over, or Stop.
    private func pause(_ seconds: Int) async throws {
        try check()
        let sleep = parts.sleep
        let task = Task { _ = try? await sleep(.seconds(seconds)) }
        pausing = task
        await task.value
        pausing = nil
        try check()
    }

    private func waitForLimit(_ seconds: Int) async throws {
        let before = stage
        await say(.limit(until: parts.now().addingTimeInterval(TimeInterval(seconds))))
        try await pause(seconds)
        await say(before)
    }

    /// Leaves the person's other apps their part of the account's limit.
    private func leaveRoom(_ limit: RateLimit?) async throws {
        if let seconds = AccountDeletion.roomWait(limit) { try await waitForLimit(seconds) }
    }

    /// `wake` ends a wait at once; the device is asked every few seconds too.
    private func waitForConnection() async throws {
        let before = stage
        if !(await parts.isOnline()) {
            await say(.offline)
            repeat { try await pause(5) } while !(await parts.isOnline())
        }
        await say(before)
    }
}

/// Carries a request's answer out of `Needs.held`, which returns nothing.
private actor Answer<T: Sendable> {
    private var result: Result<T, any Error>?

    func keep(_ request: @Sendable () async throws -> T) async {
        do {
            result = .success(try await request())
        } catch {
            result = .failure(error)
        }
    }

    func value() throws -> T {
        guard let result else { throw CancellationError() }
        return try result.get()
    }
}
