import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// services/trackerService.js's network halves over a repo kept in memory
/// (`FakeRepoAgent`): 03 §5.5's vectors and 01 §6.15's, which this suite
/// absorbs (00 §4.6). The record shapes the writers build are
/// `RecordBuilderTests`' (01 §6.12), the orders `RecordOrderTests`'; here
/// they are seen through the service. `+Differential` runs the service
/// against `js-services-repo.json`, the web's own module over a script.
///
/// Project writes go through a chain of each test's own, so a test that
/// holds one never holds up another (the service's public init shares the
/// module's chain, as the JS does). Interleavings are made with gates and
/// the chain's `joined` signal, never with time.
@Suite struct TrackerServiceTests {
    static let did = "did:plc:x"
    /// 2026-10-18T19:20:00.000Z.
    static let now = Date(timeIntervalSince1970: 1_792_351_200)
    static let stamp = "2026-10-18T19:20:00.000Z"
    static let london = TimeZone(identifier: "Europe/London")!
    static let clock = FixedStoreClock(now: now, timeZone: london, locale: Locale(identifier: "en_US"))

    static let number = TrackerCollection.number.nsid
    static let entry = TrackerCollection.entry.nsid
    static let project = TrackerCollection.project.nsid
    static let list = "com.atproto.repo.listRecords"
    static let get = "com.atproto.repo.getRecord"
    static let put = "com.atproto.repo.putRecord"

    static func service(_ agent: any RepoAgent, tids: [String] = [], chain: ProjectWriteChain = ProjectWriteChain()) -> TrackerService {
        TrackerService(agent: agent, ids: SequenceIDSource(tids), clock: clock, projectWrites: chain)
    }

    static func record(_ collection: String, _ rkey: String, _ value: JSONObject) -> RepoRecord {
        RepoRecord(uri: buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, collection: collection, value: value)
    }

    // MARK: Days, addresses and keys (03 §5.5)

    /// `todayLocalDate(d)` is `cal.dayKey(d)` (00 §5): the device's local
    /// day, never UTC's.
    @Test func todayIsTheLocalDay() throws {
        let london = JSCalendar(timeZone: Self.london)
        #expect(london.dayKey(london.make(2026, 2, 7, 0, 30)) == "2026-03-07")
        // Half past midnight in Paris is still the 6th in UTC.
        let paris = JSCalendar(timeZone: try #require(TimeZone(identifier: "Europe/Paris")))
        let early = paris.make(2026, 2, 7, 0, 30)
        #expect(paris.dayKey(early) == "2026-03-07")
        #expect(ISOTime.string(early) == "2026-03-06T23:30:00.000Z")
    }

    @Test func addressesAndKeys() {
        #expect(buildAtUri(did: "did:plc:x", collection: "to.atpota.tracker.number", rkey: "3k") == "at://did:plc:x/to.atpota.tracker.number/3k")
        #expect(deterministicEntryRkey(trackerUri: "at://did:plc:alexrivera/to.atpota.tracker.number/3kabc", date: "2026-10-18") == "fzvlox5h7g365")
        #expect(deterministicEntryRkey(trackerUri: "at://did:plc:abc/to.atpota.tracker.number/3l2b3c4d5e6f7", date: "2026-01-01") == "ijqza7wztfepw")
        #expect(deterministicRkey("at://did:plc:x/to.atpota.tracker.challenge/3kchl") == "ez2akch27rbfp")
        // Date.parse("2026-10-18T19:20:00Z") * 1000.
        let micros: UInt64 = 1_792_351_200_000 * 1000
        #expect(TID.encode(micros: micros, clockId: 0) == "3my6d6dhi2222")
        #expect(TID.encode(micros: micros, clockId: 1023) == "3my6d6dhi22zz")
    }

    /// `uri.split('/').pop()`.
    @Test func anRkeyIsTheLastSegment() {
        #expect(TrackerService.lastSegment("at://did:plc:x/to.atpota.tracker.number/3kabc") == "3kabc")
        #expect(TrackerService.lastSegment("at://did:plc:x/to.atpota.tracker.number/") == "")
        #expect(TrackerService.lastSegment("at://did/c/r/extra") == "extra")
        #expect(TrackerService.lastSegment("plain") == "plain")
        #expect(TrackerService.lastSegment("at://did/c/caf\u{E9}") == "caf\u{E9}")
    }

    // MARK: Orders, through the loaders (03 §5.5)

    /// byEntryTime: by day, then by `createdAt`; an entry with no date
    /// first.
    @Test func entriesComeOldestFirst() async throws {
        let values: [JSONObject] = [
            ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"], ["date": "2026-10-17", "createdAt": "2026-10-17T09:00:00.000Z"],
            ["date": "2026-10-18", "createdAt": "2026-10-18T08:00:00.000Z"], [:],
        ]
        let records = values.enumerated().map { Self.record(Self.entry, "e\($0.offset)", $0.element) }
        #expect(records.stableSorted(by: byEntryTime).map(\.rkey) == ["e3", "e1", "e2", "e0"])

        let agent = FakeRepoAgent(did: Self.did)
        let tracker = "at://did:plc:x/to.atpota.tracker.list/3kl"
        for record in records {
            var value = record.value
            value["tracker"] = .string(tracker)
            agent.seed(value, collection: Self.entry, rkey: record.rkey)
        }
        #expect(try await Self.service(agent).loadEntries(did: Self.did, trackerUri: tracker).map(\.rkey) == ["e3", "e1", "e2", "e0"])
        #expect(try await Self.service(agent).loadEntriesByTracker(did: Self.did)[tracker]?.map(\.rkey) == ["e3", "e1", "e2", "e0"])
    }

    /// byOccurrence: by day, then `startedAt`, then the record key.
    @Test func occurrencesComeInTheOrderTheyHappened() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let checkin = TrackerCollection.checkin.nsid
        agent.seed(["date": "2026-10-18", "startedAt": "2026-10-18T19:00:00.000Z"], collection: checkin, rkey: "evening-2026-10-18-2")
        agent.seed(["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00.000Z"], collection: checkin, rkey: "morning-2026-10-18-1")
        agent.seed(["date": "2026-10-17"], collection: checkin, rkey: "b")
        agent.seed(["date": "2026-10-17"], collection: checkin, rkey: "a")
        let got = try await Self.service(agent).loadCheckinRecords(did: Self.did)
        #expect(got.map(\.rkey) == ["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"])
    }

    /// byNewest: `updatedAt || createdAt` descending, a record with
    /// neither last, ties in the order the PDS listed them.
    @Test func theOwnCollectionsComeNewestFirst() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let challenge = TrackerCollection.challenge.nsid
        // The fake lists newest rkey first: r5, r4, r3, r2, r1.
        agent.seed(["updatedAt": "2026-10-18T10:00:00.000Z"], collection: challenge, rkey: "r1")      // A
        agent.seed(["createdAt": "2026-10-19T00:00:00.000Z"], collection: challenge, rkey: "r2")      // B
        agent.seed([:], collection: challenge, rkey: "r3")                                            // C
        agent.seed(["updatedAt": "2026-10-18T10:00:00.000Z", "createdAt": "x"], collection: challenge, rkey: "r4")
        agent.seed(["createdAt": "2026-10-18T10:00:00.000Z"], collection: challenge, rkey: "r5")
        let service = Self.service(agent)
        #expect(try await service.loadChallenges(did: Self.did).map(\.rkey) == ["r2", "r5", "r4", "r1", "r3"])
        // Not sorted: as listed.
        #expect(try await service.loadOwnCollection(did: Self.did, collection: .challenge).map(\.rkey) == ["r5", "r4", "r3", "r2", "r1"])

        // Each named loader reads its own collection, and sorts the same way.
        typealias Loader = @Sendable (TrackerService) async throws -> [RepoRecord]
        let loaders: [(TrackerCollection, Loader)] = [
            (.folder, { try await $0.loadFolders(did: Self.did) }), (.challengeParticipant, { try await $0.loadParticipations(did: Self.did) }),
            (.follow, { try await $0.loadFollows(did: Self.did) }), (.like, { try await $0.loadLikes(did: Self.did) }),
            (.block, { try await $0.loadBlocks(did: Self.did) }), (.dashboard, { try await $0.loadDashboards(did: Self.did) }),
            (.dashboardWidget, { try await $0.loadDashboardWidgets(did: Self.did) }),
        ]
        for (collection, load) in loaders {
            agent.seed(["updatedAt": "2026-01-01T00:00:00.000Z"], collection: collection.nsid, rkey: "old")
            agent.seed(["createdAt": "2026-02-01T00:00:00.000Z"], collection: collection.nsid, rkey: "new")
            agent.seed([:], collection: collection.nsid, rkey: "none")
            agent.clearCalls()
            let got = try await load(service)
            #expect(got.map(\.rkey) == ["new", "old", "none"], "\(collection)")
            #expect(got.allSatisfy { $0.collection == collection.nsid && $0.substrate == nil }, "\(collection)")
            #expect(agent.calls.map { $0.params["collection"] } == [collection.nsid], "\(collection)")
        }
    }

    // MARK: Paging (03 §5.5, 01 §6.15)

    /// Two pages: the second asked for with the first's cursor.
    @Test func aCursorAsksForTheNextPage() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let base = "at://did:plc:x/to.atpota.tracker.number"
        agent.answerNext(Self.list, with: ["records": [["uri": .string("\(base)/r1"), "cid": "c1", "value": ["name": "One"]],
                                                       ["uri": .string("\(base)/r2"), "value": [:]]], "cursor": "c1"])
        agent.answerNext(Self.list, with: ["records": [["uri": .string("\(base)/r3"), "value": ["name": "Three"]]]])
        let got = try await Self.service(agent).loadTrackers(did: Self.did, substrate: .number)
        #expect(agent.calls.count == 2)
        #expect(agent.calls.map { $0.params["cursor"] } == [nil, "c1"])
        #expect(agent.calls.allSatisfy { $0.params["limit"] == "100" && $0.params["repo"] == Self.did && $0.params["collection"] == Self.number })
        #expect(got.map(\.rkey) == ["r1", "r2", "r3"])
        #expect(got.map(\.cid) == ["c1", nil, nil])
        #expect(got.allSatisfy { $0.substrate == .number })
    }

    /// 01 §6.15: three pages of 100, 100 and 7.
    @Test func everyPageIsRead() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        for n in 0..<207 { agent.seed(["name": .string("T\(n)")], collection: Self.number, rkey: String(format: "3k%04d", n)) }
        let got = try await Self.service(agent).loadTrackers(did: Self.did, substrate: .number)
        #expect(got.count == 207)
        #expect(agent.calls(of: Self.list).count == 3)
        #expect(got.first?.rkey == "3k0206" && got.last?.rkey == "3k0000")
        #expect(got.allSatisfy { $0.substrate == .number && $0.uri == buildAtUri(did: Self.did, collection: Self.number, rkey: $0.rkey) })
    }

    /// One failed page fails the whole load: nothing of what was read is
    /// answered. (`+Differential` has pages that fail part way through.)
    @Test func aFailedPageFailsTheLoad() async {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["tracker": "u"], collection: Self.entry, rkey: "e1")
        agent.failNext(Self.list, with: XRPCError(status: 502, code: nil, message: "Bad Gateway"))
        await #expect(throws: XRPCError(status: 502, code: nil, message: "Bad Gateway")) {
            try await Self.service(agent).loadEntriesByTracker(did: Self.did)
        }
        agent.failNext(Self.list, with: XRPCError(status: nil, code: nil, message: "offline"))
        await #expect(throws: XRPCError(status: nil, code: nil, message: "offline")) {
            try await Self.service(agent).loadCheckinRecords(did: Self.did)
        }
    }

    // MARK: All six substrates (03 §5.5, 01 §6.15)

    /// `list` fails: onError's answer stands in its place before the sort,
    /// and without onError the list reads as none.
    @Test func aFailedSubstrateIsWhatOnErrorHolds() async {
        let agent = FakeRepoAgent(did: Self.did)
        for substrate in Substrate.order where substrate != .list {
            agent.seed(["name": .string(substrate.rawValue)], collection: substrate.collection.nsid, rkey: "\(substrate.rawValue)1")
        }
        agent.fail(Self.list, collection: Substrate.list.collection.nsid, with: XRPCError(status: 503, code: nil, message: "later"))
        let x = Self.record(Substrate.list.collection.nsid, "X", ["name": "X"])
        let asked = Seen<String>()
        let service = Self.service(agent)
        let all = await service.loadAllTrackers(did: Self.did) { substrate, error in
            asked.add("\(substrate.rawValue): \(error)")
            return substrate == .list ? [x] : []
        }
        // No record has a date, so the sort keeps the substrates' order.
        #expect(all.map(\.rkey) == ["number1", "time1", "X", "dataset1", "game1", "project1"])
        #expect(asked.all == ["list: later"])
        #expect(Set(agent.calls(of: Self.list).compactMap { $0.params["collection"] }) == Set(Substrate.order.map(\.collection.nsid)))

        let without = await service.loadAllTrackers(did: Self.did)
        #expect(without.map(\.rkey) == ["number1", "time1", "dataset1", "game1", "project1"])
        #expect(without.allSatisfy { $0.substrate.map { $0.collection.nsid } == $0.collection })
    }

    /// 01 §6.15: `number` fails and onError holds one; the whole comes
    /// newest first by `updatedAt || createdAt`, ties in substrate order.
    @Test func theSixComeNewestFirst() async {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["createdAt": "2026-10-01T00:00:00.000Z"], collection: TrackerCollection.time.nsid, rkey: "t-old")
        agent.seed(["updatedAt": "2026-10-05T00:00:00.000Z"], collection: TrackerCollection.time.nsid, rkey: "t-new")
        agent.seed(["updatedAt": "2026-10-05T00:00:00.000Z"], collection: TrackerCollection.list.nsid, rkey: "l-tie")
        agent.seed([:], collection: TrackerCollection.project.nsid, rkey: "p-none")
        agent.seed(["createdAt": "2026-10-09T00:00:00.000Z"], collection: TrackerCollection.game.nsid, rkey: "g")
        agent.fail(Self.list, collection: Self.number, with: XRPCError(status: nil, code: nil, message: "offline"))
        let held = Self.record(Self.number, "n-held", ["updatedAt": "2026-10-05T00:00:00.000Z"])
        let service = Self.service(agent)
        let all = await service.loadAllTrackers(did: Self.did) { substrate, _ in substrate == .number ? [held] : [] }
        #expect(all.map(\.rkey) == ["g", "n-held", "t-new", "l-tie", "t-old", "p-none"])
        let without = await service.loadAllTrackers(did: Self.did)
        #expect(without.map(\.rkey) == ["g", "t-new", "l-tie", "t-old", "p-none"])
    }

    // MARK: Entries (01 §6.15)

    @Test func aTrackersEntriesAreTheOnesThatNameIt() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let mine = "at://did:plc:x/to.atpota.tracker.number/3kmine"
        agent.seed(["tracker": .string(mine), "date": "2026-10-18"], collection: Self.entry, rkey: "e1")
        agent.seed(["tracker": .string("\(mine) "), "date": "2026-10-17"], collection: Self.entry, rkey: "e2")
        agent.seed(["tracker": "at://did:plc:x/to.atpota.tracker.number/3kother", "date": "2026-10-16"], collection: Self.entry, rkey: "e3")
        agent.seed(["tracker": .string(mine), "date": "2026-10-15"], collection: Self.entry, rkey: "e4")
        agent.seed(["date": "2026-10-15"], collection: Self.entry, rkey: "e5")
        agent.seed(["tracker": "", "date": "2026-10-15"], collection: Self.entry, rkey: "e6")
        agent.seed(["tracker": 5, "date": "2026-10-15"], collection: Self.entry, rkey: "e7")
        let service = Self.service(agent)
        #expect(try await service.loadEntries(did: Self.did, trackerUri: mine).map(\.rkey) == ["e4", "e1"])

        let byTracker = try await service.loadEntriesByTracker(did: Self.did)
        // No tracker, or an empty one: left out. A number is filed under its text, as a JS key is.
        #expect(Set(byTracker.keys) == [mine, "\(mine) ", "at://did:plc:x/to.atpota.tracker.number/3kother", "5"])
        #expect(byTracker[mine]?.map(\.rkey) == ["e4", "e1"])
        #expect(byTracker.values.joined().allSatisfy { $0.collection == Self.entry && $0.substrate == nil })
    }

    /// A deliberate difference (03's Build corrections, §2.8.1): `tracker`
    /// texts that are canonically equivalent but differ in code units are
    /// three keys of the JS's object and one key here, the first one
    /// listed, holding all three entries oldest first. `loadEntries` still
    /// tells them apart by code unit. (A JSON fixture cannot hold the
    /// three as keys of one object, so this is built in memory.)
    @Test func canonicallyEquivalentTrackersShareOneKey() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let base = "at://did:plc:x/to.atpota.tracker.number/"
        let composed = base + "\u{00C5}", decomposed = base + "A\u{030A}", angstrom = base + "\u{212B}"
        agent.seed(["tracker": .string(composed), "date": "2026-10-18"], collection: Self.entry, rkey: "e1")
        agent.seed(["tracker": .string(decomposed), "date": "2026-10-17"], collection: Self.entry, rkey: "e2")
        agent.seed(["tracker": .string(angstrom), "date": "2026-10-16"], collection: Self.entry, rkey: "e3")
        let service = Self.service(agent)
        let listed = try await service.loadOwnCollection(did: Self.did, collection: .entry)
        let first = try #require(listed.first?.value["tracker"]?.stringValue)

        let byTracker = try await service.loadEntriesByTracker(did: Self.did)
        #expect(byTracker.count == 1)
        #expect(byTracker.keys.first.map { JSText.utf8Equal($0, first) } == true)
        #expect(byTracker.values.first?.map(\.rkey) == ["e3", "e2", "e1"])
        #expect(try await service.loadEntries(did: Self.did, trackerUri: composed).map(\.rkey) == ["e1"])
        #expect(try await service.loadEntries(did: Self.did, trackerUri: decomposed).map(\.rkey) == ["e2"])
    }

    // MARK: Singletons (03 §5.5, 01 §6.15)

    /// Absent is nil; a failed read throws.
    @Test(arguments: [
        (XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record: at://did:plc:x/to.atpota.tracker.preferences/self"), true),
        (XRPCError(status: 404, code: nil, message: "x"), true),
        (XRPCError(status: 500, code: nil, message: "Could not locate record"), true),
        (XRPCError(status: 400, code: nil, message: "Could not locate record: at://did:plc:x/to.atpota.tracker.preferences/self"), true),
        (XRPCError(status: nil, code: nil, message: "offline"), false),
        (XRPCError(status: 500, code: nil, message: "Internal Server Error"), false),
        (XRPCError(status: 400, code: nil, message: "boom"), false),
        (XRPCError(status: 400, code: "recordnotfound", message: "x"), false),
    ])
    func aSingletonThatIsNotThereIsNil(error: XRPCError, absent: Bool) async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["theme": "dark"], collection: TrackerCollection.preferences.nsid, rkey: "self")
        agent.failNext(Self.get, with: error)
        let service = Self.service(agent)
        if absent {
            #expect(try await service.loadPreferences(did: Self.did) == nil)
        } else {
            await #expect(throws: error) { try await service.loadPreferences(did: Self.did) }
        }
        // Another error type is a failed read, never an absence.
        agent.failNext(Self.get, with: URLError(.notConnectedToInternet))
        await #expect(throws: URLError.self) { try await service.loadPreferences(did: Self.did) }
    }

    @Test func aSingletonIsTheRecordAtSelf() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        typealias Loader = @Sendable (TrackerService) async throws -> RepoRecord?
        let loaders: [(TrackerCollection, Loader)] = [
            (.preferences, { try await $0.loadPreferences(did: Self.did) }), (.checkins, { try await $0.loadCheckins(did: Self.did) }),
            (.timer, { try await $0.loadRunningTimer(did: Self.did) }), (.progress, { try await $0.loadProgress(did: Self.did) }),
            (.referral, { try await $0.loadReferral(did: Self.did) }), (.profile, { try await $0.loadProfile(did: Self.did) }),
        ]
        for (collection, load) in loaders {
            // None yet: a first run.
            #expect(try await load(service) == nil, "\(collection)")
            agent.seed(["a": .string(collection.rawValue)], collection: collection.nsid, rkey: "self")
            let got = try #require(try await load(service), "\(collection)")
            #expect(got.rkey == "self" && got.collection == collection.nsid && got.value == ["a": .string(collection.rawValue)])
            #expect(got.uri == buildAtUri(did: Self.did, collection: collection.nsid, rkey: "self"))
            #expect(got.cid?.hasPrefix("bafyfake") == true)
            #expect(agent.calls.last?.params == ["repo": Self.did, "collection": collection.nsid, "rkey": "self"])
        }

        // Found, with no value and no cid: `{}`, nil. No uri: the one the parts make.
        agent.answerNext(Self.get, with: [:])
        let bare = try #require(try await service.loadProgress(did: Self.did))
        #expect(bare.value == [:] && bare.rkey == "self" && bare.cid == nil)
        #expect(bare.uri == "at://did:plc:x/to.atpota.tracker.progress/self")
        agent.answerNext(Self.get, with: ["uri": "at://did:plc:x/to.atpota.tracker.progress/self", "cid": "", "value": .null])
        #expect(try await service.loadProgress(did: Self.did)?.value == [:])
        #expect(try #require(try await service.loadSingleton(did: Self.did, collection: .profile)).collection == TrackerCollection.profile.nsid)
    }

    /// Any failure reads as no Bluesky profile.
    @Test func aBlueskyProfileThatCannotBeReadIsNone() async {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        #expect(await service.loadBskyProfileRecord(did: Self.did) == nil)
        agent.seed(["displayName": "Mira"], collection: TrackerService.bskyProfileCollection, rkey: "self")
        #expect(await service.loadBskyProfileRecord(did: Self.did) == ["displayName": "Mira"])
        for error: any Error in [XRPCError(status: 500, code: nil, message: "x"), XRPCError(status: nil, code: nil, message: "offline"),
                                 URLError(.timedOut)] {
            agent.failNext(Self.get, with: error)
            #expect(await service.loadBskyProfileRecord(did: Self.did) == nil)
        }
        agent.answerNext(Self.get, with: ["value": .null])
        #expect(await service.loadBskyProfileRecord(did: Self.did) == nil)
        #expect(agent.calls.allSatisfy { $0.params["collection"] == "app.bsky.actor.profile" && $0.params["rkey"] == "self" })
    }

    // MARK: Trackers (03 §5.5, 01 §6.15)

    @Test func aNewTrackerIsPutAtAFreshTID() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent, tids: ["3ktidone22222", "3ktidtwo22222"])
        let made = try await service.createTracker(did: Self.did, substrate: .number, fields: ["name": "Run", "visibility": "public"])
        #expect(made.value == ["$type": .string(Self.number), "visibility": "public", "name": "Run", "createdAt": .string(Self.stamp),
                               "updatedAt": .string(Self.stamp)])
        #expect(made.rkey == "3ktidone22222" && made.substrate == .number && made.collection == Self.number)
        #expect(made.uri == "at://did:plc:x/to.atpota.tracker.number/3ktidone22222")
        #expect(made.cid?.hasPrefix("bafyfake") == true)
        #expect(agent.record(collection: Self.number, rkey: "3ktidone22222") == made.value)
        let put = try #require(agent.calls(of: Self.put).last)
        #expect(put.input?["repo"] == .string(Self.did) && put.input?["collection"] == .string(Self.number) && put.input?["rkey"] == "3ktidone22222")

        // No visibility: "unlisted". An answer with no uri and no cid: the built address, nil.
        agent.answerNext(Self.put, with: [:])
        let bare = try await service.createTracker(did: Self.did, substrate: .list, fields: ["name": "Read"])
        #expect(bare.value["visibility"] == "unlisted")
        #expect(bare.uri == "at://did:plc:x/to.atpota.tracker.list/3ktidtwo22222" && bare.cid == nil)
    }

    @Test func anEditIsLaidOverTheStoredTracker() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let time = TrackerCollection.time.nsid
        agent.seed(["$type": .string(time), "name": "Focus", "unit": "h", "createdAt": "2026-01-01T00:00:00.000Z", "futureKey": [1, ["b": .null]]],
                   collection: time, rkey: "3kfocus")
        let service = Self.service(agent)
        let edited = try await service.updateTracker(did: Self.did, substrate: .time, rkey: "3kfocus", patch: ["name": "Deep work", "unit": .remove])
        #expect(edited.value == ["$type": .string(time), "name": "Deep work", "createdAt": "2026-01-01T00:00:00.000Z",
                                 "futureKey": [1, ["b": .null]], "updatedAt": .string(Self.stamp)])
        #expect(agent.calls.map(\.nsid) == [Self.get, Self.put])
        #expect(agent.record(collection: time, rkey: "3kfocus") == edited.value)
        #expect(edited.uri == "at://did:plc:x/to.atpota.tracker.time/3kfocus" && edited.substrate == .time)

        // A tracker that is not there is not made.
        await #expect(throws: XRPCError.self) { try await service.updateTracker(did: Self.did, substrate: .time, rkey: "gone") }
        // An answer with no data: the JS throws reading it, and nothing is written.
        agent.answerNext(Self.get, with: .null)
        await #expect(throws: URLError(.badServerResponse)) { try await service.updateTracker(did: Self.did, substrate: .time, rkey: "3kfocus") }
        #expect(agent.calls(of: Self.put).count == 1)

        try await service.deleteTracker(did: Self.did, substrate: .time, rkey: "3kfocus")
        #expect(agent.record(collection: time, rkey: "3kfocus") == nil)
    }

    // MARK: Entries (03 §5.5, 01 §6.15)

    @Test func aNumberDayIsPutAtItsOwnKey() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        let tracker = "at://did:plc:alexrivera/to.atpota.tracker.number/3kabc"
        let logged = try await service.logNumber(did: Self.did, trackerUri: tracker, date: "2026-10-18", value: 3, note: "")
        #expect(logged.rkey == "fzvlox5h7g365" && logged.collection == Self.entry)
        #expect(logged.value == ["$type": .string(Self.entry), "tracker": .string(tracker), "trackerKind": "number", "date": "2026-10-18",
                                 "value": 3, "visibility": "unlisted", "createdAt": .string(Self.stamp)])
        #expect(logged.value["note"] == nil)
        #expect(agent.record(collection: Self.entry, rkey: "fzvlox5h7g365") == logged.value)

        let again = try await service.logNumber(did: Self.did, trackerUri: tracker, date: "2026-10-18", value: 4, note: "felt good", visibility: .public)
        #expect(again.rkey == "fzvlox5h7g365" && again.value["note"] == "felt good" && again.value["visibility"] == "public")
        #expect(agent.rkeys(collection: Self.entry) == ["fzvlox5h7g365"])

        try await service.deleteEntryForDate(did: Self.did, trackerUri: tracker, date: "2026-10-18")
        #expect(agent.rkeys(collection: Self.entry).isEmpty)
        let deleted = try #require(agent.calls(of: "com.atproto.repo.deleteRecord").last)
        #expect(deleted.input == ["repo": .string(Self.did), "collection": .string(Self.entry), "rkey": "fzvlox5h7g365"])
    }

    @Test func anAppendedEntryHasTheKeysItsSubstrateWrites() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent, tids: ["3kdata", "3klist", "3knote"])
        let field = FieldValue(raw: ["key": "reps", "value": 10])
        let row = try await service.appendEntry(did: Self.did, trackerUri: "at://did:plc:x/to.atpota.tracker.dataset/3kd", substrate: .dataset,
                                                date: "2026-10-18", fields: [field])
        #expect(row.rkey == "3kdata" && row.value["value"] == nil && row.value["trackerKind"] == "dataset")
        #expect(row.value["fields"] == [["key": "reps", "value": 10]])

        let page = try await service.appendEntry(did: Self.did, trackerUri: "at://did:plc:x/to.atpota.tracker.list/3kl", substrate: .list,
                                                 date: "2026-10-18", images: [])
        #expect(page.rkey == "3klist" && page.value["value"] == 1 && page.value["images"] == nil && page.value["trackerKind"] == "list")

        let noted = try await service.appendEntry(did: Self.did, trackerUri: "at://did:plc:x/to.atpota.tracker.list/3kl", substrate: .list,
                                                  date: "2026-10-18", note: "Dry at last", title: "", choice: "good", visibility: .public)
        #expect(noted.value["note"] == "Dry at last" && noted.value["title"] == nil && noted.value["choice"] == "good")
        #expect(noted.value["visibility"] == "public")
        #expect(agent.rkeys(collection: Self.entry) == ["3kdata", "3klist", "3knote"])

        try await service.deleteEntry(did: Self.did, rkey: "3klist")
        #expect(agent.rkeys(collection: Self.entry) == ["3kdata", "3knote"])
    }

    // MARK: A project's steps (03 §5.5, 01 §6.15)

    static let stepsWithALink: JSONValue = [["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u", "done": true, "doneAt": "t"]]

    /// The write strips a linked step's flags whatever the mutator did.
    @Test func aLinkedStepIsNeverWrittenDone() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["name": "Kitchen", "milestones": Self.stepsWithALink], collection: Self.project, rkey: "3kp")
        let service = Self.service(agent)
        let same = try await service.mutateProject(did: Self.did, rkey: "3kp") { _ in }
        #expect(same.value["milestones"] == [["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u"]])
        #expect(same.value["$type"] == .string(Self.project) && same.value["updatedAt"] == .string(Self.stamp) && same.value["name"] == "Kitchen")
        #expect(same.substrate == .project && same.space == nil && same.uri == "at://did:plc:x/to.atpota.tracker.project/3kp")

        let ticked = try await service.mutateProject(did: Self.did, rkey: "3kp") { project in
            project.raw["milestones"] = [["id": "c", "trackerUri": "v", "done": true, "doneAt": "now"], ["id": "d", "done": true]]
            project.raw["$type"] = "wrong"
            project.updatedAt = "then"
        }
        #expect(ticked.value["milestones"] == [["id": "c", "trackerUri": "v"], ["id": "d", "done": true]])
        #expect(ticked.value["$type"] == .string(Self.project) && ticked.value["updatedAt"] == .string(Self.stamp))
        #expect(agent.record(collection: Self.project, rkey: "3kp") == ticked.value)
    }

    @Test func aManualStepTurnsOverAndALinkedOneDoesNot() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        let cases: [(JSONValue, JSONValue)] = [
            ([["id": "m", "done": false]], [["id": "m", "done": true, "doneAt": .string(Self.stamp)]]),
            ([["id": "m", "done": true, "doneAt": "t"]], [["id": "m", "done": false]]),
            ([["id": "m", "trackerUri": "u"]], [["id": "m", "trackerUri": "u"]]),
            ([["id": "m", "trackerUri": "u", "done": true]], [["id": "m", "trackerUri": "u"]]),
        ]
        for (before, after) in cases {
            agent.seed(["milestones": before, "updatedAt": "earlier"], collection: Self.project, rkey: "3kp")
            let got = try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "m")
            #expect(got.value == ["milestones": after, "$type": .string(Self.project), "updatedAt": .string(Self.stamp)], "\(before)")
        }

        // A project with no steps is written with none.
        agent.seed(["name": "Empty"], collection: Self.project, rkey: "3kp")
        #expect(try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "m").value["milestones"] == [])
        // Steps that are not a list: the JS cannot map them, and nothing is written.
        agent.seed(["milestones": ["a": 1]], collection: Self.project, rkey: "3kp")
        let puts = agent.calls(of: Self.put).count
        await #expect(throws: URLError(.badServerResponse)) { try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "m") }
        #expect(agent.calls(of: Self.put).count == puts)
        #expect(agent.record(collection: Self.project, rkey: "3kp") == ["milestones": ["a": 1]])
    }

    /// Steps with a `null` among them: the JS's map reads `m.id` of it and
    /// throws (node: "Cannot read properties of null (reading 'id')"),
    /// wherever it is and whichever step is asked for, so nothing is
    /// written. A mutator of the caller's that leaves the null is written
    /// with it, as the JS writes it.
    @Test func aToggleOverANullStepWritesNothing() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        let service = Self.service(agent)
        let lists: [(JSONValue, String)] = [
            ([.null, ["id": "m", "done": false]], "m"),
            ([["id": "m", "done": false], .null], "m"),
            ([["id": "a"], .null], "zz"),
        ]
        for (steps, id) in lists {
            agent.seed(["milestones": steps], collection: Self.project, rkey: "3kp")
            let puts = agent.calls(of: Self.put).count
            await #expect(throws: URLError(.badServerResponse)) { try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: id) }
            #expect(agent.calls(of: Self.put).count == puts, "\(steps)")
            #expect(agent.record(collection: Self.project, rkey: "3kp") == ["milestones": steps], "\(steps)")
        }
        // The chain goes on: the next toggle writes.
        agent.seed(["milestones": [["id": "m", "done": false]]], collection: Self.project, rkey: "3kp")
        #expect(try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "m").value["milestones"]
            == [["id": "m", "done": true, "doneAt": .string(Self.stamp)]])
        // mutateProject itself keeps a null step (stripLinkedDone's `m && m.trackerUri`).
        agent.seed(["milestones": [.null, ["id": "b", "trackerUri": "u", "done": true]]], collection: Self.project, rkey: "3kp")
        #expect(try await service.mutateProject(did: Self.did, rkey: "3kp") { _ in }.value["milestones"] == [.null, ["id": "b", "trackerUri": "u"]])
    }

    /// Two at once: the second reads what the first wrote. The first read
    /// is held until the second run has joined the chain behind it.
    @Test func twoEditsAtOnceBothLand() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["milestones": [["id": "a", "done": false], ["id": "b", "done": false]]], collection: Self.project, rkey: "3kp")
        let gate = MockGate()
        agent.hold(Self.get, at: gate)
        let joins = JoinCount()
        let service = Self.service(agent, chain: ProjectWriteChain(joined: { joins.add() }))
        let first = Task { try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "a") }
        await joins.reach(1)
        let second = Task { try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "b") }
        await joins.reach(2)
        gate.open()
        let one = try await first.value
        let two = try await second.value
        #expect(agent.calls.map(\.nsid) == [Self.get, Self.put, Self.get, Self.put])
        #expect(one.value["milestones"] == [["id": "a", "done": true, "doneAt": .string(Self.stamp)], ["id": "b", "done": false]])
        #expect(two.value["milestones"] == [["id": "a", "done": true, "doneAt": .string(Self.stamp)], ["id": "b", "done": true, "doneAt": .string(Self.stamp)]])
        #expect(agent.record(collection: Self.project, rkey: "3kp") == two.value)
    }

    /// A failed first run rejects only its caller.
    @Test func aFailedEditDoesNotHoldUpTheNext() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["name": "Kitchen"], collection: Self.project, rkey: "3kp")
        let gate = MockGate()
        agent.hold(Self.get, at: gate)
        agent.failNext(Self.get, with: XRPCError(status: nil, code: nil, message: "offline"))
        let joins = JoinCount()
        let service = Self.service(agent, chain: ProjectWriteChain(joined: { joins.add() }))
        let first = Task { try await service.mutateProject(did: Self.did, rkey: "3kp") { $0.name = "First" } }
        await joins.reach(1)
        let second = Task { try await service.mutateProject(did: Self.did, rkey: "3kp") { $0.name = "Second" } }
        await joins.reach(2)
        gate.open()
        await #expect(throws: XRPCError(status: nil, code: nil, message: "offline")) { try await first.value }
        #expect(try await second.value.value["name"] == "Second")
        #expect(agent.calls.map(\.nsid) == [Self.get, Self.get, Self.put])
    }

    /// In a space the project is read and written there, and its address is
    /// the space-record form. An empty space is the public repo.
    @Test func aSpacesProjectStaysInTheSpace() async throws {
        let space = "at://did:plc:x/space/to.atpota.tracker.group/3kgrp"
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["name": "Private", "milestones": Self.stepsWithALink], collection: Self.project, rkey: "3kp", space: space)
        agent.seed(["name": "Public"], collection: Self.project, rkey: "3kp")
        let service = Self.service(agent)
        let got = try await service.mutateProject(did: Self.did, rkey: "3kp", space: space) { $0.name = "Still private" }
        #expect(agent.calls.map(\.nsid) == ["com.atproto.space.getRecord", "com.atproto.space.putRecord"])
        #expect(agent.calls.first?.params == ["space": space, "repo": Self.did, "collection": Self.project, "rkey": "3kp"])
        #expect(got.uri == "\(space)/did:plc:x/to.atpota.tracker.project/3kp")
        #expect(got.space == space && got.spaceURI == space && got.cid?.hasPrefix("bafyfake") == true)
        #expect(got.value["milestones"] == [["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u"]])
        #expect(agent.record(collection: Self.project, rkey: "3kp", space: space)?["name"] == "Still private")
        #expect(agent.record(collection: Self.project, rkey: "3kp") == ["name": "Public"])

        agent.clearCalls()
        let toggled = try await service.toggleMilestone(did: Self.did, rkey: "3kp", milestoneId: "a", space: space)
        #expect(toggled.value["milestones"] == [["id": "a", "done": false], ["id": "b", "trackerUri": "u"]])
        #expect(agent.calls.map(\.nsid) == ["com.atproto.space.getRecord", "com.atproto.space.putRecord"])

        agent.clearCalls()
        let open = try await service.mutateProject(did: Self.did, rkey: "3kp", space: "") { _ in }
        #expect(open.space == nil && open.uri == "at://did:plc:x/to.atpota.tracker.project/3kp")
        #expect(agent.calls.map(\.nsid) == [Self.get, Self.put])
    }

    /// RecordBuilders.projectPercent, 03 §5.5's rows.
    @Test func howMuchOfAProjectIsDone() {
        let steps: JSONValue = [["weight": 2, "done": true], ["done": false], ["trackerUri": "x"]]
        let project = TrackerValue(raw: ["milestones": steps])
        #expect(RecordBuilders.projectPercent(project, resolveDone: { _ in true }) == 0.75)
        #expect(RecordBuilders.projectPercent(project) == 0.5)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": []])) == 0)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": [["trackerUri": "x", "weight": 0]]]), resolveDone: { _ in nil }) == 0)
    }

    // MARK: The chain itself

    /// Runs go in the order they joined, each after the one before has
    /// settled, whatever each answered.
    @Test func theChainRunsInTheOrderRunsJoined() async throws {
        let joins = JoinCount()
        let chain = ProjectWriteChain(joined: { joins.add() })
        let log = Seen<String>()
        let started = MockGate()
        let release = MockGate()
        let first = Task {
            try await chain.run { () async throws -> Int in
                log.add("a-start")
                started.open()
                await release.wait()
                log.add("a-end")
                throw XRPCError(status: 500, code: nil, message: "a failed")
            }
        }
        await started.wait()
        let second = Task { try await chain.run { () async throws -> Int in log.add("b"); return 2 } }
        await joins.reach(2)
        let third = Task { try await chain.run { () async throws -> Int in log.add("c"); return 3 } }
        await joins.reach(3)
        // Both are queued behind the one held: neither has run.
        #expect(log.all == ["a-start"])
        release.open()
        await #expect(throws: XRPCError(status: 500, code: nil, message: "a failed")) { try await first.value }
        #expect(try await second.value == 2)
        #expect(try await third.value == 3)
        #expect(log.all == ["a-start", "a-end", "b", "c"])
    }

    /// One chain for every project, as the JS has one for the page.
    @Test func everyProjectWaitsInTheOneChain() async throws {
        let agent = FakeRepoAgent(did: Self.did)
        agent.seed(["name": "One"], collection: Self.project, rkey: "3kp1")
        agent.seed(["name": "Two"], collection: Self.project, rkey: "3kp2")
        let gate = MockGate()
        agent.hold(Self.get, at: gate)
        let joins = JoinCount()
        let service = Self.service(agent, chain: ProjectWriteChain(joined: { joins.add() }))
        let first = Task { try await service.mutateProject(did: Self.did, rkey: "3kp1") { $0.name = "One!" } }
        await joins.reach(1)
        let second = Task { try await service.mutateProject(did: Self.did, rkey: "3kp2") { $0.name = "Two!" } }
        await joins.reach(2)
        gate.open()
        _ = try await (first.value, second.value)
        #expect(agent.calls.map { "\($0.nsid) \($0.params["rkey"] ?? $0.input?["rkey"]?.stringValue ?? "")" } == [
            "\(Self.get) 3kp1", "\(Self.put) 3kp1", "\(Self.get) 3kp2", "\(Self.put) 3kp2",
        ])
        // The public init's service waits in the module's chain.
        #expect(TrackerService(agent: agent, ids: SequenceIDSource([]), clock: Self.clock).projectWrites === ProjectWriteChain.shared)
    }
}

// MARK: - Helpers

extension TrackerServiceTests {
    /// What closures saw, in order.
    final class Seen<T: Sendable>: Sendable {
        private let items = Mutex<[T]>([])

        func add(_ item: T) {
            items.withLock { $0.append(item) }
        }

        var all: [T] {
            items.withLock { $0 }
        }
    }

    /// How many runs have joined a chain: `reach(n)` returns once `n` have.
    /// The chain says so itself (`joined`), so no test waits on a clock.
    final class JoinCount: Sendable {
        private struct State {
            var count = 0
            var waiting: [(Int, CheckedContinuation<Void, Never>)] = []
        }

        private let state = Mutex(State())

        func add() {
            let ready = state.withLock { held -> [CheckedContinuation<Void, Never>] in
                held.count += 1
                let count = held.count
                let ready = held.waiting.filter { $0.0 <= count }.map(\.1)
                held.waiting.removeAll { $0.0 <= count }
                return ready
            }
            for continuation in ready { continuation.resume() }
        }

        func reach(_ n: Int) async {
            await withCheckedContinuation { continuation in
                let now = state.withLock { held -> Bool in
                    if held.count >= n { return true }
                    held.waiting.append((n, continuation))
                    return false
                }
                if now { continuation.resume() }
            }
        }
    }
}
