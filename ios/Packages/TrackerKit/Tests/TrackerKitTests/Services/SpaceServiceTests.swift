// 03-services.md §5.6: whether spaces work here, the spaces themselves, and
// the records in one. Expected values: the section's, and Node 22 over
// `src/services/spaceService.js`.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct SpaceServiceTests {
    private static let alex = "did:plc:alex"
    private static let personal = "at:space/did:plc:alex/app.ethogram.personal/self"
    private static let group = "at:space/did:plc:alex/app.ethogram.group/3lgroupskey22"
    private static let list = "com.atproto.space.listRecords"
    private static let down = XRPCError(status: 502, code: nil, message: "down")
    private static let on: BFFCapabilities = {
        var c = BFFCapabilities()
        c.spaces = true
        return c
    }()

    /// The service over `agent`, and what the device keeps.
    private struct Rig {
        let device = BFFRig.Device(offline: false, now: BFFRig.now)
        let kv = MemoryKeyValueStore()
        let service: SpaceService

        init(_ agent: any RepoAgent, client: BFFClient = BFFRig().client) {
            let device = device
            service = SpaceService(agent: agent, client: client, cache: SpaceSupportCache(kv: kv) { device.now() },
                                   ids: SequenceIDSource(), clock: device)
        }

        var saved: String? { word(of: alex) }
        func word(of did: String) -> String? { kv.string(forKey: "tracker-spaces-support-\(did)") }

        func save(_ served: Bool, hoursAgo: Int) {
            kv.setString(#"{"v":\#(served),"at":\#(1792351200000 - hoursAgo * 3_600_000)}"#, forKey: "tracker-spaces-support-\(alex)")
        }
    }

    /// A host that answers every listing with nothing, but for these.
    private static func lists(_ rows: [String: JSONValue] = [:], failing: Set<String> = []) -> ScriptedRepoAgent {
        ScriptedRepoAgent { call in
            let name = call.input["collection"]?.stringValue.map { String($0.dropFirst("app.ethogram.".count)) } ?? ""
            if failing.contains(name) { throw down }
            return ["records": rows[name] ?? []]
        }
    }

    private func asked(_ agent: ScriptedRepoAgent) -> [String] {
        agent.calls.compactMap { $0.input["collection"]?.stringValue?.split(separator: ".").last.map(String.init) }.sorted()
    }

    // MARK: Whose they are

    /// One account's: its own calls and what the backend reads of the members
    /// both go as that one, whoever the app is in (C-128).
    @Test func oneAccountsOwn() async throws {
        let rig = await BFFRig.signedIn(Self.alex, token: "tok", others: ["did:plc:b": "tok-b"])
        let theirs = Rig(rig.client.agent, client: rig.client).service.of("did:plc:b")
        rig.net.enqueue(.json(["success": true, "data": ["spaces": []]]))
        #expect(try await theirs.listSpaces(.group).isEmpty)
        for _ in 0 ..< 2 { rig.net.enqueue(.json(["success": true, "data": ["records": [], "members": []]])) }
        #expect(try await theirs.readAcrossMembers(space: Self.group, collections: ["a.b.c"]).records.isEmpty)
        #expect(try await theirs.loadSpaceLabel(Self.group) == nil)
        #expect(rig.net.requests.dropFirst().map(\.path) == ["/oauth/proxy", "/spaces/read", "/spaces/read"])
        #expect(rig.net.requests.dropFirst().allSatisfy { $0.bearer == "tok-b" })
    }

    // MARK: Support

    @Test func whatSaysTheHostDoesntKnow() {
        func says(_ status: Int?, _ code: String? = nil, _ message: String = "x") -> Bool {
            doesntKnowSpaces(XRPCError(status: status, code: code, message: message))
        }
        #expect(says(501, "MethodNotImplemented") && says(404, "XRPCNotSupported") && says(501, "NotImplemented"))
        #expect(says(400, "InvalidRequest", "No service configured for com.atproto.space.listSpaces"))
        #expect(says(400, nil, "Unknown XRPC method: com.atproto.space.listSpaces") && says(500, nil, "unknown METHOD"))
        #expect(says(400, nil, "Not Implemented") && says(400, nil, "Unsupported method"))
        // A status alone, or this request refused, is not that.
        for status in [404, 501] {
            #expect(!says(status, nil, "com.atproto.space.listSpaces failed (HTTP \(status))") && !says(status, "NotFound", "Not Found"))
        }
        #expect(!says(400, "InvalidRequest", "Invalid limit") && !says(415, "InvalidRequest", "Unsupported media type"))
        #expect(!says(403, "ScopeMissingError", "Missing required scope"))
        #expect(!says(401, "FRONTEND_SESSION_INVALID") && !says(503) && !says(400, nil, "unknown  method"))
        #expect(!says(nil, nil, "The network connection was lost."))
        #expect(!doesntKnowSpaces(CancellationError()))
    }

    @Test func noGrantNoQuestion() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let rig = Rig(agent)
        #expect(await rig.service.probeSupport(capabilities: BFFCapabilities(), hasAgent: true, did: Self.alex) == SpaceProbe(supported: false, reason: .backend))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: false, did: Self.alex) == SpaceProbe(supported: false, reason: .backend))
        #expect(agent.calls.isEmpty && rig.saved == nil)
    }

    @Test func aNoIsAskedAgainAfterADay() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let recent = Rig(agent)
        recent.save(false, hoursAgo: 23)
        #expect(await recent.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex) == SpaceProbe(supported: false, reason: .pds))
        #expect(agent.calls.isEmpty)
        // Read once, it keeps for as long as the app runs.
        recent.device.pass(3 * 60 * 60)
        #expect(await recent.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).supported == false)
        #expect(agent.calls.isEmpty)

        let old = Rig(agent)
        old.save(false, hoursAgo: 25)
        #expect(await old.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex) == SpaceProbe(supported: true))
        // A listing of one type: of every type, it would take a grant for each.
        #expect(agent.calls == [.init(nsid: "com.atproto.space.listSpaces", input: ["limit": 1, "spaceType": "app.ethogram.group"])])
        #expect(old.saved == #"{"v":true,"at":1792351200000}"#)
        #expect(await old.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex) == SpaceProbe(supported: true))
        #expect(agent.calls.count == 1)
    }

    @Test func aYesKeepsAndForceAsksAgain() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let rig = Rig(agent)
        rig.save(true, hoursAgo: 24 * 300)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).supported)
        #expect(agent.calls.isEmpty)
        agent.fail("com.atproto.space.listSpaces", with: XRPCError(status: 501, code: nil, message: "Method Not Implemented"))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex, force: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(rig.saved == #"{"v":false,"at":1792351200000}"#)
        rig.service.resetSupportCache(of: Self.alex)
        #expect(rig.saved == nil)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).supported)
    }

    /// The account was left while its host was being asked: what that host
    /// said is no word on the next account's.
    @Test(arguments: [true, false]) func anAnswerForTheAccountThatLeft(_ served: Bool) async {
        let (asked, askedOut) = AsyncStream.makeStream(of: Void.self), (left, leftOut) = AsyncStream.makeStream(of: Void.self)
        let agent = ScriptedRepoAgent { _ in
            askedOut.finish()
            for await _ in left {}
            if !served { throw XRPCError(status: 501, code: nil, message: "Method Not Implemented") }
            return ["spaces": []]
        }
        let rig = Rig(agent), service = rig.service
        let probe = Task { await service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex) }
        for await _ in asked {}
        service.resetSupportCache(of: Self.alex)
        leftOut.finish()
        #expect(await probe.value.supported == served)
        #expect(rig.saved == nil)
        _ = await service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex)
        #expect(agent.calls.count == 2)
    }

    @Test func noAnswerIsNoWordEitherWay() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let rig = Rig(agent)
        let busy = XRPCError(status: 503, code: nil, message: "busy")
        agent.fail("com.atproto.space.listSpaces", with: busy, URLError(.networkConnectionLost))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex) == SpaceProbe(supported: false, error: busy))
        let lost = await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex)
        #expect(!lost.supported && lost.reason == nil && lost.error != nil && lost.error?.status == nil)
        #expect(rig.saved == nil)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).supported)
    }

    @Test func aStoredWordThatIsntOne() async {
        for text in ["", "null", "{", "[]", #"{"v":"true"}"#, #"{"v":false}"#] {
            let agent = FakeRepoAgent(did: Self.alex)
            let rig = Rig(agent)
            rig.kv.setString(text, forKey: "tracker-spaces-support-\(Self.alex)")
            #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).supported)
            #expect(agent.calls.count == 1, "\(text)")
        }
    }

    /// One account's host may serve spaces and the next one's not. A word kept
    /// for the whole device, as earlier builds kept it, is nobody's.
    @Test func eachAccountsHostSpeaksForItself() async {
        let agent = FakeRepoAgent(did: Self.alex), mira = "did:plc:mira"
        let rig = Rig(agent)
        rig.kv.setString(#"{"v":true,"at":1792351200000}"#, forKey: "tracker-spaces-support")
        agent.fail("com.atproto.space.listSpaces", with: XRPCError(status: 501, code: "MethodNotImplemented", message: "x"))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).reason == .pds)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: mira).supported)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, did: Self.alex).reason == .pds)
        #expect(agent.calls.count == 2)
        #expect(rig.saved?.contains("false") == true && rig.word(of: mira)?.contains("true") == true)
        // Forgetting one leaves the other's, and takes the old word with it.
        rig.service.resetSupportCache(of: Self.alex)
        #expect(rig.saved == nil && rig.word(of: mira) != nil && rig.kv.string(forKey: "tracker-spaces-support") == nil)
    }

    // MARK: Spaces

    @Test func thePersonalSpace() async throws {
        let agent = ScriptedRepoAgent { call in
            if call.nsid.hasSuffix("createSpace") { throw XRPCError(status: 400, code: "SpaceAlreadyExists", message: "exists") }
            return [:]
        }
        #expect(try await Rig(agent).service.ensurePersonalSpace(did: "did:plc:x") == "at:space/did:plc:x/app.ethogram.personal/self")
        #expect(agent.calls == [.init(nsid: "com.atproto.space.createSpace", input: [
            "spaceType": "app.ethogram.personal", "skey": "self", "policy": ["$type": "com.atproto.personalspace.policy"],
        ])])

        // Its authority is its only reader, so nobody is put on a list. Asked for twice, it is the same one.
        let own = FakeRepoAgent(did: Self.alex)
        for _ in 0 ..< 2 { #expect(try await Rig(own).service.ensurePersonalSpace(did: Self.alex) == Self.personal) }
        #expect(own.calls.map(\.nsid) == ["com.atproto.space.createSpace", "com.atproto.space.createSpace"])

        // One whose answer names no address is the address it asked for; any other refusal is one.
        let silent = ScriptedRepoAgent { _ in [:] }
        #expect(try await Rig(silent).service.ensurePersonalSpace(did: Self.alex) == Self.personal)
        own.fail("com.atproto.space.createSpace", with: Self.down)
        await #expect(throws: Self.down) { try await Rig(own).service.ensurePersonalSpace(did: Self.alex) }
    }

    /// What a group is made of: the space, who is in it, then its name.
    /// `SpaceStore.createGroupSteps` runs them, and says where they stopped.
    @Test func aGroupItsMembersAndItsName() async throws {
        let agent = FakeRepoAgent(did: Self.alex), service = Rig(agent).service
        let space = try #require(try await service.createSpace(type: SpaceType.group.nsid, skey: "3kcrew"))
        #expect(space == "at:space/did:plc:alex/app.ethogram.group/3kcrew")
        try await service.putMembers(space, [SpaceMember(did: Self.alex, read: true, write: true), SpaceMember(did: "", read: true, write: true),
                                             SpaceMember(did: "did:plc:mira", read: true, write: false)])
        let folder = try await service.writeSpaceDescriptor(did: Self.alex, space: space, name: "Crew", description: "Hills").rkey
        #expect(agent.calls.map(\.nsid) == ["com.atproto.space.createSpace", "com.atproto.memberspace.putMembers", "com.atproto.space.putRecord"])
        // A member list, said to whoever is in it.
        #expect(agent.calls[0].input["policy"] == .object(SpacePolicy.member()))
        #expect(agent.calls[1].input["members"]
            == [["did": .string(Self.alex), "read": true, "write": true], ["did": "did:plc:mira", "read": true, "write": false]])
        // Nobody to let in is no call.
        try await service.putMembers(space, [])
        #expect(agent.calls.count == 3)
        #expect(folder == TID.encode(micros: 1_792_351_200_000_001, clockId: 0))
        #expect(agent.record("app.ethogram.folder", folder, space: space) == [
            "$type": "app.ethogram.folder", "name": "Crew", "description": "Hills", "members": [], "visibility": "unlisted",
            "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z",
        ])
        let refusing = FakeRepoAgent(did: Self.alex)
        refusing.fail("com.atproto.memberspace.putMembers", with: Self.down)
        await #expect(throws: Self.down) { try await Rig(refusing).service.putMember(space, did: "did:plc:mira") }
    }

    @Test func theFolderThatNamesASpace() async throws {
        let agent = FakeRepoAgent(did: Self.alex)
        let (rkey, value) = try await Rig(agent).service.writeSpaceDescriptor(
            did: Self.alex, space: Self.group, name: String(repeating: "a", count: 250), description: String(repeating: "é", count: 3001), rkey: "3kfolder")
        #expect(rkey == "3kfolder")
        #expect(value["name"]?.stringValue.map(JSText.utf16Count) == 200 && value["description"]?.stringValue.map(JSText.utf16Count) == 3000)
        #expect(value["members"] == [] && value["visibility"] == "unlisted")
        #expect(agent.record("app.ethogram.folder", "3kfolder", space: Self.group) == value)
        let bare = try await Rig(agent).service.writeSpaceDescriptor(did: Self.alex, space: Self.group, name: nil, description: "")
        #expect(bare.value["name"] == "" && bare.value["description"] == nil && bare.rkey.utf8.count == 13)
    }

    @Test func pagesOfSpacesAndMembers() async throws {
        let agent = ScriptedRepoAgent { call in
            let next = call.input["cursor"] == nil
            if call.nsid.hasSuffix("listSpaces") {
                return next ? ["spaces": [["space": "at:space/1"], [:]], "cursor": "c"] : ["spaces": [["space": "at:space/2"]]]
            }
            return next ? ["members": [["did": "did:a", "read": true, "write": true]], "cursor": "c"] : ["members": [["did": "did:b", "read": true]], "cursor": ""]
        }
        let service = Rig(agent).service
        #expect(try await service.listSpaces(.group) == ["at:space/1", "at:space/2"])
        #expect(agent.calls.map(\.input)
            == [["limit": 100, "spaceType": "app.ethogram.group"], ["limit": 100, "spaceType": "app.ethogram.group", "cursor": "c"]])
        #expect(try await service.listMembers("s") == [SpaceMember(did: "did:a", read: true, write: true), SpaceMember(did: "did:b", read: true, write: false)])
    }

    /// A listing for each type, the personal space's of this account's own:
    /// a grant covers no more. One that fails is not a shorter list.
    @Test func everySpaceOfItsOwn() async throws {
        let agent = FakeRepoAgent(did: Self.alex), service = Rig(agent).service
        let theirs = "at:space/did:plc:mira/app.ethogram.group/3lcrew"
        for space in [Self.group, theirs, Self.personal, "at:space/\(Self.alex)/x.y.z/self"] { agent.has(space: space) }
        #expect(try await service.ownSpaces(did: Self.alex) == [Self.personal, theirs, Self.group])
        #expect(Set(agent.calls.map(\.input)) == [
            ["limit": 100, "spaceType": "app.ethogram.personal", "spaceDid": .string(Self.alex)], ["limit": 100, "spaceType": "app.ethogram.group"],
        ])
        for type in SpaceType.allCases {
            let host = ScriptedRepoAgent { call in
                if call.input["spaceType"] == .string(type.nsid) { throw Self.down }
                return ["spaces": [["space": .string(Self.group)]]]
            }
            await #expect(throws: Self.down) { try await Rig(host).service.ownSpaces(did: Self.alex) }
        }
    }

    /// The list a group's host writes into its maker's repo there, for those
    /// in it who didn't make it.
    @Test func theMembersAGroupPublishes() async throws {
        let rig = await BFFRig.signedIn("did:plc:mira")
        let service = Rig(FakeRepoAgent(did: "did:plc:mira"), client: rig.client).service
        let nsid = "com.atproto.memberspace.member"
        func row(_ did: String, _ rkey: String, _ value: JSONValue = [:], in collection: String = nsid) -> JSONValue {
            ["did": .string(did), "collection": .string(collection), "rkey": .string(rkey), "uri": .string("\(Self.group)/\(did)/\(collection)/\(rkey)"),
             "value": value]
        }
        func members(_ rows: JSONValue...) async throws -> [SpaceMember]? {
            rig.net.enqueue(.json(["success": true, "data": ["records": .array(rows)]]))
            return try await service.readPublishedMembers(Self.group)
        }
        #expect(try await members(
            row(Self.alex, Self.alex, ["read": true, "write": true]), row(Self.alex, "did:plc:mira", ["read": true, "write": false]),
            row(Self.alex, "did:plc:ben"),
            // Only the maker's copy counts, and only of a person.
            row("did:plc:mira", "did:plc:eve", ["read": true]), row(Self.alex, "self"), row(Self.alex, "did:plc:zed", in: "a.b.c")
        ) == [SpaceMember(did: Self.alex, read: true, write: true), SpaceMember(did: "did:plc:mira", read: true, write: false),
              SpaceMember(did: "did:plc:ben", read: true, write: true)])
        #expect(rig.net.requests.last?.bodyJSON
            == ["space": .string(Self.group), "collections": [.string(nsid)], "dids": [.string(Self.alex)]])
        // None there: the group keeps it to itself. Never an empty group.
        #expect(try await members() == nil)
        // The host that has it didn't answer, or only in part: that isn't known.
        for rows in [[], [row(Self.alex, Self.alex)]] {
            rig.net.enqueue(.json(["success": true, "data": ["records": .array(rows), "partial": true]]))
            await #expect(throws: XRPCError.self) { try await service.readPublishedMembers(Self.group) }
        }
        let asked = rig.net.requests.count
        #expect(try await service.readPublishedMembers("at://did:plc:alex/app.ethogram.group/3lgroupskey22") == nil && rig.net.requests.count == asked)
        rig.net.enqueue(.json(["success": false, "error": "Not authorized", "code": "NotAuthorized"], status: 403))
        await #expect(throws: XRPCError.self) { try await service.readPublishedMembers(Self.group) }
    }

    /// As `TrackerServiceTests.cursorsInACircle`.
    @Test(arguments: [["c1", "c1"], ["c1", "c2", "c1"], [["after": 3], ["after": 3]]] as [[JSONValue]])
    func cursorsInACircle(_ cursors: [JSONValue]) async {
        let reads: [(String, JSONValue, @Sendable (SpaceService) async throws -> Void)] = [
            ("spaces", ["space": "at:space/1"], { _ = try await $0.listSpaces(.group) }), ("members", ["did": "did:a"], { _ = try await $0.listMembers("s") }),
            ("records", ["rkey": "3k", "value": [:]], { _ = try await $0.listSpaceRecords(space: "s", did: "d", collection: "a.b.c") }),
        ]
        for (key, row, read) in reads {
            let host = ScriptedRepoAgent.circling(cursors, key, row)
            do {
                try await read(Rig(host).service)
                Issue.record("\(key): a circle read as a list")
            } catch {
                #expect((error as? XRPCError)?.status == nil && host.calls.count == cursors.count, "\(key)")
            }
        }
    }

    /// Left out, the row would read as a record that was deleted.
    @Test func aRowWithNoKey() async {
        let agent = Self.lists(["entry": [["rkey": "3k", "value": [:]], ["value": ["tracker": "at://t"]]]])
        let service = Rig(agent).service
        await #expect(throws: XRPCError.self) { try await service.loadSpaceEntriesByTracker(did: Self.alex, space: Self.personal) }
        #expect(await service.loadSpaceBundle(did: Self.alex, space: Self.group).failed == ["app.ethogram.entry"])
    }

    @Test func policiesAndMembers() async throws {
        let agent = FakeRepoAgent(did: Self.alex)
        let service = Rig(agent).service
        let uri = try #require(try await service.createSpace(type: SpaceType.group.nsid, policy: ["$type": "x"]))
        #expect(agent.calls.last?.input == ["spaceType": "app.ethogram.group", "policy": ["$type": "x"]])
        try await service.updateSpace(uri, policy: ["$type": "y", "n": 2])
        #expect(agent.calls.last?.input == ["space": .string(uri), "policy": ["$type": "y", "n": 2]])
        #expect(try await service.getSpace(uri) == ["space": .string(uri), "policy": ["$type": "y", "n": 2]])
        for did in ["did:plc:mira", "did:plc:ben"] { try await service.putMember(uri, did: did, write: false) }
        #expect(try await service.listMembers(uri).contains(SpaceMember(did: "did:plc:mira", read: true, write: false)))
        try await service.removeMember(uri, did: "did:plc:mira")
        #expect(agent.calls.last?.input == ["space": .string(uri), "dids": ["did:plc:mira"]])
        #expect(try await service.listMembers(uri).map(\.did) == ["did:plc:ben"])
        try await service.deleteSpace(uri)
        #expect(try await service.listSpaces(.group).isEmpty)
        #expect(SpaceService.isOwnSpace(Self.group, did: Self.alex) && !SpaceService.isOwnSpace(Self.group, did: "did:plc:b"))
        #expect(!SpaceService.isOwnSpace("at://did:plc:alex/a.b.c/1", did: Self.alex))
    }

    // MARK: Records

    @Test func recordsTakeTheirAddressFromTheSpace() async throws {
        let space = "at:space/did:plc:a/app.ethogram.group/3kg"
        let agent = ScriptedRepoAgent { call in
            call.input["cursor"] == nil ? ["records": [["rkey": "3k", "cid": "c", "value": ["a": 1]]], "cursor": "n"]
                : ["records": [["rkey": "3l", "collection": "a.b.c"]]]
        }
        let entry = "app.ethogram.entry"
        #expect(try await Rig(agent).service.listSpaceRecords(space: space, did: "did:plc:b", collection: entry) == [
            SpaceRecord(uri: "\(space)/did:plc:b/\(entry)/3k", cid: "c", rkey: "3k", did: "did:plc:b", space: space, collection: entry, value: ["a": 1]),
            SpaceRecord(uri: "\(space)/did:plc:b/a.b.c/3l", cid: nil, rkey: "3l", did: "did:plc:b", space: space, collection: "a.b.c", value: nil),
        ])

        let own = FakeRepoAgent(did: Self.alex)
        let service = Rig(own).service
        #expect(try await service.putSpaceRecord(space: Self.group, did: Self.alex, collection: entry, rkey: "1", record: ["n": 1])?["cid"] == "cid1")
        #expect(try await service.getSpaceRecord(space: Self.group, did: Self.alex, collection: entry, rkey: "1")?["value"] == ["n": 1])
        try await service.deleteSpaceRecord(space: Self.group, did: Self.alex, collection: entry, rkey: "1")
        #expect(own.record(entry, "1", space: Self.group) == nil)
    }

    @Test func aSpacesName() async throws {
        let rig = await BFFRig.signedIn(Self.alex)
        let service = Rig(FakeRepoAgent(did: Self.alex), client: rig.client).service
        func row(_ name: String, _ value: JSONValue) -> JSONValue {
            ["did": "did:plc:b", "collection": .string("app.ethogram.\(name)"), "rkey": "1", "uri": "at://1", "value": value]
        }
        func label(_ rows: JSONValue...) async throws -> String? {
            rig.net.enqueue(.json(["success": true, "data": ["records": .array(rows)]]))
            return try await service.loadSpaceLabel(Self.group)
        }
        #expect(try await label(row("challenge", ["name": "League"]), row("folder", ["name": ""]), row("folder", ["name": "Family"])) == "Family")
        #expect(rig.net.requests.last?.bodyJSON == ["space": .string(Self.group), "collections": ["app.ethogram.challenge", "app.ethogram.folder"]])
        #expect(try await label(row("challenge", ["name": "League"])) == "League")
        #expect(try await label() == nil)
        #expect(try await label(row("folder", .null)) == nil)

        // Someone's host didn't answer: only the name itself is an answer then.
        func half(_ rows: JSONValue...) async throws -> String? {
            rig.net.enqueue(.json(["success": true, "data": ["records": .array(rows), "partial": true]]))
            return try await service.loadSpaceLabel(Self.group)
        }
        #expect(try await half(row("challenge", ["name": "League"]), row("folder", ["name": "Family"])) == "Family")
        await #expect(throws: XRPCError.self) { try await half(row("challenge", ["name": "League"])) }
        await #expect(throws: XRPCError.self) { try await half() }
    }

    // MARK: A whole space

    @Test func theAppsOwnRecords() async throws {
        func row(_ rkey: String, _ value: JSONValue) -> JSONValue { ["rkey": .string(rkey), "value": value] }
        let agent = Self.lists([
            "number": [row("n1", ["name": "Water"])], "project": [row("p1", ["name": "Book"])],
            "entry": [row("late", ["tracker": "at://t", "date": "2026-10-18"]), row("stray", [:]), row("early", ["tracker": "at://t", "date": "2026-10-17"])],
            "folder": [row("f", ["name": "Crew"])], "challenge": [row("c", ["name": "League"])], "challengeParticipant": [row("q", ["challenge": "at://c"])],
        ])
        let service = Rig(agent).service
        let bundle = await service.loadSpaceBundle(did: Self.alex, space: Self.group)
        func record(_ name: String, _ rkey: String, _ value: JSONObject) -> RepoRecord {
            RepoRecord(uri: "\(Self.group)/\(Self.alex)/app.ethogram.\(name)/\(rkey)", rkey: rkey, collection: "app.ethogram.\(name)",
                       space: Self.group, value: value)
        }
        #expect(bundle.space == Self.group && bundle.failed.isEmpty)
        #expect(bundle.trackers == [record("number", "n1", ["name": "Water"]), record("project", "p1", ["name": "Book"])])
        #expect(bundle.entriesByTracker.mapValues { $0.map(\.rkey) } == ["at://t": ["early", "late"]])
        #expect(bundle.folders == [record("folder", "f", ["name": "Crew"])])
        #expect(bundle.challenges.map(\.rkey) == ["c"] && bundle.participations.map(\.rkey) == ["q"])
        #expect(await service.loadSpaceTrackers(did: Self.alex, space: Self.group) == bundle.trackers)
        #expect(try await service.loadSpaceEntriesByTracker(did: Self.alex, space: Self.group) == bundle.entriesByTracker)
        #expect(try await service.loadSpaceFolders(did: Self.alex, space: Self.group) == bundle.folders)
    }

    @Test func whatFailedIsNamed() async throws {
        let agent = Self.lists(["number": [["rkey": "n1", "value": [:]]]], failing: ["entry", "time"])
        let service = Rig(agent).service
        let bundle = await service.loadSpaceBundle(did: Self.alex, space: Self.group)
        #expect(Set(bundle.failed) == ["app.ethogram.time", "app.ethogram.entry"] && bundle.failed.count == 2)
        #expect(bundle.entriesByTracker.isEmpty && bundle.trackers.map(\.rkey) == ["n1"])
        await #expect(throws: Self.down) { try await service.loadSpaceEntriesByTracker(did: Self.alex, space: Self.group) }
        // A substrate that failed is what the caller says, else nothing.
        let held = RepoRecord(uri: "at://held", rkey: "held", collection: "app.ethogram.time", value: [:])
        #expect(await service.loadSpaceTrackers(did: Self.alex, space: Self.group) { substrate, _ in substrate == .time ? [held] : [] }.map(\.rkey) == ["n1", "held"])
        #expect(await service.loadSpaceTrackers(did: Self.alex, space: Self.group).map(\.rkey) == ["n1"])
    }

    /// The reads that failed are named in the order they did.
    @Test func failuresInTheirOrder() async {
        let settled = Mutex(false)
        let agent = ScriptedRepoAgent { call in
            switch call.input["collection"] {
            case "app.ethogram.time":
                settled.withLock { $0 = true }
                throw Self.down
            case "app.ethogram.entry":
                while !settled.withLock({ $0 }) { await Task.yield() }
                try await Task.sleep(for: .milliseconds(100))
                throw Self.down
            default: return ["records": []]
            }
        }
        #expect(await Rig(agent).service.loadSpaceBundle(did: Self.alex, space: Self.group).failed == ["app.ethogram.time", "app.ethogram.entry"])
    }

    /// A row that came without its record is a read that failed: the store
    /// drops what a whole read doesn't hold.
    @Test func aRowWithoutItsRecord() async {
        let bundle = await Rig(Self.lists(["entryPart": [["rkey": "1", "value": [:]], ["rkey": "2"]]])).service
            .loadSpaceBundle(did: Self.alex, space: Self.personal)
        #expect(bundle.parts.isEmpty && bundle.failed == ["app.ethogram.entryPart"])
    }

    @Test func theParts() async {
        let part: JSONObject = [
            "entry": "at://did:plc:alex/app.ethogram.entry/3lrow1", "tracker": "at://did:plc:alex/app.ethogram.dataset/run",
            "fields": [["key": "hr", "value": 152]], "createdAt": "2026-12-12T09:00:00.000Z",
        ]
        let folderPart: JSONObject = [
            "folder": "at://did:plc:alex/app.ethogram.folder/3lbody", "createdAt": "2026-12-01T09:00:00.000Z",
            "members": ["at://did:plc:alex/app.ethogram.number/water", .string("\(Self.personal)/did:plc:alex/app.ethogram.number/pulse")],
        ]
        let rows: [String: JSONValue] = [
            "entryPart": [["rkey": "3lrow1", "cid": "c1", "value": .object(part)]],
            "folderPart": [["rkey": "3lbody", "cid": "c2", "value": .object(folderPart)]],
        ]
        let ten = ["challenge", "challengeParticipant", "dataset", "entry", "folder", "game", "list", "number", "project", "time"]

        let own = Self.lists(rows)
        let bundle = await Rig(own).service.loadSpaceBundle(did: Self.alex, space: Self.personal)
        #expect(asked(own) == (ten + ["entryPart", "folderPart"]).sorted())
        func at(_ name: String, _ rkey: String, _ cid: String, _ value: JSONObject) -> RepoRecord {
            RepoRecord(uri: "\(Self.personal)/did:plc:alex/app.ethogram.\(name)/\(rkey)", rkey: rkey, cid: cid,
                       collection: "app.ethogram.\(name)", space: Self.personal, value: value)
        }
        #expect(bundle.parts == [at("entryPart", "3lrow1", "c1", part)])
        #expect(bundle.folderParts == [at("folderPart", "3lbody", "c2", folderPart)])
        // A part names a public tracker: it is never one of its entries, nor a folder.
        #expect(bundle.entriesByTracker.isEmpty && bundle.folders.isEmpty && bundle.failed.isEmpty)

        for space in [Self.group, "not a space uri"] {
            let shared = Self.lists(rows)
            let bundle = await Rig(shared).service.loadSpaceBundle(did: Self.alex, space: space)
            #expect(asked(shared) == ten)
            #expect(bundle.parts.isEmpty && bundle.folderParts.isEmpty && bundle.failed.isEmpty)
        }

        let failing = Self.lists(rows, failing: ["entryPart", "time"])
        let partly = await Rig(failing).service.loadSpaceBundle(did: Self.alex, space: Self.personal)
        #expect(partly.parts.isEmpty && partly.folderParts.count == 1)
        #expect(Set(partly.failed) == ["app.ethogram.time", "app.ethogram.entryPart"])
    }

    // MARK: A group's challenge

    @Test func aGroupsStanding() async throws {
        let rig = await BFFRig.signedIn(Self.alex)
        let service = Rig(FakeRepoAgent(did: Self.alex), client: rig.client).service
        func row(_ did: String, _ name: String, _ rkey: String, _ value: JSONValue) -> JSONValue {
            ["did": .string(did), "collection": .string("app.ethogram.\(name)"), "rkey": .string(rkey), "uri": .string("at://\(did)/\(rkey)"), "value": value]
        }
        rig.net.enqueue(.json(["success": true, "data": ["records": [
            row("a", "challengeParticipant", "1", [:]), row("b", "number", "t", ["name": "Swim"]),
            row("b", "entry", "late", ["tracker": "at://t", "date": "2026-10-18"]), row("b", "entry", "none", .null),
            row("b", "entry", "early", ["tracker": "at://t", "date": "2026-10-17"]),
        ], "members": ["a", "b", "c"], "partial": true]]))
        let field = try await service.loadSpaceChallengeField(space: Self.group, substrate: "number")
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["collections"]
            == ["app.ethogram.challengeParticipant", "app.ethogram.entry", "app.ethogram.number"])
        #expect(field.participants.map(\.did) == ["a"] && field.trackers.map(\.rkey) == ["t"])
        #expect(field.entriesByTracker.mapValues { $0.map(\.rkey) } == ["at://t": ["early", "late"]])
        #expect(field.partial && field.members == ["a", "b", "c"])

        rig.net.enqueue(.json(["success": true, "data": ["records": [row("b", "number", "t", [:])]]]))
        let unknown = try await service.loadSpaceChallengeField(space: Self.group, substrate: "habit")
        #expect(unknown == SpaceChallengeField())
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["collections"]?.arrayValue?.count == 2)
    }
}
