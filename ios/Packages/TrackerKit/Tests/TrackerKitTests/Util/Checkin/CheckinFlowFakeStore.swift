// The store, this device and the router as `CheckinFlowEngineTests` give them
// to the engine: 02 §3's actions over plain arrays, at once, each call kept in
// `calls` as the web's own store would have been called (the uri of a tracker,
// the rkey of an entry, nil as null).

import Foundation
@testable import TrackerKit

@MainActor final class CheckinFlowFakeStore: CheckinFlowEffects {
    var engine: CheckinFlowEngine
    var flow: CheckinFlow
    var now: Date

    var status = LoadStatus.ready
    var settledAt: Date?
    var checkinsKnown = true
    var online = true
    var waited = false
    var checkins: CheckinsValue?
    var records: [OccurrenceRecord] = []
    var trackers: [TrackerRef] = []
    var health: [String: HealthDeviceEntry] = [:]
    var entriesByTracker: [String: [EntryRef]] = [:]
    var running: RunningClock?
    var partSpace = true
    var device: [String: CheckinDevice] = [:]
    var later: [String: [String]] = [:]
    var letGo: Set<String> = []

    /// Every call of the last `send`, or since `calls` was emptied.
    var calls: [JSONValue] = []
    /// The calls to refuse, by their place among those the store may refuse.
    var refuse: Set<Int> = []
    var asked = 0
    /// Where the engine went: the summary, with the occurrence and what it
    /// carries.
    var done: (rkey: String?, last: CarriedUndo?)?
    private var made = 0
    /// Another app's records of a day this one has written over since.
    private var behind: [String: [EntryRef]] = [:]

    static let did = "did:plc:me"
    static func entryUri(_ rkey: String) -> String { "at://\(did)/app.ethogram.entry/\(rkey)" }

    init(_ id: String = "evening", flow: CheckinFlow, now: Date) {
        engine = CheckinFlowEngine(checkin: id)
        self.flow = flow
        self.now = now
        settledAt = now
    }

    func reading() -> CheckinFlowEngine.Reading {
        let later = later
        return CheckinFlowEngine.Reading(
            flow: flow, now: now, status: status, settledAt: settledAt, checkinsKnown: checkinsKnown, online: online, waited: waited,
            checkins: checkins, records: records, trackers: trackers, health: health, entriesByTracker: entriesByTracker, running: running,
            partsWritable: partSpace, device: device[engine.checkinId], laterFor: { later["\($0)|\($1)"] ?? [] }, letGo: letGo)
    }

    /// The screen opens, or opens again from the summary.
    func open(_ start: CheckinStart = CheckinStart()) {
        engine = CheckinFlowEngine(checkin: engine.checkinId, start: start)
        done = nil
        waited = false
        send(.update)
    }

    // MARK: The records

    func tracker(_ uri: String) -> TrackerRef? { trackers.first { $0.uri == uri } }
    func entries(_ uri: String) -> [EntryRef] { entriesByTracker[uri] ?? [] }
    func record(_ rkey: String) -> OccurrenceRecord? { records.first { $0.rkey == rkey } }

    func putEntry(_ uri: String, _ e: EntryRef) {
        if let i = entries(uri).firstIndex(where: { $0.rkey == e.rkey }) {
            entriesByTracker[uri]![i] = e
        } else {
            entriesByTracker[uri, default: []].append(e)
        }
    }

    func dropEntry(_ uri: String, _ rkey: String) { entriesByTracker[uri]?.removeAll { $0.rkey == rkey } }

    func putRecord(_ rkey: String, _ value: JSONObject) {
        let record = OccurrenceRecord(uri: "at://\(Self.did)/app.ethogram.checkin/\(rkey)", rkey: rkey, value: value)
        if let i = records.firstIndex(where: { $0.rkey == rkey }) { records[i] = record } else { records.append(record) }
    }

    private var stamp: JSONValue { .string(ISOTime.string(now)) }
    private func refused() -> Bool {
        defer { asked += 1 }
        return refuse.contains(asked)
    }

    private static let no = OkResult(ok: false)

    private func fresh(_ t: TrackerRef, _ value: KeyValuePairs<String, JSONValue?>) -> OkResult {
        made += 1
        let rkey = "m\(made)"
        var record: JSONObject = ["tracker": .string(t.uri), "createdAt": stamp]
        for (key, v) in value { if let v { record[key] = v } }
        putEntry(t.uri, EntryRef(uri: Self.entryUri(rkey), rkey: rkey, collection: "app.ethogram.entry", value: record))
        return OkResult(ok: true, rkey: rkey)
    }

    /// nil leaves a field, `""` takes it out.
    private func edited(_ t: TrackerRef, _ rkey: String, _ patch: KeyValuePairs<String, JSONValue?>) -> OkResult {
        guard var entry = entries(t.uri).first(where: { $0.rkey == rkey }) else { return Self.no }
        for (key, v) in patch { if let v { entry.value[key] = v == "" ? nil : v } }
        putEntry(t.uri, entry)
        return OkResult(ok: true, rkey: rkey)
    }

    /// The rkey this app keeps a number's day under.
    private static func dayRkey(_ t: TrackerRef, _ date: String) -> String { "d-\(t.rkey)-\(date)" }

    private func number(_ t: TrackerRef, _ date: String, _ value: Int, _ note: String?) -> OkResult {
        let rkey = Self.dayRkey(t, date), day = entries(t.uri).filter { $0.value["date"] == .string(date) }
        if var entry = day.first {
            // Another app's record of the day goes behind this one (D-59).
            for other in day where other.rkey != rkey {
                dropEntry(t.uri, other.rkey)
                behind["\(t.uri)|\(date)", default: []].append(other)
            }
            entry.rkey = rkey
            entry.uri = Self.entryUri(rkey)
            putEntry(t.uri, entry)
            return edited(t, rkey, ["value": .int(value), "note": note.map(JSONValue.string)])
        }
        var record: JSONObject = ["tracker": .string(t.uri), "date": .string(date), "value": .int(value), "createdAt": stamp]
        if let note, !note.isEmpty { record["note"] = .string(note) }
        putEntry(t.uri, EntryRef(uri: Self.entryUri(rkey), rkey: rkey, collection: "app.ethogram.entry", value: record))
        return OkResult(ok: true, rkey: rkey)
    }

    private func session(_ t: TrackerRef, _ from: String, _ to: String, _ category: String?, _ note: String?) -> OkResult {
        let began = JSDate.parse(from, cal: flow.model.cal)!, ended = JSDate.parse(to, cal: flow.model.cal)!
        return fresh(t, ["date": .string(flow.model.dayKey(began)), "value": .int(Int(jsRound(ended.timeIntervalSince(began)))),
                         "startedAt": .string(from), "endedAt": .string(to), "choice": Self.text(category), "note": Self.text(note)])
    }

    /// Stops the clock as another device would.
    @discardableResult func endClock() -> OkResult? {
        guard let run = running else { return nil }
        let t = tracker(run.trackerUri)
        if t?.value["archivedAt"] != nil { return nil }
        let result = t.map { session($0, run.startedAt, ISOTime.string(now), run.category, run.note) }
        running = nil
        return result
    }

    private static func text(_ s: String?) -> JSONValue? { s.flatMap { $0.isEmpty ? nil : .string($0) } }
    private func log(_ name: String, _ args: JSONValue?...) { calls.append(.array([.string(name)] + args.map { $0 ?? .null })) }

    // MARK: The occurrence

    private func change(_ rkey: String, _ edit: (inout JSONObject) -> Void) -> OkResult {
        guard var value = record(rkey)?.value else { return Self.no }
        edit(&value)
        putRecord(rkey, value)
        return OkResult(ok: true)
    }

    private static func list(_ v: JSONObject, _ key: String) -> [String] { v[key]?.arrayValue?.compactMap(\.stringValue) ?? [] }
    private static func set(_ v: inout JSONObject, _ key: String, _ list: [String], keepEmpty: Bool = true) {
        v[key] = list.isEmpty && !keepEmpty ? nil : .array(list.map(JSONValue.string))
    }

    /// The occurrence's entries without this tracker's.
    private func without(_ v: inout JSONObject, _ uri: String) {
        let mine = Set(entries(uri).map { Self.entryUri($0.rkey) })
        Self.set(&v, "entries", Self.list(v, "entries").filter { !mine.contains($0) }, keepEmpty: false)
    }

    private func off(_ v: inout JSONObject, _ key: String, _ uri: String) { Self.set(&v, key, Self.list(v, key).filter { $0 != uri }) }
    private func on(_ v: inout JSONObject, _ key: String, _ uri: String) {
        if !Self.list(v, key).contains(uri) { Self.set(&v, key, Self.list(v, key) + [uri]) }
    }

    /// An answer or a no leaves Later on this device.
    private func noLonger(_ rkey: String, _ uri: String) {
        guard let v = record(rkey)?.value, let id = v["checkin"]?.stringValue, let date = v["date"]?.stringValue else { return }
        later["\(id)|\(date)"]?.removeAll { $0 == uri }
    }

    // MARK: What the engine asks for

    func perform(_ effect: CheckinFlowEngine.Effect) -> OkResult? {
        let ok = OkResult(ok: true)
        func s(_ v: String?) -> JSONValue? { v.map(JSONValue.string) }
        switch effect {
        case let .startOccurrence(id, date, n):
            log("startOccurrence", s(id), s(date), .int(n))
            if refused() { return nil }
            let rkey = "\(id)-\(date)-\(n)"
            if record(rkey) == nil {
                putRecord(rkey, ["checkin": .string(id), "date": .string(date), "n": .int(n), "answered": [], "skipped": [],
                                 "startedAt": stamp, "createdAt": stamp])
            }
            return OkResult(ok: true, rkey: rkey)
        case let .answerOccurrence(rkey, uri, entry):
            log("answerOccurrence", s(rkey), s(uri), s(entry))
            let result = change(rkey) { v in
                on(&v, "answered", uri)
                off(&v, "skipped", uri)
                if let entry { on(&v, "entries", Self.entryUri(entry)) }
            }
            noLonger(rkey, uri)
            return result
        case let .skipOccurrence(rkey, uri):
            log("skipOccurrence", s(rkey), s(uri))
            let result = change(rkey) { v in
                off(&v, "answered", uri)
                on(&v, "skipped", uri)
                without(&v, uri)
            }
            noLonger(rkey, uri)
            return result
        case let .unanswerOccurrence(rkey, uri, reopen):
            log("unanswerOccurrence", s(rkey), s(uri), .bool(reopen))
            return change(rkey) { v in
                off(&v, "answered", uri)
                off(&v, "skipped", uri)
                without(&v, uri)
                if reopen { v["finishedAt"] = nil }
            }
        case let .finishOccurrence(rkey):
            log("finishOccurrence", s(rkey))
            return change(rkey) { v in if v["finishedAt"] == nil { v["finishedAt"] = stamp } }

        case let .logNumber(t, value, date, note):
            log("logNumber", s(t.uri), .int(value), s(date), s(note))
            return refused() ? Self.no : number(t, date, value, note)
        case let .editDay(t, date, value, note):
            log("editDay", s(t.uri), s(date), .int(value), s(note))
            return refused() ? Self.no : number(t, date, value, note)
        case let .clearDay(t, date, own):
            log("clearDay", s(t.uri), s(date), own ? .bool(true) : nil)
            if refused() { return ok }
            let day = entries(t.uri).filter { $0.value["date"] == .string(date) } + (behind.removeValue(forKey: "\(t.uri)|\(date)") ?? [])
            let gone = day.filter { !own || $0.rkey == Self.dayRkey(t, date) }
            for entry in day { dropEntry(t.uri, entry.rkey) }
            for entry in day where !gone.contains(entry) { putEntry(t.uri, entry) }
            return OkResult(ok: true, removed: gone)
        case let .restoreEntry(t, e):
            log("restoreEntry", s(t.uri), s(e.rkey), .object(e.value))
            if !refused() { putEntry(t.uri, e) }
            return ok
        case let .addListEntry(t, text, choice, date):
            log("addListEntry", s(t.uri), s(text), s(choice), s(date))
            if refused() || (Self.text(text) == nil && Self.text(choice) == nil) { return Self.no }
            return fresh(t, ["date": .string(date), "value": 1, "note": Self.text(text), "choice": Self.text(choice)])
        case let .editListEntry(t, e, text, choice):
            log("editListEntry", s(t.uri), s(e.rkey), s(text), s(choice))
            return refused() ? Self.no : edited(t, e.rkey, ["note": s(text), "choice": s(choice)])
        case let .deleteListEntry(t, e), let .deleteRow(t, e), let .deleteTimeEntry(t, e):
            let name = switch effect {
            case .deleteListEntry: "deleteListEntry"
            case .deleteRow: "deleteRow"
            default: "deleteTimeEntry"
            }
            log(name, s(t.uri), s(e.rkey))
            if !refused() { dropEntry(t.uri, e.rkey) }
            return ok
        case let .addRow(t, fields, date, note):
            log("addRow", s(t.uri), .array(fields.map(JSONValue.object)), s(date), s(note))
            return refused() ? Self.no
                : fresh(t, ["date": .string(date), "fields": .array(fields.map(JSONValue.object)), "note": Self.text(note)])
        case let .editRow(t, e, fields, note):
            let fields = fields.map { JSONValue.array($0.map(JSONValue.object)) }
            log("editRow", s(t.uri), s(e.rkey), fields, s(note))
            return refused() ? Self.no : edited(t, e.rkey, ["fields": fields, "note": s(note)])
        case let .addTimeEntry(t, from, to, seconds, category, note):
            log("addTimeEntry", s(t.uri), s(from), s(to), .int(Int(seconds)), s(category), s(note))
            return refused() ? Self.no : session(t, from, to, category, note)
        case let .editTimeEntry(t, e, ended, category, note):
            log("editTimeEntry", s(t.uri), s(e.rkey), s(ended), s(category), s(note))
            if refused() { return Self.no }
            let cal = flow.model.cal
            let seconds = JSDate.parse(e.value["startedAt"]?.stringValue, cal: cal).flatMap { from in
                JSDate.parse(ended, cal: cal).map { JSONValue.int(Int(jsRound($0.timeIntervalSince(from)))) }
            }
            return edited(t, e.rkey, ["endedAt": s(ended), "value": seconds, "choice": s(category), "note": s(note)])
        case let .startClock(t, category, note):
            log("startClock", s(t.uri), s(category), s(note))
            if refused() { return nil }
            let prior = endClock()
            if running == nil { running = RunningClock(trackerUri: t.uri, startedAt: ISOTime.string(now), category: category, note: note) }
            return prior
        case .stopClock:
            log("stopClock")
            return refused() ? Self.no : endClock()
        case .cancelClock:
            log("cancelClock")
            running = nil
            return ok
        case let .restoreClock(clock):
            log("restoreClock", s(clock.trackerUri), s(clock.startedAt), s(clock.category), s(clock.note))
            if running != nil { return Self.no }
            running = clock
            return ok
        case let .setClockNote(note):
            log("setClockNote", s(note))
            running?.note = note
            return ok
        case let .toggleMilestone(t, id):
            log("toggleMilestone", s(t.uri), s(id))
            if refused() { return Self.no }
            guard let i = trackers.firstIndex(where: { $0.uri == t.uri }) else { return ok }
            trackers[i].value["milestones"] = trackers[i].value["milestones"]?.arrayValue.map { steps in
                .array(steps.map { step in
                    guard var o = step.objectValue, o["id"] == .string(id) else { return step }
                    o["done"] = .bool(o["done"] != .bool(true))
                    return .object(o)
                })
            }
            return ok

        case let .setLater(id, date, uri, on):
            log("setLater", s(id), s(date), s(uri), .bool(on))
            let key = "\(id)|\(date)"
            var list = later[key] ?? []
            if !on { list.removeAll { $0 == uri } } else if !list.contains(uri) { list.append(uri) }
            later[key] = list
            return ok
        case .refresh:
            log("refresh")
            return ok
        case let .showSummary(rkey):
            log("summary", s(rkey))
            done = (rkey, nil)
            return ok
        case let .done(rkey, last):
            log("done", s(rkey), last.map { .string("\($0.text)\($0.reopen ? " (reopens)" : "")") })
            done = (rkey, last)
            return ok
        }
    }
}
