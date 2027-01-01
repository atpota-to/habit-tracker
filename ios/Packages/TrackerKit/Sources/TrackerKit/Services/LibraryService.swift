// Reading and writing another app's records in your own repo
// (docs/ios/port/14-books-and-films.md §2.9, §3.8; vectors §5.3;
// `src/services/libraryService.js`): Bookhive's books and Popfeed's diary,
// reviews and lists. Network only, never the outbox (architecture rule 16): a
// write here names the version it replaces (`swapRecord`), so it has to be
// sent while that version is known, and the sheet says it needs a connection
// rather than queue something that may land on top of an edit made meanwhile
// in the other app.

import Foundation

/// One collection, read whole.
public struct LibraryList: Sendable, Hashable {
    public var records: [LibraryRecord]
    /// It stopped at the most pages it reads: older records are left out.
    public var capped: Bool

    public init(records: [LibraryRecord], capped: Bool) {
        self.records = records
        self.capped = capped
    }
}

/// One write that landed.
public struct LibraryWritten: Sendable, Hashable {
    public var op: LibraryOp
    public var uri: String
    /// nil for a delete, and when the host named none.
    public var cid: String?

    public init(op: LibraryOp, uri: String, cid: String?) {
        self.op = op
        self.uri = uri
        self.cid = cid
    }
}

/// A plan that stopped part way, what it made taken back.
public struct LibraryRunFailure: Error, Sendable, Hashable {
    /// Its `code` says why: `InvalidSwap` (changed elsewhere meanwhile),
    /// `SCOPE_MISSING`, …
    public var error: XRPCError
    /// How many edits and deletes landed before it, and stay.
    public var done: Int
    /// Those, for the shelf to show.
    public var written: [LibraryWritten]

    public init(error: XRPCError, done: Int, written: [LibraryWritten] = []) {
        self.error = error
        self.done = done
        self.written = written
    }
}

public enum LibraryRunResult: Sendable, Hashable {
    case ok(written: [LibraryWritten])
    case failed(LibraryRunFailure)

    /// What is in the repo because of it, whether it went to its end or not.
    public var written: [LibraryWritten] {
        switch self {
        case .ok(let written): written
        case .failed(let failure): failure.written
        }
    }
}

/// `writeWords`: a write that failed, in words for the person.
public enum LibraryWriteWords {
    /// `code` is the error's, `app` the library's ("Bookhive").
    public static func words(code: String?, app: String, online: Bool) -> String {
        switch code {
        case "InvalidSwap": "It changed in \(app) while this was open. Close it and try again."
        case "SCOPE_MISSING": "Let \(AppInfo.name) save to \(app) first."
        case "FRONTEND_SESSION_INVALID", "OAUTH_SESSION_MISSING": "Sign in again first, then try once more."
        default: online ? "That didn’t save. Check your connection and try again."
            : "You’re offline. This needs a connection."
        }
    }
}

public enum LibraryService {
    /// The most pages read for one collection.
    public static let maxPages = 40
    /// Records a page.
    public static let pageSize = 100
    /// The most bytes a cover holds: Bookhive's blob takes a million.
    static let maxCoverBytes = 950_000

    // MARK: Reading

    /// Every record in one of the account's collections. A row with no
    /// address or no record in it is left out. A page that fails fails the
    /// read, so what came before it is never taken for all there is.
    @concurrent public static func listAll(_ agent: any RepoAgent, did: String, collection: String,
                                           maxPages: Int = LibraryService.maxPages) async throws -> LibraryList {
        var list = LibraryList(records: [], capped: false)
        guard maxPages > 0 else { return LibraryList(records: [], capped: true) }
        var pages = 0
        try await eachCursor { cursor in
            let answer = try await agent.query("com.atproto.repo.listRecords", params: [
                ("repo", .string(did)), ("collection", .string(collection)), ("limit", .int(pageSize)),
                ("cursor", cursor.map(QueryValue.string)),
            ], atprotoProxy: nil)
            // An answer that names no records has none; one that isn't an answer fails the read.
            let rows = try answer.answered("listRecords")["records"] == nil ? [] : answer.page("records", of: "listRecords")
            list.records += rows.compactMap(record)
            pages += 1
            guard rows.count >= pageSize, let next = answer.nextCursor else { return nil }
            list.capped = pages >= maxPages
            return list.capped ? nil : next
        }
        return list
    }

    private static func record(_ row: JSONValue) -> LibraryRecord? {
        guard let row = row.objectValue, let uri = named(row["uri"]), let value = row["value"]?.objectValue else { return nil }
        return LibraryRecord(uri: uri, cid: named(row["cid"]), value: value)
    }

    /// Several collections at once. One that fails fails them all.
    public static func listCollections(_ agent: any RepoAgent, did: String,
                                       collections: [String]) async throws -> [String: LibraryList] {
        try await withThrowingTaskGroup(of: (String, LibraryList).self) { group in
            for collection in collections {
                group.addTask { (collection, try await listAll(agent, did: did, collection: collection)) }
            }
            return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
    }

    // MARK: Writing

    /// Runs a plan's writes in order. The first to fail stops it, and what
    /// this run made is deleted again, newest first, so a film half saved
    /// leaves nothing; an edit or a delete that already landed stays (there is
    /// no old version to put back blind).
    ///
    /// Once begun it goes on to its end, whoever asked for it: a caller that
    /// has gone away never leaves half of it behind.
    public static func run(_ agent: any RepoAgent, did: String, ops: [LibraryOp]) async -> LibraryRunResult {
        await Task { await runToEnd(agent, did: did, ops: ops) }.value
    }

    private static func runToEnd(_ agent: any RepoAgent, did: String, ops: [LibraryOp]) async -> LibraryRunResult {
        var written: [LibraryWritten] = []
        for op in ops {
            do {
                written.append(try await write(agent, did: did, op))
            } catch {
                for made in written.reversed() where made.op.op == .create {
                    let undo = LibraryOp(op: .delete, collection: made.op.collection, rkey: made.op.rkey)
                    _ = try? await write(agent, did: did, undo)
                }
                let kept = written.filter { $0.op.op != .create }
                return .failed(LibraryRunFailure(error: XRPCError(error), done: kept.count, written: kept))
            }
        }
        return .ok(written: written)
    }

    private static func write(_ agent: any RepoAgent, did: String, _ op: LibraryOp) async throws -> LibraryWritten {
        var input: JSONObject = ["repo": .string(did), "collection": .string(op.collection), "rkey": .string(op.rkey)]
        if op.op != .delete { input["record"] = op.record.map(JSONValue.object) }
        if op.op != .create, let swap = op.swap, !swap.isEmpty { input["swapRecord"] = .string(swap) }
        let answer = try await agent.procedure("com.atproto.repo.\(op.op.rawValue)Record", input: input).objectValue
        let at = "at://\(did)/\(op.collection)/\(op.rkey)"
        guard op.op != .delete else { return LibraryWritten(op: op, uri: at, cid: nil) }
        return LibraryWritten(op: op, uri: named(answer?["uri"]) ?? at, cid: named(answer?["cid"]))
    }

    /// A catalogue's cover as a blob in the account's repo, as Bookhive keeps
    /// one (JPEG or PNG, under 1 MB); nil when it can't be fetched, isn't one
    /// or is too big. Never stops a save.
    public static func uploadCover(_ agent: any RepoAgent, transport: any HTTPTransport, url: String?) async -> JSONValue? {
        guard let url, url.utf8.starts(with: "https://".utf8), let address = URL(string: url) else { return nil }
        do {
            let cover = try await transport.send(HTTPRequest(method: .GET, url: address))
            // The type alone: with a parameter (`; charset=…`) it is no longer one of the two, as on the web.
            let parts = (cover.header("content-type") ?? "").lowercased().split(separator: ";").map { JSText.trim(String($0)) }
            guard cover.ok, let type = parts.first, type == "image/png" || type == "image/jpeg",
                  parts.dropFirst().allSatisfy(\.isEmpty), cover.body.count <= maxCoverBytes else { return nil }
            return Library.truthy(try await agent.uploadBlob(cover.body, encoding: type).objectValue?["blob"])
        } catch {
            return nil
        }
    }

    /// `x || null` where only a text will do.
    private static func named(_ v: JSONValue?) -> String? {
        v?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }
}
