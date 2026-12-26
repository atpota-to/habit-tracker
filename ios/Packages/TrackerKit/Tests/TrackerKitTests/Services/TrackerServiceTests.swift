// 03-services.md §5.5: the trackers, entries and singletons of a repo, read
// and written. The rows about sorting, keys and record shapes run 01's own
// functions, as the service does. Expected values: the section's, and Node 22
// over `src/services/trackerService.js` where a row says so.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct TrackerServiceTests {
    private static let me = "did:plc:x"
    /// `BFFRig.now`, as records write it.
    private static let now = "2026-10-18T19:20:00.000Z"
    private static let clock = FixedStoreClock(now: BFFRig.now, timeZone: TimeZone(identifier: "Europe/London")!,
                                               locale: Locale(identifier: "en_GB"))

    private let repo = FakeRepoAgent(did: me)
    private let service: TrackerService

    init() {
        service = TrackerService(agent: repo, ids: SequenceIDSource(), clock: Self.clock)
    }

    private func record(_ rkey: String, _ value: JSONObject) -> RepoRecord {
        RepoRecord(uri: "at://\(Self.me)/a.b.c/\(rkey)", rkey: rkey, collection: "a.b.c", value: value)
    }

    // MARK: What the records are made of

    @Test func daysAndAddresses() {
        let halfPastMidnight = JSEpoch.date(ms: 1772843400000) // 7 March 2026, 00:30 in London
        #expect(Self.clock.cal.dayKey(halfPastMidnight) == "2026-03-07")
        #expect(JSCalendar(timeZone: TimeZone(identifier: "America/New_York")!).dayKey(halfPastMidnight) == "2026-03-06")
        #expect(buildAtUri(did: "did:plc:x", collection: "to.atpota.tracker.number", rkey: "3k") == "at://did:plc:x/to.atpota.tracker.number/3k")
    }

    @Test func recordKeys() {
        #expect(deterministicEntryRkey(trackerUri: "at://did:plc:alexrivera/to.atpota.tracker.number/3kabc", date: "2026-10-18") == "fzvlox5h7g365")
        #expect(deterministicEntryRkey(trackerUri: "at://did:plc:abc/to.atpota.tracker.number/3l2b3c4d5e6f7", date: "2026-01-01") == "ijqza7wztfepw")
        #expect(deterministicRkey("at://did:plc:x/to.atpota.tracker.challenge/3kchl") == "ez2akch27rbfp")
        let micros = UInt64(1_792_351_200_000_000)
        #expect(TID.encode(micros: micros, clockId: 0) == "3my6d6dhi2222")
        #expect(TID.encode(micros: micros, clockId: 1023) == "3my6d6dhi22zz")
    }

    @Test func orders() {
        let entries = [
            record("late", ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"]),
            record("before", ["date": "2026-10-17", "createdAt": "2026-10-17T09:00:00.000Z"]),
            record("early", ["date": "2026-10-18", "createdAt": "2026-10-18T08:00:00.000Z"]),
            record("none", [:]),
        ]
        #expect(entries.stableSorted(by: byEntryTime).map(\.rkey) == ["none", "before", "early", "late"])
        #expect(entries.inEntryOrder().map(\.rkey) == ["none", "before", "early", "late"])
        let checkins = [
            record("evening-2026-10-18-2", ["date": "2026-10-18", "startedAt": "2026-10-18T19:00:00.000Z"]),
            record("morning-2026-10-18-1", ["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00.000Z"]),
            record("b", ["date": "2026-10-17"]), record("a", ["date": "2026-10-17"]),
        ]
        #expect(checkins.stableSorted(by: byOccurrence).map(\.rkey) == ["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"])
        #expect(checkins.inOccurrenceOrder().map(\.rkey) == ["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"])
        let trackers = [
            record("A", ["updatedAt": "2026-10-18T10:00:00.000Z"]), record("B", ["createdAt": "2026-10-19T00:00:00.000Z"]),
            record("C", [:]), record("D", ["createdAt": "2026-10-19T00:00:00.000Z"]),
        ]
        #expect(trackers.stableSorted(by: byNewest).map(\.rkey) == ["B", "D", "A", "C"])
        #expect(trackers.newestFirst().map(\.rkey) == ["B", "D", "A", "C"])
    }

    /// A whole read's sort is the comparator's, on lists with every kind of tie.
    @Test func wholeReadsSortAsTheComparatorsDo() {
        var seed = 7
        func random(_ below: Int) -> Int {
            seed = (seed &* 1_103_515_245 &+ 12345) & 0x7FFF_FFFF
            return (seed >> 8) % below
        }
        let stamps: [JSONValue?] = [nil, .null, "", 0, "2026-10-18", "2026-10-18T08:00:00Z", "2026-10-18T08:00:00.000Z", "2026-1-8",
                                    "2026-10-19", "é", "10", 9, true]
        for _ in 0 ..< 60 {
            let list = (0 ..< 24).map { i in
                var value: JSONObject = [:]
                for key in ["date", "createdAt", "startedAt", "updatedAt"] { value[key] = stamps[random(stamps.count)] }
                return record("r\(i % 7)-\(i)", value)
            }
            #expect(list.inEntryOrder() == list.stableSorted(by: byEntryTime))
            #expect(list.inOccurrenceOrder() == list.stableSorted(by: byOccurrence))
            #expect(list.newestFirst() == list.stableSorted(by: byNewest))
        }
    }

    // MARK: Reads

    @Test func pages() async throws {
        let rig = await BFFRig.signedIn()
        func row(_ rkey: String) -> JSONValue { ["uri": .string("at://did:plc:x/to.atpota.tracker.list/\(rkey)"), "cid": "c", "value": ["n": 1]] }
        rig.net.enqueue(.json(["success": true, "data": ["records": [row("3c"), row("3b")], "cursor": "c1"]]),
                        .json(["success": true, "data": ["records": [row("3a")]]]))
        let service = TrackerService(agent: rig.client.agent, ids: SequenceIDSource(), clock: rig.device)
        let read = try await service.loadTrackers(did: Self.me, substrate: .list)
        let asked = "repo=did%3Aplc%3Ax&collection=to.atpota.tracker.list&limit=100"
        #expect(rig.net.requests.dropFirst().map { $0.url.query(percentEncoded: true) } == [asked, asked + "&cursor=c1"])
        #expect(read.map(\.rkey) == ["3c", "3b", "3a"])
        #expect(read[0] == RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.list/3c", rkey: "3c", cid: "c",
                                      collection: "to.atpota.tracker.list", value: ["n": 1]))
        #expect(read[0].substrate == .list)
    }

    /// A list is never part of one: the second page's failure is the read's.
    @Test func aFailedPageFailsTheRead() async {
        let rig = await BFFRig.signedIn()
        rig.net.enqueue(.json(["success": true, "data": ["records": [["uri": "at://did:plc:x/to.atpota.tracker.entry/3c", "value": [:]]], "cursor": "c1"]]),
                        .json(["error": "down"], status: 502))
        let service = TrackerService(agent: rig.client.agent, ids: SequenceIDSource(), clock: rig.device)
        #expect(await rig.refusal { _ = try await service.loadEntriesByTracker(did: Self.me) }?.status == 502)
    }

    /// A host whose cursors go in a circle would be read for ever, and part of
    /// a list is not one.
    @Test(arguments: [["c1", "c1"], ["c1", "c2", "c1"], [["after": 3], ["after": 3]], [["c1"], "c1"]] as [[JSONValue]])
    func cursorsInACircle(_ cursors: [JSONValue]) async {
        let host = ScriptedRepoAgent.circling(cursors, "records", ["uri": "at://did:plc:x/a.b.c/3c", "value": [:]])
        let service = TrackerService(agent: host, ids: SequenceIDSource(), clock: Self.clock)
        for read in [{ _ = try await service.loadOwnCollection(did: Self.me, collection: "a.b.c") },
                     { _ = try await service.loadEntries(did: Self.me, trackerUri: "at://t") }] as [@Sendable () async throws -> Void] {
            let before = host.calls.count
            do {
                try await read()
                Issue.record("a circle read as a list")
            } catch {
                #expect((error as? XRPCError)?.status == nil && host.calls.count - before == cursors.count)
            }
        }
    }

    /// A row the app can't hold is a record it hasn't read: left out, it would read as deleted.
    @Test(arguments: [["uri": "at://did:plc:x/a.b.c/3c"], ["value": [:]], ["uri": "at://did:plc:x/a.b.c/3c", "value": .null], ["uri": 3, "value": [:]], .null] as [JSONValue])
    func aRowThatIsntARecord(_ row: JSONValue) async {
        let host = ScriptedRepoAgent { _ in ["records": [["uri": "at://did:plc:x/a.b.c/3d", "value": [:]], row]] }
        let service = TrackerService(agent: host, ids: SequenceIDSource(), clock: Self.clock)
        await #expect(throws: XRPCError.self) { try await service.loadOwnCollection(did: Self.me, collection: "a.b.c") }
    }

    @Test func allTrackers() async {
        let stamp = { (at: String) -> JSONObject in ["updatedAt": .string(at)] }
        repo.put("to.atpota.tracker.number", "3n", stamp("2026-10-01"))
        repo.put("to.atpota.tracker.project", "3p", stamp("2026-10-01"))
        repo.put("to.atpota.tracker.game", "3g", stamp("2026-10-05"))
        let down = XRPCError(status: 502, code: nil, message: "down")
        let held = RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.list/3x", rkey: "3x", collection: "to.atpota.tracker.list",
                              value: stamp("2026-10-01"))
        repo.fail("com.atproto.repo.listRecords:to.atpota.tracker.list", with: down, down)
        // The list's own place is between number and project, so among equal times it reads there.
        let asked = Mutex<[Substrate]>([])
        let all = await service.loadAllTrackers(did: Self.me) { substrate, error in
            asked.withLock { $0.append(substrate) }
            #expect((error as? XRPCError)?.status == 502)
            return [held]
        }
        #expect(all.map(\.rkey) == ["3g", "3n", "3x", "3p"])
        #expect(asked.withLock { $0 } == [.list])
        #expect(await service.loadAllTrackers(did: Self.me).map(\.rkey) == ["3g", "3n", "3p"])
    }

    @Test func listsNewestFirst() async throws {
        let loads: [(TrackerCollection, (TrackerService) async throws -> [RepoRecord])] = [
            (.folder, { try await $0.loadFolders(did: Self.me) }),
            (.challenge, { try await $0.loadChallenges(did: Self.me) }),
            (.challengeParticipant, { try await $0.loadParticipations(did: Self.me) }),
            (.follow, { try await $0.loadFollows(did: Self.me) }),
            (.like, { try await $0.loadLikes(did: Self.me) }),
            (.block, { try await $0.loadBlocks(did: Self.me) }),
            (.dashboard, { try await $0.loadDashboards(did: Self.me) }),
            (.dashboardWidget, { try await $0.loadDashboardWidgets(did: Self.me) }),
        ]
        for (collection, load) in loads {
            repo.put(collection.nsid, "3a", ["createdAt": "2026-10-03"])
            repo.put(collection.nsid, "3b", ["createdAt": "2026-10-01", "updatedAt": "2026-10-04"])
            repo.put(collection.nsid, "3c", ["createdAt": "2026-10-02"])
            #expect(try await load(service).map(\.rkey) == ["3b", "3a", "3c"], "\(collection)")
            #expect(try await service.loadOwnCollection(did: Self.me, collection: collection.nsid).map(\.rkey) == ["3c", "3b", "3a"])
        }
        repo.put("to.atpota.tracker.checkin", "morning-2026-10-18-1", ["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00Z"])
        repo.put("to.atpota.tracker.checkin", "evening-2026-10-17-1", ["date": "2026-10-17", "startedAt": "2026-10-17T20:00:00Z"])
        #expect(try await service.loadCheckinRecords(did: Self.me).map(\.rkey) == ["evening-2026-10-17-1", "morning-2026-10-18-1"])
    }

    @Test func singletons() async throws {
        let collection = "to.atpota.tracker.preferences"
        func answer(_ error: XRPCError) async throws -> RepoRecord? {
            repo.fail("com.atproto.repo.getRecord", with: error)
            return try await service.loadSingleton(did: Self.me, collection: collection)
        }
        #expect(try await answer(XRPCError(status: 400, code: "RecordNotFound", message: "no")) == nil)
        #expect(try await answer(XRPCError(status: 404, code: "RecordNotFound", message: "no")) == nil)
        #expect(try await answer(XRPCError(status: 500, code: nil, message: "Could not locate record: at://x")) == nil)
        let offline = XRPCError(status: nil, code: nil, message: "offline")
        await #expect(throws: offline) { try await answer(offline) }
        // A 404 from in front of the host: read as none, the next save would
        // write a record of nothing over the one there.
        let front = XRPCError(status: 404, code: "XRPCNotSupported", message: "XRPCNotSupported")
        repo.fail("com.atproto.repo.listRecords", with: front)
        await #expect(throws: front) { try await answer(front) }
        // One whose own list goes without it says so.
        #expect(try await answer(front) == nil)
        await #expect(throws: URLError.self) {
            repo.fail("com.atproto.repo.getRecord", with: URLError(.timedOut))
            _ = try await service.loadSingleton(did: Self.me, collection: collection)
        }
        repo.put(collection, "self", ["theme": "dark"])
        await #expect(throws: front) { try await answer(front) }
        #expect(try await service.loadSingleton(did: Self.me, collection: collection)
            == RepoRecord(uri: "at://did:plc:x/\(collection)/self", rkey: "self", collection: collection, value: ["theme": "dark"]))
    }

    /// The web reads an answer with no record in it as an empty one (§5.5),
    /// which the next save would write over the real one.
    @Test func aRecordThatDidntComeIsNotAnEmptyOne() async {
        let host = ScriptedRepoAgent { _ in ["uri": "at://did:plc:x/to.atpota.tracker.checkins/self"] }
        let service = TrackerService(agent: host, ids: SequenceIDSource(), clock: Self.clock)
        let reads: [() async throws -> RepoRecord?] = [
            { try await service.loadSingleton(did: Self.me, collection: "to.atpota.tracker.checkins") },
            { try await service.updateTracker(did: Self.me, substrate: .number, rkey: "3k", patch: ["name": .set("Run")]) },
            { try await service.mutateProject(did: Self.me, rkey: "3k") { $0.raw["name"] = "Run" } },
            { try await service.mutateProject(did: Self.me, rkey: "3k", space: "at://did:plc:x/space/t/s") { $0.raw["name"] = "Run" } },
        ]
        for read in reads {
            let error = await #expect(throws: XRPCError.self) { try await read() }
            #expect(error?.status == nil)
        }
        #expect(host.calls.allSatisfy { $0.nsid.hasSuffix(".getRecord") } && host.calls.count == 4)
    }

    @Test func blueskyProfile() async throws {
        #expect(try await service.loadBskyProfileRecord(did: Self.me) == nil)
        repo.put("app.bsky.actor.profile", "self", ["displayName": "Alex"])
        #expect(try await service.loadBskyProfileRecord(did: Self.me) == ["displayName": "Alex"])
        let down = XRPCError(status: 502, code: nil, message: "down")
        repo.fail("com.atproto.repo.getRecord", with: down)
        await #expect(throws: down) { try await service.loadBskyProfileRecord(did: Self.me) }
    }

    @Test func entriesByTracker() async throws {
        let entry = TrackerCollection.entry.nsid
        repo.put(entry, "3a", ["tracker": "at://t/1", "date": "2026-10-18", "createdAt": "2026-10-18T10:00:00Z"])
        repo.put(entry, "3b", ["tracker": "at://t/2", "date": "2026-10-18"])
        repo.put(entry, "3c", ["tracker": "at://t/1", "date": "2026-10-17"])
        repo.put(entry, "3d", ["tracker": "at://t/1", "date": "2026-10-18", "createdAt": "2026-10-18T08:00:00Z"])
        repo.put(entry, "3e", ["date": "2026-10-18"])
        repo.put(entry, "3f", ["tracker": "", "date": "2026-10-18"])
        let all = try await service.loadEntriesByTracker(did: Self.me)
        #expect(all.mapValues { $0.map(\.rkey) } == ["at://t/1": ["3c", "3d", "3a"], "at://t/2": ["3b"]])
        #expect(try await service.loadEntries(did: Self.me, trackerUri: "at://t/1") == all["at://t/1"])
        #expect(try await service.loadEntries(did: Self.me, trackerUri: "at://t/3").isEmpty)
    }

    /// Tens of thousands of entries, in no order of theirs.
    @Test func aLargeRepoIsReadWhole() async throws {
        let rows = (0 ..< 20000).map { i -> JSONValue in
            let at = JSEpoch.date(ms: 1_700_000_000_000 + (i * 7919) % 20000 * 3_600_000)
            return ["uri": .string("at://did:plc:x/to.atpota.tracker.entry/\(i)"), "value": [
                "tracker": .string("at://t/\(i % 20)"), "date": .string(Self.clock.cal.dayKey(at)), "createdAt": .string(ISOTime.string(at)),
            ]]
        }
        let host = ScriptedRepoAgent { call in
            let from = call.input["cursor"]?.stringValue.flatMap { Int($0) } ?? 0
            var page: JSONObject = ["records": .array(Array(rows[from ..< from + 100]))]
            if from + 100 < rows.count { page["cursor"] = .string("\(from + 100)") }
            return .object(page)
        }
        let read = try await TrackerService(agent: host, ids: SequenceIDSource(), clock: Self.clock).loadEntriesByTracker(did: Self.me)
        #expect(host.calls.count == 200 && read.count == 20)
        for list in read.values {
            let times = list.compactMap { $0.value["createdAt"]?.stringValue }
            #expect(times.count == 1000 && times == times.sorted())
        }
    }

    // MARK: Writes

    @Test func createsATracker() async throws {
        let number = TrackerCollection.number.nsid
        let made = try await service.createTracker(did: Self.me, substrate: .number, fields: ["name": "Run", "visibility": "public"])
        #expect(made.value == ["$type": .string(number), "visibility": "public", "name": "Run", "createdAt": .string(Self.now), "updatedAt": .string(Self.now)])
        #expect(made.rkey.count == 13 && made.uri == "at://did:plc:x/\(number)/\(made.rkey)" && made.cid == "cid1")
        #expect(repo.record(number, made.rkey) == made.value)
        // The type and the times win over the fields; a null is kept.
        let list = try await service.createTracker(did: Self.me, substrate: .list, fields: ["createdAt": "x", "$type": "y", "unit": .null])
        #expect(list.value["visibility"] == "unlisted" && list.value["createdAt"] == .string(Self.now) && list.value["unit"] == .null)
    }

    @Test func updatesATracker() async throws {
        let number = TrackerCollection.number.nsid
        repo.put(number, "3k", ["name": "Run", "goal": ["type": "reach"], "createdAt": "2026-01-01", "future": 1])
        let next = try await service.updateTracker(did: Self.me, substrate: .number, rkey: "3k", patch: ["name": .set("Runs"), "goal": .remove])
        #expect(next.value == ["$type": .string(number), "name": "Runs", "createdAt": "2026-01-01", "future": 1, "updatedAt": .string(Self.now)])
        #expect(repo.record(number, "3k") == next.value)
        try await service.deleteTracker(did: Self.me, substrate: .number, rkey: "3k")
        #expect(repo.record(number, "3k") == nil)
        #expect(repo.calls.map(\.nsid) == ["com.atproto.repo.getRecord", "com.atproto.repo.putRecord", "com.atproto.repo.deleteRecord"])
        // Nothing is written over a record that couldn't be read.
        await #expect(throws: XRPCError.self) { try await service.updateTracker(did: Self.me, substrate: .number, rkey: "3k", patch: [:]) }
        #expect(repo.calls.count == 4)
    }

    @Test func logsANumber() async throws {
        let entry = TrackerCollection.entry.nsid
        let tracker = "at://did:plc:alexrivera/to.atpota.tracker.number/3kabc"
        let made = try await service.logNumber(did: Self.me, trackerUri: tracker, date: "2026-10-18", value: 3, note: "")
        #expect(made.rkey == "fzvlox5h7g365")
        #expect(made.value == ["$type": .string(entry), "tracker": .string(tracker), "trackerKind": "number", "date": "2026-10-18", "value": 3,
                               "visibility": "unlisted", "createdAt": .string(Self.now)])
        let again = try await service.logNumber(did: Self.me, trackerUri: tracker, date: "2026-10-18", value: 4, note: "wet", visibility: .public)
        #expect(again.rkey == made.rkey && again.value["note"] == "wet" && again.value["visibility"] == "public")
        #expect(repo.record(entry, made.rkey)?["value"] == 4)
        try await service.deleteEntryForDate(did: Self.me, trackerUri: tracker, date: "2026-10-18")
        #expect(repo.record(entry, made.rkey) == nil)
    }

    @Test func appendsAnEntry() async throws {
        let field = FieldValue(raw: ["key": "km", "value": 5])
        let row = try await service.appendEntry(did: Self.me, .init(trackerUri: "at://t", substrate: .dataset, date: "2026-10-18", fields: [field], images: []))
        #expect(row.value == ["$type": "to.atpota.tracker.entry", "tracker": "at://t", "trackerKind": "dataset", "date": "2026-10-18",
                              "visibility": "unlisted", "createdAt": .string(Self.now), "fields": [["key": "km", "value": 5]]])
        let note = try await service.appendEntry(did: Self.me, .init(trackerUri: "at://t", substrate: .list, date: "2026-10-18", note: "Hi", title: ""))
        #expect(note.value["value"] == 1 && note.value["note"] == "Hi" && note.value["title"] == nil)
        #expect(note.rkey != row.rkey)
        try await service.deleteEntry(did: Self.me, rkey: note.rkey)
        #expect(repo.record("to.atpota.tracker.entry", note.rkey) == nil)
    }

    // MARK: Projects

    private static let project = TrackerCollection.project.nsid

    @Test func linkedStepsAreNeverWrittenDone() {
        #expect(RecordBuilders.stripLinkedDone([["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u", "done": true, "doneAt": "t"]])
            == [["id": "a", "done": true, "doneAt": "t"], ["id": "b", "trackerUri": "u"]])
    }

    @Test func togglesAStep() async throws {
        repo.put(Self.project, "3p", ["name": "Race", "milestones": [["id": "m", "done": false], ["id": "n", "done": true, "doneAt": "t"], ["id": "l", "trackerUri": "u"]]])
        let on = try await service.toggleMilestone(did: Self.me, rkey: "3p", milestoneId: "m")
        #expect(on.value == [
            "$type": .string(Self.project), "name": "Race", "updatedAt": .string(Self.now),
            "milestones": [["id": "m", "done": true, "doneAt": .string(Self.now)], ["id": "n", "done": true, "doneAt": "t"], ["id": "l", "trackerUri": "u"]],
        ])
        let off = try await service.toggleMilestone(did: Self.me, rkey: "3p", milestoneId: "n")
        #expect(off.value["milestones"]?.arrayValue?[1] == ["id": "n", "done": false])
        let linked = try await service.toggleMilestone(did: Self.me, rkey: "3p", milestoneId: "l")
        #expect(linked.value["milestones"] == off.value["milestones"])
        // Node: a project with no steps is written with an empty list.
        repo.put(Self.project, "3q", ["name": "Bare"])
        #expect(try await service.toggleMilestone(did: Self.me, rkey: "3q", milestoneId: "m").value["milestones"] == [])
    }

    @Test func editsWaitForEachOther() async throws {
        repo.put(Self.project, "3p", ["n": 0])
        async let one = service.mutateProject(did: Self.me, rkey: "3p") { $0.raw["n"] = .int(($0.raw["n"]?.intValue ?? 0) + 1) }
        async let two = service.mutateProject(did: Self.me, rkey: "3p") { $0.raw["n"] = .int(($0.raw["n"]?.intValue ?? 0) + 1) }
        #expect(try await Set([one.value["n"], two.value["n"]]) == [1, 2])
        let (get, put) = ("com.atproto.repo.getRecord", "com.atproto.repo.putRecord")
        #expect(repo.calls.map(\.nsid) == [get, put, get, put])
        // One that fails doesn't stop the next.
        repo.fail(get, with: XRPCError(status: 502, code: nil, message: "down"))
        await #expect(throws: XRPCError.self) { try await service.mutateProject(did: Self.me, rkey: "3p") { _ in } }
        #expect(try await service.mutateProject(did: Self.me, rkey: "3p") { _ in }.value["n"] == 2)
    }

    /// A private project is read from its space and written back there, never into the public repo.
    @Test func aSpacesProjectStaysInIt() async throws {
        let space = "at://did:plc:x/space/to.atpota.tracker.personal/self"
        repo.put(Self.project, "3p", ["milestones": [["id": "b", "trackerUri": "u", "done": true]]], space: space)
        let next = try await service.mutateProject(did: Self.me, rkey: "3p", space: space) { $0.raw["name"] = "Private" }
        #expect(next.uri == "\(space)/did:plc:x/\(Self.project)/3p" && next.space == space && next.cid == "cid1")
        #expect(next.value["milestones"] == [["id": "b", "trackerUri": "u"]])
        #expect(repo.record(Self.project, "3p", space: space) == next.value && repo.record(Self.project, "3p") == nil)
        #expect(repo.calls.map(\.nsid) == ["com.atproto.space.getRecord", "com.atproto.space.putRecord"])
    }

    @Test func projectPercent() {
        let steps: JSONObject = ["milestones": [["weight": 2, "done": true], ["done": false], ["trackerUri": "x"]]]
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: steps)) { _ in true } == 0.75)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: steps)) == 0.5)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": []])) == 0)
        #expect(RecordBuilders.projectPercent(TrackerValue(raw: ["milestones": [["trackerUri": "x", "weight": 0]]])) { _ in nil } == 0)
    }
}
