// The running clock on its way to the host (docs/ios/port/02-store.md §2.8,
// §4.4). There is one record, `…timer/self`, and every device writes it: a
// start or a stop sent late, from a phone that was offline, would replace or
// delete a clock started elsewhere in the meantime, and its time would be lost
// on every device without a word. So each write goes with the clocks this
// device knew of, and one it finds on the host that it never knew is dealt
// with as when a load finds two: the later start runs, and the earlier one
// ends where that began.
//
// A new category or note is a put of the whole clock, for the clock it was
// chosen for only: sent once another device has stopped that one, it would
// bring it back, and over the next one it would take its place.

import Foundation

/// What a pass has done about a clock's write before sending it.
enum ClockWrite {
    case toSend
    /// Over the version of that clock it was read as.
    case written
    /// The host's clock stands, or its lack of one: this isn't to be sent.
    case yielded
    /// It can't be told in this pass.
    case waits
}

extension TrackerStore {
    /// Queues `…timer/self`: `record`, or its delete for nil. `known` is the
    /// clock that was here until now; `isChange`, `record` is that one with
    /// another category or note.
    func enqueueTimer(_ record: JSONObject?, knowing known: RunningClock?, isChange: Bool = false) {
        guard let did else { return }
        let collection = TrackerCollection.timer.nsid
        let queued = outbox.op(forKey: OutboxOp.key(did: did, collection: collection, rkey: "self"))
        let clocks = Set(queued?.knownClocks ?? []).union([queued?.record?["startedAt"]?.stringValue, known?.startedAt].compactMap(\.self)).sorted()
        var base: JSONObject = [OutboxOp.clocks: .array(clocks.map(JSONValue.string))]
        // While its start is queued, the change goes as that start.
        let isStarting = queued.map { $0.type == .put && !$0.isClockChange && $0.record?["startedAt"] == record?["startedAt"] } ?? false
        if isChange, !isStarting { base[OutboxOp.change] = true }
        enqueue([OutboxOp(id: ids.opId(), did: did, type: record == nil ? .delete : .put, collection: collection, rkey: "self",
                          record: record, ts: nowMs, base: base)])
    }

    /// What becomes of a clock's write before it is sent; `.toSend` for any
    /// other op. A change made while its start was on its way is told by
    /// `clockSent`.
    func settleClock(_ op: OutboxOp, generation: Int) async throws -> ClockWrite {
        guard op.isTimer else { return .toSend }
        if op.type == .put, op.isClockChange || (clockSent != nil && op.record?["startedAt"]?.stringValue == clockSent) {
            return try await putClockChange(op, generation: generation)
        }
        return try await yieldsToAnotherClock(op) ? .yielded : .toSend
    }

    /// How many times one pass reads and writes a clock that keeps changing on
    /// the host between the read and the put.
    private static let clockTries = 5

    /// Writes a change over the clock it was chosen for. When the host has no
    /// such clock any more nothing is written, and this device lets the clock
    /// go, as a load that read that would. A read that fails throws, and
    /// nothing is written.
    private func putClockChange(_ op: OutboxOp, generation: Int) async throws -> ClockWrite {
        let ours = ClockResolution.clock(from: op.record)
        for _ in 0 ..< Self.clockTries {
            let held = try await services.loadSingleton(did: op.did, collection: .timer)
            guard generation == self.generation, mayWrite(op.did) else { return .waits }
            let theirs = ClockResolution.clock(from: held?.value)
            guard ClockResolution.same(theirs, ours) else {
                letGo(of: ours, for: theirs)
                return .yielded
            }
            do {
                let limit = try await services.putRecord(did: op.did, collection: op.collection, rkey: op.rkey, record: op.record ?? [:],
                                                         swap: held?.cid.flatMap { $0.isEmpty ? nil : .version($0) })
                if generation == self.generation { noteHostLimit(limit) }
                return .written
            } catch where generation == self.generation && isSwapRefused(error) {
                continue
            }
        }
        return .waits
    }

    /// Shows the clock the host has, nil for none, where `ours` still ran.
    private func letGo(of ours: RunningClock?, for theirs: RunningClock?) {
        guard ClockResolution.same(runningTimer, ours) else { return }
        timerEpoch += 1
        runningTimer = isLocalClock(theirs) ? nil : theirs
        persist()
    }

    /// Settles a clock on the host this device never knew of. A read worth
    /// trying again throws, and leaves the op queued; one that fails for good
    /// lets it go as it is.
    ///
    /// - Returns: whether that clock runs on, so that `op` isn't to be sent.
    func yieldsToAnotherClock(_ op: OutboxOp) async throws -> Bool {
        guard op.isTimer, let known = op.knownClocks else { return false }
        let generation = generation
        let host: JSONObject?
        do {
            host = try await services.loadSingleton(did: op.did, collection: .timer)?.value
        } catch {
            if retryable(error, online: isOnline) { throw error }
            return false
        }
        let ours = op.type == .put ? ClockResolution.clock(from: op.record) : nil
        guard generation == self.generation, let theirs = ClockResolution.clock(from: host), !isLocalClock(theirs),
              theirs.startedAt != ours?.startedAt, !known.contains(theirs.startedAt) else { return false }
        // A stop is of the clock that ran here, not of theirs.
        guard let ours else { return true }
        guard let from = JSDate.parseMs(theirs.startedAt, cal: clock.cal),
              let to = JSDate.parseMs(ours.startedAt, cal: clock.cal) else { return false }
        let ended = from < to ? theirs : ours
        let tracker = try await clockTracker(ended)
        guard generation == self.generation else { return false }
        endUnlessLogged(ended, on: tracker, at: from < to ? ours.startedAt : theirs.startedAt)
        if from < to { return false }
        letGo(of: ours, for: theirs)
        return true
    }

    /// The tracker a clock runs on. One this device hasn't read (made on
    /// another since its last load) is read off the host, so that the clock's
    /// time isn't lost with it. nil when it's gone, or not a public one of
    /// this account's. Throws when that can't be told yet.
    func clockTracker(_ running: RunningClock) async throws -> RepoRecord? {
        if let held = currentTracker(running.trackerUri) { return held }
        guard let did, let rkey = running.trackerUri.split(separator: "/").last.map(String.init),
              running.trackerUri == buildAtUri(did: did, collection: TrackerCollection.time.nsid, rkey: rkey) else { return nil }
        do {
            return try await services.getRecord(did: did, collection: TrackerCollection.time.nsid, rkey: rkey)
        } catch {
            let isMissing = await isRecordMissing(error, rkey: rkey) {
                ListRecordsOutput(records: try await services.loadTrackers(did: did, substrate: .time).map { ListedRecord(uri: $0.uri, value: $0.value) })
            }
            if !isMissing, retryable(error, online: isOnline) { throw error }
            return nil
        }
    }

    /// Its session is there already when it was stopped since, or when this
    /// comes round again.
    func endUnlessLogged(_ running: RunningClock, on tracker: RepoRecord?, at end: String) {
        guard let tracker, !isLogged(running, among: entries(for: tracker.uri)) else { return }
        commitClock(running, on: tracker, endedAt: end)
    }

    /// Whether a clock's session is among its tracker's `rows`.
    func isLogged(_ running: RunningClock, among rows: [RepoRecord]?) -> Bool {
        rows?.contains { $0.value["startedAt"]?.stringValue == running.startedAt } ?? false
    }
}

extension OutboxOp {
    fileprivate static let clocks = "clocks"
    fileprivate static let change = "change"

    var isTimer: Bool { space == nil && collection == TrackerCollection.timer.nsid }

    /// A new category or note for a clock that ran already, not its start.
    fileprivate var isClockChange: Bool { base?[Self.change]?.boolValue == true }

    /// When each clock the device had dealt with began; nil for an op queued
    /// before they were noted.
    fileprivate var knownClocks: [String]? { base?[Self.clocks]?.arrayValue?.compactMap(\.stringValue) }
}
