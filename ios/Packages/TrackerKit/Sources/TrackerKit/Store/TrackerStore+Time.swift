// Time sessions (docs/ios/port/02-store.md §2.12; `src/state/trackerStore.js
// #addTimeEntry`): a session is an entry like any other, many a day, whose
// value is its length in whole seconds.

import Foundation

public extension TrackerStore {
    /// Logs a session: one a clock timed, or one added by hand. It belongs
    /// whole to the local day it started on.
    @discardableResult
    func addTimeEntry(_ tracker: RepoRecord, startedAt: String, endedAt: String, category: String? = nil,
                      note: String? = nil, durationSeconds: Double? = nil) -> OkResult {
        guard let did, tracker.substrate == .time else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        guard let start = JSDate.parseMs(startedAt, cal: clock.cal), let end = JSDate.parseMs(endedAt, cal: clock.cal),
              let from = ISOTime.string(ms: start), let to = ISOTime.string(ms: end) else { return OkResult(ok: false) }
        let given = durationSeconds.flatMap { $0.isFinite ? $0 : nil }
        let seconds = max(0, jsRound(given ?? (end - start) / 1000))
        let rkey = ids.tid()
        let entry = TrackerCollection.entry
        let visibility = tracker.value["visibility"]
        var value: JSONObject = [
            "$type": .string(entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.time.rawValue),
            "date": .string(clock.cal.dayKey(JSEpoch.date(ms: Int(start)))),
            "value": .int(Int(min(seconds, 9_007_199_254_740_991))),
            "startedAt": .string(from),
            "endedAt": .string(to),
            "visibility": jsTruthy(visibility) ? visibility ?? .null : .string("unlisted"),
            "createdAt": .string(nowIso),
        ]
        let choice = JSText.trim(category ?? "")
        if !choice.isEmpty { value["choice"] = .string(choice) }
        let words = JSText.trim(note ?? "")
        if !words.isEmpty { value["note"] = .string(words) }
        let row = record(entry, rkey, value, space: tracker.spaceURI, author: did)
        entriesByTracker[tracker.uri] = (entries(for: tracker.uri) + [row]).inEntryOrder()
        persist()
        enqueuePut(entry, rkey, value)
        return OkResult(ok: true, rkey: rkey)
    }
}
