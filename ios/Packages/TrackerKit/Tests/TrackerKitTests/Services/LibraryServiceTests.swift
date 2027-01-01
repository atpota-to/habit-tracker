// Another app's records, read and written (docs/ios/port/
// 14-books-and-films.md §5.3, every row; scripts/check-library.mjs L319 to
// L322; `src/services/libraryService.js`). `ScriptedRepoAgent` is the host and
// `MockTransport` a catalogue's covers.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@Suite struct LibraryServiceTests {
    static let did = "did:plc:reader"
    static let swapped = XRPCError(status: 400, code: "InvalidSwap", message: "Record was at bafyx")

    static func at(_ rkey: String) -> String { "at://did:plc:reader/a.b.c/\(rkey)" }
    static func create(_ rkey: String) -> LibraryOp { LibraryOp(op: .create, collection: "a.b.c", rkey: rkey, record: ["n": 1]) }
    static func put(_ rkey: String, _ swap: String? = nil) -> LibraryOp {
        LibraryOp(op: .put, collection: "a.b.c", rkey: rkey, record: ["n": 2], swap: swap)
    }
    static func delete(_ rkey: String, _ swap: String? = nil) -> LibraryOp {
        LibraryOp(op: .delete, collection: "a.b.c", rkey: rkey, swap: swap)
    }
    static let plan = [create("r1"), create("r2"), put("r3", "old")]

    /// "create r1", "put r3 old", "delete r2 -".
    static func words(_ call: ScriptedRepoAgent.Call) -> String {
        let method = call.nsid.replacingOccurrences(of: "com.atproto.repo.", with: "").replacingOccurrences(of: "Record", with: "")
        let rkey = call.input["rkey"]?.stringValue ?? "?"
        return method == "create" ? "create \(rkey)" : "\(method) \(rkey) \(call.input["swapRecord"]?.stringValue ?? "-")"
    }

    /// A host where the calls `refused` names throw; what it is sent, in words.
    static func host(_ refused: [String: XRPCError] = [:], bare: Bool = false) -> ScriptedRepoAgent {
        ScriptedRepoAgent { call in
            if let error = refused[words(call)] { throw error }
            if call.nsid.hasSuffix("deleteRecord") || (bare && !call.nsid.hasSuffix("putRecord")) { return [:] }
            return ["uri": .string(at(call.input["rkey"]?.stringValue ?? "")), "cid": call.nsid.hasSuffix("putRecord") ? "c2" : "c"]
        }
    }

    private static func run(_ host: ScriptedRepoAgent, _ ops: [LibraryOp] = plan) async -> (result: LibraryRunResult, calls: [String]) {
        let result = await LibraryService.run(host, did: did, ops: ops)
        return (result, host.calls.map(words))
    }

    private static func failed(_ error: XRPCError, written: [LibraryWritten] = []) -> LibraryRunResult {
        .failed(LibraryRunFailure(error: error, done: written.count, written: written))
    }

    // MARK: run

    @Test func inOrder() async {                                                                                // 1
        let ran = await Self.run(Self.host())
        #expect(ran.calls == ["create r1", "create r2", "put r3 old"])
        #expect(ran.result == .ok(written: [
            LibraryWritten(op: Self.plan[0], uri: Self.at("r1"), cid: "c"),
            LibraryWritten(op: Self.plan[1], uri: Self.at("r2"), cid: "c"),
            LibraryWritten(op: Self.plan[2], uri: Self.at("r3"), cid: "c2"),
        ]))
        let none = await Self.run(Self.host(), [])                                                              // 9
        #expect(none.result == .ok(written: []) && none.calls.isEmpty)
    }

    @Test func aRefusedPutUndoesTheCreates() async {                                                            // 2, 3, 7
        let undone = ["create r1", "create r2", "put r3 old", "delete r2 -", "delete r1 -"]
        let ran = await Self.run(Self.host(["put r3 old": Self.swapped]))
        #expect(ran.calls == undone && ran.result == Self.failed(Self.swapped))
        let scope = XRPCError(status: 403, code: "SCOPE_MISSING", message: "no", collection: "a.b.c", actions: ["update"])
        let missing = await Self.run(Self.host(["put r3 old": scope]))
        #expect(missing.calls == undone && missing.result == Self.failed(scope))
        let down = XRPCError(status: 502, code: nil, message: "down")
        let stuck = await Self.run(Self.host(["put r3 old": scope, "delete r2 -": down, "delete r1 -": down]))
        #expect(stuck.calls == undone && stuck.result == Self.failed(scope))
    }

    @Test func aRefusedCreate() async {                                                                         // 4, 5
        let first = await Self.run(Self.host(["create r1": Self.swapped]))
        #expect(first.calls == ["create r1"] && first.result == Self.failed(Self.swapped))
        let second = await Self.run(Self.host(["create r2": Self.swapped]))
        #expect(second.calls == ["create r1", "create r2", "delete r1 -"] && second.result == Self.failed(Self.swapped))
    }

    @Test func whatLandedStays() async {                                                                        // 6
        let ran = await Self.run(Self.host(["delete d1 s2": Self.swapped]), [Self.put("p1", "s1"), Self.create("r1"), Self.delete("d1", "s2")])
        #expect(ran.calls == ["put p1 s1", "create r1", "delete d1 s2", "delete r1 -"])
        #expect(ran.result == Self.failed(Self.swapped, written: [LibraryWritten(op: Self.put("p1", "s1"), uri: Self.at("p1"), cid: "c2")]))
    }

    @Test func anAnswerThatNamesNothing() async {                                                               // 8
        let ops = [Self.create("r1"), Self.delete("d1"), Self.put("p1")]
        let ran = await Self.run(Self.host(bare: true), ops)
        #expect(ran.result == .ok(written: [
            LibraryWritten(op: ops[0], uri: Self.at("r1"), cid: nil),
            LibraryWritten(op: ops[1], uri: Self.at("d1"), cid: nil),
            LibraryWritten(op: ops[2], uri: Self.at("p1"), cid: "c2"),
        ]))
        for answer: JSONValue in [[:], .null, ["uri": "", "cid": ""], ["uri": 3, "cid": 4]] {
            let put = await Self.run(ScriptedRepoAgent { _ in answer }, [Self.put("p1")])
            #expect(put.result == .ok(written: [LibraryWritten(op: Self.put("p1"), uri: Self.at("p1"), cid: nil)]))
        }
    }

    @Test func whatIsSent() async {                                                                             // 10
        let host = Self.host()
        _ = await LibraryService.run(host, did: Self.did, ops: Self.plan + [Self.put("p", ""), Self.put("q"), Self.delete("d", "s"), Self.delete("e", "")])
        func input(_ rkey: String, _ more: JSONObject = [:]) -> JSONObject {
            ["repo": "did:plc:reader", "collection": "a.b.c", "rkey": .string(rkey)].merging(more) { $1 }
        }
        #expect(host.calls == [
            .init(nsid: "com.atproto.repo.createRecord", input: input("r1", ["record": ["n": 1]])),
            .init(nsid: "com.atproto.repo.createRecord", input: input("r2", ["record": ["n": 1]])),
            .init(nsid: "com.atproto.repo.putRecord", input: input("r3", ["record": ["n": 2], "swapRecord": "old"])),
            .init(nsid: "com.atproto.repo.putRecord", input: input("p", ["record": ["n": 2]])),
            .init(nsid: "com.atproto.repo.putRecord", input: input("q", ["record": ["n": 2]])),
            .init(nsid: "com.atproto.repo.deleteRecord", input: input("d", ["swapRecord": "s"])),
            .init(nsid: "com.atproto.repo.deleteRecord", input: input("e")),
        ])
        // The version a create carries, which no plan gives one, isn't sent.
        let made = Self.host()
        _ = await LibraryService.run(made, did: Self.did, ops: [LibraryOp(op: .create, collection: "a.b.c", rkey: "r", record: [:], swap: "x")])
        #expect(made.calls.map(\.input) == [input("r", ["record": [:]])])
    }

    /// An error that isn't the host's keeps its words, with no code.
    @Test func noAnswerAtAll() async {
        let host = ScriptedRepoAgent { _ in throw HTTPStatusError(status: 502, message: "down") }
        #expect(await Self.run(host).result == Self.failed(XRPCError(status: 502, code: nil, message: "down")))
    }

    /// The sheet that asked goes away part way: the plan is still finished.
    @Test func aCallerThatWentAway() async {
        let host = ScriptedRepoAgent { call in
            try Task.checkCancellation()
            if call.nsid.hasSuffix("putRecord") { throw Self.swapped }
            return [:]
        }
        let save = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await LibraryService.run(host, did: Self.did, ops: Self.plan)
        }
        #expect(await save.value == Self.failed(Self.swapped))
        #expect(host.calls.map(Self.words) == ["create r1", "create r2", "put r3 old", "delete r2 -", "delete r1 -"])
    }

    // MARK: listAll

    private static func recs(_ n: Int, _ from: Int = 0) -> [JSONValue] {
        (from ..< from + n).map { i in
            var row: JSONObject = ["uri": .string("at://did:plc:reader/a.b.c/\(i)"), "value": ["i": .int(i)]]
            if i % 2 == 1 { row["cid"] = .string("c\(i)") }
            return .object(row)
        }
    }
    private static func page(_ rows: [JSONValue], _ cursor: String? = nil) -> JSONValue {
        var page: JSONObject = ["records": .array(rows)]
        page["cursor"] = cursor.map(JSONValue.string)
        return .object(page)
    }
    private static func pages(_ pages: JSONValue...) -> ScriptedRepoAgent {
        let left = Mutex(pages)
        return ScriptedRepoAgent { _ in
            guard let page = left.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) else {
                throw XRPCError(status: nil, code: nil, message: "boom")
            }
            return page
        }
    }
    private static func listed(_ host: ScriptedRepoAgent, maxPages: Int = LibraryService.maxPages) async throws -> LibraryList {
        try await LibraryService.listAll(host, did: did, collection: "a.b.c", maxPages: maxPages)
    }

    @Test func onePage() async throws {                                                                         // 11, 16
        let host = Self.pages(Self.page(Self.recs(2) + [["uri": "x"], ["value": [:]], .null, ["uri": "", "value": [:]], ["uri": 1, "value": [:]],
                                                       ["uri": "x", "value": "text"]], "c1"))
        #expect(try await Self.listed(host) == LibraryList(records: [
            LibraryRecord(uri: Self.at("0"), value: ["i": 0]), LibraryRecord(uri: Self.at("1"), cid: "c1", value: ["i": 1]),
        ], capped: false))
        #expect(host.calls == [.init(nsid: "com.atproto.repo.listRecords", input: ["repo": "did:plc:reader", "collection": "a.b.c", "limit": 100])])
        for none: JSONValue in [[:], ["records": .null], ["records": []]] {
            #expect(try await Self.listed(Self.pages(none)) == LibraryList(records: [], capped: false))
        }
    }

    @Test func pageByPage() async throws {                                                                      // 12, 13, 14
        let three = Self.pages(Self.page(Self.recs(100), "c1"), Self.page(Self.recs(100, 100), "c2"), Self.page(Self.recs(3, 200), "c3"))
        let all = try await Self.listed(three)
        #expect(all.records.count == 203 && !all.capped && all.records.last?.value == ["i": 202])
        #expect(three.calls.map { $0.input["cursor"] } == [nil, "c1", "c2"])
        let ended = Self.pages(Self.page(Self.recs(100), "c1"), Self.page(Self.recs(100, 100), ""))
        let two = try await Self.listed(ended)
        #expect(ended.calls.count == 2 && two.records.count == 200 && !two.capped)
        let busy = Self.pages(Self.page(Self.recs(100), "c1"), Self.page(Self.recs(100, 100), "c2"))
        let capped = try await Self.listed(busy, maxPages: 2)
        #expect(busy.calls.count == 2 && capped.records.count == 200 && capped.capped)
        // The rows left out of a full page still make it one.
        let odd = Self.pages(Self.page(Self.recs(99) + [.null], "c1"), Self.page(Self.recs(1, 99)))
        #expect(try await Self.listed(odd).records.count == 100)
        let unread = Self.pages()
        #expect(try await Self.listed(unread, maxPages: 0) == LibraryList(records: [], capped: true) && unread.calls.isEmpty)
        #expect(LibraryService.maxPages == 40 && LibraryService.pageSize == 100)                                // 17
    }

    /// A failed read is never none.
    @Test func aPageThatFails() async {                                                                         // 15
        await #expect(throws: XRPCError(status: nil, code: nil, message: "boom")) {
            try await Self.listed(Self.pages(Self.page(Self.recs(100), "c1")))
        }
        for wrong: JSONValue in [.null, "nope", ["records": "nope"]] {
            await #expect(throws: XRPCError.self) { try await Self.listed(Self.pages(wrong)) }
        }
        // The same page over and over would be counted as many records.
        let circle = Self.pages(Self.page(Self.recs(100), "c1"), Self.page(Self.recs(100), "c1"), Self.page(Self.recs(1)))
        await #expect(throws: XRPCError.self) { try await Self.listed(circle) }
        #expect(circle.calls.count == 2)
    }

    @Test func severalAtOnce() async throws {                                                                   // 18
        @Sendable func row(_ call: ScriptedRepoAgent.Call) -> JSONValue {
            ["uri": .string("at://did:plc:reader/\(call.input["collection"]?.stringValue ?? "")/1"), "value": [:]]
        }
        let both = try await LibraryService.listCollections(ScriptedRepoAgent { ["records": [row($0)]] }, did: Self.did, collections: ["x.a", "x.b"])
        #expect(both == ["x.a": LibraryList(records: [LibraryRecord(uri: "at://did:plc:reader/x.a/1", value: [:])], capped: false),
                         "x.b": LibraryList(records: [LibraryRecord(uri: "at://did:plc:reader/x.b/1", value: [:])], capped: false)])
        await #expect(throws: Self.swapped) {
            try await LibraryService.listCollections(ScriptedRepoAgent { call in
                if call.input["collection"] == "x.b" { throw Self.swapped }
                return ["records": [row(call)]]
            }, did: Self.did, collections: ["x.a", "x.b"])
        }
    }

    // MARK: uploadCover

    /// The account's host keeping what it is sent.
    private static let blobs = ScriptedRepoAgent { call in
        ["blob": ["$type": "blob", "ref": ["$link": "bafy"], "mimeType": call.input["mimeType"] ?? .null, "size": call.input["size"] ?? .null]]
    }
    private static func cover(_ type: String?, _ bytes: Int, status: Int = 200, to host: ScriptedRepoAgent = blobs) async -> JSONValue? {
        let net = MockTransport(.response(HTTPResponse(status: status, headers: type.map { ["Content-Type": $0] } ?? [:], body: Data(count: bytes))))
        let blob = await LibraryService.uploadCover(host, transport: net, url: "https://c/x.jpg")
        #expect(net.urls == ["https://c/x.jpg"] && net.requests[0].headers.isEmpty)
        return blob
    }
    private static func blob(_ type: String, _ size: Int) -> JSONValue {
        ["$type": "blob", "ref": ["$link": "bafy"], "mimeType": .string(type), "size": .int(size)]
    }

    @Test func aCover() async {                                                                                 // 19, 20
        #expect(await Self.cover("image/jpeg", 1000) == Self.blob("image/jpeg", 1000))
        #expect(await Self.cover("image/png", 950_000) == Self.blob("image/png", 950_000))
        #expect(await Self.cover(" IMAGE/PNG ; ", 1) == Self.blob("image/png", 1))
    }

    @Test func notACover() async {                                                                              // 21, 22, 23
        #expect(await Self.cover("image/png", 950_001) == nil)
        #expect(await Self.cover("image/gif", 10) == nil)
        #expect(await Self.cover(nil, 10) == nil)
        #expect(await Self.cover("image/png", 10, status: 404) == nil)
        #expect(await Self.cover("image/jpeg; charset=binary", 10) == nil)
        let silent = MockTransport()
        for url in ["http://c/x.jpg", "", "HTTPS://c/x.jpg", nil] {
            #expect(await LibraryService.uploadCover(Self.blobs, transport: silent, url: url) == nil)
        }
        #expect(silent.requests.isEmpty)
        #expect(await LibraryService.uploadCover(Self.blobs, transport: MockTransport(.offline), url: "https://c/x.jpg") == nil)
        // A host that refuses it, or answers without it.
        #expect(await Self.cover("image/png", 10, to: ScriptedRepoAgent { _ in throw Self.swapped }) == nil)
        #expect(await Self.cover("image/png", 10, to: ScriptedRepoAgent { _ in ["blob": .null] }) == nil)
    }

    // MARK: The words

    @Test func whatAFailedWriteSays() {                                                                         // 24 to 28
        func words(_ code: String?, _ app: String = "Popfeed", online: Bool = true) -> String {
            LibraryWriteWords.words(code: code, app: app, online: online)
        }
        #expect(words("InvalidSwap") == "It changed in Popfeed while this was open. Close it and try again.")
        #expect(words("SCOPE_MISSING") == "Let Ethogram save to Popfeed first.")
        #expect(words("FRONTEND_SESSION_INVALID") == "Sign in again first, then try once more.")
        #expect(words("OAUTH_SESSION_MISSING") == "Sign in again first, then try once more.")
        #expect(words("Other") == "That didn’t save. Check your connection and try again.")
        #expect(words(nil, "Bookhive") == "That didn’t save. Check your connection and try again.")
        #expect(words("Other", online: false) == "You’re offline. This needs a connection.")
        #expect(words("InvalidSwap", online: false) == words("InvalidSwap"))
    }
}
