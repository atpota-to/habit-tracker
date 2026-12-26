// 03-services.md §5.6: whether spaces work here, the spaces themselves, and
// the records in one. Expected values: the section's, and Node 22 over
// `src/services/spaceService.js`.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct SpaceServiceTests {
    private static let alex = "did:plc:alex"
    private static let personal = "at://did:plc:alex/space/to.atpota.tracker.personal/self"
    private static let group = "at://did:plc:alex/space/to.atpota.tracker.group/3lgroupskey22"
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

        var saved: String? { kv.string(forKey: "tracker-spaces-support") }

        func save(_ served: Bool, hoursAgo: Int) {
            kv.setString(#"{"v":\#(served),"at":\#(1792351200000 - hoursAgo * 3_600_000)}"#, forKey: "tracker-spaces-support")
        }
    }

    /// A host that answers every listing with nothing, but for these.
    private static func lists(_ rows: [String: JSONValue] = [:], failing: Set<String> = []) -> ScriptedRepoAgent {
        ScriptedRepoAgent { call in
            let name = call.input["collection"]?.stringValue.map { String($0.dropFirst("to.atpota.tracker.".count)) } ?? ""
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
        #expect(try await theirs.listSpaces().isEmpty)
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
        #expect(await rig.service.probeSupport(capabilities: BFFCapabilities(), hasAgent: true) == SpaceProbe(supported: false, reason: .backend))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: false) == SpaceProbe(supported: false, reason: .backend))
        #expect(agent.calls.isEmpty && rig.saved == nil)
    }

    @Test func aNoIsAskedAgainAfterADay() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let recent = Rig(agent)
        recent.save(false, hoursAgo: 23)
        #expect(await recent.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(agent.calls.isEmpty)
        // Read once, it keeps for as long as the app runs.
        recent.device.pass(3 * 60 * 60)
        #expect(await recent.service.probeSupport(capabilities: Self.on, hasAgent: true).supported == false)
        #expect(agent.calls.isEmpty)

        let old = Rig(agent)
        old.save(false, hoursAgo: 25)
        #expect(await old.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(agent.calls == [.init(nsid: "com.atproto.space.listSpaces", input: ["limit": 1])])
        #expect(old.saved == #"{"v":true,"at":1792351200000}"#)
        #expect(await old.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: true))
        #expect(agent.calls.count == 1)
    }

    @Test func aYesKeepsAndForceAsksAgain() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let rig = Rig(agent)
        rig.save(true, hoursAgo: 24 * 300)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true).supported)
        #expect(agent.calls.isEmpty)
        agent.fail("com.atproto.space.listSpaces", with: XRPCError(status: 501, code: nil, message: "Method Not Implemented"))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true, force: true) == SpaceProbe(supported: false, reason: .pds))
        #expect(rig.saved == #"{"v":false,"at":1792351200000}"#)
        await rig.service.resetSupportCache()
        #expect(rig.saved == nil)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true).supported)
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
        let probe = Task { await service.probeSupport(capabilities: Self.on, hasAgent: true) }
        for await _ in asked {}
        await service.resetSupportCache()
        leftOut.finish()
        #expect(await probe.value.supported == served)
        #expect(rig.saved == nil)
        _ = await service.probeSupport(capabilities: Self.on, hasAgent: true)
        #expect(agent.calls.count == 2)
    }

    @Test func noAnswerIsNoWordEitherWay() async {
        let agent = FakeRepoAgent(did: Self.alex)
        let rig = Rig(agent)
        let busy = XRPCError(status: 503, code: nil, message: "busy")
        agent.fail("com.atproto.space.listSpaces", with: busy, URLError(.networkConnectionLost))
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true) == SpaceProbe(supported: false, error: busy))
        let lost = await rig.service.probeSupport(capabilities: Self.on, hasAgent: true)
        #expect(!lost.supported && lost.reason == nil && lost.error != nil && lost.error?.status == nil)
        #expect(rig.saved == nil)
        #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true).supported)
    }

    @Test func aStoredWordThatIsntOne() async {
        for text in ["", "null", "{", "[]", #"{"v":"true"}"#, #"{"v":false}"#] {
            let agent = FakeRepoAgent(did: Self.alex)
            let rig = Rig(agent)
            rig.kv.setString(text, forKey: "tracker-spaces-support")
            #expect(await rig.service.probeSupport(capabilities: Self.on, hasAgent: true).supported)
            #expect(agent.calls.count == 1, "\(text)")
        }
    }

    // MARK: Spaces

    @Test func thePersonalSpace() async throws {
        let agent = ScriptedRepoAgent { call in
            if call.nsid.hasSuffix("createSpace") { throw XRPCError(status: 400, code: "SpaceAlreadyExists", message: "exists") }
            return [:]
        }
        #expect(try await Rig(agent).service.ensurePersonalSpace(did: "did:plc:x") == "at://did:plc:x/space/to.atpota.tracker.personal/self")
        let members: JSONValue = ["$type": "com.atproto.simplespace.defs#memberListPolicy"]
        #expect(agent.calls == [.init(nsid: "com.atproto.simplespace.createSpace", input: [
            "type": "to.atpota.tracker.personal", "skey": "self", "readPolicy": members, "writePolicy": members,
            "appAccess": ["$type": "com.atproto.simplespace.defs#open"],
        ])])

        // A host that adds the owner itself may refuse to add them.
        let own = FakeRepoAgent(did: Self.alex)
        own.fail("com.atproto.simplespace.putMember", with: XRPCError(status: 400, code: "InvalidRequest", message: "already a member"))
        #expect(try await Rig(own).service.ensurePersonalSpace(did: Self.alex) == Self.personal)
        #expect(own.calls.map(\.nsid) == ["com.atproto.simplespace.createSpace", "com.atproto.simplespace.putMember"])
        #expect(own.calls.last?.input == ["space": .string(Self.personal), "did": .string(Self.alex), "read": true, "write": true])

        // One whose answer names no address is the address it asked for; any other refusal is one.
        let silent = ScriptedRepoAgent { _ in [:] }
        #expect(try await Rig(silent).service.ensurePersonalSpace(did: Self.alex) == Self.personal)
        own.fail("com.atproto.simplespace.createSpace", with: Self.down)
        await #expect(throws: Self.down) { try await Rig(own).service.ensurePersonalSpace(did: Self.alex) }
    }

    /// What a group is made of: the space, who is in it, then its name.
    /// `SpaceStore.createGroupSteps` runs them, and says where they stopped.
    @Test func aGroupItsMembersAndItsName() async throws {
        let agent = FakeRepoAgent(did: Self.alex), service = Rig(agent).service
        let space = try #require(try await service.createSpace(type: SpaceType.group.nsid, skey: "3kcrew"))
        #expect(space == "at://did:plc:alex/space/to.atpota.tracker.group/3kcrew")
        for did in [Self.alex, "did:plc:mira"] { try await service.putMember(space, did: did) }
        let folder = try await service.writeSpaceDescriptor(did: Self.alex, space: space, name: "Crew", description: "Hills").rkey
        #expect(agent.calls.map(\.nsid.last!) == ["e", "r", "r", "d"])
        #expect(agent.calls[1 ... 2].map { $0.input["did"] } == [.string(Self.alex), "did:plc:mira"])
        #expect(folder == TID.encode(micros: 1_792_351_200_000_001, clockId: 0))
        #expect(agent.record("to.atpota.tracker.folder", folder, space: space) == [
            "$type": "to.atpota.tracker.folder", "name": "Crew", "description": "Hills", "members": [], "visibility": "unlisted",
            "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z",
        ])
        let refusing = FakeRepoAgent(did: Self.alex)
        refusing.fail("com.atproto.simplespace.putMember", with: Self.down)
        await #expect(throws: Self.down) { try await Rig(refusing).service.putMember(space, did: "did:plc:mira") }
    }

    @Test func theFolderThatNamesASpace() async throws {
        let agent = FakeRepoAgent(did: Self.alex)
        let (rkey, value) = try await Rig(agent).service.writeSpaceDescriptor(
            did: Self.alex, space: Self.group, name: String(repeating: "a", count: 250), description: String(repeating: "é", count: 3001), rkey: "3kfolder")
        #expect(rkey == "3kfolder")
        #expect(value["name"]?.stringValue.map(JSText.utf16Count) == 200 && value["description"]?.stringValue.map(JSText.utf16Count) == 3000)
        #expect(value["members"] == [] && value["visibility"] == "unlisted")
        #expect(agent.record("to.atpota.tracker.folder", "3kfolder", space: Self.group) == value)
        let bare = try await Rig(agent).service.writeSpaceDescriptor(did: Self.alex, space: Self.group, name: nil, description: "")
        #expect(bare.value["name"] == "" && bare.value["description"] == nil && bare.rkey.utf8.count == 13)
    }

    @Test func pagesOfSpacesAndMembers() async throws {
        let agent = ScriptedRepoAgent { call in
            let next = call.input["cursor"] == nil
            if call.nsid.hasSuffix("listSpaces") {
                return next ? ["spaces": [["uri": "at://1"], [:]], "cursor": "c"] : ["spaces": [["uri": "at://2"]]]
            }
            return next ? ["members": [["did": "did:a", "read": true, "write": true]], "cursor": "c"] : ["members": [["did": "did:b", "read": true]], "cursor": ""]
        }
        let service = Rig(agent).service
        #expect(try await service.listSpaces(type: "t") == ["at://1", "at://2"])
        #expect(agent.calls.map(\.input) == [["limit": 100, "type": "t"], ["limit": 100, "type": "t", "cursor": "c"]])
        #expect(try await service.listMembers("s") == [SpaceMember(did: "did:a", read: true, write: true), SpaceMember(did: "did:b", read: true, write: false)])
    }

    /// As `TrackerServiceTests.cursorsInACircle`.
    @Test(arguments: [["c1", "c1"], ["c1", "c2", "c1"], [["after": 3], ["after": 3]]] as [[JSONValue]])
    func cursorsInACircle(_ cursors: [JSONValue]) async {
        let reads: [(String, JSONValue, @Sendable (SpaceService) async throws -> Void)] = [
            ("spaces", ["uri": "at://1"], { _ = try await $0.listSpaces() }), ("members", ["did": "did:a"], { _ = try await $0.listMembers("s") }),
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
        #expect(await service.loadSpaceBundle(did: Self.alex, space: Self.group).failed == ["to.atpota.tracker.entry"])
    }

    @Test func policiesAndMembers() async throws {
        let agent = FakeRepoAgent(did: Self.alex)
        let service = Rig(agent).service
        let uri = try #require(try await service.createSpace(type: "a.b.c", readPolicy: ["x": 1]))
        #expect(agent.calls.last?.input["skey"] == nil && agent.calls.last?.input["readPolicy"] == ["x": 1])
        try await service.updateSpace(uri, writePolicy: ["y": 2])
        #expect(agent.calls.last?.input == ["space": .string(uri), "writePolicy": ["y": 2]])
        #expect(try await service.getSpace(uri)?["readPolicy"] == ["x": 1])
        try await service.putMember(uri, did: "did:plc:mira", write: false)
        #expect(try await service.listMembers(uri).contains(SpaceMember(did: "did:plc:mira", read: true, write: false)))
        try await service.removeMember(uri, did: "did:plc:mira")
        #expect(try await service.listMembers(uri).map(\.did) == [Self.alex])
        try await service.deleteSpace(uri)
        #expect(try await service.listSpaces().isEmpty)
        #expect(SpaceService.isOwnSpace(Self.group, did: Self.alex) && !SpaceService.isOwnSpace(Self.group, did: "did:plc:b"))
        #expect(!SpaceService.isOwnSpace("at://did:plc:alex/a.b.c/1", did: Self.alex))
    }

    // MARK: Records

    @Test func recordsTakeTheirAddressFromTheSpace() async throws {
        let space = "at://did:plc:a/space/to.atpota.tracker.group/3kg"
        let agent = ScriptedRepoAgent { call in
            call.input["cursor"] == nil ? ["records": [["rkey": "3k", "cid": "c", "value": ["a": 1]]], "cursor": "n"]
                : ["records": [["rkey": "3l", "collection": "a.b.c"]]]
        }
        let entry = "to.atpota.tracker.entry"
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
            ["did": "did:plc:b", "collection": .string("to.atpota.tracker.\(name)"), "rkey": "1", "uri": "at://1", "value": value]
        }
        func label(_ rows: JSONValue...) async throws -> String? {
            rig.net.enqueue(.json(["success": true, "data": ["records": .array(rows)]]))
            return try await service.loadSpaceLabel(Self.group)
        }
        #expect(try await label(row("challenge", ["name": "League"]), row("folder", ["name": ""]), row("folder", ["name": "Family"])) == "Family")
        #expect(rig.net.requests.last?.bodyJSON == ["space": .string(Self.group), "collections": ["to.atpota.tracker.challenge", "to.atpota.tracker.folder"]])
        #expect(try await label(row("challenge", ["name": "League"])) == "League")
        #expect(try await label() == nil)
        #expect(try await label(row("folder", .null)) == nil)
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
            RepoRecord(uri: "\(Self.group)/\(Self.alex)/to.atpota.tracker.\(name)/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.\(name)",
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
        #expect(Set(bundle.failed) == ["to.atpota.tracker.time", "to.atpota.tracker.entry"] && bundle.failed.count == 2)
        #expect(bundle.entriesByTracker.isEmpty && bundle.trackers.map(\.rkey) == ["n1"])
        await #expect(throws: Self.down) { try await service.loadSpaceEntriesByTracker(did: Self.alex, space: Self.group) }
        // A substrate that failed is what the caller says, else nothing.
        let held = RepoRecord(uri: "at://held", rkey: "held", collection: "to.atpota.tracker.time", value: [:])
        #expect(await service.loadSpaceTrackers(did: Self.alex, space: Self.group) { substrate, _ in substrate == .time ? [held] : [] }.map(\.rkey) == ["n1", "held"])
        #expect(await service.loadSpaceTrackers(did: Self.alex, space: Self.group).map(\.rkey) == ["n1"])
    }

    /// The reads that failed are named in the order they did.
    @Test func failuresInTheirOrder() async {
        let settled = Mutex(false)
        let agent = ScriptedRepoAgent { call in
            switch call.input["collection"] {
            case "to.atpota.tracker.time":
                settled.withLock { $0 = true }
                throw Self.down
            case "to.atpota.tracker.entry":
                while !settled.withLock({ $0 }) { await Task.yield() }
                try await Task.sleep(for: .milliseconds(100))
                throw Self.down
            default: return ["records": []]
            }
        }
        #expect(await Rig(agent).service.loadSpaceBundle(did: Self.alex, space: Self.group).failed == ["to.atpota.tracker.time", "to.atpota.tracker.entry"])
    }

    /// A row that came without its record is a read that failed: the store
    /// drops what a whole read doesn't hold.
    @Test func aRowWithoutItsRecord() async {
        let bundle = await Rig(Self.lists(["entryPart": [["rkey": "1", "value": [:]], ["rkey": "2"]]])).service
            .loadSpaceBundle(did: Self.alex, space: Self.personal)
        #expect(bundle.parts.isEmpty && bundle.failed == ["to.atpota.tracker.entryPart"])
    }

    @Test func theParts() async {
        let part: JSONObject = [
            "entry": "at://did:plc:alex/to.atpota.tracker.entry/3lrow1", "tracker": "at://did:plc:alex/to.atpota.tracker.dataset/run",
            "fields": [["key": "hr", "value": 152]], "createdAt": "2026-12-12T09:00:00.000Z",
        ]
        let folderPart: JSONObject = [
            "folder": "at://did:plc:alex/to.atpota.tracker.folder/3lbody", "createdAt": "2026-12-01T09:00:00.000Z",
            "members": ["at://did:plc:alex/to.atpota.tracker.number/water", .string("\(Self.personal)/did:plc:alex/to.atpota.tracker.number/pulse")],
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
            RepoRecord(uri: "\(Self.personal)/did:plc:alex/to.atpota.tracker.\(name)/\(rkey)", rkey: rkey, cid: cid,
                       collection: "to.atpota.tracker.\(name)", space: Self.personal, value: value)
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
        #expect(Set(partly.failed) == ["to.atpota.tracker.time", "to.atpota.tracker.entryPart"])
    }

    // MARK: A group's challenge

    @Test func aGroupsStanding() async throws {
        let rig = await BFFRig.signedIn(Self.alex)
        let service = Rig(FakeRepoAgent(did: Self.alex), client: rig.client).service
        func row(_ did: String, _ name: String, _ rkey: String, _ value: JSONValue) -> JSONValue {
            ["did": .string(did), "collection": .string("to.atpota.tracker.\(name)"), "rkey": .string(rkey), "uri": .string("at://\(did)/\(rkey)"), "value": value]
        }
        rig.net.enqueue(.json(["success": true, "data": ["records": [
            row("a", "challengeParticipant", "1", [:]), row("b", "number", "t", ["name": "Swim"]),
            row("b", "entry", "late", ["tracker": "at://t", "date": "2026-10-18"]), row("b", "entry", "none", .null),
            row("b", "entry", "early", ["tracker": "at://t", "date": "2026-10-17"]),
        ], "members": ["a", "b", "c"], "partial": true]]))
        let field = try await service.loadSpaceChallengeField(space: Self.group, substrate: "number")
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["collections"]
            == ["to.atpota.tracker.challengeParticipant", "to.atpota.tracker.entry", "to.atpota.tracker.number"])
        #expect(field.participants.map(\.did) == ["a"] && field.trackers.map(\.rkey) == ["t"])
        #expect(field.entriesByTracker.mapValues { $0.map(\.rkey) } == ["at://t": ["early", "late"]])
        #expect(field.partial && field.members == ["a", "b", "c"])

        rig.net.enqueue(.json(["success": true, "data": ["records": [row("b", "number", "t", [:])]]]))
        let unknown = try await service.loadSpaceChallengeField(space: Self.group, substrate: "habit")
        #expect(unknown == SpaceChallengeField())
        #expect(rig.net.requests.last?.bodyJSON?.objectValue?["collections"]?.arrayValue?.count == 2)
    }
}
