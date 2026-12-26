// The running clock on its way to the host (docs/ios/port/02-store.md §2.8,
// §4.4). There is one record, `…timer/self`, and every device writes it: a
// start or a stop sent late, from a phone that was offline, would replace or
// delete a clock started elsewhere in the meantime, and its time would be lost
// on every device without a word. So each write goes with the clocks this
// device knew of, and one it finds on the host that it never knew is dealt
// with as when a load finds two: the later start runs, and the earlier one
// ends where that began.

import Foundation

extension TrackerStore {
    /// Queues `…timer/self`: `record`, or its delete for nil. `known` is the
    /// clock that was here until now.
    func enqueueTimer(_ record: JSONObject?, knowing known: RunningClock?) {
        guard let did else { return }
        let collection = TrackerCollection.timer.nsid
        let queued = outbox.op(forKey: OutboxOp.key(did: did, collection: collection, rkey: "self"))
        let clocks = Set(queued?.knownClocks ?? []).union([queued?.record?["startedAt"]?.stringValue, known?.startedAt].compactMap(\.self)).sorted()
        enqueue([OutboxOp(id: ids.opId(), did: did, type: record == nil ? .delete : .put, collection: collection, rkey: "self",
                          record: record, ts: nowMs, base: [OutboxOp.clocks: .array(clocks.map(JSONValue.string))])])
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
            if let again = tryAgain(error) { throw again }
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
        if ClockResolution.same(runningTimer, ours) {
            timerEpoch += 1
            runningTimer = theirs
            persist()
        }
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
            if !isMissing, let again = tryAgain(error) { throw again }
            return nil
        }
    }

    /// The error of a read worth trying again, nil for one that never will be.
    /// A 404 that isn't the host's word (`isRecordMissing`) comes from in
    /// front of one that is away, so it says nothing.
    private func tryAgain(_ error: any Error) -> (any Error)? {
        if XRPCError(error).status == 404 { return URLError(.badServerResponse) }
        return retryable(error, online: isOnline) ? error : nil
    }

    /// Its session is there already when it was stopped since, or when this
    /// comes round again.
    func endUnlessLogged(_ running: RunningClock, on tracker: RepoRecord?, at end: String) {
        guard let tracker else { return }
        let isLogged = entries(for: tracker.uri).contains { $0.value["startedAt"]?.stringValue == running.startedAt }
        if !isLogged { commitClock(running, on: tracker, endedAt: end) }
    }
}

private extension OutboxOp {
    static let clocks = "clocks"

    var isTimer: Bool { space == nil && collection == TrackerCollection.timer.nsid }

    /// When each clock the device had dealt with began; nil for an op queued
    /// before they were noted.
    var knownClocks: [String]? { base?[Self.clocks]?.arrayValue?.compactMap(\.stringValue) }
}
