// 03-services.md §3.5 and §2.4.5: what each typed call sends through the proxy
// and reads back, and the in-memory repo the other tests use.

import Foundation
import Testing
@testable import TrackerKit

struct RepoAgentTests {
    private static let me = "did:plc:x"
    private static let space = "at:space/did:plc:x/app.ethogram.group/3k"

    /// What one call sent, `GET nsid?query` or `POST nsid body` (its keys in
    /// order), and what it read back.
    private func sent<T>(_ answer: JSONValue = [:], _ call: (XRPCAgent) async throws -> T) async throws -> (String, T) {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "data": answer]))
        let read = try await call(rig.client.agent)
        let r = try #require(rig.net.requests.last)
        #expect(r.path == "/oauth/proxy")
        let nsid = r.headers["X-XRPC-Method"] ?? ""
        if r.method == .GET { return ("GET \(nsid)?\(r.url.query(percentEncoded: true) ?? "")", read) }
        let sorted = JSONEncoder()
        sorted.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return ("POST \(nsid) \(String(decoding: try sorted.encode(#require(r.bodyJSON)), as: UTF8.self))", read)
    }

    @Test func writesRecords() async throws {
        let (me, entry) = (Self.me, "app.ethogram.entry")
        let created = try await sent(["uri": "at://1", "cid": "c"]) { try await $0.createRecord(["collection": "a.b.c"]) }
        #expect(created.0 == #"POST com.atproto.repo.createRecord {"collection":"a.b.c"}"#)
        #expect(created.1 == WriteOutput(uri: "at://1", cid: "c"))
        let put = try await sent(.null) { try await $0.putRecord(repo: me, collection: entry, rkey: "1", record: ["n": 1]) }
        #expect(put.0 == #"POST com.atproto.repo.putRecord {"collection":"app.ethogram.entry","record":{"n":1},"repo":"did:plc:x","rkey":"1"}"#)
        #expect(put.1 == WriteOutput())
        // Over the version it names, or none yet.
        for (swap, named) in [(SwapRecord.version("c1"), #""c1""#), (.absent, "null")] {
            let over = try await sent { try await $0.putRecord(repo: me, collection: entry, rkey: "1", record: [:], swap: swap) }
            #expect(over.0 == #"POST com.atproto.repo.putRecord {"collection":"app.ethogram.entry","record":{},"repo":"did:plc:x","rkey":"1","swapRecord":\#(named)}"#)
        }
        let deleted = try await sent { try await $0.deleteRecord(repo: me, collection: entry, rkey: "1") }
        #expect(deleted.0 == #"POST com.atproto.repo.deleteRecord {"collection":"app.ethogram.entry","repo":"did:plc:x","rkey":"1"}"#)
    }

    /// What the backend says of the host's limit comes back with either put
    /// (26-health-history.md §5.4), and with neither when it says nothing.
    @Test func whereTheLimitStands() async throws {
        let rig = await BFFRig.signedIn(), limit = RateLimit(limit: 5000, remaining: 12, resetIn: 340)
        let said: JSONValue = ["limit": 5000, "remaining": 12, "resetIn": 340]
        rig.net.enqueue(.json(["success": true, "data": ["uri": "at://1"], "limit": said]), .json(["success": true, "data": ["uri": "at://2"], "limit": said]),
                        .json(["success": true, "data": [:]]))
        let agent = rig.client.agent
        #expect(try await agent.putRecord(repo: Self.me, collection: "a.b.c", rkey: "1", record: [:]) == WriteOutput(uri: "at://1", limit: limit))
        let inSpace = try await agent.limitedSpacePut(space: Self.space, repo: Self.me, collection: "a.b.c", rkey: "1", record: [:])
        #expect(inSpace.output == ["uri": "at://2"] && inSpace.limit == limit)
        #expect(try await agent.putRecord(repo: Self.me, collection: "a.b.c", rkey: "1", record: [:]).limit == nil)
    }

    @Test func readsRecords() async throws {
        let (me, entry) = (Self.me, "app.ethogram.entry")
        let one = try await sent(["uri": "at://1", "value": ["n": 1]]) { try await $0.getRecord(repo: me, collection: entry, rkey: "self") }
        #expect(one.0 == "GET com.atproto.repo.getRecord?repo=did%3Aplc%3Ax&collection=app.ethogram.entry&rkey=self")
        #expect(one.1 == GetRecordOutput(uri: "at://1", value: ["n": 1]))
        let page = try await sent([
            "records": [["uri": "at://1", "cid": "c", "value": ["n": 1]]], "cursor": "next",
        ]) { try await $0.listRecords(repo: me, collection: entry, limit: 50, cursor: "c 1") }
        #expect(page.0 == "GET com.atproto.repo.listRecords?repo=did%3Aplc%3Ax&collection=app.ethogram.entry&limit=50&cursor=c+1")
        #expect(page.1 == ListRecordsOutput(records: [ListedRecord(uri: "at://1", cid: "c", value: ["n": 1])], cursor: "next"))
        let held = try await sent(["collections": ["a.b.c", "d.e.f"]]) { try await $0.describeRepo(repo: me) }
        #expect(held.0 == "GET com.atproto.repo.describeRepo?repo=did%3Aplc%3Ax" && held.1 == ["a.b.c", "d.e.f"])
        #expect(try await sent { try await $0.describeRepo(repo: me) }.1 == nil)
        // An empty cursor is the last page, as the web's `while (cursor)`.
        let last = try await sent(["records": [], "cursor": ""]) { try await $0.listRecords(repo: me, collection: entry) }
        #expect(last.1 == ListRecordsOutput())
    }

    /// The web pages `while (cursor)` and sends whatever it was: taken for the
    /// last page, a cursor that isn't text would cut the list short.
    @Test(arguments: [(3, "3"), (1.5, "1.5"), (true, "true"), (0, nil), (false, nil), (.null, nil)] as [(JSONValue, String?)])
    func aCursorThatIsntText(_ cursor: JSONValue, _ next: String?) async throws {
        let page = try await sent(["records": [], "cursor": cursor]) { try await $0.listRecords(repo: Self.me, collection: "a.b.c") }
        #expect(page.1.cursor == next)
    }

    @Test func spaceRecords() async throws {
        let (me, space, at) = (Self.me, Self.space, "at%3Aspace%2Fdid%3Aplc%3Ax%2Fapp.ethogram.group%2F3k")
        let put = try await sent(["uri": "at://1"]) {
            try await $0.spacePutRecord(space: space, repo: me, collection: "a.b.c", rkey: "1", record: [:])
        }
        #expect(put.0 == #"POST com.atproto.space.putRecord {"collection":"a.b.c","record":{},"repo":"did:plc:x","rkey":"1","space":"\#(space)"}"#)
        #expect(put.1 == ["uri": "at://1"])
        let deleted = try await sent { try await $0.spaceDeleteRecord(space: space, repo: me, collection: "a.b.c", rkey: "1") }
        #expect(deleted.0 == #"POST com.atproto.space.deleteRecord {"collection":"a.b.c","repo":"did:plc:x","rkey":"1","space":"\#(space)"}"#)
        let one = try await sent(["value": ["n": 1]]) { try await $0.spaceGetRecord(space: space, repo: me, collection: "a.b.c", rkey: "1") }
        #expect(one.0 == "GET com.atproto.space.getRecord?space=\(at)&repo=did%3Aplc%3Ax&collection=a.b.c&rkey=1" && one.1 == ["value": ["n": 1]])
        let page = try await sent([
            "records": [["rkey": "1", "cid": "c", "value": ["n": 1]], ["collection": "d.e.f", "rkey": "2", "value": .null]],
        ]) { try await $0.spaceListRecords(space: space, repo: me, collection: "a.b.c") }
        #expect(page.0 == "GET com.atproto.space.listRecords?space=\(at)&repo=did%3Aplc%3Ax&collection=a.b.c&limit=100")
        #expect(page.1 == SpaceListRecordsOutput(records: [
            SpaceListedRecord(rkey: "1", cid: "c", value: ["n": 1]), SpaceListedRecord(collection: "d.e.f", rkey: "2"),
        ]))
        // An address by the alpha's name is none.
        let rows: JSONValue = ["spaces": [["space": .string(space)], ["space": ""], ["uri": .string(space)], [:]], "cursor": "n"]
        let spaces = try await sent(rows) { try await $0.listSpaces(limit: 1) }
        #expect(spaces.0 == "GET com.atproto.space.listSpaces?limit=1" && spaces.1.uris == [space] && spaces.1.cursor == "n")
        let own = try await sent(["spaces": []]) { try await $0.listSpaces(limit: 100, cursor: "n", type: "app.ethogram.personal", authority: me) }
        #expect(own.0 == "GET com.atproto.space.listSpaces?limit=100&cursor=n&spaceType=app.ethogram.personal&spaceDid=did%3Aplc%3Ax")
    }

    @Test func spaces() async throws {
        let space = Self.space
        let made = try await sent(["space": .string(space)]) { try await $0.createSpace(["spaceType": "app.ethogram.group"]) }
        #expect(made.0 == #"POST com.atproto.space.createSpace {"spaceType":"app.ethogram.group"}"# && made.1 == space)
        let updated = try await sent { try await $0.updateSpace(space: space, policy: ["$type": "p"]) }
        #expect(updated.0 == #"POST com.atproto.space.updateSpace {"policy":{"$type":"p"},"space":"\#(space)"}"#)
        let deleted = try await sent { try await $0.deleteSpace(space: space) }
        #expect(deleted.0 == #"POST com.atproto.space.deleteSpace {"space":"\#(space)"}"#)
        let got = try await sent(["space": "s", "policy": [:]]) { try await $0.getSpace(space: "s") }
        #expect(got.0 == "GET com.atproto.space.getSpace?space=s" && got.1 == ["space": "s", "policy": [:]])
        let added = try await sent {
            try await $0.putMembers(space: "s", [SpaceMember(did: "did:plc:m", read: true, write: false), SpaceMember(did: "did:plc:n", read: true, write: true)])
        }
        #expect(added.0 == #"POST com.atproto.memberspace.putMembers {"members":[{"did":"did:plc:m","read":true,"write":false},{"did":"did:plc:n","read":true,"write":true}],"space":"s"}"#)
        let removed = try await sent { try await $0.removeMembers(space: "s", dids: ["did:plc:m"]) }
        #expect(removed.0 == #"POST com.atproto.memberspace.removeMembers {"dids":["did:plc:m"],"space":"s"}"#)
        let members = try await sent(["members": [["did": "did:plc:m", "read": true], [:]], "cursor": "n"]) {
            try await $0.listMembers(space: "s", cursor: "c")
        }
        #expect(members.0 == "GET com.atproto.memberspace.listMembers?space=s&limit=100&cursor=c")
        #expect(members.1.members == [SpaceMember(did: "did:plc:m", read: true, write: false)] && members.1.cursor == "n")
    }

    /// C-33: a sample record's fields in the order its app wrote them.
    @Test func keepsTheOrder() async throws {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.text(#"{"success":true,"data":{"records":[{"value":{"b":1,"a":{"z":1,"y":2}}}]}}"#), .json(["success": true]))
        let page = try await rig.client.agent.queryOrdered("com.atproto.repo.listRecords", params: [("limit", .int(1))], atprotoProxy: "did:web:x#y")
        #expect(page.stringify() == #"{"records":[{"value":{"b":1,"a":{"z":1,"y":2}}}]}"#)
        #expect(rig.net.requests.last?.headers["X-Atproto-Proxy"] == "did:web:x#y")
        #expect(try await rig.client.agent.queryOrdered("a.b.c", params: [], atprotoProxy: nil) == .null)
        rig.net.enqueue(.json(["success": false, "error": "no", "code": "RecordNotFound"], status: 400))
        #expect(await rig.refusal { _ = try await rig.client.agent.queryOrdered("a.b.c", params: [], atprotoProxy: nil) }?.isRecordNotFound == true)
    }

    // MARK: The fake

    @Test func theFakeRepo() async throws {
        let repo = FakeRepoAgent(did: Self.me)
        for key in ["3a", "3c", "3b"] { repo.put("a.b.c", key, ["k": .string(key)]) }
        let first = try await repo.listRecords(repo: Self.me, collection: "a.b.c", limit: 2)
        #expect(first.records.map(\.uri) == ["at://did:plc:x/a.b.c/3c", "at://did:plc:x/a.b.c/3b"])
        let cursor = try #require(first.cursor)
        let second = try await repo.listRecords(repo: Self.me, collection: "a.b.c", limit: 2, cursor: cursor)
        #expect(second.records.map(\.value) == [["k": "3a"]] && second.cursor == nil)

        #expect(try await repo.putRecord(repo: Self.me, collection: "a.b.c", rkey: "3a", record: ["k": 2]).uri == "at://did:plc:x/a.b.c/3a")
        #expect(repo.record("a.b.c", "3a") == ["k": 2])
        repo.fail("com.atproto.repo.deleteRecord", with: XRPCError(status: 503, code: nil, message: "down"))
        await #expect(throws: XRPCError.self) { try await repo.deleteRecord(repo: Self.me, collection: "a.b.c", rkey: "3a") }
        try await repo.deleteRecord(repo: Self.me, collection: "a.b.c", rkey: "3a")
        do {
            _ = try await repo.getRecord(repo: Self.me, collection: "a.b.c", rkey: "3a")
            Issue.record("a deleted record was found")
        } catch {
            #expect(isRecordNotFound(error))
        }
        #expect(try await repo.describeRepo(repo: Self.me) == ["a.b.c"])
        #expect(repo.calls.last?.nsid == "com.atproto.repo.describeRepo")

        let space = try #require(try await repo.createSpace(["spaceType": "app.ethogram.personal", "skey": "self", "policy": ["$type": "p"]]))
        #expect(space == "at:space/did:plc:x/app.ethogram.personal/self")
        try await repo.spacePutRecord(space: space, repo: Self.me, collection: "a.b.c", rkey: "1", record: ["n": 1])
        #expect(repo.record("a.b.c", "1") == nil && repo.record("a.b.c", "1", space: space) == ["n": 1])
        #expect(try await repo.spaceListRecords(space: space, repo: Self.me, collection: "a.b.c").records.map(\.rkey) == ["1"])
        #expect(try await repo.listSpaces(limit: 10, type: "app.ethogram.group").uris.isEmpty)
        #expect(try await repo.listSpaces(limit: 10, type: "app.ethogram.personal", authority: Self.me).uris == [space])
        await #expect(throws: XRPCError.self) { try await repo.listSpaces(limit: 10) }
        try await repo.putMembers(space: space, [SpaceMember(did: "did:plc:m", read: true, write: false)])
        #expect(try await repo.listMembers(space: space).members == [SpaceMember(did: "did:plc:m", read: true, write: false)])
        #expect(try await repo.getSpace(space: space) == ["space": .string(space), "policy": ["$type": "p"]])
        #expect(try await repo.uploadBlob(Data([1, 2]), encoding: "image/png").objectValue?["blob"]?.objectValue?["size"] == 2)
    }
}
