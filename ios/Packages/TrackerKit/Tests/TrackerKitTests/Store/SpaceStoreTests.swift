import Foundation
import Observation
import Testing
@testable import TrackerKit

/// `SpaceStore` (state/spaceStore.js; 02 §1.17, §2.23). For now its state
/// half: what a cold start paints from the device's cache, the text the
/// cache is written as, `allSpaceUris`, the observers and `reset`, with
/// every row of `js-store-leaf-spaces.json` beside the JS.
///
/// The file imports the package `@testable` because the two steps a cache
/// is seen through, `bind(did:)` and `writeCache()`, are the store's own
/// until K3.6 adds `initialize(did:)` and the calls that write the cache.
/// K3.6 adds 02 §5.13's cases (the group steps and the listing, over a fake
/// space service).
@MainActor @Suite struct SpaceStoreTests {
    private static let me = "did:plc:me"
    private static let personal = "at://did:plc:me/space/to.atpota.tracker.personal/self"
    private static let crew = SpaceStore.Group(uri: "at://did:plc:me/space/to.atpota.tracker.group/3kcrew", authority: "did:plc:me", skey: "3kcrew", mine: true)
    private static let club = SpaceStore.Group(uri: "at://did:plc:mira/space/to.atpota.tracker.group/3kclub", authority: "did:plc:mira", skey: "3kclub", mine: false)

    @MainActor private final class Tally {
        var count = 0
        var seen: [String] = []
    }

    /// A store over a cache that holds `text` for `did`, and the cache.
    private static func store(caching text: String? = nil, for did: String = me) -> (store: SpaceStore, kv: MemoryKeyValueStore) {
        let kv = MemoryKeyValueStore()
        kv.setString(text, forKey: "tracker-spaces-\(did)")
        return (SpaceStore(kv: kv), kv)
    }

    private static func check(_ store: SpaceStore, is state: JSStoreLeafFixture.Spaces.State, _ rows: inout Mismatches, _ at: String) {
        rows.check(store.status.rawValue, state.status, "\(at): status")
        rows.check(store.supported, state.supported, "\(at): supported")
        rows.check(store.reason?.rawValue, state.reason, "\(at): reason")
        rows.checkText(store.personal, state.personal, "\(at): personal")
        rows.check(store.groups, state.groups.map(\.value), "\(at): groups")
        rows.check(store.membersBySpace, state.membersBySpace.mapValues { $0.map(\.value) }, "\(at): membersBySpace")
        rows.check(store.labelsBySpace, state.labelsBySpace, "\(at): labelsBySpace")
        rows.check(store.busy, state.busy, "\(at): busy")
        rows.check(store.error, state.error, "\(at): error")
        rows.check(store.errorStatus, state.errorStatus, "\(at): errorStatus")
    }

    // MARK: The state

    @Test func aStoreStartsIdleWithNothing() throws {
        let (store, kv) = Self.store()
        let fixture: JSStoreLeafFixture.Spaces = try JSStoreLeafFixture.load("js-store-leaf-spaces")
        var rows = Mismatches()
        Self.check(store, is: fixture.idle, &rows, "a new store")
        rows.report("spaceStore.js's first state")
        #expect(store.status == .idle && store.allSpaceUris.isEmpty && store.did == nil && store.gen == 0)
        store.writeCache()                                                      // no account: nothing to write for
        #expect(kv.string(forKey: "tracker-spaces-") == nil && kv.string(forKey: "tracker-spaces-did:plc:me") == nil)
        #expect(SpaceStore.cacheKey(did: Self.me) == "tracker-spaces-did:plc:me")
        #expect(SpaceStore.Status.allRawValues == ["idle", "checking", "ready", "unsupported"])
        #expect(SpaceStore.Reason(rawValue: "backend") == .backend && SpaceStore.Reason(rawValue: "pds") == .pds && SpaceStore.Reason(rawValue: "") == nil)
    }

    // MARK: The cache, beside the JS

    /// Every cached text: what is painted from it before the network is
    /// read, `allSpaceUris`, the text written back, the same account bound
    /// again, and the reset.
    @Test func aColdStartPaintsWhatTheJSPaints() throws {
        let fixture: JSStoreLeafFixture.Spaces = try JSStoreLeafFixture.load("js-store-leaf-spaces")
        var rows = Mismatches()
        var painted: [String: Int] = [:]
        for (n, row) in fixture.rows.enumerated() {
            let at = "row \(n + 1) (\(row.stored.map { String(reflecting: $0) } ?? "no text"))"
            let (store, kv) = Self.store(caching: row.stored, for: row.did)
            let key = "tracker-spaces-\(row.did)"
            let told = Tally()
            store.onChange { told.count += 1 }

            rows.check(store.bind(did: row.did), true, "\(at): bound")
            rows.check(told.count, 1, "\(at): observers told of the paint")
            Self.check(store, is: row.painted, &rows, at)
            rows.check(store.allSpaceUris, row.uris, "\(at): allSpaceUris")
            rows.checkText(kv.string(forKey: key), row.stored, "\(at): the paint wrote nothing")
            painted[row.painted.status, default: 0] += 1

            store.writeCache()
            rows.check(JSStoreLeafFixture.json(kv.string(forKey: key)), JSStoreLeafFixture.json(row.rewritten), "\(at): the cache written back")

            // The same account again: nothing is painted and no one is told.
            rows.check(store.bind(did: row.did), false, "\(at): bound again")
            rows.check(told.count, 1, "\(at): observers told of a second bind")

            store.reset(forgetCache: row.forget)
            rows.check(told.count, 2, "\(at): observers told of the reset")
            Self.check(store, is: fixture.idle, &rows, "\(at), reset")
            rows.check(store.allSpaceUris, [], "\(at), reset: allSpaceUris")
            rows.check(kv.string(forKey: key) == nil, row.forget, "\(at), reset: the cache forgotten")
            rows.check(store.gen, 1, "\(at), reset: gen")
            rows.check(store.did, nil, "\(at), reset: did")
        }
        rows.report("spaceStore.js's cache")
        #expect(painted.keys.sorted() == ["checking", "ready", "unsupported"])
        #expect(fixture.rows.count >= 100)
    }

    /// A second account bound with no reset between: what its cache does
    /// not paint is still the first one's, as in the JS.
    @Test func aSecondAccountKeepsWhatItsCacheDoesNotPaint() throws {
        let fixture: JSStoreLeafFixture.Spaces = try JSStoreLeafFixture.load("js-store-leaf-spaces")
        var rows = Mismatches()
        var kept = 0
        for (n, row) in fixture.rebinds.enumerated() {
            let at = "rebind \(n + 1)"
            let kv = MemoryKeyValueStore()
            kv.setString(row.first.stored, forKey: "tracker-spaces-\(row.first.did)")
            kv.setString(row.second.stored, forKey: "tracker-spaces-\(row.second.did)")
            let store = SpaceStore(kv: kv)
            rows.check(store.bind(did: row.first.did), true, "\(at): the first bound")
            rows.check(store.bind(did: row.second.did), true, "\(at): the second bound")
            rows.check(store.did, row.second.did, "\(at): did")
            Self.check(store, is: row.painted, &rows, at)
            rows.check(store.allSpaceUris, row.uris, "\(at): allSpaceUris")
            store.writeCache()
            rows.check(JSStoreLeafFixture.json(kv.string(forKey: "tracker-spaces-\(row.second.did)")), JSStoreLeafFixture.json(row.rewritten), "\(at): the cache written")
            rows.checkText(kv.string(forKey: "tracker-spaces-\(row.first.did)"), row.first.stored, "\(at): the first account's cache")
            if row.painted.status == "checking", !row.uris.isEmpty { kept += 1 }
        }
        rows.report("spaceStore.js, two accounts")
        #expect(kept > 0, "no row keeps the first account's spaces")
    }

    // MARK: The cache, where the JS has no answer a Swift value holds

    /// Only this store writes the cache, so what it could not have written
    /// is read loosely (SpaceStore.swift's header): a `personal` that is no
    /// text is none, `groups` that is no list is no groups, an entry that is
    /// no object or has no `uri` is left out, a missing `authority`, `skey`
    /// or `mine` is empty or false, and a label that is no text is a key
    /// with no name.
    @Test func aCacheTheStoreCouldNotHaveWrittenIsReadLoosely() {
        let cached = """
        {"supported":true,"personal":5,"groups":[7,null,"x",{"authority":"did:plc:me"},{"uri":null,"skey":"a"},
          {"uri":"at://did:plc:me/space/to.atpota.tracker.group/3kcrew"},
          {"uri":"at://did:plc:mira/space/to.atpota.tracker.group/3kclub","authority":7,"skey":"3kclub","mine":"yes","name":"kept by no one"}],
         "labelsBySpace":{"a":5,"b":true,"c":{"name":"x"},"d":"Crew","e":null}}
        """
        let (store, kv) = Self.store(caching: cached)
        #expect(store.bind(did: Self.me))
        #expect(store.status == .ready && store.supported)
        #expect(store.personal == nil)
        #expect(store.groups == [
            SpaceStore.Group(uri: "at://did:plc:me/space/to.atpota.tracker.group/3kcrew", authority: "", skey: "", mine: false),
            SpaceStore.Group(uri: "at://did:plc:mira/space/to.atpota.tracker.group/3kclub", authority: "", skey: "3kclub", mine: true),
        ])
        #expect(store.labelsBySpace == ["a": nil, "b": nil, "c": nil, "d": "Crew", "e": nil])
        #expect(store.labelsBySpace.keys.count == 5)                            // a key with no name is still a key
        #expect(store.allSpaceUris == store.groups.map(\.uri))
        // Written back, it is a cache this store writes.
        store.writeCache()
        #expect(JSStoreLeafFixture.json(kv.string(forKey: "tracker-spaces-did:plc:me")) == [
            "supported": true, "personal": .null,
            "groups": [
                ["uri": "at://did:plc:me/space/to.atpota.tracker.group/3kcrew", "authority": "", "skey": "", "mine": false],
                ["uri": "at://did:plc:mira/space/to.atpota.tracker.group/3kclub", "authority": "", "skey": "3kclub", "mine": true],
            ],
            "labelsBySpace": ["a": .null, "b": .null, "c": .null, "d": "Crew", "e": .null],
        ])
    }

    @Test(arguments: [
        "{\"supported\":true,\"groups\":{\"uri\":\"x\"}}", "{\"supported\":true,\"groups\":\"at://x\"}", "{\"supported\":true,\"groups\":7}",
        "{\"supported\":true,\"labelsBySpace\":[\"Crew\"]}", "{\"supported\":true,\"labelsBySpace\":\"Crew\"}", "{\"supported\":true,\"labelsBySpace\":7}",
        "{\"supported\":true,\"personal\":{\"uri\":\"x\"}}", "{\"supported\":true,\"personal\":[\"x\"]}", "{\"supported\":true,\"personal\":true}",
    ])
    func aCacheOfTheWrongShapeIsNoSpacesAtAll(_ cached: String) {
        let (store, _) = Self.store(caching: cached)
        #expect(store.bind(did: Self.me))
        #expect(store.status == .ready && store.supported)
        #expect(store.personal == nil && store.groups.isEmpty && store.labelsBySpace.isEmpty && store.allSpaceUris.isEmpty)
    }

    // MARK: allSpaceUris, binding, reset, observers

    /// `[personal, ...groups].filter(Boolean)`: the personal space first,
    /// then the groups in their order, and nothing that is empty.
    @Test func everySpaceIsListedThePersonalOneFirst() throws {
        let groups = [Self.club, SpaceStore.Group(uri: "", authority: "did:plc:me", skey: "", mine: true), Self.crew, Self.club]
        let cached = String(decoding: try TrackerJSON.encode([
            "supported": true, "personal": .string(Self.personal),
            "groups": .array(groups.map { ["uri": .string($0.uri), "authority": .string($0.authority), "skey": .string($0.skey), "mine": .bool($0.mine)] }),
            "labelsBySpace": [:],
        ]), as: UTF8.self)
        let (store, _) = Self.store(caching: cached)
        #expect(store.bind(did: Self.me))
        #expect(store.groups == groups)
        #expect(store.allSpaceUris == [Self.personal, Self.club.uri, Self.crew.uri, Self.club.uri])
    }

    @Test func noAccountBindsNothing() {
        let (store, kv) = Self.store(caching: "{\"supported\":true}", for: "")
        let told = Tally()
        store.onChange { told.count += 1 }
        #expect(!store.bind(did: ""))
        #expect(store.status == .idle && !store.supported && store.did == nil && told.count == 0)
        #expect(kv.string(forKey: "tracker-spaces-") == "{\"supported\":true}")
    }

    /// `resetSpaces`: the account is forgotten, `gen` moves so that what is
    /// in flight is dropped, and the cache goes only when asked and only
    /// the bound account's.
    @Test func aResetForgetsTheAccount() {
        let kv = MemoryKeyValueStore()
        kv.setString("{\"supported\":true,\"personal\":\"\(Self.personal)\"}", forKey: "tracker-spaces-did:plc:me")
        kv.setString("{\"supported\":true}", forKey: "tracker-spaces-did:plc:mira")
        kv.setString("{\"v\":true}", forKey: "tracker-spaces-support")
        let store = SpaceStore(kv: kv)

        store.reset(forgetCache: true)                                          // no account bound: no cache is touched
        #expect(store.gen == 1)
        #expect(kv.string(forKey: "tracker-spaces-did:plc:me") != nil && kv.string(forKey: "tracker-spaces-did:plc:mira") != nil)

        #expect(store.bind(did: Self.me))
        #expect(store.personal == Self.personal && store.status == .ready)
        store.reset()                                                           // sign-out that keeps the device's cache
        #expect(store.gen == 2 && store.did == nil && store.status == .idle && store.personal == nil && !store.supported)
        #expect(kv.string(forKey: "tracker-spaces-did:plc:me") != nil)

        #expect(store.bind(did: Self.me))                                       // bound afresh after a reset: painted again
        #expect(store.personal == Self.personal)
        store.reset(forgetCache: true)
        #expect(store.gen == 3)
        #expect(kv.string(forKey: "tracker-spaces-did:plc:me") == nil)
        #expect(kv.string(forKey: "tracker-spaces-did:plc:mira") == "{\"supported\":true}")   // another account's stays
        #expect(kv.string(forKey: "tracker-spaces-support") == "{\"v\":true}")                // K3.6 forgets the probe; this half does not

        #expect(store.bind(did: Self.me))                                       // nothing cached now
        #expect(store.status == .checking && store.personal == nil)
    }

    /// `subscribeSpaces`: each observer is called once for each change,
    /// in the order they registered, with the change already made and
    /// before the call that made it returns. A reset keeps them.
    @Test func observersAreToldAfterEachChange() {
        let (store, _) = Self.store(caching: "{\"supported\":true,\"personal\":\"\(Self.personal)\"}")
        let told = Tally()
        store.onChange { told.seen.append("first: \(store.status.rawValue), \(store.personal ?? "none")") }
        store.onChange { told.seen.append("second: \(store.status.rawValue)") }
        #expect(told.seen.isEmpty)                                              // registering tells no one
        #expect(store.bind(did: Self.me))
        #expect(told.seen == ["first: ready, \(Self.personal)", "second: ready"])
        store.reset()
        #expect(told.seen.suffix(2) == ["first: idle, none", "second: idle"])
        #expect(store.bind(did: Self.me))
        #expect(told.seen.count == 6)

        // A patch that changes nothing still tells them, as the JS's `set`
        // calls its listeners whatever the patch holds: a reset of a store
        // that is idle already.
        let (idle, _) = Self.store()
        let calls = Tally()
        idle.onChange { calls.count += 1 }
        idle.reset()
        idle.reset(forgetCache: true)
        #expect(calls.count == 2 && idle.status == .idle)
    }

    /// A view is told only of what changed: a reset of an idle store, and a
    /// second account whose cache paints what the first one's did, change
    /// nothing a view reads.
    @Test func aPatchThatChangesNothingRedrawsNothing() {
        let cached = "{\"supported\":true,\"personal\":\"\(Self.personal)\"}"
        let kv = MemoryKeyValueStore()
        kv.setString(cached, forKey: "tracker-spaces-did:plc:me")
        kv.setString(cached, forKey: "tracker-spaces-did:plc:mira")
        let store = SpaceStore(kv: kv)
        let changes = SmallStoresTests.Changes()
        let read = {
            _ = store.status
            _ = store.supported
            _ = store.reason
            _ = store.personal
            _ = store.groups
            _ = store.membersBySpace
            _ = store.labelsBySpace
            _ = store.busy
            _ = store.error
            _ = store.errorStatus
        }
        changes.watch(read)
        store.reset()
        #expect(changes.count == 0)
        #expect(store.bind(did: Self.me))
        #expect(changes.count == 1)
        changes.watch(read)
        #expect(store.bind(did: "did:plc:mira"))                                // the same paint over the same state
        #expect(changes.count == 1 && store.did == "did:plc:mira")
        store.reset()
        #expect(changes.count == 2)
    }

    /// The state is observed too: a view that reads it is told when a cold
    /// start paints it.
    @Test func theStateIsObserved() async {
        let (store, _) = Self.store(caching: "{\"supported\":true,\"personal\":\"\(Self.personal)\"}")
        let told = Tally()
        withObservationTracking {
            _ = store.personal
            _ = store.status
        } onChange: { Task { @MainActor in told.count += 1 } }
        #expect(store.bind(did: Self.me))
        // The change is told through a task on the main actor: wait for it
        // (a whole run on a shared machine can hold that task for minutes),
        // then a moment more, so a second telling would be seen.
        let give = ContinuousClock.now + .seconds(600)
        while told.count == 0, ContinuousClock.now < give { try? await Task.sleep(for: .milliseconds(5)) }
        try? await Task.sleep(for: .milliseconds(10))
        #expect(told.count == 1)
    }

    // MARK: The value types

    @Test func aGroupAndAMemberAreTheJSsObjects() throws {
        let group = try JSONDecoder().decode(SpaceStore.Group.self, from: Data("{\"uri\":\"\(Self.crew.uri)\",\"authority\":\"did:plc:me\",\"skey\":\"3kcrew\",\"mine\":true}".utf8))
        #expect(group == Self.crew)
        #expect(try TrackerJSON.decode(JSONEncoder().encode(group)) == ["uri": .string(Self.crew.uri), "authority": "did:plc:me", "skey": "3kcrew", "mine": true])
        let member = try JSONDecoder().decode(SpaceStore.Member.self, from: Data("{\"did\":\"did:plc:mira\",\"read\":true,\"write\":false}".utf8))
        #expect(member == SpaceStore.Member(did: "did:plc:mira", read: true, write: false))
        #expect(try TrackerJSON.decode(JSONEncoder().encode(member)) == ["did": "did:plc:mira", "read": true, "write": false])
    }
}

private extension SpaceStore.Status {
    static let allRawValues = [SpaceStore.Status.idle, .checking, .ready, .unsupported].map(\.rawValue)
}
