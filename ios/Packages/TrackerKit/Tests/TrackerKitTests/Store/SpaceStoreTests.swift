// SpaceStore (docs/ios/port/02-store.md §1.17, §2.23, §3.8, vectors §5.13;
// `src/state/spaceStore.js`): the real `SpaceService` over a host in memory.
// Expected values: the section's, and Node 22 over the web's store with the
// same answers.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor @Suite struct SpaceStoreTests {
    nonisolated static let me = StoreVectors.me
    nonisolated static let personal = StoreVectors.personal
    nonisolated static let group = StoreVectors.group
    nonisolated static let personalType = "\(StoreVectors.ns).personal"
    nonisolated static let groupType = "\(StoreVectors.ns).group"
    nonisolated static let (a, b) = ("did:plc:a", "did:plc:b")
    nonisolated static let cache = "tracker-spaces-did:plc:me"
    nonisolated static let support = "tracker-spaces-support"
    nonisolated static let down = XRPCError(status: 502, code: nil, message: "Bad gateway")
    nonisolated static let listSpaces = "com.atproto.space.listSpaces"
    nonisolated static let putRecord = "com.atproto.space.putRecord"
    nonisolated static let createSpace = "com.atproto.simplespace.createSpace"
    nonisolated static let deleteSpace = "com.atproto.simplespace.deleteSpace"
    nonisolated static let putMember = "com.atproto.simplespace.putMember"
    nonisolated static let removeMember = "com.atproto.simplespace.removeMember"
    nonisolated static let listMembers = "com.atproto.simplespace.listMembers"

    /// An account's host: `FakeRepoAgent`, whose calls a test can answer, refuse or hold.
    final class Host: RepoAgent {
        typealias Rule = @Sendable (_ nsid: String, _ input: JSONObject) throws -> JSONValue?
        private struct Script {
            var rule: Rule = { _, _ in nil }
            var holds: [String: FakeStoreServices.Gate] = [:]
            var calls: [(nsid: String, input: JSONObject)] = []
        }

        private let repo: FakeRepoAgent
        private let script = Mutex(Script())

        init(did: String) { repo = FakeRepoAgent(did: did) }

        /// What calls get from now on: the rule's answer or error, or for nil the host's own.
        func answer(_ rule: @escaping Rule) { script.withLock { $0.rule = rule } }
        func fail(_ nsid: String, _ error: XRPCError = SpaceStoreTests.down) {
            answer { asked, _ in if asked == nsid { throw error } else { nil } }
        }

        func recover() { answer { _, _ in nil } }

        /// The next call of `nsid` waits until the gate opens.
        func hold(_ nsid: String) -> FakeStoreServices.Gate {
            let gate = FakeStoreServices.Gate()
            script.withLock { $0.holds[nsid] = gate }
            return gate
        }

        /// What `nsid` was asked with, every time.
        func calls(_ nsid: String) -> [JSONObject] { script.withLock { $0.calls.filter { $0.nsid == nsid }.map(\.input) } }
        var callCount: Int { script.withLock { $0.calls.count } }

        /// A space that is there already.
        func has(_ type: String, _ skey: String) async throws {
            _ = try await repo.createSpace(["type": .string(type), "skey": .string(skey)])
        }

        private func ask(_ nsid: String, _ input: JSONObject, _ call: () async throws -> JSONValue) async throws -> JSONValue {
            let gate = script.withLock { script in
                script.calls.append((nsid, input))
                return script.holds.removeValue(forKey: nsid)
            }
            if let gate { try await gate.wait() }
            if let given = try script.withLock({ $0.rule })(nsid, input) { return given }
            return try await call()
        }

        func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
            try await ask(nsid, FakeRepoAgent.input(params)) { try await repo.query(nsid, params: params, atprotoProxy: atprotoProxy) }
        }

        func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
            OrderedJSON(try await query(nsid, params: params, atprotoProxy: atprotoProxy))
        }

        func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
            try await ask(nsid, input) { try await repo.procedure(nsid, input: input) }
        }

        func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
            try await repo.uploadBlob(bytes, encoding: encoding)
        }
    }

    /// A device, two accounts' hosts and the backend.
    @MainActor final class Rig {
        let bff: BFFRig
        let kv = MemoryKeyValueStore()
        let toasts = ToastCenter(timers: ManualStoreTimers())
        let ids = SequenceIDSource()
        let host = Host(did: SpaceStoreTests.me)
        let other = Host(did: "did:plc:other")
        private(set) var store = SpaceStore()
        private(set) var changes = 0

        /// `spaces`: the backend asked for the grants at sign-in.
        init(spaces: Bool = true) async {
            var session = BFFRig.session(SpaceStoreTests.me).objectValue ?? [:]
            session["capabilities"] = ["spaces": .bool(spaces), "spacesForm": "alpha"]
            bff = BFFRig(.json(.object(session)), tokens: [SpaceStoreTests.me: "tok"], active: SpaceStoreTests.me)
            _ = await bff.client.initialize()
            launch()
        }

        /// One whose spaces were asked about.
        static func ready() async -> Rig {
            let rig = await Rig()
            await rig.store.initialize(did: SpaceStoreTests.me)
            return rig
        }

        /// The app again, on the same device.
        func launch() {
            let support = SpaceSupportCache(kv: kv) { BFFRig.now }
            store = SpaceStore(kv: kv, toasts: toasts, ids: ids) { [bff, host, other, ids] did in
                SpaceService(agent: did == SpaceStoreTests.me ? host : other, client: bff.client, cache: support, ids: ids, clock: bff.device)
            }
            store.onChange { [unowned self] in changes += 1 }
        }

        var said: [String] { toasts.toasts.map { "\($0.kind.rawValue): \($0.message)" } }
        var kept: JSONObject? {
            kv.string(forKey: SpaceStoreTests.cache).flatMap { try? TrackerJSON.decode(Data($0.utf8)).objectValue }
        }

        /// The backend's answer to the next `/spaces/read`.
        func names(_ folder: String?) {
            let rows: [JSONValue] = folder.map { [
                ["did": .string(SpaceStoreTests.a), "collection": "app.ethogram.folder", "rkey": "f", "uri": "at://f", "value": ["name": .string($0)]],
            ] } ?? []
            bff.net.enqueue(.json(["success": true, "data": ["records": .array(rows), "members": []]]))
        }
    }

    private func settle(until done: () -> Bool) async {
        for turn in 0 ..< 15_000 where !done() {
            if turn < 10_000 { await Task.yield() } else { try? await Task.sleep(for: .milliseconds(1)) }
        }
        #expect(done())
    }

    // MARK: §5.13

    @Test func aGroupStepByStep() async throws {
        let rig = await Rig.ready(), store = rig.store
        #expect(store.supported && store.status == .ready)

        // b can't be added: the group is in the list, without a name it never got, and nothing is toasted.
        rig.host.answer { nsid, input in
            if nsid == Self.putMember, input["did"] == .string(Self.b) { throw XRPCError(status: 400, code: nil, message: "No such account") }
            return nil
        }
        let half = try #require(await store.createGroupSteps(name: "Crew", members: [Self.a, Self.b]))
        let uri = try #require(half.uri)
        #expect(half.failed == .members && half.pending == [Self.b] && !half.named)
        #expect(store.groups.map(\.uri) == [uri] && store.groups[0].mine && uri.hasPrefix("at://\(Self.me)/space/\(Self.groupType)/"))
        #expect(store.labelsBySpace[uri] == nil)
        #expect(store.error == "No such account" && !store.busy && rig.said.isEmpty)

        // Carried on: who was left, then the name.
        rig.host.recover()
        let done = try #require(await store.createGroupSteps(name: "Crew", members: [Self.a, Self.b], resume: half))
        #expect(done.failed == nil && done.uri == uri && done.named && done.pending.isEmpty)
        let added = rig.host.calls(Self.putMember)
        #expect(added.map { $0["did"]?.stringValue } == [Self.me, Self.a, Self.b, Self.b])
        #expect(added.allSatisfy { $0["read"] == true && $0["write"] == true })
        #expect(rig.host.calls(Self.createSpace).count == 1)
        #expect(store.labelsBySpace[uri] == .some("Crew") && store.groups.count == 1 && store.error == nil)

        // Whether it listed.
        #expect(await store.refresh() == (true, true))
        rig.host.answer { nsid, _ in if nsid == Self.listSpaces { throw Self.down } else { nil } }
        #expect(await store.refresh() == (true, false))
        #expect(store.groups.map(\.uri) == [uri] && store.status == .ready && store.supported)
        #expect(store.error == "Bad gateway" && store.errorStatus == 502)
        rig.host.recover()

        #expect(await store.nameGroup(uri, name: "  Crew two "))
        #expect(store.labelsBySpace[uri] == .some("Crew two"))
        #expect(rig.host.calls(Self.putRecord).last?["record"]?.objectValue?["name"] == "Crew two")
        #expect(rig.kept?["labelsBySpace"] == .object([uri: "Crew two"]))
    }

    // MARK: Starting

    @Test func aFirstLaunch() async throws {
        let rig = await Rig()
        try await rig.host.has(Self.personalType, "self")
        try await rig.host.has(Self.groupType, "3kgrp")
        let gate = rig.host.hold(Self.listSpaces)
        let start = Task.immediate { await rig.store.initialize(did: Self.me) }
        #expect(rig.store.status == .checking && !rig.store.supported && rig.store.gateInput == SpaceGateInput(status: "checking"))
        await settle { gate.isWaiting }
        gate.open()
        await start.value
        #expect(rig.store.status == .ready && rig.store.personal == Self.personal)
        #expect(rig.store.groups == [.init(uri: Self.group, authority: Self.me, skey: "3kgrp", mine: true)])
        #expect(rig.store.allSpaceUris == [Self.personal, Self.group])
        #expect(rig.store.gateInput == SpaceGateInput(status: "ready", supported: true, groupCount: 1))
        // Once for `checking`, once for the answer.
        #expect(rig.changes == 2)
        #expect(rig.kept == ["supported": true, "personal": .string(Self.personal), "labelsBySpace": [:],
                             "groups": [["uri": .string(Self.group), "authority": .string(Self.me), "skey": "3kgrp", "mine": true]]])

        // The same account again: nothing asked.
        let asked = rig.host.callCount
        await rig.store.initialize(did: Self.me)
        await rig.store.initialize(did: "")
        #expect(rig.host.callCount == asked && rig.changes == 2)
    }

    /// What was kept is in place before the first wait.
    @Test func theNextLaunch() async {
        let rig = await Rig()
        rig.kv.setString(#"{"supported":true,"personal":"\#(Self.personal)","groups":[{"uri":"\#(Self.group)","authority":"did:plc:me","skey":"3kgrp","mine":true}],"labelsBySpace":{"\#(Self.group)":"Crew","at://x":null}}"#, forKey: Self.cache)
        rig.host.fail(Self.listSpaces)
        let start = Task.immediate { await rig.store.initialize(did: Self.me) }
        #expect(rig.store.status == .ready && rig.store.supported && rig.store.allSpaceUris == [Self.personal, Self.group])
        #expect(rig.store.labelsBySpace == [Self.group: "Crew"])
        await start.value
        // No answer: known to work, so it still does, and the lists stand.
        #expect(rig.store.status == .ready && rig.store.supported && rig.store.personal == Self.personal)
        #expect(rig.store.error == "Bad gateway" && rig.store.errorStatus == 502)

        // One kept as a no says so until it is asked again, with no reason yet.
        let off = await Rig()
        off.kv.setString(#"{"supported":false,"personal":null,"groups":[],"labelsBySpace":{}}"#, forKey: Self.cache)
        let again = Task.immediate { await off.store.initialize(did: Self.me) }
        #expect(off.store.status == .unsupported && off.store.reason == nil)
        await again.value
        #expect(off.store.status == .ready)

        // What doesn't read is nothing kept.
        let broken = await Rig()
        broken.kv.setString("{", forKey: Self.cache)
        let third = Task.immediate { await broken.store.initialize(did: Self.me) }
        #expect(broken.store.status == .checking)
        await third.value
    }

    // MARK: Asking the host

    @Test func whoSaysNo() async {
        // The backend: nobody is asked.
        let backend = await Rig(spaces: false)
        await backend.store.initialize(did: Self.me)
        #expect(backend.store.status == .unsupported && backend.store.reason == .backend && backend.host.callCount == 0)
        #expect(backend.store.gateInput == SpaceGateInput(status: "unsupported", reason: "backend"))
        #expect(backend.kept?["supported"] == false)
        #expect(await backend.store.refresh() == (true, false))

        // The host.
        let host = await Rig()
        host.host.fail(Self.listSpaces, XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented"))
        await host.store.initialize(did: Self.me)
        #expect(host.store.status == .unsupported && host.store.reason == .pds && host.store.error == nil && host.store.errorStatus == nil)
        // Remembered, until it is asked for.
        host.host.recover()
        #expect(await host.store.refresh() == (true, false))
        #expect(await host.store.refresh(force: true) == (true, true))
        #expect(host.store.supported && host.store.reason == nil)
    }

    /// Nobody answered: not a no.
    @Test func noAnswer() async {
        let rig = await Rig()
        rig.host.fail(Self.listSpaces, XRPCError(status: 401, code: nil, message: "expired"))
        await rig.store.initialize(did: Self.me)
        #expect(rig.store.status == .unsupported && rig.store.reason == nil)
        #expect(rig.store.gateInput == SpaceGateInput(status: "unsupported", error: "expired", errorStatus: 401))
        #expect(await rig.store.refresh() == (false, false))
        #expect(rig.kv.string(forKey: Self.support) == nil)

        // Found to work, then asked while nobody answers.
        rig.host.recover()
        #expect(await rig.store.refresh() == (true, true))
        rig.host.fail(Self.listSpaces)
        #expect(await rig.store.refresh(force: true) == (false, false))
        #expect(rig.store.status == .ready && rig.store.supported && rig.store.errorStatus == 502 && rig.kept?["supported"] == true)
        // A listing that works clears it.
        rig.host.recover()
        #expect(await rig.store.refresh() == (true, true))
        #expect(rig.store.error == nil && rig.store.errorStatus == nil)
        // A 404 with no word of the method is no answer either.
        rig.host.fail(Self.listSpaces, XRPCError(status: 404, code: nil, message: "com.atproto.space.listSpaces failed (HTTP 404)"))
        #expect(await rig.store.refresh(force: true) == (false, false))
        #expect(rig.store.supported && rig.kept?["supported"] == true)
        // A no the host gave stands when it is asked again and nobody answers.
        rig.host.fail(Self.listSpaces, XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented"))
        #expect(await rig.store.refresh(force: true) == (true, false))
        rig.host.fail(Self.listSpaces)
        #expect(await rig.store.refresh(force: true) == (false, false))
        #expect(!rig.store.supported && rig.store.reason == .pds)
        // Nobody signed in: nothing asked.
        #expect(await SpaceStore().refresh() == (false, false))
    }

    @Test func whoseSpacesTheyAre() async {
        let rig = await Rig()
        let theirs = "at://\(Self.a)/space/\(Self.groupType)/3kother"
        rig.host.answer { nsid, _ in
            guard nsid == Self.listSpaces else { return nil }
            let uris = ["at://\(Self.a)/space/\(Self.personalType)/self", theirs, Self.personal, "at://\(Self.me)/space/x.y.z/self", "at://nonsense", Self.group]
            return ["spaces": .array(uris.map { ["uri": .string($0)] })]
        }
        await rig.store.initialize(did: Self.me)
        #expect(rig.store.personal == Self.personal)
        #expect(rig.store.groups == [.init(uri: theirs, authority: Self.a, skey: "3kother", mine: false),
                                     .init(uri: Self.group, authority: Self.me, skey: "3kgrp", mine: true)])
    }

    // MARK: Leaving

    @Test func anAccountLeft() async throws {
        let rig = await Rig.ready(), store = rig.store
        #expect(await store.ensurePersonalSpace() == Self.personal)
        rig.host.fail(Self.listMembers)
        await store.loadMembers(Self.personal)
        #expect(rig.kv.string(forKey: Self.support) != nil)

        // Forgetting another one leaves this one's be.
        rig.kv.setString("{}", forKey: "tracker-spaces-did:plc:b")
        store.forgetCache(of: Self.me)
        store.forgetCache(of: "")
        store.forgetCache(of: Self.b)
        #expect(rig.kept != nil && rig.kv.string(forKey: "tracker-spaces-did:plc:b") == nil)

        store.reset()
        #expect(store.status == .idle && !store.supported && store.allSpaceUris.isEmpty && store.membersBySpace.isEmpty && rig.kept != nil)
        // The next account's host is asked for itself, even straight after.
        rig.other.fail(Self.listSpaces, XRPCError(status: 404, code: "XRPCNotSupported", message: "XRPCNotSupported"))
        await store.initialize(did: "did:plc:other")
        #expect(store.status == .unsupported && store.reason == .pds && store.personal == nil)

        // Back, with nothing between: the other one's word isn't this one's.
        await store.initialize(did: Self.me)
        #expect(store.status == .ready && store.personal == Self.personal)
        store.reset(forgetCache: true)
        #expect(rig.kept == nil)
    }

    /// What comes back to another account, or to nobody, changes nothing and says nothing.
    @Test func answersThatComeTooLate() async throws {
        func late(_ nsid: String, fails: Bool, _ call: @escaping @MainActor (SpaceStore) async -> Bool) async {
            let rig = await Rig.ready()
            let gate = rig.host.hold(nsid)
            let answer = Task.immediate { await call(rig.store) }
            await settle { gate.isWaiting }
            rig.store.reset()
            let changes = rig.changes
            gate.open(fails ? Self.down : nil)
            #expect(await !answer.value, "\(nsid)")
            #expect(rig.changes == changes && rig.said.isEmpty && rig.store.allSpaceUris.isEmpty && !rig.store.busy, "\(nsid) \(fails)")
        }
        for fails in [false, true] {
            await late(Self.listSpaces, fails: fails) { await $0.refresh() != (false, false) }
            await late(Self.createSpace, fails: fails) { await $0.ensurePersonalSpace() != nil }
            await late(Self.createSpace, fails: fails) { await $0.createGroupSteps(name: "Crew") != nil }
            await late(Self.putRecord, fails: fails) { await $0.nameGroup(Self.group, name: "Crew") }
            await late(Self.listMembers, fails: fails) { await !$0.loadMembers(Self.group).isEmpty }
            await late(Self.putMember, fails: fails) { await $0.addMember(Self.group, did: Self.a) }
            await late(Self.removeMember, fails: fails) { await $0.removeMember(Self.group, did: Self.a) }
            await late(Self.deleteSpace, fails: fails) { await $0.deleteGroup(Self.group) }
        }
    }

    // MARK: The personal space

    @Test func thePersonalSpace() async {
        let rig = await Rig.ready(), store = rig.store
        rig.host.fail(Self.createSpace)
        #expect(await store.ensurePersonalSpace() == nil)
        #expect(rig.said == ["error: Couldn’t create your private space."] && store.error == "Bad gateway" && !store.busy)
        rig.host.recover()
        #expect(await store.ensurePersonalSpace() == Self.personal)
        #expect(store.personal == Self.personal && rig.kept?["personal"] == .string(Self.personal))
        // It is there: nothing is asked.
        let asked = rig.host.callCount
        #expect(await store.ensurePersonalSpace() == Self.personal && rig.host.callCount == asked)

        let off = await Rig(spaces: false)
        await off.store.initialize(did: Self.me)
        #expect(await off.store.ensurePersonalSpace() == nil && off.said.isEmpty)
    }

    // MARK: Groups

    @Test func aGroup() async throws {
        let rig = await Rig.ready(), store = rig.store
        let made = try #require(await store.createGroupSteps(name: "Crew", description: "Runs", members: [Self.a])), uri = try #require(made.uri)
        #expect(made.failed == nil && made.pending.isEmpty && made.named)
        #expect(store.groups.map(\.uri) == [uri] && store.labelsBySpace == [uri: "Crew"] && !store.busy)
        #expect(rig.host.calls(Self.putRecord).last?["record"]?.objectValue?["description"] == "Runs")
        // The newest first; one with no name has none.
        let second = try #require(await store.createGroupSteps(name: "")?.uri)
        #expect(store.groups.map(\.uri) == [second, uri] && store.labelsBySpace == [uri: "Crew"])
        // One that stopped part way is there all the same, and it says nothing.
        rig.host.fail(Self.putMember)
        let half = try #require(await store.createGroupSteps(name: "Half", members: [Self.a]))
        #expect(half.failed == .members && half.pending == [Self.me, Self.a] && !half.named)
        #expect(rig.said.isEmpty && store.groups.map(\.uri) == [half.uri, second, uri] && store.error == "Bad gateway")

        // Not offered where spaces don't work.
        let off = await Rig(spaces: false)
        await off.store.initialize(did: Self.me)
        let none = await off.store.createGroupSteps(name: "Crew", resume: GroupStepsResult(uri: Self.group, failed: .name))
        #expect(none == nil && off.host.callCount == 0)
    }

    @Test func stepsThatStopEarly() async throws {
        let rig = await Rig.ready(), store = rig.store
        rig.host.fail(Self.createSpace)
        let nothing = try #require(await store.createGroupSteps(name: "Crew", members: [Self.a]))
        #expect(nothing.uri == nil && nothing.failed == .space && nothing.pending == [Self.me, Self.a])
        #expect(store.groups.isEmpty && store.error == "Bad gateway" && rig.said.isEmpty)

        // A host that doesn't say where it is: its address is known all the same.
        rig.host.answer { nsid, _ in nsid == Self.createSpace ? [:] : nil }
        let unnamed = try #require(await store.createGroupSteps(name: "  "))
        #expect(unnamed.failed == nil && !unnamed.named)
        #expect(unnamed.uri == "at://\(Self.me)/space/\(Self.groupType)/\(try #require(rig.host.calls(Self.createSpace).last?["skey"]?.stringValue))")
        #expect(store.labelsBySpace.isEmpty && rig.host.calls(Self.putRecord).isEmpty)

        rig.host.fail(Self.putRecord)
        let nameless = try #require(await store.createGroupSteps(name: "Crew"))
        #expect(nameless.failed == .name && nameless.pending.isEmpty && store.groups.first?.uri == nameless.uri)
    }

    @Test func namingAGroup() async {
        let rig = await Rig.ready(), store = rig.store
        #expect(!(await store.nameGroup("", name: "Crew")))
        #expect(!(await store.nameGroup(Self.group, name: "  ")))
        rig.host.fail(Self.putRecord)
        #expect(!(await store.nameGroup(Self.group, name: "Crew")))
        #expect(rig.said == ["error: Couldn’t name the group."] && store.labelsBySpace.isEmpty)
    }

    @Test func aGroupsName() async {
        let rig = await Rig.ready(), store = rig.store
        rig.names("Crew")
        // Every row asks; one read answers them all.
        let first = Task.immediate { await store.loadLabel(Self.group) }
        #expect(store.labelsBySpace == [Self.group: nil])
        #expect(await store.loadLabel(Self.group) == nil)
        #expect(await first.value == "Crew")
        #expect(await store.loadLabel(Self.group) == "Crew")
        #expect(store.labelsBySpace == [Self.group: "Crew"] && rig.kept?["labelsBySpace"] == .object([Self.group: "Crew"]))

        // None yet, and a read that fails: not asked again in this launch, and not kept past it.
        rig.names(nil)
        #expect(await store.loadLabel("\(Self.group)2") == nil)
        rig.bff.net.enqueue(.status(502))
        #expect(await store.loadLabel("\(Self.group)3") == nil)
        #expect(await store.loadLabel("\(Self.group)2") == nil)
        #expect(await store.loadLabel("\(Self.group)3") == nil)
        #expect(store.labelsBySpace == [Self.group: "Crew", "\(Self.group)2": nil, "\(Self.group)3": nil])
        await store.refresh()
        #expect(rig.kept?["labelsBySpace"] == .object([Self.group: "Crew"]) && rig.bff.net.unused == 0)
        rig.launch()
        await rig.store.initialize(did: Self.me)
        rig.names("Named since")
        #expect(await rig.store.loadLabel("\(Self.group)2") == "Named since")
        #expect(await rig.store.loadLabel("") == nil)
        #expect(await SpaceStore().loadLabel(Self.group) == nil)
    }

    @Test func members() async {
        let rig = await Rig.ready(), store = rig.store
        #expect(await store.addMember(Self.group, did: Self.a))
        #expect(await store.addMember(Self.group, did: Self.b, read: true, write: false))
        #expect(store.membersBySpace[Self.group] == [.init(did: Self.a, read: true, write: true), .init(did: Self.b, read: true, write: false)])
        // The same one again changes what they may do, in place.
        #expect(await store.addMember(Self.group, did: Self.a, read: true, write: false))
        #expect(store.membersBySpace[Self.group]?.map(\.write) == [false, false])
        #expect(rig.host.calls(Self.putMember).last == ["space": .string(Self.group), "did": .string(Self.a), "read": true, "write": false])
        #expect(await store.loadMembers(Self.group).map(\.did) == [Self.b, Self.a])
        #expect(await store.removeMember(Self.group, did: Self.b))
        #expect(store.membersBySpace[Self.group]?.map(\.did) == [Self.a])

        // The host's words when it has some, else the app's.
        rig.host.fail(Self.putMember, XRPCError(status: 400, code: nil, message: "Too many members"))
        #expect(!(await store.addMember(Self.group, did: Self.b)))
        rig.host.fail(Self.putMember, XRPCError(status: 400, code: nil, message: ""))
        #expect(!(await store.addMember(Self.group, did: Self.b)))
        rig.host.fail(Self.removeMember, XRPCError(status: 400, code: nil, message: ""))
        #expect(!(await store.removeMember(Self.group, did: Self.a)))
        #expect(rig.said == ["error: Too many members", "error: Couldn’t add that member.", "error: Couldn’t remove that member."])
        #expect(store.membersBySpace[Self.group]?.map(\.did) == [Self.a])

        // Only its owner may be told: nobody, and nothing said.
        rig.host.fail(Self.listMembers, XRPCError(status: 403, code: nil, message: "no"))
        #expect(await store.loadMembers(Self.group).isEmpty)
        #expect(store.membersBySpace[Self.group] == [] && rig.said.count == 3)
        #expect(!(await store.addMember("", did: Self.a)))
        #expect(!(await store.removeMember(Self.group, did: "")))
        #expect(await store.loadMembers("").isEmpty)
    }

    @Test func deletingAGroup() async throws {
        let rig = await Rig.ready(), store = rig.store
        let uri = try #require(await store.createGroupSteps(name: "Crew")?.uri)
        await store.loadMembers(uri)
        rig.host.fail(Self.deleteSpace)
        #expect(!(await store.deleteGroup(uri)))
        #expect(rig.said == ["error: Couldn’t delete the space."] && store.groups.count == 1 && !store.busy)
        rig.host.recover()
        #expect(await store.deleteGroup(uri))
        #expect(store.groups.isEmpty && store.membersBySpace.isEmpty && rig.kept?["groups"] == [])
        #expect(!(await store.deleteGroup("")))
    }
}
