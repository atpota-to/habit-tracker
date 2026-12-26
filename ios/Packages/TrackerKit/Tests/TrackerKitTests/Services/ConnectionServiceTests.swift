// 03-services.md §5.7: reading another app's records out of the account's own
// repo. Expected values: the section's, and Node 22 over
// `src/services/connectionService.js`.

import Foundation
import Testing
@testable import TrackerKit

struct ConnectionServiceTests {
    private static let me = "did:plc:x"
    private static let post = "app.bsky.feed.post"
    private static let clock = FixedStoreClock(now: BFFRig.now, timeZone: TimeZone(identifier: "Europe/London")!,
                                               locale: Locale(identifier: "en_GB"))

    private func service(_ agent: any RepoAgent) -> ConnectionService { ConnectionService(agent: agent, clock: Self.clock) }

    /// A collection of `count` pages, one record each.
    private func pages(_ count: Int) -> ScriptedRepoAgent {
        ScriptedRepoAgent { call in
            let page = call.input["cursor"]?.stringValue.flatMap { Int($0) } ?? 1
            var answer: JSONObject = ["records": [["uri": .string("at://\(page)"), "value": ["n": .int(page)]]]]
            if page < count { answer["cursor"] = .string(String(page + 1)) }
            return .object(answer)
        }
    }

    @Test func aBusyCollectionIsCapped() async throws {
        let busy = pages(45)
        let read = try await service(busy).listForeignRecords(did: Self.me, collection: Self.post)
        #expect(busy.calls.count == 40 && read.records.count == 40 && read.capped)
        #expect(busy.calls.first?.input == ["repo": .string(Self.me), "collection": .string(Self.post), "limit": 100])
        let small = pages(3)
        let whole = try await service(small).listForeignRecords(did: Self.me, collection: Self.post)
        #expect(small.calls.count == 3 && !whole.capped && whole.records == [["n": 1], ["n": 2], ["n": 3]])
        let exact = try await service(pages(40)).listForeignRecords(did: Self.me, collection: Self.post)
        #expect(exact.records.count == 40 && !exact.capped)
        // One page is read whatever the cap, as the web's `do … while`.
        for most in [0, 1] {
            let one = try await service(pages(3)).listForeignRecords(did: Self.me, collection: Self.post, maxPages: most)
            #expect(one.records.count == 1 && one.capped)
        }
        let down = XRPCError(status: 502, code: nil, message: "down")
        let failing = ScriptedRepoAgent { call in
            if call.input["cursor"] != nil { throw down }
            return ["records": [], "cursor": "2"]
        }
        await #expect(throws: down) { try await service(failing).listForeignRecords(did: Self.me, collection: Self.post) }
    }

    /// The same page over and over would be counted as many records.
    @Test func cursorsInACircle() async {
        let host = ScriptedRepoAgent.circling(["2", "3", "2"], "records", ["uri": "at://1", "value": ["createdAt": "2026-10-18T08:00:00Z"]])
        await #expect(throws: XRPCError.self) {
            try await service(host).previewConnection(did: Self.me, connection: ConnectionConfig(raw: ["collection": .string(Self.post)]))
        }
        #expect(host.calls.count == 3)
    }

    @Test func noCollectionNoRequest() async throws {
        let agent = pages(1)
        for collection in [nil, ""] {
            let read = try await service(agent).listForeignRecords(did: Self.me, collection: collection)
            #expect(read.records.isEmpty && !read.capped)
            #expect(await service(agent).fetchSampleFields(did: Self.me, collection: collection) == SampleFields())
        }
        #expect(try await service(agent).previewConnection(did: Self.me, connection: ConnectionConfig())
            == ConnectionPreview(records: 0, entries: [], capped: false))
        #expect(agent.calls.isEmpty)
    }

    @Test func aReposCollections() async {
        let agent = FakeRepoAgent(did: Self.me)
        agent.fail("com.atproto.repo.describeRepo", with: XRPCError(status: 502, code: nil, message: "down"))
        #expect(await service(agent).listRepoCollections(did: Self.me) == nil)
        #expect(await service(agent).listRepoCollections(did: Self.me) == [])
        agent.put(Self.post, "1", [:])
        #expect(await service(agent).listRepoCollections(did: Self.me) == [Self.post])
        // Without a list nobody said there is nothing: what waits to be sent is let go of over an empty one.
        #expect(await service(ScriptedRepoAgent { _ in ["did": "x"] }).listRepoCollections(did: Self.me) == nil)
        #expect(await service(ScriptedRepoAgent { _ in ["did": "x", "collections": []] }).listRepoCollections(did: Self.me) == [])
    }

    /// What it would count, by this device's days: 23:30Z on the 17th of June is the 18th in London.
    @Test func aPreviewByLocalDay() async throws {
        let agent = FakeRepoAgent(did: Self.me)
        for (rkey, at) in [("1", "2026-06-17T23:30:00.000Z"), ("2", "2026-06-18T12:00:00.000Z"), ("3", "2026-06-17T12:00:00.000Z")] {
            agent.put(Self.post, rkey, ["createdAt": .string(at), "text": "hi"])
        }
        agent.put(Self.post, "4", ["text": "no day"])
        let count = ConnectionConfig(raw: ["collection": .string(Self.post), "metric": "count"])
        let preview = try await service(agent).previewConnection(did: Self.me, connection: count, scale: 1)
        #expect(preview.records == 4 && !preview.capped)
        #expect(preview.entries.map { "\($0.date)=\($0.value)" } == ["2026-06-17=10", "2026-06-18=20"])
    }

    @Test func aReadThatFailedHasNoCount() async {
        let agent = FakeRepoAgent(did: Self.me)
        agent.fail("com.atproto.repo.listRecords", with: URLError(.timedOut))
        #expect(await service(agent).fetchSampleFields(did: Self.me, collection: Self.post) == SampleFields(sample: nil, fields: [], count: nil))
        #expect(await service(agent).fetchSampleFields(did: Self.me, collection: Self.post) == SampleFields(sample: nil, fields: [], count: 0))
        #expect(await service(ScriptedRepoAgent { _ in [:] }).fetchSampleFields(did: Self.me, collection: Self.post).count == nil)
    }

    @Test func fieldsSortAsJSWould() async {
        let names = ["subjectURI", "subjectid", "track.id", "track_id", "$type", "Zebra", "apple"]
        let agent = FakeRepoAgent(did: Self.me)
        agent.put(Self.post, "1", Dictionary(uniqueKeysWithValues: names.map { ($0, "v") }))
        let read = await service(agent).fetchSampleFields(did: Self.me, collection: Self.post)
        #expect(read.fields.map(\.path) == ["$type", "apple", "subjectid", "subjectURI", "track_id", "track.id", "Zebra"])
        #expect(read.count == 1)
    }

    @Test func fieldsAreEveryRecords() async {
        let agent = FakeRepoAgent(did: Self.me)
        agent.put(Self.post, "3", ["text": "", "embed": ["$type": "a"]])
        agent.put(Self.post, "2", ["text": "hello", "embed": ["$type": "b"], "langs": ["en"]])
        agent.put(Self.post, "1", ["text": "later"])
        let read = await service(agent).fetchSampleFields(did: Self.me, collection: Self.post)
        #expect(read.count == 3 && read.sample?.json == ["text": "", "embed": ["$type": "a"]])
        // Each shows the first value that has words.
        #expect(read.fields.map { "\($0.path)=\($0.preview)" } == ["embed.$type=a", "langs=[1]", "text=hello"])
        #expect(agent.calls.map(\.input) == [["repo": .string(Self.me), "collection": .string(Self.post), "limit": 100]])
    }

    /// The first record keeps the order its app wrote it in (C-33).
    @Test func theSampleKeepsItsOrder() async throws {
        let rig = await BFFRig.signedIn(Self.me)
        rig.net.enqueue(.text(#"{"success":true,"data":{"records":[{"uri":"at://1","value":{"z":1,"a":{"y":2,"b":3}}}]}}"#))
        let read = await service(rig.client.agent).fetchSampleFields(did: Self.me, collection: "a.b.c")
        #expect(read.sample?.stringify() == #"{"z":1,"a":{"y":2,"b":3}}"#)
        #expect(read.fields.map(\.path) == ["a.b", "a.y", "z"])
    }
}
