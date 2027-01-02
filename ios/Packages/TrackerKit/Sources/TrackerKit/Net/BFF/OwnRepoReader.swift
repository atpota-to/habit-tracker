// Net/BFF/OwnRepoReader.swift (owner 03; docs/ios/port/03-services.md §3.5a;
// `src/services/ownRepo.js#ownRepoReader`): the account's own public records,
// read straight from its host.
//
// A public repo needs no sign-in to read, and its host answers any page, so
// the app asks it itself: a plain GET to the address the session's answer gave
// (`BFFClient.pds`). Through the backend every page would cost a check of the
// session first, and the same question to the same host.
//
// Only a page of the collection asked for, the record asked for, or the host's
// own "there is no such record" is taken from it. Anything else (no answer, a
// page of HTML, a rate limit, a repo it says it doesn't have) is asked again
// through the backend, as is the rest of that load: a read that failed is
// never an empty one.
//
// The records come as they were written, the person's own. They must never go
// through `JSONValue.foreign`, as other people's do (`IdentityResolver`): a
// long title it cut short would be written back short.
//
// A session that ended isn't noticed by a read that carries none. A load that
// isn't the launch's asks about it beside its reads (`stands`), and drops them
// when it has. Writes, and everything in a space, stay with the backend, which
// holds the keys.

import Foundation
import Synchronization

/// One load's, or one listing's.
final class OwnRepoReader: RepoAgent {
    /// How long the host may send nothing, and how long a whole answer may
    /// take: a dozen pages side by side share the line, and on a slow one each
    /// can be a long time on its way. The backend is asked after that, and it
    /// has its own ways to give up.
    static let idle: TimeInterval = 10
    static let whole: TimeInterval = 40
    static let pageSize = 100

    private let host: String
    private let did: String
    private let transport: any HTTPTransport
    private let proxied: any RepoAgent
    private let isSignedIn: @Sendable () async -> Bool
    private let asksHost = Switch()
    /// Whether the session it reads for still stands, and its host is still
    /// that one.
    let stands: @Sendable () async -> Bool

    /// - Parameters:
    ///   - host: the origin of `did`'s host, as `BFFClient.pds` has it.
    ///   - proxied: what answers everything it doesn't ask the host.
    ///   - isSignedIn: whether the app is still in that account. A load of one
    ///     it left asks nothing more.
    init(host: String, did: String, transport: any HTTPTransport, proxied: any RepoAgent,
         isSignedIn: @escaping @Sendable () async -> Bool, stands: @escaping @Sendable () async -> Bool) {
        self.host = host
        self.did = did
        self.transport = transport
        self.proxied = proxied
        self.isSignedIn = isSignedIn
        self.stands = stands
    }

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        if atprotoProxy == nil, let answer = try await straight(nsid, params) { return answer }
        return try await proxied.query(nsid, params: params, atprotoProxy: atprotoProxy)
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        try await proxied.queryOrdered(nsid, params: params, atprotoProxy: atprotoProxy)
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue { try await proxied.procedure(nsid, input: input) }

    func limited(_ nsid: String, input: JSONObject) async throws -> (output: JSONValue, limit: RateLimit?) {
        try await proxied.limited(nsid, input: input)
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue { try await proxied.uploadBlob(bytes, encoding: encoding) }

    // MARK: The host's answer

    /// What the host says; nil, and it is not asked again, when that isn't an
    /// answer. Off the caller's actor: a page of someone's records can be large.
    @concurrent private func straight(_ nsid: String, _ params: QueryItems) async throws -> JSONValue? {
        guard asksHost.isOn, let asked = Asked(nsid, params), JSText.utf8Equal(asked.repo, did),
              let url = URL(string: "\(host)/xrpc/\(nsid)?\(FormURLEncoding.query(items: params))") else { return nil }
        guard await isSignedIn() else { throw XRPCError.notAuthenticated }
        // No header of ours, and no token: the host is only asked what anyone may ask it.
        let answer = try? await transport.send(HTTPRequest(method: .GET, url: url, timeout: Self.whole, idle: Self.idle))
        try Task.checkCancellation()
        let said = try? answer?.json()
        if let answer, let said {
            if answer.ok {
                if asked.isAnswered(by: said) { return said }
            } else if asked.rkey != nil {
                let code = said.objectValue?["error"]?.stringValue, message = said.objectValue?["message"]?.stringValue
                var refusal = XRPCError(status: answer.status, code: code, message: message ?? code ?? "")
                if refusal.isRecordNotFound {
                    refusal.code = "RecordNotFound"
                    throw refusal
                }
            }
        }
        asksHost.turnOff()
        return nil
    }

    /// The two questions the host is asked, and whether an answer is one.
    private struct Asked {
        let repo: String, collection: String
        /// nil: a page of the collection.
        let rkey: String?

        init?(_ nsid: String, _ params: QueryItems) {
            func text(_ name: String) -> String? { params.first { $0.0 == name }?.1?.text }
            guard let repo = text("repo"), let collection = text("collection") else { return nil }
            switch nsid {
            case "com.atproto.repo.listRecords": rkey = nil
            case "com.atproto.repo.getRecord":
                guard let named = text("rkey") else { return nil }
                rkey = named
            default: return nil
            }
            (self.repo, self.collection) = (repo, collection)
        }

        func isAnswered(by said: JSONValue) -> Bool {
            guard let said = said.objectValue else { return false }
            let under = "at://\(repo)/\(collection)/"
            if let rkey {
                return said["uri"]?.stringValue.map { JSText.utf8Equal($0, under + rkey) } == true && said["value"]?.objectValue != nil
            }
            guard let rows = said["records"]?.arrayValue, said["cursor"].map({ $0.isNull || $0.stringValue != nil }) ?? true else { return false }
            return rows.allSatisfy { row in
                guard let row = row.objectValue, row["value"]?.objectValue != nil else { return false }
                return row["uri"]?.stringValue?.utf8.starts(with: under.utf8) == true
            }
        }
    }

    // MARK: In ranges

    /// On most hosts a cursor is only the key to go on below, so one can be
    /// made up and a listing started part way down. That a host's cursors are
    /// keys is never assumed. The first page is read with no cursor, and it
    /// has to be full, go down key by key and give its last key as its cursor;
    /// every page after it has to hold to the same, and each range has to walk
    /// down to the very row the one below it started with, so that no gap
    /// between two can go unseen. Where any of it fails, nothing read that way
    /// is kept and the list is walked a page at a time. Never through the
    /// backend, which has a session to check for every call.
    func listInRanges(repo: String, collection: String, cuts: @escaping @Sendable () async -> [String]) async throws -> ListRecordsOutput? {
        guard let first = try await page(repo, collection, below: nil) else { return nil }
        let keys = Self.keys(first)
        guard keys.count >= Self.pageSize, Self.goDown(keys), let last = keys.last, Self.isSame(first.cursor, last) else { return first }
        let lower = Set(await cuts()).filter { Self.isBelow($0, last) }.sorted { Self.isBelow($1, $0) }
        let starts = [last] + lower
        let isWhole = Switch()
        let ranges = try await withThrowingTaskGroup(of: (Int, Range?).self) { group in
            for (i, start) in starts.enumerated() {
                let floor = i + 1 < starts.count ? starts[i + 1] : ""
                group.addTask { (i, try await self.walk(repo, collection, from: start, to: floor, while: isWhole)) }
            }
            var out = [Range?](repeating: nil, count: starts.count)
            for try await (i, range) in group { out[i] = range }
            return out.compactMap(\.self)
        }
        guard ranges.count == starts.count,
              zip(ranges, ranges.dropFirst()).allSatisfy({ Self.isSame($0.under, $1.top) }) else { return nil }
        return ListRecordsOutput(records: first.records + ranges.flatMap(\.records))
    }

    private struct Range: Sendable {
        var records: [ListedRecord] = []
        /// The first key it met; nil for none.
        var top: String?
        /// The first one under its floor; nil when the list ended above it.
        var under: String?
    }

    /// From below `start` down to `floor`; nil when a page of it was in doubt,
    /// which stops the others too.
    private func walk(_ repo: String, _ collection: String, from start: String, to floor: String, while isWhole: Switch) async throws -> Range? {
        var range = Range(), cursor = start, isFirst = true
        while isWhole.isOn {
            guard let page = try await page(repo, collection, below: cursor) else { break }
            let keys = Self.keys(page)
            guard Self.goDown([cursor] + keys), page.cursor == nil || Self.isSame(page.cursor, keys.last) else { break }
            if isFirst { range.top = keys.first }
            isFirst = false
            if let under = keys.firstIndex(where: { Self.isBelow($0, floor) }) {
                range.records += page.records[..<under]
                range.under = keys[under]
                return range
            }
            range.records += page.records
            guard !keys.isEmpty, let next = page.cursor else { return range }
            cursor = next
        }
        isWhole.turnOff()
        return nil
    }

    private func page(_ repo: String, _ collection: String, below cursor: String?) async throws -> ListRecordsOutput? {
        try await straight("com.atproto.repo.listRecords", [
            ("repo", .string(repo)), ("collection", .string(collection)), ("limit", .int(Self.pageSize)),
            ("cursor", cursor.map(QueryValue.string)),
        ]).map(ListRecordsOutput.init(json:))
    }

    private static func keys(_ page: ListRecordsOutput) -> [String] {
        page.records.map { String($0.uri[($0.uri.utf8.lastIndex(of: UInt8(ascii: "/")).map($0.uri.utf8.index(after:)) ?? $0.uri.startIndex)...]) }
    }

    /// Whether each key is below the one before it.
    private static func goDown(_ keys: [String]) -> Bool { zip(keys, keys.dropFirst()).allSatisfy { isBelow($1, $0) } }

    /// As the host sorts them: by their bytes.
    private static func isBelow(_ a: String, _ b: String) -> Bool { a.utf8.lexicographicallyPrecedes(b.utf8) }

    private static func isSame(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return JSText.utf8Equal(a, b)
    }

    /// On until something turns it off, for good.
    private final class Switch: Sendable {
        private let on = Mutex(true)
        var isOn: Bool { on.withLock { $0 } }
        func turnOff() { on.withLock { $0 = false } }
    }
}
