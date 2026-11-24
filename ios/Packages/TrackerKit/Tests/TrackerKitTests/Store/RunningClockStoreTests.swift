import Foundation
import Testing
@testable import TrackerKit

/// Time sessions and the running clock over a fake network (02 §5.16 #7,
/// #8 and #12, §5.17, the clock and time rows of §5.25), and what a load
/// makes of the clock (`settleClock`, `commitClockAt`, 02 §2.8). The rig
/// starts at 2026-10-18T19:20:00.000Z (20:20 in London, BST) with the TIDs
/// `3ksession0001`, `3ksession0002`, … for the sessions it makes.
@MainActor @Suite struct RunningClockStoreTests {
    static let me = StoreRig.me
    static let personal = "at://\(me)/space/\(trackerNS).personal/self"
    static let tids = (1...12).map { "3ksession" + String(repeating: "0", count: 4 - String($0).count) + String($0) }
    static let entryNS = TrackerCollection.entry.nsid
    static let timerNS = TrackerCollection.timer.nsid
    static let timerKey = OutboxOp.key(did: me, collection: timerNS, rkey: "self")
    static let now = "2026-10-18T19:20:00.000Z"

    /// A time tracker, public or in `space`.
    static func time(_ rkey: String, _ name: String, archived: Bool = false, space: String? = nil) -> TrackerRef {
        let collection = TrackerCollection.time.nsid
        var value: JSONObject = ["$type": .string(collection), "name": .string(name), "inputMethod": "clock", "visibility": "unlisted",
                                 "createdAt": "2026-10-01T08:00:00.000Z", "updatedAt": "2026-10-01T08:00:00.000Z"]
        if archived { value["archivedAt"] = "2026-10-10T08:00:00.000Z" }
        let uri = space.flatMap { SpaceURI.buildRecord(spaceUri: $0, authorDid: me, collection: collection, rkey: rkey) }
            ?? buildAtUri(did: me, collection: collection, rkey: rkey)
        return RepoRecord(uri: uri, rkey: rkey, cid: "bafy\(rkey)", collection: collection, space: space, value: value)
    }

    /// A finished session of `tracker` as the PDS holds it.
    static func session(_ tracker: TrackerRef, _ rkey: String, start: String, end: String, seconds: Int) -> EntryRef {
        RepoRecord(uri: buildAtUri(did: me, collection: entryNS, rkey: rkey), rkey: rkey, cid: "bafy\(rkey)", collection: entryNS,
                   value: ["$type": .string(entryNS), "tracker": .string(tracker.uri), "trackerKind": "time", "date": "2026-10-18",
                           "value": .int(seconds), "startedAt": .string(start), "endedAt": .string(end), "visibility": "unlisted",
                           "createdAt": .string(end)])
    }

    /// The `timer/self` record of a clock.
    static func timerRecord(_ clock: RunningClock) -> JSONObject {
        var record: JSONObject = ["$type": .string(timerNS), "tracker": .string(clock.trackerUri), "startedAt": .string(clock.startedAt),
                                  "createdAt": .string(clock.startedAt)]
        if let category = clock.category { record["category"] = .string(category) }
        if let note = clock.note { record["note"] = .string(note) }
        return record
    }

    /// A rig signed in, its PDS holding `pds` and its snapshot (when given)
    /// painting first; the resync's load waited for.
    static func rig(pds: [RepoRecord] = [], snapshot: StoreSnapshot? = nil, online: Bool = true) async throws -> StoreRig {
        let rig = try StoreRig(tids: tids, online: online)
        rig.services.preview.seed(pds, did: me)
        if let snapshot { rig.snapshots.write(snapshot, did: me) }
        await rig.signIn()
        return rig
    }

    // MARK: 02 §5.17, the clock

    /// Rows 1 and 2: a start writes the singleton; another start ten
    /// minutes later commits the first clock's session and the singleton
    /// becomes the second's (one op under its key).
    @Test func aStartWritesTheSingletonAndASecondHandsOver() async throws {
        let (reading, piano) = (Self.time("3ktimeaaaa22", "Reading"), Self.time("3ktimebbbb22", "Piano"))
        let rig = try await Self.rig(pds: [reading, piano])
        let store = rig.store
        #expect(store.trackers.count == 2 && store.status == .ready)

        #expect(store.startClock(reading) == nil)
        let first = RunningClock(trackerUri: reading.uri, startedAt: Self.now)
        #expect(store.runningTimer == first)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.type == .put)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.record == Self.timerRecord(first))
        #expect(!store.isLocalClock())

        rig.clock.advance(by: 600)
        let prior = store.startClock(piano, category: "Deep")
        #expect(prior == OkResult(ok: true, rkey: "3ksession0001"))
        let session = try #require(store.entriesByTracker[reading.uri]?.first)
        #expect(session.rkey == "3ksession0001" && session.uri == buildAtUri(did: Self.me, collection: Self.entryNS, rkey: "3ksession0001"))
        #expect(session.value == [
            "$type": .string(Self.entryNS), "tracker": .string(reading.uri), "trackerKind": "time", "date": "2026-10-18",
            "value": 600, "startedAt": .string(Self.now), "endedAt": "2026-10-18T19:30:00.000Z", "visibility": "unlisted",
            "createdAt": "2026-10-18T19:30:00.000Z",
        ])
        let second = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:30:00.000Z", category: "Deep")
        #expect(store.runningTimer == second)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.record == Self.timerRecord(second))
        #expect(rig.queued() == [OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: "3ksession0001"), Self.timerKey])
        #expect(store.timerConflicts.isEmpty && rig.toasts.toasts.isEmpty)

        // Drained: the singleton is the second clock's.
        await rig.tick()
        #expect(rig.services.preview.records(did: Self.me, collection: Self.timerNS).map(\.value) == [Self.timerRecord(second)])
    }

    /// Row 3: under a second the clock is let go with nothing committed,
    /// and the start and the stop come to one delete. 499 ms discards, 500
    /// ms commits.
    @Test func aBlipUnderASecondCommitsNothing() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let rig = try await Self.rig(pds: [reading])
        let store = rig.store
        store.startClock(reading)
        rig.clock.advance(by: 0.4)
        #expect(store.stopClock() == nil)
        #expect(store.runningTimer == nil && store.entriesByTracker[reading.uri] == nil)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.type == .delete)

        store.startClock(reading)
        rig.clock.advance(by: 0.499)
        #expect(store.stopClock() == nil && store.entriesByTracker[reading.uri] == nil)
        store.startClock(reading)
        rig.clock.advance(by: 0.5)
        #expect(store.stopClock() == OkResult(ok: true, rkey: "3ksession0001"))
        #expect(store.entriesByTracker[reading.uri]?.first?.value["value"] == 1)
        #expect(store.runningTimer == nil && rig.outbox.op(forKey: Self.timerKey)?.type == .delete)
    }

    /// Row 4: a clock on an archived tracker keeps running, with a toast
    /// for four seconds; a start elsewhere then answers the prior (nil) and
    /// starts nothing.
    @Test func anArchivedTrackersClockKeepsRunning() async throws {
        let (old, reading) = (Self.time("3ktimecccc22", "Old", archived: true), Self.time("3ktimeaaaa22", "Reading"))
        let rig = try await Self.rig(pds: [old, reading])
        let store = rig.store
        #expect(store.startClock(old) == nil)
        rig.clock.advance(by: 60)
        #expect(store.stopClock() == nil)
        let words = "Unarchive this tracker to save the running session"
        #expect(rig.toastLines == [words] && rig.toasts.toasts.first?.kind == .info)
        #expect(store.runningTimer?.trackerUri == old.uri)
        #expect(store.startClock(reading) == nil)
        #expect(store.runningTimer?.trackerUri == old.uri && store.entriesByTracker.isEmpty)
        #expect(rig.toastLines == [words, words])
        rig.toastTimers.advance(by: .milliseconds(3999))
        #expect(rig.toasts.toasts.count == 2)
        rig.toastTimers.advance(by: .milliseconds(1))
        #expect(rig.toasts.toasts.isEmpty)
    }

    /// Row 5: a clock on a tracker in a space never writes the singleton:
    /// not on a start, an edit, a stop or a cancel. Its session goes into
    /// the space.
    @Test func aSpaceTrackersClockStaysOnThisDevice() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let rig = try await Self.rig(snapshot: StoreSnapshot(trackers: [secret]))
        let store = rig.store
        #expect(store.trackers.map(\.uri) == [secret.uri], "the load keeps the space records it holds")
        store.startClock(secret, category: "Focus")
        #expect(store.isLocalClock() && store.isLocalClock(store.runningTimer))
        store.setClockCategory("Deep")
        store.setClockNote("chapter 3")
        #expect(store.runningTimer == RunningClock(trackerUri: secret.uri, startedAt: Self.now, category: "Deep", note: "chapter 3"))
        rig.clock.advance(by: 120)
        #expect(store.stopClock() == OkResult(ok: true, rkey: "3ksession0001"))
        #expect(store.runningTimer == nil)
        let row = try #require(store.entriesByTracker[secret.uri]?.first)
        #expect(row.space == Self.personal && row.uri == SpaceURI.buildRecord(spaceUri: Self.personal, authorDid: Self.me,
                                                                                 collection: Self.entryNS, rkey: "3ksession0001"))
        #expect(row.value["choice"] == "Deep" && row.value["note"] == "chapter 3" && row.value["value"] == 120)
        store.startClock(secret)
        store.cancelClock()
        #expect(store.runningTimer == nil)
        #expect(rig.queued() == [OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: "3ksession0001", space: Self.personal)])
        await rig.tick()
        #expect(!rig.services.writes.contains { $0.collection == Self.timerNS })
        #expect(store.settleLocalClock(), "no clock on this device: nothing to settle")
    }

    /// Row 6: before the store has loaded, a clock whose tracker is not held
    /// is kept; once a load came back without it, it is let go.
    @Test func beforeHydrationAClockIsKept() async throws {
        let gone = Self.time("3ktimexxxx22", "Gone")
        let rig = try await Self.rig(online: false)
        let store = rig.store
        #expect(store.status == .loading)
        store.startClock(gone)
        rig.clock.advance(by: 60)
        #expect(store.stopClock() == nil)
        #expect(store.runningTimer?.trackerUri == gone.uri && rig.toasts.toasts.isEmpty)

        rig.network.isOnline = true
        await store.refresh()
        #expect(store.status == .ready && store.trackers.isEmpty)
        #expect(store.runningTimer?.trackerUri == gone.uri, "the PDS has the clock the flush wrote")
        #expect(store.stopClock() == nil)
        #expect(store.runningTimer == nil && rig.outbox.op(forKey: Self.timerKey)?.type == .delete)
        #expect(rig.toasts.toasts.isEmpty)
    }

    /// Row 7: `restoreClock` puts a clock back only when none runs, and only
    /// one with a tracker and a start that is a date.
    @Test func restoreClockRefusesWhatItCannotPutBack() async throws {
        let (reading, piano) = (Self.time("3ktimeaaaa22", "Reading"), Self.time("3ktimebbbb22", "Piano"))
        let rig = try await Self.rig(pds: [reading, piano])
        let store = rig.store
        store.startClock(reading)
        let back = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T18:00:00.000Z", category: "Scales")
        #expect(store.restoreClock(back) == OkResult(ok: false))
        store.cancelClock()
        #expect(store.restoreClock(RunningClock(trackerUri: piano.uri, startedAt: "not a date")) == OkResult(ok: false))
        #expect(store.restoreClock(RunningClock(trackerUri: "", startedAt: back.startedAt)) == OkResult(ok: false))
        #expect(store.runningTimer == nil)
        #expect(store.restoreClock(back) == OkResult(ok: true))
        #expect(store.runningTimer == back)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.record == Self.timerRecord(back))
    }

    /// A clock kept on this device whose tracker is not held: gone for good
    /// once the space store says its space is not the account's, else not
    /// loaded yet.
    @Test func aLocalClockWhoseTrackerIsMissing() async throws {
        let elsewhere = "at://\(Self.me)/space/\(trackerNS).group/3kgroupaaa22"
        let lost = Self.time("3kspacetrk22", "Lost", space: elsewhere)
        let rig = try await Self.rig()
        let store = rig.store
        store.startClock(lost)
        rig.clock.advance(by: 60)
        // The spaces probe has no answer: not loaded yet.
        #expect(store.stopClock() == nil)
        #expect(rig.toastLines == ["This clock’s tracker hasn’t loaded yet. Try again in a moment."])
        #expect(store.runningTimer?.trackerUri == lost.uri)

        // The space store, ready, lists only the personal space: the clock's
        // space is gone, and so is its session.
        rig.kv.setString(#"{"supported":true,"personal":"\#(Self.personal)","groups":[]}"#, forKey: "tracker-spaces-\(Self.me)")
        #expect(rig.spaces.bind(did: Self.me))
        await rig.store.backgroundWork()
        #expect(rig.spaces.status == .ready)
        #expect(store.stopClock() == nil)
        #expect(rig.toastLines.last == "This clock’s tracker is gone, so its session wasn’t saved.")
        #expect(store.runningTimer == nil && rig.outbox.op(forKey: Self.timerKey) == nil)
        #expect(rig.toasts.toasts.allSatisfy { $0.kind == .info })
    }

    /// `settleLocalClock`: a clock on this device is committed before a
    /// sign-out; one that cannot be is left, and says so.
    @Test func settleLocalClockCommitsTheDevicesClock() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let rig = try await Self.rig(snapshot: StoreSnapshot(trackers: [secret]))
        rig.store.startClock(secret)
        rig.clock.advance(by: 30)
        #expect(rig.store.settleLocalClock())
        #expect(rig.store.entriesByTracker[secret.uri]?.count == 1)
        let lost = Self.time("3kspacetrk23", "Lost", space: Self.personal)
        rig.store.startClock(lost)
        rig.clock.advance(by: 30)
        #expect(!rig.store.settleLocalClock(), "its tracker has not loaded")
    }

    // MARK: 00 §3.17, a replayed moment (`at`)

    /// The moment as the intent inbox gives it: a stop at it ends the
    /// session there (`createdAt` is when it was written), a start at it
    /// starts the clock then.
    @Test func aStopOrAStartAtAGivenMoment() async throws {
        let (reading, piano) = (Self.time("3ktimeaaaa22", "Reading"), Self.time("3ktimebbbb22", "Piano"))
        let rig = try await Self.rig(pds: [reading, piano])
        let store = rig.store
        store.startClock(reading)
        rig.clock.advance(by: 600)
        #expect(store.stopClock(at: try Self.moment("2026-10-18T19:25:00.000Z")) == OkResult(ok: true, rkey: "3ksession0001"))
        let session = try #require(store.entriesByTracker[reading.uri]?.first?.value)
        #expect(session["startedAt"] == .string(Self.now) && session["endedAt"] == "2026-10-18T19:25:00.000Z")
        #expect(session["value"] == 300 && session["createdAt"] == "2026-10-18T19:30:00.000Z")
        #expect(store.startClock(piano, at: try Self.moment("2026-10-18T19:26:00.000Z")) == nil)
        #expect(store.runningTimer == RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:26:00.000Z"))
    }

    /// A replayed stop or start from before the running clock began (it
    /// was started later, on another device, and a load brought it in):
    /// the stop was for an earlier clock, so this one keeps running, and
    /// nothing is committed, queued or said; the start loses to the later
    /// clock and starts nothing. Not a blip: the negative length used to
    /// let the later clock go and delete its singleton. At the clock's own
    /// start the length is 0, a blip as ever.
    @Test func aReplayFromBeforeTheClockStartedKeepsIt() async throws {
        let (reading, piano) = (Self.time("3ktimeaaaa22", "Reading"), Self.time("3ktimebbbb22", "Piano"))
        let theirs = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:10:00.000Z")
        let rig = try await Self.rig(pds: [reading, piano, Self.timerSingleton(theirs)])
        let store = rig.store
        #expect(store.runningTimer == theirs)
        let early = try Self.moment("2026-10-18T19:05:00.000Z")
        #expect(store.stopClock(at: early) == nil)
        #expect(store.startClock(reading, at: early) == nil)
        #expect(store.stopClock(at: try Self.moment("2026-10-18T19:09:59.999Z")) == nil)
        #expect(store.runningTimer == theirs && store.entriesByTracker.isEmpty)
        #expect(rig.queued().isEmpty && rig.toasts.toasts.isEmpty)

        // A stop after its start commits as ever.
        #expect(store.stopClock(at: try Self.moment("2026-10-18T19:15:00.000Z")) == OkResult(ok: true, rkey: "3ksession0001"))
        #expect(store.entriesByTracker[piano.uri]?.first?.value["value"] == 300)
        #expect(store.runningTimer == nil && rig.outbox.op(forKey: Self.timerKey)?.type == .delete)

        #expect(store.restoreClock(theirs) == OkResult(ok: true))
        #expect(store.stopClock(at: try Self.moment(theirs.startedAt)) == nil)
        #expect(store.runningTimer == nil && store.entriesByTracker[piano.uri]?.count == 1)
    }

    /// With no `at` the JS's rule stands: a clock started after now
    /// (another device's clock ahead of this one) is let go as a blip,
    /// with nothing committed and the singleton deleted.
    @Test func withNoMomentAClockAheadOfNowIsABlip() async throws {
        let piano = Self.time("3ktimebbbb22", "Piano")
        let ahead = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:25:00.000Z")
        let rig = try await Self.rig(pds: [piano, Self.timerSingleton(ahead)])
        #expect(rig.store.runningTimer == ahead)
        #expect(rig.store.stopClock() == nil)
        #expect(rig.store.runningTimer == nil && rig.store.entriesByTracker.isEmpty)
        #expect(rig.outbox.op(forKey: Self.timerKey)?.type == .delete)
    }

    /// An ISO instant as a `Date`.
    static func moment(_ iso: String) throws -> Date {
        try #require(JSDate.parse(iso, cal: JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)))
    }

    /// The PDS's `timer/self` record of a clock.
    static func timerSingleton(_ clock: RunningClock) -> RepoRecord {
        RepoRecord(uri: buildAtUri(did: me, collection: timerNS, rkey: "self"), rkey: "self", cid: "bafytimer", collection: timerNS,
                   value: timerRecord(clock))
    }

    // MARK: 02 §5.16, time sessions

    /// #7: a session dated by the local day it started on, its length
    /// rounded, its category trimmed; `durationSeconds` wins when given.
    @Test func addTimeEntry() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let rig = try await Self.rig(pds: [reading])
        let store = rig.store
        let added = store.addTimeEntry(reading, startedAt: "2026-10-18T23:30:00.000Z", endedAt: "2026-10-19T00:15:30.400Z",
                                       category: "  Deep ", note: " read ")
        #expect(added == OkResult(ok: true, rkey: "3ksession0001"))
        let row = try #require(store.entriesByTracker[reading.uri]?.first)
        #expect(row.value == [
            "$type": .string(Self.entryNS), "tracker": .string(reading.uri), "trackerKind": "time", "date": "2026-10-19",
            "value": 2730, "startedAt": "2026-10-18T23:30:00.000Z", "endedAt": "2026-10-19T00:15:30.400Z", "visibility": "unlisted",
            "createdAt": .string(Self.now), "choice": "Deep", "note": "read",
        ])
        #expect(rig.outbox.op(forKey: OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: "3ksession0001"))?.record == row.value)

        let timed = store.addTimeEntry(reading, startedAt: "2026-10-18T08:00:00.000Z", endedAt: "2026-10-18T08:00:10.000Z",
                                       category: "   ", durationSeconds: 59.5)
        #expect(timed.ok)
        let second = try #require(store.entriesByTracker[reading.uri]?.first { $0.rkey == "3ksession0002" })
        #expect(second.value["value"] == 60 && second.value["choice"] == nil && second.value["note"] == nil)
        #expect(store.entriesByTracker[reading.uri]?.map(\.rkey) == ["3ksession0002", "3ksession0001"], "byEntryTime")
        #expect(store.addTimeEntry(reading, startedAt: "2026-10-18T09:00:00.000Z", endedAt: "2026-10-18T08:00:00.000Z").ok)
        #expect(store.entriesByTracker[reading.uri]?.first { $0.rkey == "3ksession0003" }?.value["value"] == 0, "never below 0")
        #expect(store.addTimeEntry(reading, startedAt: "x", endedAt: "2026-10-18T08:00:00.000Z") == OkResult(ok: false))
        #expect(store.timerConflicts.isEmpty, "a new session works out no double stop (02 §2.25 #3)")
    }

    /// The trackers a session is refused for: one that is not a time
    /// tracker, and an archived one (with its toast and refusal).
    @Test func addTimeEntryRefusals() async throws {
        let old = Self.time("3ktimecccc22", "Old", archived: true)
        let rig = try await Self.rig(pds: [old])
        let number = RepoRecord(uri: buildAtUri(did: Self.me, collection: TrackerCollection.number.nsid, rkey: "3kruntrack22a"),
                                rkey: "3kruntrack22a", collection: TrackerCollection.number.nsid, value: ["name": "Run"])
        let (start, end) = ("2026-10-18T08:00:00.000Z", "2026-10-18T09:00:00.000Z")
        #expect(rig.store.addTimeEntry(number, startedAt: start, endedAt: end) == OkResult(ok: false))
        #expect(rig.toasts.toasts.isEmpty)
        #expect(rig.store.addTimeEntry(old, startedAt: start, endedAt: end) == OkResult(ok: false, refusal: .archived))
        #expect(rig.toastLines == ["This tracker is archived. Unarchive it to log."] && rig.toasts.toasts.first?.kind == .info)
        // Archived as the store holds it now, even when the passed copy is not.
        var stale = old
        stale.value["archivedAt"] = nil
        #expect(rig.store.addTimeEntry(stale, startedAt: start, endedAt: end).refusal == .archived)
        #expect(rig.queued().isEmpty && rig.store.entriesByTracker.isEmpty)
    }

    /// #8: a new start keeps the end, works out the length and the day
    /// again, and is written as an ISO instant; an empty category takes the
    /// choice off.
    @Test func editTimeEntry() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let rig = try await Self.rig(pds: [reading])
        let store = rig.store
        store.addTimeEntry(reading, startedAt: "2026-10-18T23:30:00.000Z", endedAt: "2026-10-19T00:15:30.400Z", category: "Deep",
                           note: "read")
        let entry = try #require(store.entriesByTracker[reading.uri]?.first)
        #expect(store.editTimeEntry(reading, entry: entry, startedAt: "2026-10-18T10:00:00Z", category: "") == OkResult(ok: true))
        let edited = try #require(store.entriesByTracker[reading.uri]?.first)
        #expect(edited.value["startedAt"] == "2026-10-18T10:00:00.000Z" && edited.value["endedAt"] == "2026-10-19T00:15:30.400Z")
        #expect(edited.value["value"] == 51330 && edited.value["date"] == "2026-10-18")
        #expect(edited.value["choice"] == nil && edited.value["note"] == "read", ".none keeps the note")
        #expect(edited.uri == entry.uri && edited.value["createdAt"] == entry.value["createdAt"])
        let key = OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: entry.rkey)
        #expect(rig.outbox.op(forKey: key)?.record == edited.value)

        // nil clears the note; a new end alone keeps the start; an end that
        // is no date refuses.
        #expect(store.editTimeEntry(reading, entry: edited, endedAt: "2026-10-18T10:30:00.000Z", note: .some(nil)).ok)
        let again = try #require(store.entriesByTracker[reading.uri]?.first)
        #expect(again.value["value"] == 1800 && again.value["note"] == nil && again.value["startedAt"] == "2026-10-18T10:00:00.000Z")
        #expect(store.editTimeEntry(reading, entry: again, endedAt: "soon") == OkResult(ok: false))
        var keyless = again
        keyless.rkey = ""
        #expect(store.editTimeEntry(reading, entry: keyless, category: "x") == OkResult(ok: false))
    }

    /// An edit of a record with no `startedAt`: the start falls back to its
    /// `createdAt`, the end to `startedAt` or `createdAt`, as `new Date(a || b)`.
    @Test func editTimeEntryFallsBackAsTheJS() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let rig = try await Self.rig(pds: [reading])
        let bare = RepoRecord(uri: buildAtUri(did: Self.me, collection: Self.entryNS, rkey: "3kbareentry2"), rkey: "3kbareentry2",
                              collection: Self.entryNS,
                              value: ["tracker": .string(reading.uri), "trackerKind": "time", "createdAt": "2026-10-18T07:00:00.000Z",
                                      "startedAt": ""])
        #expect(rig.store.editTimeEntry(reading, entry: bare, endedAt: "2026-10-18T07:00:42.000Z").ok)
        let key = OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: "3kbareentry2")
        let written = try #require(rig.outbox.op(forKey: key)?.record)
        #expect(written["startedAt"] == "2026-10-18T07:00:00.000Z" && written["value"] == 42)
        let null = RepoRecord(uri: bare.uri, rkey: bare.rkey, collection: Self.entryNS, value: ["createdAt": .null])
        #expect(rig.store.editTimeEntry(reading, entry: null, startedAt: "2026-10-18T07:00:00.000Z").ok)
        #expect(rig.outbox.op(forKey: key)?.record?["endedAt"] == "1970-01-01T00:00:00.000Z", "new Date(null) is 1970")
        let none = RepoRecord(uri: bare.uri, rkey: bare.rkey, collection: Self.entryNS, value: [:])
        #expect(rig.store.editTimeEntry(reading, entry: none, startedAt: "2026-10-18T07:00:00.000Z") == OkResult(ok: false))
    }

    /// #12: two stops of one clock are a double stop, worked out by a load;
    /// keeping a session that is gone deletes nothing; dropping the other
    /// settles it.
    @Test func aDoubleStopIsResolved() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let (a, b) = ("2026-10-18T08:00:00.000Z", "2026-10-18T09:00:00.000Z")
        let (x1, x2) = ("2026-10-18T08:00:30.000Z", "2026-10-18T08:01:00.000Z")
        let s1 = Self.session(reading, "3kentrys1aa2", start: a, end: x2, seconds: 60)
        let s2 = Self.session(reading, "3kentrys2aa2", start: a, end: x1, seconds: 30)
        let s3 = Self.session(reading, "3kentrys3aa2", start: b, end: "2026-10-18T09:10:00.000Z", seconds: 600)
        let rig = try await Self.rig(pds: [reading, s1, s2, s3])
        let store = rig.store
        let conflict = SessionConflict(trackerUri: reading.uri, startedAt: a, sessions: [
            .init(rkey: s2.rkey, endedAt: x1, seconds: 30), .init(rkey: s1.rkey, endedAt: x2, seconds: 60),
        ])
        #expect(store.timerConflicts == [conflict])

        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: [s1.rkey], keep: "gone") == OkResult(ok: false))
        #expect(rig.queued().isEmpty && store.timerConflicts == [conflict])
        #expect(store.resolveTimerConflict(trackerUri: "at://\(Self.me)/\(TrackerCollection.time.nsid)/nope", drop: [s1.rkey])
            == OkResult(ok: false))

        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: [s1.rkey, "3kmissing222"], keep: s2.rkey) == OkResult(ok: true))
        #expect(store.timerConflicts.isEmpty)
        #expect(store.entriesByTracker[reading.uri]?.map(\.rkey).sorted() == [s2.rkey, s3.rkey])
        #expect(rig.queued() == [OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: s1.rkey)])
        #expect(rig.outbox.op(forKey: rig.queued()[0])?.type == .delete)
    }

    /// `deleteTimeEntry`: the session goes, in its tracker's space when it
    /// is in one, and the double stops are worked out again.
    @Test func deleteTimeEntry() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let rig = try await Self.rig(snapshot: StoreSnapshot(trackers: [secret]))
        let store = rig.store
        store.addTimeEntry(secret, startedAt: "2026-10-18T08:00:00.000Z", endedAt: "2026-10-18T08:30:00.000Z")
        await rig.tick()
        let row = try #require(store.entriesByTracker[secret.uri]?.first)
        store.deleteTimeEntry(secret, entry: row)
        #expect(store.entriesByTracker[secret.uri] == [])
        let key = OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: row.rkey, space: Self.personal)
        #expect(rig.queued() == [key] && rig.outbox.op(forKey: key)?.type == .delete)
    }

    // MARK: What a load makes of the clock (02 §2.8)

    /// A clock started here while it is queued wins over a read that has
    /// none.
    @Test func aQueuedStartWinsOverTheRead() async throws {
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let rig = try await Self.rig(pds: [reading])
        rig.store.startClock(reading)
        await rig.store.load()
        #expect(rig.store.runningTimer == RunningClock(trackerUri: reading.uri, startedAt: Self.now))
        #expect(rig.outbox.op(forKey: Self.timerKey)?.type == .put)
    }

    /// Two clocks, this device's (a space tracker's) and the PDS's: the
    /// later start runs, and the earlier is committed where the later began.
    @Test func twoClocksTheLaterRuns() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let piano = Self.time("3ktimebbbb22", "Piano")
        let mine = RunningClock(trackerUri: secret.uri, startedAt: "2026-10-18T19:00:00.000Z", category: "Deep")

        // The PDS's started later: it runs; this device's is a session.
        let theirs = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:10:00.000Z")
        let timer = RepoRecord(uri: buildAtUri(did: Self.me, collection: Self.timerNS, rkey: "self"), rkey: "self", cid: "bafytimer",
                               collection: Self.timerNS, value: Self.timerRecord(theirs))
        let rig = try await Self.rig(pds: [piano, timer], snapshot: StoreSnapshot(trackers: [secret], runningTimer: mine))
        #expect(rig.store.runningTimer == theirs)
        let session = try #require(rig.store.entriesByTracker[secret.uri]?.first)
        #expect(session.value["startedAt"] == "2026-10-18T19:00:00.000Z" && session.value["endedAt"] == "2026-10-18T19:10:00.000Z")
        #expect(session.value["value"] == 600 && session.value["choice"] == "Deep")
        #expect(rig.queued() == [OutboxOp.key(did: Self.me, collection: Self.entryNS, rkey: "3ksession0001", space: Self.personal)])

        // The PDS's started earlier: this device's runs, the PDS's is a
        // session, and its singleton is deleted.
        let earlier = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T18:50:00.000Z")
        var old = timer
        old.value = Self.timerRecord(earlier)
        let other = try await Self.rig(pds: [piano, old], snapshot: StoreSnapshot(trackers: [secret], runningTimer: mine))
        #expect(other.store.runningTimer == mine)
        #expect(other.store.entriesByTracker[piano.uri]?.first?.value["endedAt"] == "2026-10-18T19:00:00.000Z")
        #expect(other.outbox.op(forKey: Self.timerKey)?.type == .delete)
    }

    /// A public singleton that names a space tracker (written before space
    /// clocks stayed on the device) moves to this device, and the public copy
    /// goes. A handoff under a second commits nothing.
    @Test func aLeakedSingletonMovesToTheDevice() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let leaked = RunningClock(trackerUri: secret.uri, startedAt: "2026-10-18T19:00:00.000Z")
        let timer = RepoRecord(uri: buildAtUri(did: Self.me, collection: Self.timerNS, rkey: "self"), rkey: "self",
                               collection: Self.timerNS, value: Self.timerRecord(leaked))
        let rig = try await Self.rig(pds: [timer], snapshot: StoreSnapshot(trackers: [secret]))
        #expect(rig.store.runningTimer == leaked && rig.store.isLocalClock())
        #expect(rig.queued() == [Self.timerKey] && rig.outbox.op(forKey: Self.timerKey)?.type == .delete)

        let piano = Self.time("3ktimebbbb22", "Piano")
        let close = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:00:00.999Z")
        var near = timer
        near.value = Self.timerRecord(close)
        let other = try await Self.rig(pds: [piano, near], snapshot: StoreSnapshot(trackers: [secret], runningTimer: leaked))
        #expect(other.store.runningTimer == close)
        #expect(other.store.entriesByTracker[secret.uri] == nil && other.queued().isEmpty, "999 ms: nothing to commit")
    }

    /// A handoff of exactly a second is committed (`>= 1000`).
    @Test func aHandoffOfASecondIsCommitted() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let piano = Self.time("3ktimebbbb22", "Piano")
        let mine = RunningClock(trackerUri: secret.uri, startedAt: "2026-10-18T19:00:00.000Z")
        let theirs = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:00:01.000Z")
        let timer = RepoRecord(uri: buildAtUri(did: Self.me, collection: Self.timerNS, rkey: "self"), rkey: "self",
                               collection: Self.timerNS, value: Self.timerRecord(theirs))
        let rig = try await Self.rig(pds: [piano, timer], snapshot: StoreSnapshot(trackers: [secret], runningTimer: mine))
        #expect(rig.store.runningTimer == theirs)
        #expect(rig.store.entriesByTracker[secret.uri]?.first?.value["value"] == 1)
    }

    /// The clock changed here while a load read (a clock on this device
    /// started, which writes nothing): the load keeps it, and settles nothing
    /// against the PDS's older clock it read.
    @Test func aClockChangedMidLoadIsKept() async throws {
        let secret = Self.time("3kspacetrk22", "Secret", space: Self.personal)
        let piano = Self.time("3ktimebbbb22", "Piano")
        let rig = try await Self.rig(pds: [piano], snapshot: StoreSnapshot(trackers: [secret]))
        let theirs = RunningClock(trackerUri: piano.uri, startedAt: "2026-10-18T19:00:00.000Z")
        rig.services.preview.seed([RepoRecord(uri: buildAtUri(did: Self.me, collection: Self.timerNS, rkey: "self"), rkey: "self",
                                              collection: Self.timerNS, value: Self.timerRecord(theirs))], did: Self.me)
        let hold = rig.services.preview.hold(.call(.loadEntriesByTracker))
        let load = Task { @MainActor in await rig.store.load() }
        await hold.reached()
        rig.store.startClock(secret)
        #expect(rig.queued().isEmpty, "a clock on this device writes nothing")
        hold.release()
        await load.value
        #expect(rig.store.runningTimer == RunningClock(trackerUri: secret.uri, startedAt: Self.now))
        #expect(rig.store.entriesByTracker[piano.uri] == nil && rig.queued().isEmpty, "no handoff, no delete")
    }

    // MARK: 02 §5.25, signed out (the clock and time rows)

    /// With no account every clock and time action refuses with its
    /// failure value, and nothing changes, is queued or is said.
    @Test func signedOutTheClockRefuses() async throws {
        let rig = try StoreRig(tids: Self.tids)
        let store = rig.store
        store.reset()
        let reading = Self.time("3ktimeaaaa22", "Reading")
        let entry = Self.session(reading, "3kentrys1aa2", start: "2026-10-20T08:00:00.000Z", end: "2026-10-20T08:30:00.000Z",
                                 seconds: 1800)
        let before = store.snapshot
        let (from, to) = ("2026-10-20T08:00:00.000Z", "2026-10-20T08:30:00.000Z")
        #expect(store.addTimeEntry(reading, startedAt: from, endedAt: to) == OkResult(ok: false))
        #expect(store.editTimeEntry(reading, entry: entry, endedAt: to) == OkResult(ok: false))
        store.deleteTimeEntry(reading, entry: entry)
        #expect(store.startClock(reading) == nil)
        #expect(store.restoreClock(RunningClock(trackerUri: reading.uri, startedAt: from)) == OkResult(ok: false))
        #expect(store.stopClock() == nil)
        store.cancelClock()
        store.setClockCategory("Deep")
        store.setClockNote("n")
        #expect(store.resolveTimerConflict(trackerUri: reading.uri, drop: [entry.rkey]) == OkResult(ok: false))
        #expect(store.settleLocalClock())
        #expect(store.snapshot == before && store.status == .idle && store.timerConflicts.isEmpty)
        #expect(rig.outbox.count(for: Self.me) == 0 && rig.log.appends == 0)
        #expect(rig.toasts.toasts.isEmpty && rig.timers.waiting == 0)
        await store.backgroundWork()
        #expect(rig.services.calls.isEmpty)
    }
}
