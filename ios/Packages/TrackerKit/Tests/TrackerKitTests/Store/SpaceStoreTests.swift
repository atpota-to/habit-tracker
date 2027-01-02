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
    nonisolated static let support = "tracker-spaces-support-did:plc:me"
    nonisolated static let down = XRPCError(status: 502, code: nil, message: "Bad gateway")
    nonisolated static let listSpaces = "com.atproto.space.listSpaces"
    nonisolated static let putRecord = "com.atproto.space.putRecord"
    nonisolated static let createSpace = "com.atproto.space.createSpace"
    nonisolated static let deleteSpace = "com.atproto.space.deleteSpace"
    nonisolated static let putMembers = "com.atproto.memberspace.putMembers"
    nonisolated static let removeMembers = "com.atproto.memberspace.removeMembers"
    nonisolated static let listMembers = "com.atproto.memberspace.listMembers"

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
        func has(_ space: String) { repo.has(space: space) }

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
            session["capabilities"] = ["spaces": .bool(spaces)]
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

        /// What the device keeps of anyone's spaces.
        var keys: Set<String> {
            Set(["did:plc:me", "did:plc:b", "did:plc:other"].flatMap { ["tracker-spaces-\($0)", "tracker-spaces-support-\($0)"] } + ["tracker-spaces-support"])
                .filter { kv.string(forKey: $0) != nil }
        }

        var said: [String] { toasts.toasts.map { "\($0.kind.rawValue): \($0.message)" } }
        var kept: JSONObject? {
            kv.string(forKey: SpaceStoreTests.cache).flatMap { try? TrackerJSON.decode(Data($0.utf8)).objectValue }
        }

        /// How often the backend was asked for what others keep in a space.
        var reads: Int { bff.net.requests.filter { $0.path == "/spaces/read" }.count }

        /// The backend's answer to the next `/spaces/read`: a folder and a
        /// challenge with these names, and whether a member's host didn't say.
        func names(_ folder: String?, challenge: String? = nil, partial: Bool = false) {
            let rows: [JSONValue] = [("folder", folder), ("challenge", challenge)].compactMap { kind, name in
                name.map { ["did": .string(SpaceStoreTests.a), "collection": .string("app.ethogram.\(kind)"), "rkey": "f", "uri": "at://f",
                            "value": ["name": .string($0)]] }
            }
            bff.net.enqueue(.json(["success": true, "data": ["records": .array(rows), "members": [], "partial": .bool(partial)]]))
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
            if nsid == Self.putMembers, FakeRepoAgent.people(input) == [Self.b] { throw XRPCError(status: 400, code: nil, message: "No such account") }
            return nil
        }
        let half = try #require(await store.createGroupSteps(name: "Crew", members: [Self.a, Self.b]))
        let uri = try #require(half.uri)
        #expect(half.failed == .members && half.pending == [Self.b] && !half.named)
        #expect(store.groups.map(\.uri) == [uri] && store.groups[0].mine && uri.hasPrefix("at:space/\(Self.me)/\(Self.groupType)/"))
        #expect(store.labelsBySpace[uri] == nil)
        #expect(store.error == "No such account" && !store.busy && rig.said.isEmpty)

        // Carried on: who was left, then the name.
        rig.host.recover()
        let done = try #require(await store.createGroupSteps(name: "Crew", members: [Self.a, Self.b], resume: half))
        #expect(done.failed == nil && done.uri == uri && done.named && done.pending.isEmpty)
        // One at a time, so that where it stopped is known.
        let added = rig.host.calls(Self.putMembers)
        #expect(added.map(FakeRepoAgent.people) == [[Self.me], [Self.a], [Self.b], [Self.b]])
        #expect(added.allSatisfy { $0["members"]?.arrayValue?.first?.objectValue.map { $0["read"] == true && $0["write"] == true } == true })
        // Those in it can see who else is: it publishes its policy and its members.
        #expect(rig.host.calls(Self.createSpace).map { $0["policy"] } == [.object(SpacePolicy.member())])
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

    @Test func aFirstLaunch() async {
        let rig = await Rig()
        rig.host.has(Self.personal)
        rig.host.has(Self.group)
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

        // One kept as a no is asked about again, and nothing is known until then.
        let off = await Rig()
        off.kv.setString(#"{"supported":false,"personal":null,"groups":[],"labelsBySpace":{}}"#, forKey: Self.cache)
        let again = Task.immediate { await off.store.initialize(did: Self.me) }
        #expect(off.store.status == .checking && !off.store.supported && off.store.reason == nil)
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
        let theirs = "at:space/\(Self.a)/\(Self.groupType)/3kother"
        rig.host.answer { nsid, input in
            guard nsid == Self.listSpaces else { return nil }
            let uris = input["spaceType"] == .string(Self.personalType) ? ["at:space/\(Self.a)/\(Self.personalType)/self", Self.personal]
                : [theirs, "at:space/\(Self.me)/x.y.z/self", "at://\(Self.a)/\(Self.groupType)/3kalpha", "nonsense", Self.group]
            return ["spaces": .array(uris.map { ["space": .string($0)] })]
        }
        await rig.store.initialize(did: Self.me)
        // The probe, then a listing for each type, the personal space's of this account's own.
        #expect(Set(rig.host.calls(Self.listSpaces)) == [
            ["limit": 1, "spaceType": .string(Self.groupType)], ["limit": 100, "spaceType": .string(Self.groupType)],
            ["limit": 100, "spaceType": .string(Self.personalType), "spaceDid": .string(Self.me)],
        ])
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
        for key in ["tracker-spaces-did:plc:b", "tracker-spaces-support-did:plc:b"] { rig.kv.setString("{}", forKey: key) }
        store.forgetCache(of: Self.me)
        store.forgetCache(of: "")
        #expect(rig.keys.count == 4)
        store.forgetCache(of: Self.b)
        #expect(rig.keys == [Self.cache, Self.support])

        store.reset()
        #expect(store.status == .idle && !store.supported && store.allSpaceUris.isEmpty && store.membersBySpace.isEmpty)
        #expect(rig.keys == [Self.cache, Self.support], "it may be back")
        // The next account's host is asked for itself, even straight after.
        rig.other.fail(Self.listSpaces, XRPCError(status: 404, code: "XRPCNotSupported", message: "XRPCNotSupported"))
        await store.initialize(did: "did:plc:other")
        #expect(store.status == .unsupported && store.reason == .pds && store.personal == nil)

        // Back, with nothing between: the other one's word isn't this one's.
        await store.initialize(did: Self.me)
        #expect(store.status == .ready && store.personal == Self.personal)
        store.reset(forgetCache: true)
        store.forgetCache(of: "did:plc:other")
        #expect(rig.keys.isEmpty)
    }

    /// `check-services.mjs`: one account's host serving spaces says nothing of
    /// the next one's. The word an earlier build kept for the whole device is
    /// nobody's.
    @Test func eachAccountsHost() async {
        let rig = await Rig()
        rig.kv.setString(#"{"v":true,"at":1792351200000}"#, forKey: "tracker-spaces-support")
        rig.other.fail(Self.listSpaces, XRPCError(status: 501, code: "MethodNotImplemented", message: "MethodNotImplemented"))
        for (did, serves) in [(Self.me, true), ("did:plc:other", false), (Self.me, true), ("did:plc:other", false)] {
            // A switch opens the app anew as the other account.
            rig.launch()
            await rig.store.initialize(did: did)
            #expect(rig.store.supported == serves, "\(did)")
        }
        // Signed out with a check still out: its answer isn't kept.
        rig.launch()
        rig.kv.setString(nil, forKey: Self.support)
        let gate = rig.host.hold(Self.listSpaces), store = rig.store
        let waiting = Task.immediate { await store.initialize(did: Self.me) }
        await settle { gate.isWaiting }
        store.reset(forgetCache: true)
        gate.open()
        await waiting.value
        #expect(rig.keys == ["tracker-spaces-did:plc:other", "tracker-spaces-support-did:plc:other"])
        store.forgetCache(of: "did:plc:other")
        #expect(rig.keys.isEmpty)
    }

    nonisolated private static let nos = [
        XRPCError(status: 501, code: "MethodNotImplemented", message: "Method Not Implemented"),
        XRPCError(status: 404, code: "XRPCNotSupported", message: "XRPCNotSupported"),
        XRPCError(status: 400, code: "InvalidRequest", message: "No service configured for com.atproto.space.listSpaces"),
        XRPCError(status: 400, code: nil, message: "Unknown XRPC method: com.atproto.space.listSpaces"),
    ]
    nonisolated private static let untold = [
        down, XRPCError(status: nil, code: nil, message: "The network connection was lost."),
        XRPCError(status: 400, code: "InvalidRequest", message: "Invalid limit"),
        XRPCError(status: 403, code: "ScopeMissingError", message: "Missing required scope"),
        XRPCError(status: 501, code: nil, message: "com.atproto.space.listSpaces failed (HTTP 501)"),
        XRPCError(status: 415, code: "InvalidRequest", message: "Unsupported media type"),
    ]

    /// `check-services.mjs`: spaces are off only when the host says it doesn't
    /// know them; anything else leaves what was known.
    @Test func offOnlyWhenTheHostSaysSo() async {
        func said(_ rig: Rig) -> [String] {
            ["\(rig.store.status)", "\(rig.store.supported)", rig.store.reason?.rawValue ?? "nil", "\(rig.store.groups.count)",
             rig.kv.string(forKey: Self.support) ?? "nil"]
        }
        func start(_ error: XRPCError?) async -> Rig {
            let rig = await Rig()
            rig.host.has(Self.group)
            if let error { rig.host.fail(Self.listSpaces, error) }
            await rig.store.initialize(did: Self.me)
            return rig
        }
        let kept = #"{"v":false,"at":1792351200000}"#
        for no in Self.nos {
            #expect(await said(start(no)) == ["unsupported", "false", "pds", "0", kept], "\(no.message)")
            let once = await start(nil)
            once.host.fail(Self.listSpaces, no)
            await once.store.refresh(force: true)
            #expect(said(once).dropLast(2) == ["unsupported", "false", "pds"] && said(once).last == kept, "\(no.message), once it did")
        }
        for answer in Self.untold {
            #expect(await said(start(answer)) == ["unsupported", "false", "nil", "0", "nil"], "\(answer.message)")
            for first in [nil, Self.nos[1]] {
                let rig = await start(first), before = said(rig)
                rig.host.fail(Self.listSpaces, answer)
                #expect(await rig.store.refresh(force: true) == (false, false))
                #expect(said(rig) == before, "\(answer.message), where \(first == nil ? "they work" : "they don't")")
            }
        }
    }

    /// What an earlier build kept in the alpha's form is dropped, at launch and
    /// where a deletion looks: no host knows a space by it.
    @Test func anAddressOfTheAlphas() async {
        let alpha = "at://did:plc:me/space/\(Self.groupType)/3kgrp"
        let rig = await Rig()
        func keep(_ personal: String, _ groups: [String]) {
            let rows = groups.map { #"{"uri":"\#($0)","authority":"did:plc:me","skey":"3kgrp","mine":true}"# }.joined(separator: ",")
            rig.kv.setString(#"{"supported":true,"personal":"\#(personal)","groups":[\#(rows)],"labelsBySpace":{"\#(alpha)":"Old","\#(Self.group)":"Crew"}}"#, forKey: Self.cache)
        }
        keep("at://did:plc:me/space/\(Self.personalType)/self", [alpha, Self.group])
        #expect(rig.store.kept(of: Self.me) == [Self.group])
        rig.host.fail(Self.listSpaces)
        await rig.store.initialize(did: Self.me)
        #expect(rig.store.supported && rig.store.personal == nil && rig.store.allSpaceUris == [Self.group])
        #expect(rig.store.labelsBySpace == [Self.group: "Crew"])
        rig.host.recover()
        await rig.store.refresh()
        #expect(rig.kv.string(forKey: Self.cache)?.contains("at://") == false)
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
            await late(Self.putMembers, fails: fails) { await $0.addMember(Self.group, did: Self.a) }
            await late(Self.removeMembers, fails: fails) { await $0.removeMember(Self.group, did: Self.a) }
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
        rig.host.fail(Self.putMembers)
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
        #expect(unnamed.uri == "at:space/\(Self.me)/\(Self.groupType)/\(try #require(rig.host.calls(Self.createSpace).last?["skey"]?.stringValue))")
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
        #expect(rig.said == ["error: Couldn’t name the circle."] && store.labelsBySpace.isEmpty)
    }

    /// `check-services.mjs`: a group named later shows its name, and one whose
    /// name couldn't be read is asked again.
    @Test func aGroupsName() async {
        let rig = await Rig.ready(), store = rig.store
        rig.names("Crew")
        // Every row asks; one read answers them all.
        let first = Task.immediate { await store.loadLabel(Self.group) }
        let second = Task.immediate { await store.loadLabel(Self.group) }
        #expect(store.labelsBySpace.isEmpty)
        #expect(await first.value == "Crew")
        #expect(await second.value == "Crew")
        #expect(await store.loadLabel(Self.group) == "Crew" && rig.reads == 1)
        #expect(store.labelsBySpace == [Self.group: "Crew"] && rig.kept?["labelsBySpace"] == .object([Self.group: "Crew"]))

        // None yet: that stands while the app is open, and isn't kept past it.
        let (none, unread) = ("\(Self.group)2", "\(Self.group)3")
        rig.names(nil)
        #expect(await store.loadLabel(none) == nil)
        #expect(await store.loadLabel(none) == nil && rig.reads == 2)
        #expect(store.labelsBySpace == [Self.group: "Crew", none: nil])
        await store.refresh()
        #expect(rig.kept?["labelsBySpace"] == .object([Self.group: "Crew"]))

        // A read that fails is no answer: whoever asks next asks again.
        rig.bff.net.enqueue(.status(502))
        #expect(await store.loadLabel(unread) == nil && store.labelsBySpace[unread] == nil)
        rig.names("Read at last")
        #expect(await store.loadLabel(unread) == "Read at last" && rig.reads == 4)

        // Nor is one a member's host was missing from, unless the name came:
        // neither "no name" nor a challenge's stands in for it.
        let half = "\(Self.group)5"
        for challenge in [nil, "Autumn kilometres"] {
            rig.names(nil, challenge: challenge, partial: true)
            #expect(await store.loadLabel(half) == nil && store.labelsBySpace[half] == nil)
        }
        rig.names("Night runs", challenge: "Autumn kilometres", partial: true)
        #expect(await store.loadLabel(half) == "Night runs" && rig.reads == 7)

        // The next launch: a name is kept, and one that was missing is asked for.
        rig.launch()
        await rig.store.initialize(did: Self.me)
        #expect(await rig.store.loadLabel(Self.group) == "Crew" && rig.reads == 7)
        rig.names("Named since")
        #expect(await rig.store.loadLabel(none) == "Named since")
        #expect(await rig.store.loadLabel("") == nil)
        #expect(await SpaceStore().loadLabel(Self.group) == nil)

        // Left while it was read: nothing is kept of it.
        rig.launch()
        await rig.store.initialize(did: Self.me)
        rig.names("Too late")
        let late = Task.immediate { [store = rig.store] in await store.loadLabel("\(Self.group)4") }
        rig.store.reset()
        #expect(await late.value == nil && rig.store.labelsBySpace.isEmpty)
    }

    @Test func members() async {
        let rig = await Rig.ready(), store = rig.store
        #expect(await store.addMember(Self.group, did: Self.a))
        #expect(await store.addMember(Self.group, did: Self.b, read: true, write: false))
        #expect(store.membersBySpace[Self.group] == [.init(did: Self.a, read: true, write: true), .init(did: Self.b, read: true, write: false)])
        // The same one again changes what they may do, in place.
        #expect(await store.addMember(Self.group, did: Self.a, read: true, write: false))
        #expect(store.membersBySpace[Self.group]?.map(\.write) == [false, false])
        #expect(rig.host.calls(Self.putMembers).last
            == ["space": .string(Self.group), "members": [["did": .string(Self.a), "read": true, "write": false]]])
        #expect(await store.loadMembers(Self.group).map(\.did) == [Self.b, Self.a])
        #expect(await store.removeMember(Self.group, did: Self.b))
        #expect(rig.host.calls(Self.removeMembers) == [["space": .string(Self.group), "dids": [.string(Self.b)]]])
        #expect(store.membersBySpace[Self.group]?.map(\.did) == [Self.a])

        // The host's words when it has some, else the app's.
        rig.host.fail(Self.putMembers, XRPCError(status: 400, code: nil, message: "Too many members"))
        #expect(!(await store.addMember(Self.group, did: Self.b)))
        rig.host.fail(Self.putMembers, XRPCError(status: 400, code: nil, message: ""))
        #expect(!(await store.addMember(Self.group, did: Self.b)))
        rig.host.fail(Self.removeMembers, XRPCError(status: 400, code: nil, message: ""))
        #expect(!(await store.removeMember(Self.group, did: Self.a)))
        #expect(rig.said == ["error: Too many members", "error: Couldn’t add that member.", "error: Couldn’t remove that member."])
        #expect(store.membersBySpace[Self.group]?.map(\.did) == [Self.a])

        // The host didn't say: the list there was stands, and nothing is said.
        rig.host.fail(Self.listMembers)
        #expect(await store.loadMembers(Self.group).map(\.did) == [Self.a])
        #expect(store.membersBySpace[Self.group]?.map(\.did) == [Self.a] && store.membersUnread == [Self.group] && rig.said.count == 3)
        #expect(store.membersFailed == [Self.group])
        // With none there, nobody, which isn't an empty group.
        #expect(await store.loadMembers("\(Self.group)2").isEmpty)
        #expect(store.membersBySpace["\(Self.group)2"] == [] && store.membersUnread.count == 2)
        rig.host.recover()
        #expect(await store.loadMembers(Self.group).map(\.did) == [Self.a] && store.membersUnread == ["\(Self.group)2"] && store.membersFailed == store.membersUnread)
        #expect(!(await store.addMember("", did: Self.a)))
        #expect(!(await store.removeMember(Self.group, did: "")))
        #expect(await store.loadMembers("").isEmpty)
    }

    /// Someone else's group: only its maker's host has the list, so it is read
    /// from what the group publishes to its members.
    @Test func membersOfSomeoneElsesGroup() async {
        let rig = await Rig.ready(), store = rig.store
        let theirs = "at:space/\(Self.a)/\(Self.groupType)/3kother", nsid = "com.atproto.memberspace.member"
        func publishes(_ people: [String], partial: Bool = false) {
            rig.bff.net.enqueue(.json(["success": true, "data": ["records": .array(people.map { did in
                ["did": .string(Self.a), "collection": .string(nsid), "rkey": .string(did), "uri": .string("\(theirs)/\(Self.a)/\(nsid)/\(did)"),
                 "value": ["read": true, "write": .bool(did != Self.b)]]
            }), "members": [.string(Self.a)], "partial": .bool(partial)]]))
        }
        publishes([Self.a, Self.me, Self.b])
        #expect(await store.loadMembers(theirs) == [.init(did: Self.a, read: true, write: true), .init(did: Self.me, read: true, write: true),
                                                    .init(did: Self.b, read: true, write: false)])
        #expect(store.membersBySpace[theirs]?.count == 3 && store.membersUnread.isEmpty)
        // A read that is refused, and one its maker's host was missing from,
        // leave the list there was.
        for fails in [{ rig.bff.net.enqueue(.status(502)) }, { publishes([], partial: true) }, { publishes([Self.a], partial: true) }] {
            fails()
            #expect(await store.loadMembers(theirs).count == 3)
            #expect(store.membersBySpace[theirs]?.count == 3 && store.membersUnread == [theirs] && store.membersFailed == [theirs])
        }
        // None published: nobody's list, not an empty one.
        publishes([])
        #expect(await store.loadMembers(theirs).isEmpty)
        #expect(store.membersBySpace[theirs] == [] && store.membersUnread == [theirs] && store.membersFailed.isEmpty && rig.said.isEmpty)
        #expect(rig.host.calls(Self.listMembers).isEmpty && rig.reads == 5)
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
