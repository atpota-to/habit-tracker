// The check-ins' setup (docs/ios/port/02-store.md §1.14, §2.18, §3.4, vectors
// §5.9; `src/state/trackerStore.js` "check-ins"): each check-in's name, the
// trackers it asks for in order, the shape of its schedule, and the pauses.
//
// One public record holds every check-in, and each change writes it whole. So
// a change waits until the record is known: one made over a setup that was
// never read would replace every check-in the account has. Times, random
// windows, reminders and Later stay on this device (`CheckinDeviceStore`),
// and a tracker in a space is never named here.

import Foundation

public extension TrackerStore {
    /// Merges `patch` into the whole setup: `checkins`, `pausedUntil`,
    /// `pauses`. The actions below are the usual way in.
    func saveCheckins(_ patch: RecordPatch) async {
        guard await canWrite(.checkins) else { return }
        putCheckins(patch)
    }

    /// Adds a check-in, last.
    ///
    /// - Parameter id: what its records would be named by, in place of a TID.
    ///   One that is taken, or that an old occurrence names, gets a number.
    /// - Returns: the check-in as it is kept; nil without a name, past 32, or
    ///   when the setup can't be read.
    @discardableResult
    func createCheckin(id: String? = nil, name: String, trackers: [String] = [], schedule: CheckinSchedule? = nil,
                       paused: Bool = false) async -> CheckinDef? {
        let name = CheckinSetupNormalize.clampedName(.string(name))
        guard !noAccount, !name.isEmpty, await canWrite(.checkins) else { return nil }
        let list = checkinList
        guard list.count < StoreLimits.checkins else {
            toasts.push(StoreRefusal.checkinCap.message)
            return nil
        }
        refuseSpaceTrackers(trackers)
        let used = Set(list.compactMap(\.id)).union(checkinRecords.compactMap { $0.value["checkin"]?.stringValue })
        let now = nowIso
        var raw: JSONObject = [
            "id": .string(CheckinSetupNormalize.newID(id, used: used, tid: ids.tid)), "name": .string(name),
            "trackers": .array(trackers.map(JSONValue.string)), "schedule": schedule.map { .object($0.raw) } ?? .null,
        ]
        if paused {
            raw["paused"] = true
            raw["pauses"] = [["start": .string(now)]]
        }
        guard let checkin = CheckinSetupNormalize.checkin(.object(raw), now: now, cal: clock.cal) else { return nil }
        putCheckins(list + [checkin])
        return checkin
    }

    /// Changes one check-in: `name`, `trackers` (in the order they are asked),
    /// `schedule` (whole), `paused`. Its id never changes, and one of the first
    /// three cleared stays as it was.
    ///
    /// Pausing begins a stretch in its `pauses` and resuming ends it, so the
    /// paused days stay out of its streak afterwards too.
    ///
    /// - Returns: the check-in as it is kept; nil when it isn't there.
    @discardableResult
    func updateCheckin(_ id: String, _ patch: RecordPatch) async -> CheckinDef? {
        guard await canWrite(.checkins) else { return nil }
        let list = checkinList
        guard let held = list.first(where: { $0.id == id })?.raw else { return nil }
        let now = nowIso
        var raw = patch.applied(to: held)
        raw["id"] = held["id"]
        if jsTruthy(patch.values["paused"]), !jsTruthy(held["paused"]) {
            let pauses = patch.values["pauses"] ?? held["pauses"]
            raw["pauses"] = .array(CheckinSetupNormalize.cleanPauses(pauses, cal: clock.cal).map { .object($0.raw) }
                + [["start": .string(now)]])
        }
        if CheckinSetupNormalize.clampedName(raw["name"]).isEmpty { raw["name"] = held["name"] }
        for key in ["trackers", "schedule"] where !jsTruthy(raw[key]) { raw[key] = held[key] }
        refuseSpaceTrackers((patch.values["trackers"]?.arrayValue ?? []).compactMap(\.stringValue))
        let next = CheckinSetupNormalize.checkin(.object(raw), now: now, cal: clock.cal)
        putCheckins(list.compactMap { $0.id == id ? next : $0 })
        return next
    }

    /// Its occurrences stay, as history. This device forgets its times, its
    /// reminder and what was put off.
    func deleteCheckin(_ id: String) async {
        guard await canWrite(.checkins) else { return }
        let list = checkinList
        guard list.contains(where: { $0.id == id }) else { return }
        device.forgetCheckin(id)
        putCheckins(list.filter { $0.id != id })
    }

    /// The order they are listed in. One `orderedIds` leaves out goes after,
    /// so an old list never loses one.
    func reorderCheckins(_ orderedIds: [String]) async {
        guard await canWrite(.checkins) else { return }
        putCheckins(CheckinSetupNormalize.reorder(checkinList, by: orderedIds) { $0.id ?? "" })
    }

    /// The order a check-in asks its trackers in, the same way.
    @discardableResult
    func reorderCheckinTrackers(_ id: String, orderedUris: [String]) async -> CheckinDef? {
        guard await canWrite(.checkins), let held = checkin(byId: id) else { return nil }
        return await setTrackers(id, CheckinSetupNormalize.reorder(held.trackers ?? [], by: orderedUris) { $0 })
    }

    /// Moves one tracker to a place, past either end meaning that end: the ones
    /// between shift by one.
    @discardableResult
    func moveCheckinTracker(_ id: String, trackerUri: String, to index: Int) async -> CheckinDef? {
        guard await canWrite(.checkins), let held = checkin(byId: id) else { return nil }
        var list = held.trackers ?? []
        guard let from = list.firstIndex(of: trackerUri) else { return nil }
        let to = max(0, min(list.count - 1, index))
        if to == from { return held }
        list.insert(list.remove(at: from), at: to)
        return await setTrackers(id, list)
    }

    /// Asks about a tracker, last, or stops asking.
    @discardableResult
    func toggleCheckinTracker(_ id: String, trackerUri: String) async -> CheckinDef? {
        guard await canWrite(.checkins), let held = checkin(byId: id), !trackerUri.isEmpty,
              !refuseSpaceTrackers([trackerUri]) else { return nil }
        let list = held.trackers ?? []
        return await setTrackers(id, list.contains(trackerUri) ? list.filter { $0 != trackerUri } : list + [trackerUri])
    }

    /// Not due while paused, and not counted against its streak.
    @discardableResult
    func setCheckinPaused(_ id: String, _ paused: Bool) async -> CheckinDef? {
        await updateCheckin(id, ["paused": .set(.bool(paused))])
    }

    /// "Pause check-ins": none is due before `until`. The stretch is kept, so
    /// the paused days stay out of every streak once it is over; pausing again
    /// meanwhile moves its end.
    @discardableResult
    func pauseCheckins(until: Date) async -> OkResult {
        guard JSEpoch.ms(until) > nowMs, await canWrite(.checkins) else { return OkResult(ok: false) }
        let now = nowIso, end = JSONValue.string(ISOTime.string(until))
        var pauses = pausesHeld()
        if let last = pauses.last, isRunning(last) {
            pauses[pauses.count - 1].raw["end"] = end
        } else {
            pauses.append(PauseStretch(raw: ["start": .string(now), "end": end]))
        }
        putCheckins(["pausedUntil": .set(end), "pauses": .set(.array(pauses.map { .object($0.raw) }))])
        return OkResult(ok: true)
    }

    /// Resumes early: the stretch ends now.
    func resumeCheckins() async {
        guard await canWrite(.checkins) else { return }
        let pauses = CheckinSetupNormalize.endPauses(pausesHeld(), at: nowIso, cal: clock.cal)
        putCheckins(["pausedUntil": .remove, "pauses": .set(.array(pauses.map { .object($0.raw) }))])
    }
}

extension TrackerStore {
    /// Every write of the setup: `patch` over what it has, every check-in in
    /// the lexicon's shape and each id once, saved and queued. A run of edits
    /// is one write in the queue.
    ///
    /// It does nothing while the setup isn't known: ask `canWrite` first.
    func putCheckins(_ patch: RecordPatch) {
        guard !noAccount, isKnown(.checkins) else { return }
        let now = nowIso, cal = clock.cal
        let given = patch.values["checkins"]?.arrayValue ?? checkinList.map { .object($0.raw) }
        var list: [CheckinDef] = []
        for item in given {
            guard let checkin = CheckinSetupNormalize.checkin(item, now: now, cal: cal),
                  !list.contains(where: { JSText.utf8Equal($0.id ?? "", checkin.id ?? "") }) else { continue }
            list.append(checkin)
        }
        var patch = patch
        patch["checkins"] = .set(.array(list.prefix(StoreLimits.checkins).map { .object($0.raw) }))
        let pauses = CheckinSetupNormalize.cleanPauses(patch.applied(to: checkins?.value ?? [:])["pauses"], cal: cal)
        patch["pauses"] = pauses.isEmpty ? .remove : .set(.array(pauses.map { .object($0.raw) }))
        mergeSingleton(.checkins, patch)
    }

    /// The same, for a new list of them.
    func putCheckins(_ list: [CheckinDef]) {
        putCheckins(["checkins": .set(.array(list.map { .object($0.raw) }))])
    }

    private func setTrackers(_ id: String, _ uris: [String]) async -> CheckinDef? {
        await updateCheckin(id, ["trackers": .set(.array(uris.map(JSONValue.string)))])
    }

    /// `refuseSpaceTrackers`: says so when one of them is in a space.
    @discardableResult
    private func refuseSpaceTrackers(_ uris: [String]) -> Bool {
        guard uris.contains(where: { SpaceURI.spaceOf($0) != nil }) else { return false }
        toasts.push(StoreRefusal.checkinSpaceTracker.message, .error)
        return true
    }

    private func pausesHeld() -> [PauseStretch] {
        CheckinSetupNormalize.cleanPauses(checkins?.value["pauses"], cal: clock.cal)
    }

    /// Has it begun, and not ended?
    private func isRunning(_ pause: PauseStretch) -> Bool {
        func ms(_ time: String?) -> Double? { time.flatMap { JSDate.parseMs($0, cal: clock.cal) } }
        guard let start = ms(pause.start), start <= Double(nowMs) else { return false }
        return ms(pause.end).map { $0 > Double(nowMs) } ?? true
    }
}
