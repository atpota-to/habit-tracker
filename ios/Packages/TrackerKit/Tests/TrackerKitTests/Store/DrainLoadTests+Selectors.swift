import Foundation
import Testing
@testable import TrackerKit

/// The selectors (02 §1.16, §3.4) and the own-record helpers (00 §3.18,
/// C-98, C-99; hooks/useOwnRecords.js): `loadFacts`, `ownRecords` and
/// `ownBlockRead()` over the store's own loads (05 §5.18's table through
/// the store, then real loads that land whole, partial, failed or not at
/// all), and every selector over state set by hand, with the JS's `===`
/// and truthiness.
extension DrainLoadTests {
    static func record(_ collection: TrackerCollection, _ rkey: String, _ value: JSONObject, did: String = me) -> RepoRecord {
        RepoRecord(uri: buildAtUri(did: did, collection: collection.nsid, rkey: rkey), rkey: rkey, collection: collection.nsid, value: value)
    }

    static func block(_ rkey: String, _ subject: JSONValue) -> RepoRecord {
        record(.block, rkey, ["$type": .string(TrackerCollection.block.nsid), "subject": subject])
    }

    static func ms(_ n: Double) -> Date {
        Date(timeIntervalSince1970: n / 1000)
    }

    // MARK: 05 §5.18 through the store

    /// `ownRecords` is `OwnRecords.ownRecordsState` of the store's
    /// `status`, `loadedAt` and `settledAt` and `SyncStatus.online`, row by
    /// row; `ownBlockRead()` hands `localOutgoing` only on `known`.
    @Test func ownRecordsFromTheLoadFacts() throws {
        let rig = try StoreRig()
        typealias Row = (status: LoadStatus, loadedAt: Double?, settledAt: Double?, online: Bool, want: OwnRecordsState)
        let rows: [Row] = [
            (.ready, 1, 1, true, .known),
            (.error, nil, 1, true, .failed), (.error, nil, 1, false, .offline),
            (.error, nil, nil, true, .failed), (.error, nil, nil, false, .offline),
            (.loading, nil, nil, true, .wait), (.idle, nil, nil, true, .wait), (.loading, nil, nil, false, .wait),
            (.ready, nil, nil, true, .wait), (.ready, nil, nil, false, .known),
            (.ready, nil, 5, true, .failed), (.ready, nil, 5, false, .offline),
            (.ready, 3, 5, false, .known),
        ]
        for row in rows {
            rig.store.status = row.status
            rig.store.loadedAt = row.loadedAt.map(Self.ms)
            rig.store.settledAt = row.settledAt.map(Self.ms)
            rig.sync.set(online: row.online)
            #expect(rig.store.loadFacts == LoadFacts(status: row.status, loadedAt: row.loadedAt.map(Self.ms), settledAt: row.settledAt.map(Self.ms)))
            #expect(rig.store.ownRecords == row.want, "\(row)")
            #expect(rig.store.ownBlockRead().localOutgoing == (row.want == .known), "\(row)")
        }
    }

    /// A store no account was bound to has loaded nothing: it waits.
    @Test func ownRecordsSignedOut() throws {
        let rig = try StoreRig()
        #expect(rig.store.loadFacts == LoadFacts(status: .idle))
        #expect(rig.store.ownRecords == .wait)
        #expect(rig.store.ownBlockRead() == ([], false))
    }

    /// A load that lands whole makes the store's own lists the whole of
    /// them; a later partial load does not take that back.
    @Test func ownRecordsAfterAWholeLoad() async throws {
        let rig = try StoreRig()
        rig.services.preview.seed([Self.block("3kblockaaa22", "did:plc:mira")], did: Self.me)
        await rig.signIn()
        #expect(rig.store.loadedAt != nil && rig.store.ownRecords == .known)
        #expect(rig.store.ownBlockRead() == (["did:plc:mira"], true))

        rig.services.preview.fail(.call(.loadOwnCollection, collection: TrackerCollection.folder.nsid), with: FakeStoreServices.status(500))
        rig.clock.advance(by: 5)
        await rig.store.load()
        #expect(rig.store.settledAt == rig.clock.now() && rig.store.ownRecords == .known)
    }

    /// A first load that comes back partial (a list read failed): its
    /// absences prove nothing, so the AppView's rows of who you blocked
    /// count too.
    @Test func ownRecordsAfterAPartialFirstLoad() async throws {
        let rig = try StoreRig()
        rig.services.preview.seed([Self.block("3kblockaaa22", "did:plc:mira")], did: Self.me)
        rig.services.preview.fail(.call(.loadOwnCollection, collection: TrackerCollection.follow.nsid), with: FakeStoreServices.status(500))
        await rig.signIn()
        #expect(rig.store.status == .ready && rig.store.loadedAt == nil && rig.store.settledAt != nil)
        #expect(rig.store.ownRecords == .failed)
        #expect(rig.store.ownBlockRead() == (["did:plc:mira"], false))
        rig.sync.set(online: false)
        #expect(rig.store.ownRecords == .offline)
    }

    /// A first load that fails with nothing painted: no block is known.
    @Test func ownRecordsAfterAFailedFirstLoad() async throws {
        let rig = try StoreRig()
        rig.services.preview.fail(Self.entriesRead, with: FakeStoreServices.status(502, message: "Upstream failure"))
        await rig.signIn()
        #expect(rig.store.status == .error)
        #expect(rig.store.ownRecords == .failed && rig.store.ownBlockRead() == ([], false))
        rig.sync.set(online: false)
        #expect(rig.store.ownRecords == .offline)
    }

    /// A snapshot painted while offline, with no load yet, is all this
    /// device has, and it stands (offline first); online, its load is on
    /// its way.
    @Test func ownRecordsFromASnapshot() async throws {
        let rig = try StoreRig(online: false)
        rig.snapshots.write(try Self.snapshot(#"""
            {"trackers":[],"blocks":[{"uri":"at://did:plc:me/to.atpota.tracker.block/3kblockaaa22","rkey":"3kblockaaa22","cid":"b1",
             "value":{"$type":"to.atpota.tracker.block","subject":"did:plc:mira"}}]}
            """#), did: Self.me)
        rig.sync.set(online: false)
        await rig.signIn()
        #expect(rig.store.status == .ready && rig.store.loadedAt == nil && rig.store.settledAt == nil)
        #expect(rig.store.ownRecords == .known)
        #expect(rig.store.ownBlockRead() == (["did:plc:mira"], true))
        rig.sync.set(online: true)
        #expect(rig.store.ownRecords == .wait && rig.store.ownBlockRead() == (["did:plc:mira"], false))
    }

    // MARK: The social graph

    /// `blockedDids()`: one per block, in the store's order, a falsy
    /// subject left out (and here one that is no string).
    @Test func blockedDids() throws {
        let rig = try StoreRig()
        rig.store.blocks = [Self.block("b1", "did:plc:b"), Self.block("b2", ""), Self.block("b3", 5), Self.block("b4", .null),
                            Self.block("b5", "did:plc:a"), Self.block("b6", "did:plc:b"),
                            Self.record(.block, "b7", ["$type": .string(TrackerCollection.block.nsid)])]
        #expect(rig.store.blockedDids == ["did:plc:b", "did:plc:a", "did:plc:b"])
        #expect(rig.store.isBlocked("did:plc:a") && !rig.store.isBlocked("did:plc:c"))
        // `isBlocked` is `===` on the subject, so the block whose subject is
        // empty matches "", though `blockedDids` leaves it out as falsy.
        #expect(rig.store.isBlocked("") && !rig.store.isBlocked("5"))
    }

    /// `===` on a subject: the same code units, and a value that is no
    /// string never matches.
    @Test func followsLikesAndBlocksBySubject() throws {
        let rig = try StoreRig()
        let composed = "at://did:plc:ana/\(TrackerCollection.entry.nsid)/caf\u{E9}"
        let decomposed = "at://did:plc:ana/\(TrackerCollection.entry.nsid)/cafe\u{301}"
        rig.store.follows = [Self.record(.follow, "f1", ["subject": "did:plc:ana"]), Self.record(.follow, "f2", ["subject": 7])]
        rig.store.likes = [Self.record(.like, "l1", ["subject": .string(composed)])]
        rig.store.blocks = [Self.block("b1", ["did": "did:plc:bo"])]
        #expect(rig.store.isFollowing("did:plc:ana") && !rig.store.isFollowing("did:plc:bo") && !rig.store.isFollowing("7"))
        #expect(rig.store.isLiked(composed) && !rig.store.isLiked(decomposed))
        #expect(!rig.store.isBlocked("did:plc:bo") && rig.store.blockedDids.isEmpty)
    }

    /// `participationForChallenge(uri)`: the first that names it.
    @Test func participationForChallenge() throws {
        let rig = try StoreRig()
        let challenge = "at://did:plc:ana/\(TrackerCollection.challenge.nsid)/3kchallenge2"
        let first = Self.record(.challengeParticipant, "p1", ["challenge": .string(challenge), "tracker": "a"])
        let second = Self.record(.challengeParticipant, "p2", ["challenge": .string(challenge), "tracker": "b"])
        rig.store.participations = [Self.record(.challengeParticipant, "p0", ["challenge": ["uri": .string(challenge)]]), first, second]
        #expect(rig.store.participation(forChallenge: challenge) == first)
        #expect(rig.store.participation(forChallenge: challenge + "x") == nil)
    }

    /// `challengeSelfProgress(challenge)`: nil unless you joined it with a
    /// tracker the store holds; else `Challenge.progress` of that tracker's
    /// entries inside the window, measured against the challenge's goal,
    /// now.
    @Test func challengeSelfProgress() throws {
        let rig = try StoreRig()
        let run = Self.record(.number, "3kruntrack22", ["name": "Run", "inputMethod": "value", "scale": 0,
                                                         "goal": ["type": "reach", "targetValue": 100, "aggregation": "sum"]])
        let challengeValue: JSONObject = ["title": "October km", "substrate": "number", "startDate": "2026-10-01", "endDate": "2026-10-31",
                                          "goal": ["type": "reach", "targetValue": 10, "aggregation": "sum"]]
        let challenge = Self.record(.challenge, "3kchallenge2", challengeValue, did: "did:plc:ana")
        let entries = [("2026-09-30", 50), ("2026-10-02", 3), ("2026-10-17", 4)].map { date, value in
            Self.record(.entry, "e\(date)", Self.entry(tracker: run.uri, date: date, value: value))
        }
        rig.store.trackers = [run]
        rig.store.entriesByTracker = [run.uri: entries]
        #expect(rig.store.challengeSelfProgress(challenge) == nil, "not joined")

        rig.store.participations = [Self.record(.challengeParticipant, "p1", ["challenge": .string(challenge.uri), "tracker": .string(run.uri)])]
        let status = try #require(rig.store.challengeSelfProgress(challenge))
        #expect(status == Challenge.progress(challenge.challenge, tracker: run, entries: entries, now: rig.clock.now(),
                                             engine: GoalEngine(cal: rig.clock.cal)))
        #expect(status.type == "reach" && status.current == 7 && status.target == 10 && status.met == false)

        var noUri = challenge
        noUri.uri = ""
        #expect(rig.store.challengeSelfProgress(noUri) == nil, "no URI")
        rig.store.trackers = []
        #expect(rig.store.challengeSelfProgress(challenge) == nil, "the joined tracker is not held")
        rig.store.trackers = [run]
        rig.store.participations = [Self.record(.challengeParticipant, "p1", ["challenge": .string(challenge.uri), "tracker": ["uri": .string(run.uri)]])]
        #expect(rig.store.challengeSelfProgress(challenge) == nil, "a tracker that is no string names none")
    }

    /// A project joined counts its manual steps done.
    @Test func challengeSelfProgressOfAProject() throws {
        let rig = try StoreRig()
        let project = Self.record(.project, "3kprojectp22", ["name": "Shed", "milestones": [
            ["id": "a", "title": "Plan", "done": true], ["id": "b", "title": "Build"], ["id": "c", "title": "Linked", "done": true, "trackerUri": "x"],
        ]])
        let challenge = Self.record(.challenge, "3kchallenge3", ["title": "Ship it", "substrate": "project"])
        rig.store.trackers = [project]
        rig.store.participations = [Self.record(.challengeParticipant, "p1", ["challenge": .string(challenge.uri), "tracker": .string(project.uri)])]
        let status = try #require(rig.store.challengeSelfProgress(challenge))
        #expect(status.type == "project" && status.current == 1 && status.target == 3 && status.label == "1 / 3 milestones")
    }

    // MARK: Preferences

    @Test func preferences() throws {
        let rig = try StoreRig()
        #expect(rig.store.defaultEngagement == "everyone" && rig.store.defaultVisibility == "unlisted" && !rig.store.showStreak)

        func prefs(_ value: JSONObject) {
            rig.store.preferences = Self.record(.preferences, "self", value)
        }
        prefs(["defaultEngagement": "followers", "defaultVisibility": "public", "showStreak": true])
        #expect(rig.store.defaultEngagement == "followers" && rig.store.defaultVisibility == "public" && rig.store.showStreak)
        prefs(["defaultEngagement": "", "defaultVisibility": "Public", "showStreak": "true"])
        #expect(rig.store.defaultEngagement == "everyone" && rig.store.defaultVisibility == "unlisted" && !rig.store.showStreak)
        prefs(["defaultEngagement": "nobody", "defaultVisibility": "unlisted", "showStreak": 1])
        #expect(rig.store.defaultEngagement == "nobody" && rig.store.defaultVisibility == "unlisted" && !rig.store.showStreak)
    }

    // MARK: Check-ins

    static func checkinsRecord(_ value: JSONObject) -> RepoRecord {
        record(.checkins, "self", value)
    }

    /// `getCheckins()`: the setup's check-ins that are objects with a
    /// string id, in the owner's order.
    @Test func checkinList() throws {
        let rig = try StoreRig()
        #expect(rig.store.checkinList.isEmpty && rig.store.checkin(byId: "morning") == nil)

        rig.store.checkins = Self.checkinsRecord(["checkins": [
            ["id": "morning", "name": "Morning"], .null, "evening", ["name": "No id"], ["id": 7, "name": "Seven"],
            ["id": "evening", "name": "Evening"], ["id": "morning", "name": "Again"],
        ]])
        #expect(rig.store.checkinList.map(\.name) == ["Morning", "Evening", "Again"])
        #expect(rig.store.checkin(byId: "morning")?.name == "Morning")
        #expect(rig.store.checkin(byId: "7") == nil)

        rig.store.checkins = Self.checkinsRecord(["checkins": ["id": "morning"]])
        #expect(rig.store.checkinList.isEmpty, "checkins that is no list")
    }

    /// `checkinsPaused(now)`: `pausedUntil` after `now`, read as
    /// `Date.parse` reads it.
    @Test func checkinsPaused() throws {
        let rig = try StoreRig()
        let now = StoreRig.start   // 2026-10-18T19:20:00.000Z, 20:20 in London
        #expect(!rig.store.checkinsPaused(now: now), "no setup record")
        func pausedUntil(_ value: JSONValue) {
            rig.store.checkins = Self.checkinsRecord(["checkins": [], "pausedUntil": value])
        }
        pausedUntil("2026-10-18T19:20:00.001Z")
        #expect(rig.store.checkinsPaused(now: now) && rig.store.checkinsPaused())
        pausedUntil("2026-10-18T19:20:00.000Z")
        #expect(!rig.store.checkinsPaused(now: now), "until is not after now")
        pausedUntil("2026-10-18T20:20:30")
        #expect(rig.store.checkinsPaused(now: now), "no offset: London time, 19:20:30Z")
        pausedUntil("2026-10-18T20:19:59")
        #expect(!rig.store.checkinsPaused(now: now))
        pausedUntil("")
        #expect(!rig.store.checkinsPaused(now: now))
        pausedUntil("soon")
        #expect(!rig.store.checkinsPaused(now: now))
        pausedUntil(.null)
        #expect(!rig.store.checkinsPaused(now: now))
        rig.clock.advance(by: -3600)
        pausedUntil("2026-10-18T19:00:00.000Z")
        #expect(rig.store.checkinsPaused() && !rig.store.checkinsPaused(now: now), "the store's clock")
    }

    @Test func occurrences() throws {
        let rig = try StoreRig()
        func occurrence(_ rkey: String, _ checkin: JSONValue, _ date: JSONValue) -> RepoRecord {
            Self.record(.checkin, rkey, ["checkin": checkin, "date": date, "n": 1])
        }
        let a1 = occurrence("morning-2026-10-17-1", "morning", "2026-10-17")
        let b1 = occurrence("evening-2026-10-17-1", "evening", "2026-10-17")
        let a2 = occurrence("morning-2026-10-18-1", "morning", "2026-10-18")
        let a3 = occurrence("morning-2026-10-18-2", "morning", "2026-10-18")
        let odd = occurrence("odd", 7, .null)
        rig.store.checkinRecords = [a1, b1, a2, a3, odd]
        #expect(rig.store.occurrence(byRkey: "morning-2026-10-18-1") == a2)
        #expect(rig.store.occurrence(byRkey: "") == nil && rig.store.occurrence(byRkey: "nope") == nil)
        #expect(rig.store.occurrences(for: "morning") == [a1, a2, a3])
        #expect(rig.store.occurrences(for: "morning", date: "2026-10-18") == [a2, a3])
        #expect(rig.store.occurrences(for: "evening", date: "2026-10-18").isEmpty)
        #expect(rig.store.occurrences(for: "7").isEmpty)
    }

    /// `useCheckinsKnown()`: a record held, or a read that found none.
    @Test func checkinsKnown() async throws {
        let rig = try StoreRig()
        #expect(!rig.store.checkinsKnown)
        rig.store.checkins = Self.checkinsRecord(["checkins": []])
        #expect(rig.store.checkinsKnown)
        rig.store.checkins = nil
        rig.store.known = [.checkins]
        #expect(rig.store.checkinsKnown)

        let cold = try StoreRig()
        await cold.signIn()
        #expect(cold.store.checkins == nil && cold.store.checkinsKnown, "the load found none")
        let failed = try StoreRig()
        failed.services.preview.fail(.call(.loadSingleton, collection: TrackerCollection.checkins.nsid), with: FakeStoreServices.status(500))
        await failed.signIn()
        #expect(failed.store.checkins == nil && !failed.store.checkinsKnown, "the read failed: not known")
    }

    // MARK: Trackers, entries and folders

    @Test func trackersAndEntries() throws {
        let rig = try StoreRig()
        let composed = Self.record(.number, "caf\u{E9}", ["name": "One"])
        let decomposed = Self.record(.number, "cafe\u{301}", ["name": "Two"])
        rig.store.trackers = [composed, decomposed]
        #expect(rig.store.tracker(byUri: decomposed.uri) == decomposed, "by code unit")
        #expect(rig.store.tracker(byUri: composed.uri) == composed)
        #expect(rig.store.tracker(byUri: composed.uri + "x") == nil)

        let entry = Self.record(.entry, "e1", Self.entry(tracker: composed.uri, date: "2026-10-18", value: 1))
        rig.store.entriesByTracker = [composed.uri: [entry]]
        #expect(rig.store.entries(for: composed.uri) == [entry] && rig.store.entries(for: "nope").isEmpty)

        #expect(!rig.store.trackersReady)
        rig.store.status = .ready
        #expect(rig.store.trackersReady)
        rig.store.status = .error
        #expect(!rig.store.trackersReady)
    }

    /// `foldersContaining(uri)`: a list of members by `===`; a string of
    /// them searched as `String.includes` searches it; an empty string is
    /// falsy, so `"" || []` holds nothing, not even `""`.
    @Test func foldersContaining() throws {
        let rig = try StoreRig()
        let run = Self.uri(.number, "3kruntrack22")
        let listed = Self.record(.folder, "f1", Self.folder("Listed", members: [Self.uri(.list, "x"), run]))
        let text = Self.record(.folder, "f2", ["name": "Text", "members": .string("[\(run)]")])
        let other = Self.record(.folder, "f3", Self.folder("Other", members: [Self.uri(.list, "x")]))
        let odd = Self.record(.folder, "f4", ["name": "Odd", "members": ["a": .string(run)]])
        let none = Self.record(.folder, "f5", ["name": "None"])
        let empty = Self.record(.folder, "f6", ["name": "Empty", "members": ""])
        rig.store.folders = [listed, text, other, odd, none, empty]
        #expect(rig.store.foldersContaining(run) == [listed, text])
        #expect(rig.store.foldersContaining(Self.uri(.list, "x")) == [listed, other])
        // JS (node), folder by folder for "": f2's "[…]" holds it (a string
        // holds ""), f6's "" || [] holds nothing; f4 throws there (an object
        // has no includes), which the port reads as holding nothing.
        #expect(rig.store.foldersContaining("").map(\.rkey) == ["f2"], "the empty string is in every truthy string")
    }

    @Test func theLeakRule() throws {
        let rig = try StoreRig()
        let inSpace = "\(Self.personal)/\(Self.me)/\(TrackerCollection.number.nsid)/3ksecretnm22"
        #expect(rig.store.canReference(dest: nil, uri: Self.uri(.number, "a")))
        #expect(!rig.store.canReference(dest: nil, uri: inSpace) && rig.store.canReference(dest: Self.personal, uri: inSpace))
        let tracker = RepoRecord(uri: inSpace, rkey: "3ksecretnm22", collection: TrackerCollection.number.nsid, value: [:])
        #expect(rig.store.spaceOf(tracker) == Self.personal && rig.store.spaceOf(nil) == nil)
    }
}
