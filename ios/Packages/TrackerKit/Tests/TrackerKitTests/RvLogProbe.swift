import Foundation
import Testing
@testable import TrackerKit

@MainActor struct RvLogProbe {
    static let ny = TimeZone(identifier: "America/New_York")!
    static func out(_ line: String) {
        let url = URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/probe-writes.jsonl")
        if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(Data((line + "\n").utf8)); try? h.close() }
        else { try? Data((line + "\n").utf8).write(to: url) }
    }

    func reading(_ run: PreviewRun) -> LogSheetState.Reading {
        let s = run.store
        return .init(context: ProjectContext(trackers: s.trackers, entriesByTracker: s.typedEntriesByTracker, partsState: s.partsState), load: s.loadFacts, checkinsKnown: s.checkinsKnown, online: true, writable: s.privatePartSpace != nil, health: [:],
                     now: run.world.clock.now(), cal: run.world.clock.cal, locale: Locale(identifier: "en_GB"), viewer: s.unitsViewer)
    }

    @discardableResult
    func perform(_ store: TrackerStore, _ tracker: TrackerRef, _ write: LogSheetState.Write) -> Bool {
        switch write {
        case .number(let write):
            switch write.call {
            case .logNumber: store.logNumber(tracker, value: write.value, op: write.op == .add ? .add : .set, date: write.optsDate, note: write.note ?? nil).ok
            case .editDay: store.editDay(tracker, date: write.date ?? "", value: write.value, note: write.note).ok
            }
        case .addEntry(let text, let title, let choice, let date): store.addListEntry(tracker, text: text, title: title, choice: choice, date: date, images: nil).ok
        case .addRow(let fields, let date, let note): store.addRow(tracker, fields: fields, date: date, note: note, images: nil).ok
        case .addSession(let times, let category, let note):
            store.addTimeEntry(tracker, startedAt: times.startedAt, endedAt: times.endedAt, category: category, note: note, durationSeconds: Double(times.durationSeconds)).ok
        case .addMatch(let rounds, let opponent, let result, let date): store.logGameSession(tracker, rounds: rounds, opponent: opponent, result: result, date: date).ok
        default: false
        }
    }

    @Test func writes() async throws {
        typealias Edit = (inout LogSheetState) -> Void
        let cases: [(String, String, PreviewArguments, Edit)] = [
            ("run", "Run", .init(), { $0.note = "Along the canal" }), ("water", "Water", .init(), { _ in }),
            ("mood", "Mood", .init(), { $0.rating = 4 }), ("meditate", "Meditate", .init(), { $0.yes = false }),
            ("strength", "Strength", .init(), { $0.repeatLast() }), ("reading", "Reading", .init(), { $0.note = "Along the canal" }),
            ("garden", "Garden log", .init(), { $0.text = "First frost" }),
            ("running", "Running", .init("workouts"), { $0.draft["distance"] = .text("10.2"); $0.draft["moving"] = .text("52:10") }),
            ("ride", "Ride", .init("private-fields", spaces: .on), { $0.repeatLast() }),
            ("rideoff", "Ride", .init("private-fields", spaces: .off), { $0.repeatLast() }),
            ("game", "Game night", .init("depth"), { $0.match.result = .win }),
        ]
        for (name, title, arguments, edit) in cases {
            for day in ["today", "yesterday", "older"] {
                let run = try PreviewRun(arguments, timeZone: Self.ny)
                try await run.open()
                let store = run.store
                guard let tracker = store.trackers.first(where: { $0.tracker.name == title }) else { Self.out("\(name)-\(day) NO TRACKER"); continue }
                var state = LogSheetState(.init(tracker: tracker.uri), reading(run))
                switch day {
                case "yesterday": state.choose(.yesterday)
                case "older": state.choose(.pick); state.choose(date: "2026-10-10")
                default: break
                }
                edit(&state)
                let before = Dictionary(uniqueKeysWithValues: (store.entriesByTracker[tracker.uri] ?? []).map { ($0.rkey, $0.value) })
                let parts = Set(store.entryParts.map { "\($0.rkey) \($0.value)" })
                guard case .write(let write) = state.save() else { Self.out("\(name)-\(day) NOT WRITTEN \(state.label) \(state.missingWords)"); continue }
                let label = state.label
                let ok = perform(store, tracker, write)
                let said = state.saved(ok) ?? "-"
                for e in store.entriesByTracker[tracker.uri] ?? [] where before[e.rkey] != e.value {
                    Self.out("\(name)-\(day)\t\(label)\t\(said)\t\(e.rkey)\t\(PreviewRig.canonical(.object(e.value)))\(e.part == nil ? "" : "\tpart")")
                }
                for p in store.entryParts where !parts.contains("\(p.rkey) \(p.value)") { Self.out("\(name)-\(day)\tPART\t\(p.uri)\t\(p.rkey)\t\(PreviewRig.canonical(.object(p.value)))") }
            }
        }
    }

    typealias Held = [String: String]
    func held(_ run: PreviewRun) -> Held {
        var out: Held = [:]
        let did = run.store.did!
        for repo in [PreviewHost.Repo(did: did), PreviewHost.Repo(did: did, space: "at://\(did)/space/to.atpota.tracker.personal/self")] {
            for c in run.world.host.collections(repo) {
                for r in run.world.host.records(repo, c) { out["\(repo.space == nil ? "PUBLIC" : "SPACE") \(c) \(r.rkey)"] = PreviewRig.canonical(.object(r.value)) }
            }
        }
        return out
    }
    func settle(_ run: PreviewRun) async throws {
        await run.store.flush()
        for _ in 0..<400 { try await Task.sleep(for: .milliseconds(10)); if run.store.outbox.count(for: run.store.did!) == 0 { return } }
        Self.out("NOT DRAINED")
    }

    @Test func edits() async throws {
        typealias Edit = (inout LogSheetState) -> Void
        let cases: [(String, String, PreviewArguments, Edit)] = [
            ("edit-run", "Run", .init(), { $0.note += " x" }), ("edit-reading", "Reading", .init(), { $0.note += " x" }),
            ("edit-strength", "Strength", .init(), { $0.note += " x" }), ("edit-garden", "Garden log", .init(), { $0.text += " x" }),
            ("edit-ride", "Ride", .init("private-fields", spaces: .on), { $0.note += " x" }),
            ("edit-ride-off", "Ride", .init("private-fields", spaces: .off), { $0.note += " x" }),
            ("edit-running", "Running", .init("workouts"), { $0.draft["moving"] = .text("1:00:00") }),
        ]
        for (name, title, arguments, edit) in cases {
            let run = try PreviewRun(arguments, timeZone: Self.ny)
            try await run.open()
            let store = run.store
            let tracker = try #require(store.trackers.first { $0.tracker.name == title })
            let entry = try #require(store.entriesByTracker[tracker.uri]?.max { ($0.entry.date ?? "", $0.rkey) < ($1.entry.date ?? "", $1.rkey) })
            var state = LogSheetState(.init(tracker: tracker.uri, date: entry.entry.date, rkey: entry.rkey, edit: true), reading(run))
            edit(&state)
            let before = held(run)
            guard case .write(let write) = state.save() else { Self.out("\(name) NOT WRITTEN \(state.label) \(state.refusal) \(state.missingWords)"); continue }
            let label = state.label, ok = performEdit(store, tracker, write, state), said = state.saved(ok) ?? "-"
            try await settle(run)
            let after = held(run)
            Self.out("\(name)\t\(label)\t\(said)")
            for (k, v) in after.sorted(by: { $0.key < $1.key }) where before[k] != v { Self.out("HOST\t\(k)\t\(v)") }
            for k in before.keys.sorted() where after[k] == nil { Self.out("GONE\t\(k)") }
        }
        // A private column's row, new, as it reaches the host.
        let run = try PreviewRun(.init("private-fields", spaces: .on), timeZone: Self.ny)
        try await run.open()
        let tracker = try #require(run.store.trackers.first { $0.tracker.name == "Ride" })
        var state = LogSheetState(.init(tracker: tracker.uri), reading(run))
        state.repeatLast()
        let before = held(run)
        guard case .write(let write) = state.save() else { Issue.record("no write"); return }
        _ = perform(run.store, tracker, write)
        try await settle(run)
        Self.out("new-ride")
        for (k, v) in held(run).sorted(by: { $0.key < $1.key }) where before[k] != v { Self.out("HOST\t\(k)\t\(v)") }
    }

    func performEdit(_ store: TrackerStore, _ tracker: TrackerRef, _ write: LogSheetState.Write, _ state: LogSheetState) -> Bool {
        switch write {
        case .editEntry(let entry, let text, let title, let choice):
            store.editListEntry(tracker, entry: entry, text: .some(text), title: .some(title), choice: choice.map { .some($0) } ?? .none, images: state.photos.images(for: [])).ok
        case .editRow(let entry, let fields, let note): store.editRow(tracker, entry: entry, fields: fields, note: .some(note)).ok
        case .editSession(let entry, let times, let category, let note):
            store.editTimeEntry(tracker, entry: entry, startedAt: times?.startedAt, endedAt: times?.endedAt, category: .some(category), note: .some(note)).ok
        default: perform(store, tracker, write)
        }
    }

    @Test func setups() async throws {
        let cases: [(String, String, (inout CheckinDraft, TrackerStore) -> Void)] = [
            ("setup-evening", "evening", { d, s in d.trackers = CheckinSetup.toggleIn(d.trackers, uri: s.trackers.first { $0.tracker.name == "Reading" }!.uri, on: true, Dictionary(uniqueKeysWithValues: s.trackers.map { ($0.uri, $0) }), health: [:]) }),
            ("setup-new", "new", { d, s in
                d.name = "Lunch"; d.kind = "random"
                for n in ["Run", "Mood"] { d.trackers = CheckinSetup.toggleIn(d.trackers, uri: s.trackers.first { $0.tracker.name == n }!.uri, on: true, Dictionary(uniqueKeysWithValues: s.trackers.map { ($0.uri, $0) }), health: [:]) }
            }),
            ("setup-count", "evening", { d, _ in d.kind = "count" }),
        ]
        for (name, id, edit) in cases {
            let run = try PreviewRun(.init(), timeZone: Self.ny)
            try await run.open()
            let store = run.store, device = store.device
            func reading() -> CheckinSetupState.Reading {
                let settings = Dictionary(uniqueKeysWithValues: device.checkins.keys.map { ($0, device.settings(for: $0)) })
                return .init(checkins: store.checkins.map { CheckinsValue(raw: $0.value) }, known: store.checkinsKnown, trackers: store.trackers, health: [:], settledAt: store.settledAt, settings: { settings[$0] ?? CheckinDevice() })
            }
            var state = CheckinSetupState(id: id)
            state.update(reading())
            state.edit { edit(&$0, store) }
            let before = held(run)
            guard case .write(let write) = state.save() else { Self.out("\(name) REFUSED \(state.errors)"); continue }
            let kept: CheckinDef? = if let id = write.id {
                await store.updateCheckin(id, ["name": .set(.string(write.name)), "trackers": .set(.array(write.trackers.map(JSONValue.string))),
                                               "schedule": .set(.object(write.schedule.raw)), "paused": .set(.bool(write.paused ?? false))])
            } else { await store.createCheckin(name: write.name, trackers: write.trackers, schedule: write.schedule) }
            if case .done(let done) = state.saved(kept?.id, name: kept?.name ?? "", reading()) { Self.out("\(name)\tdevice \(done.device) questions \(done.questions.count) id \(done.id)") }
            try await settle(run)
            for (k, v) in held(run).sorted(by: { $0.key < $1.key }) where before[k] != v { Self.out("HOST\t\(k)\t\(v)") }
        }
    }

    /// The reminders of random schedules over random weeks, for a comparison with the server's.
    @Test func reminders() throws {
        let lines = try String(contentsOf: URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/reminders-in.jsonl"), encoding: .utf8).split(separator: "\n")
        var out = ""
        for line in lines {
            let row = try #require(TrackerJSON.decode(Data(line.utf8)).objectValue)
            let checkin = CheckinDef(raw: row["checkin"]?.objectValue ?? [:])
            let d = row["device"]?.objectValue ?? [:]
            var device = CheckinDevice(times: d["times"]?.arrayValue?.compactMap(\.stringValue))
            if let w = d["window"]?.objectValue { device.window = CheckinWindow(from: w["from"]?.stringValue, to: w["to"]?.stringValue) }
            let now = row["now"]?.intValue ?? 0
            let zone = row["timezone"]?.stringValue ?? ""
            guard let schedule = Reminders.schedule(checkin, device: device, timezone: zone, pausedUntil: row["pausedUntil"]?.stringValue) else { out += "null\n"; continue }
            let plan = LocalReminderPlanner(limit: 1000, cal: JSCalendar(timeZone: TimeZone(identifier: zone)!)).plan([schedule], now: now) { _ in false }
            out += plan.map { "\($0.fireAt) \($0.date) \($0.n) \($0.title)" }.joined(separator: "|") + "\n"
        }
        try Data(out.utf8).write(to: URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/rv-log/reminders-swift.txt"))
    }
}
