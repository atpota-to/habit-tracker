// SCRATCH (fin-data), never committed: two phones, two accounts, one host that
// answers badly, disks that fill, apps killed anywhere, clocks that jump, a
// widget that asks. What anyone was told was logged must be on the host in the
// end, or its loss said.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@MainActor final class FinBench {
    typealias V = StoreVectors
    nonisolated static let other = "did:plc:other"

    final class Inbox: InboxFile {
        let lines = Mutex<[Data]>([])
        func append(_ line: Data) throws { lines.withLock { $0.append(line) } }
        func take(where isTaken: (Data) -> Bool) throws -> [Data] {
            lines.withLock { l in let t = l.filter(isTaken); l.removeAll(where: isTaken); return t }
        }
    }

    struct Asked { var did: String, uri: String, day: String, value: Int }

    @MainActor final class Phone {
        let n: Int
        var device = StoreWorld.Device()
        var app: StoreWorld?
        /// Whose app the widget last saw.
        var did = StoreVectors.me
        var ms: Int
        var inbox = Inbox()
        var asked: [Asked] = []
        init(_ n: Int, ms: Int) { self.n = n; self.ms = ms }
    }

    /// What is known of one record: each phone's last version, in words, and
    /// whether its loss is accounted for.
    struct Known { var last: [Int: Set<String>] = [:]; var excused = "" }

    /// How calls are answered.
    final class Dice: Sendable {
        struct State { var r: Mulberry32; var bad = 0; var refuse = 0; var refused: Set<String> = []; var answers: [String: Int] = [:]; var parts = false }
        let state: Mutex<State>
        init(_ seed: UInt32) { state = Mutex(State(r: Mulberry32(seed))) }
        func rule(_ c: FakeStoreServices.Call) -> (any Error)? {
            state.withLock { s in
                if c.kind == .put, s.refuse > 0, c.collection.hasSuffix(".entry"), s.r.next(100) < s.refuse {
                    s.refused.insert("\(c.did)/\(c.rkey ?? "")"); s.answers["400", default: 0] += 1
                    return XRPCError(status: 400, code: "InvalidRecord", message: "no")
                }
                guard s.r.next(100) < s.bad else { return nil }
                return Self.bad(&s)
            }
        }
        func lost(_ c: FakeStoreServices.Call) -> (any Error)? {
            state.withLock { s in
                guard s.r.next(100) < s.bad / 2 else { return nil }
                s.answers["landed, then", default: 0] += 1
                return Self.bad(&s)
            }
        }
        static func bad(_ s: inout State) -> any Error {
            let k = s.r.next(8)
            let (name, e): (String, any Error) = switch k {
            case 0: ("500", XRPCError(status: 500, code: nil, message: "x"))
            case 1: ("502", XRPCError(status: 502, code: nil, message: "<html>"))
            case 2: ("503", XRPCError(status: 503, code: nil, message: ""))
            case 3: ("429", XRPCError(status: 429, code: "RateLimitExceeded", message: "slow down"))
            case 4: ("no answer", XRPCError(status: nil, code: nil, message: "network request failed"))
            case 5: ("401 session", XRPCError(status: 401, code: "FRONTEND_SESSION_INVALID", message: "x"))
            case 6: ("URLError", URLError(.timedOut))
            default: ("408", XRPCError(status: 408, code: nil, message: "x"))
            }
            s.answers[name, default: 0] += 1
            return e
        }
    }

    var r: Mulberry32
    let dice: Dice
    let services: FakeStoreServices
    let zone: String
    var phones: [Phone] = []
    var launches = 0
    var known: [String: Known] = [:]
    var log: [String] = []
    var gates: [FakeStoreServices.Gate] = []
    var problems: [String] = []
    /// Every clock started, by account and moment, and the phone that ended it for nothing.
    var clocks: [String: (phone: Int, over: Bool)] = [:]
    var counts: [String: Int] = [:]
    var n = 0

    static let starts = [("Europe/London", "2026-10-18T19:20:00.000Z"), ("Europe/London", "2026-10-24T22:30:00.000Z"),
                         ("America/New_York", "2026-11-01T03:50:00.000Z"), ("Pacific/Auckland", "2026-09-26T11:40:00.000Z"),
                         ("Asia/Kolkata", "2026-12-31T18:20:00.000Z")]

    init(_ seed: Int) {
        r = Mulberry32(UInt32(truncatingIfNeeded: seed))
        dice = Dice(UInt32(truncatingIfNeeded: seed &* 7919 + 3))
        let start = Self.starts[r.next(Self.starts.count)]
        zone = start.0
        services = FakeStoreServices(clock: StoreWorld.Clock(start.1, timeZone: start.0, locale: "en_GB"))
        let ms = Int(JSEpoch.ms(JSDate.parse(start.1, cal: JSCalendar(timeZone: TimeZone(identifier: start.0)!))!))
        phones = [Phone(0, ms: ms), Phone(1, ms: ms + r.next(120_000) - 60_000)]
        for did in [V.me, Self.other] {
            services.host.put(["name": "Water", "inputMethod": "counter"], did: did, collection: V.ns + ".number", rkey: "water")
            services.host.put(["name": "Run", "inputMethod": "value", "scale": 1], did: did, collection: V.ns + ".number", rkey: "run")
            services.host.put(["name": "Garden"], did: did, collection: V.ns + ".list", rkey: "garden")
            services.host.put(["name": "Reading"], did: did, collection: V.ns + ".time", rkey: "read")
        }
        services.host.put(PartsWorld.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private")]), did: V.me, collection: V.ns + ".dataset", rkey: "ride")
        services.host.put(["name": "Pulse", "inputMethod": "counter"], did: V.me, collection: V.ns + ".number", rkey: "pulse", space: V.personal)
        let dice = dice
        services.fail { dice.rule($0) }
        services.loseAnswers { dice.lost($0) }
    }

    func say(_ p: Phone?, _ s: String) { log.append("\(log.count) \(p.map { "phone\($0.n)" } ?? "-") \(s)") }
    func count(_ s: String) { counts[s, default: 0] += 1 }

    // MARK: A phone's life

    func launch(_ p: Phone, signedIn: Bool = true) async {
        launches += 1
        p.device.log.failsReads = false
        let app = StoreWorld(on: p.device, services: services, now: ISOTime.string(JSEpoch.date(ms: p.ms)), timeZone: zone, launch: launches)
        p.app = app
        if signedIn { await signIn(p, p.did) } else { drainInbox(p) }
    }

    func signIn(_ p: Phone, _ did: String) async {
        guard let app = p.app else { return }
        if did == V.me { app.allowSpaces() } else { app.spaces.update { $0.status = .unsupported; $0.supported = false; $0.reason = .pds; $0.personal = nil } }
        p.did = did
        await app.signIn(did)
        drainInbox(p)
    }

    func kill(_ p: Phone) async {
        guard let app = p.app else { return }
        // Changes the disk never took go with it.
        if !app.outbox.isStored, let disk = try? MemoryOutboxLog(p.device.log.text).open() {
            for did in [V.me, Self.other] {
                let mem = Dictionary(uniqueKeysWithValues: app.outbox.ops(for: did).map { ($0.key, $0.id) })
                let file = Dictionary(uniqueKeysWithValues: disk.ops(for: did).map { ($0.key, $0.id) })
                for key in Set(mem.keys).union(file.keys) where mem[key] != file[key] {
                    let rkey = key.components(separatedBy: "::").last!
                    excuse("\(did)/\(rkey)", "killed with a full disk")
                }
            }
            for key in clocks.keys where clocks[key]!.phone == p.n { clocks[key]!.over = true }
            count("killed unstored")
        }
        let next = StoreWorld.Device()
        next.log.data = p.device.log.data
        next.log.failsWrites = p.device.log.failsWrites
        next.log.isFull = p.device.log.isFull
        try? next.files.prepare()
        for did in [V.me, Self.other] {
            if let data = try? Data(contentsOf: p.device.files.snapshot(did: did)) { try? data.write(to: next.files.snapshot(did: did)) }
        }
        app.store.reset()
        for gate in gates { gate.open(r.next(2) == 0 ? nil : URLError(.networkConnectionLost)) }
        gates = []
        await app.settle()
        p.device = next
        p.app = nil
    }

    func excuse(_ key: String, _ why: String) { known[key, default: Known()].excused += " " + why }

    func online(_ p: Phone, _ on: Bool) {
        guard let app = p.app, app.network.isOnline != on else { return }
        app.network.isOnline = on
        app.sync.set(online: on)
        app.store.connectivityChanged(online: on)
    }

    func pass(_ p: Phone, ms: Int) {
        p.ms += ms
        guard let app = p.app else { return }
        app.clock.advance(ms: ms)
        if ms > 0 { app.timers.advance(ms: min(ms, 5_000)) }
    }

    // MARK: What is written

    func words(_ row: RepoRecord?) -> String {
        guard let row else { return "gone" }
        let part = PartsWorld.value("hr", in: row.part?.value["fields"]) ?? PartsWorld.value("hr", in: row.value["fields"])
        return Self.words(row.value, hr: part)
    }
    static func words(_ v: JSONObject, hr: Int?) -> String {
        [v["date"]?.stringValue ?? "-", v["value"]?.intValue.map { "\($0)" } ?? "-", v["note"]?.stringValue ?? "-",
         v["choice"]?.stringValue ?? "-", PartsWorld.value("km", in: v["fields"]).map { "km\($0)" } ?? "-", hr.map { "hr\($0)" } ?? "-"].joined(separator: "|")
    }

    /// The phone's own last word on a record, as its store shows it.
    func note(_ p: Phone, _ did: String, _ uri: String, _ rkey: String) {
        let w = words(p.app!.store.entry(rkey, of: uri))
        known["\(did)/\(rkey)", default: Known()].last[p.n] = [w]
        say(p, "  \(rkey) = \(w)")
    }

    func drainInbox(_ p: Phone) {
        guard let app = p.app else { return }
        let store = app.store
        IntentInbox(file: p.inbox, store: store, log: .silent).drain()
        guard let did = store.did, store.trackersReady else {
            if p.inbox.lines.withLock({ $0.count }) != p.asked.count { problems.append("a request went with nobody to do it") }
            return
        }
        let waiting = p.inbox.lines.withLock { $0.compactMap { try? JSONDecoder().decode(InboxRequest.self, from: $0) } }
        func waits(_ a: Asked) -> Bool { waiting.contains { $0.kind == .logNumber(trackerID: a.uri, stored: a.value) } }
        if waiting.contains(where: { $0.did == did }) { count("widget request waits for its tracker") }
        let mine = p.asked.filter { $0.did == did && !waits($0) }
        guard !mine.isEmpty else { return }
        p.asked.removeAll { $0.did == did && !waits($0) }
        var last: [String: Asked] = [:]
        for a in mine { last[deterministicEntryRkey(trackerUri: a.uri, date: a.day)] = a }
        for (rkey, a) in last {
            let shown = store.entry(rkey, of: a.uri)?.value["value"]?.intValue
            if shown != a.value { problems.append("the widget's \(a.value) on \(a.day) reads \(shown.map(String.init) ?? "nothing")") }
            note(p, did, a.uri, rkey)
        }
        count("widget requests done")
    }

    func ask(_ p: Phone) {
        n += 1
        let uri = "at://\(p.did)/\(V.ns).number/\(r.next(2) == 0 ? "water" : "run")"
        let at = JSEpoch.date(ms: p.ms), day = JSCalendar(timeZone: TimeZone(identifier: zone)!).dayKey(at)
        try? p.inbox.append(try! InboxRequest(id: "\(n)", at: ISOTime.string(at), day: day, kind: .logNumber(trackerID: uri, stored: 5000 + n), did: p.did).encoded())
        p.asked.append(Asked(did: p.did, uri: uri, day: day, value: 5000 + n))
        say(p, "widget logs \(5000 + n) on \(uri.suffix(12)) \(day)")
    }

    func act(_ p: Phone) {
        guard let app = p.app, let did = app.store.did, app.store.trackersReady else { return }
        let s = app.store
        n += 1
        let uri = { (c: String, k: String) in "at://\(did)/\(V.ns).\(c)/\(k)" }
        let today = app.clock.cal.dayKey(app.clock.now())
        let day = r.next(4) == 0 ? app.clock.cal.dayKey(app.clock.cal.addingDays(-1, to: app.clock.now())) : today
        /// Only the phone that made a row changes it: two devices' halves of one row is another matter.
        func mine(_ uri: String) -> RepoRecord? {
            let rows = s.entries(for: uri).filter { known["\(did)/\($0.rkey)"].map { Set($0.last.keys) == [p.n] } ?? false }
            return rows.isEmpty ? nil : rows[r.next(rows.count)]
        }
        if r.next(8) == 0 {
            guard let t = s.tracker(byUri: uri("time", "read")) else { return }
            // Started by a device whose clock is ahead of this one's: how long it ran can't be known here.
            if let had = s.runningTimer, had.startedAt >= ISOTime.string(app.clock.now()) { count("clock from the future"); clocks["\(did)/\(had.startedAt)"]?.over = true }
            switch r.next(5) {
            case 0, 1:
                let had = s.runningTimer
                s.startClock(t)
                if let now = s.runningTimer, now != had { clocks["\(did)/\(now.startedAt)"] = (p.n, false); count("clock started"); say(p, "clock starts \(now.startedAt)") }
            case 2, 3:
                let had = s.runningTimer
                s.stopClock()
                if let had { say(p, "clock of \(had.startedAt) stops: \(s.runningTimer == nil)"); count("clock stopped")
                    if s.runningTimer == nil, !s.entries(for: t.uri).contains(where: { $0.value["startedAt"]?.stringValue == had.startedAt }) { clocks["\(did)/\(had.startedAt)"]?.over = true } }
            default:
                if let had = s.runningTimer { s.cancelClock(); clocks["\(did)/\(had.startedAt)"]?.over = true; say(p, "clock of \(had.startedAt) cancelled") }
            }
            return
        }
        switch r.next(did == V.me ? 14 : 8) {
        case 0, 1, 10:
            let u = r.next(4) == 3 && did == V.me ? V.uri(in: V.personal, "number", "pulse") : uri("number", "water")
            guard let t = s.tracker(byUri: u) else { return }
            say(p, "step \(t.rkey) \(day)")
            let got = s.stepCounter(t, delta: r.next(5) - 1, date: day)
            if got.ok { note(p, did, u, deterministicEntryRkey(trackerUri: u, date: day)); count("count") }
        case 2:
            guard let t = s.tracker(byUri: uri("number", "run")) else { return }
            say(p, "run \(n) \(day)")
            if s.logNumber(t, value: n, op: r.next(2) == 0 ? .set : .add, date: day).ok { note(p, did, t.uri, deterministicEntryRkey(trackerUri: t.uri, date: day)); count("amount") }
        case 3:
            guard let t = s.tracker(byUri: uri("number", "run")) else { return }
            say(p, "clear \(day)")
            s.clearDay(t, date: day)
            note(p, did, t.uri, deterministicEntryRkey(trackerUri: t.uri, date: day)); count("cleared")
        case 4, 5:
            guard let t = s.tracker(byUri: uri("list", "garden")) else { return }
            let got = s.addListEntry(t, text: "note \(n)", date: day)
            say(p, "note \(n) \(got.ok)")
            if got.ok, let k = got.rkey { note(p, did, t.uri, k); count("note") }
        case 6:
            guard let t = s.tracker(byUri: uri("list", "garden")), let e = mine(t.uri) else { return }
            say(p, "edit \(e.rkey)")
            if s.editListEntry(t, entry: e, text: "edited \(n)").ok { note(p, did, t.uri, e.rkey); count("note edited") }
        case 7:
            guard let t = s.tracker(byUri: uri("list", "garden")), let e = mine(t.uri) else { return }
            say(p, "delete \(e.rkey)")
            s.deleteListEntry(t, entry: e)
            note(p, did, t.uri, e.rkey); count("note deleted")
            if r.next(2) == 0 { s.restoreEntry(t, entry: e); note(p, did, t.uri, e.rkey); count("undone") }
        case 8, 9:
            guard let t = s.tracker(byUri: uri("dataset", "ride")) else { return }
            let isLocked = s.privateInputLocks(for: t, row: nil)["hr"] != nil
            let got = s.addRow(t, fields: PartsWorld.cells(isLocked ? [("km", n)] : [("km", n), ("hr", 100 + n)]), date: day)
            say(p, "row \(n) \(got.ok) locked \(isLocked)")
            if got.ok, let k = got.rkey { note(p, did, t.uri, k); count("row") }
        case 11:
            guard let t = s.tracker(byUri: uri("dataset", "ride")), let e = mine(t.uri) else { return }
            let isLocked = s.privateInputLocks(for: t, row: e)["hr"] != nil
            say(p, "edit row \(e.rkey) locked \(isLocked)")
            // As the sheet: a locked value goes back as it is held.
            let held = PartsWorld.value("hr", in: e.value["fields"])
            let cells: PartsWorld.Cells = [("km", n)] + (isLocked ? held.map { [("hr", $0)] } ?? [] : [("hr", 100 + n)])
            if s.editRow(t, entry: e, fields: PartsWorld.cells(cells)).ok {
                note(p, did, t.uri, e.rkey); count("row edited")
                // The private value isn't on this phone: the host's may be any before.
                if isLocked { known["\(did)/\(e.rkey)"]!.excused += " locked" }
            }
        case 12:
            guard let t = s.tracker(byUri: uri("dataset", "ride")), let e = mine(t.uri) else { return }
            say(p, "delete row \(e.rkey)")
            s.deleteRow(t, entry: e)
            note(p, did, t.uri, e.rkey); count("row deleted")
            if r.next(2) == 0 { s.restoreEntry(t, entry: e); note(p, did, t.uri, e.rkey); count("undone") }
        default:
            let o = s.startOccurrence("morning", date: day)
            let u = uri("number", p.n == 0 ? "water" : "run")
            if let o, s.answerOccurrence(o.rkey, trackerUri: u).ok {
                known["\(did)/\(o.rkey)", default: Known()].last[p.n, default: []].insert(u)
                say(p, "answered \(p.n == 0 ? "water" : "run") in \(o.rkey)"); count("answered")
            }
        }
    }

    // MARK: A step

    func step() async {
        let p = phones[r.next(2)]
        switch r.next(100) {
        case 0 ..< 50: act(p)
        case 50 ..< 56: ask(p); if p.app != nil, r.next(2) == 0 { drainInbox(p) }
        case 56 ..< 61:
            let bad = [0, 0, 20, 50, 100][r.next(5)], refuse = r.next(6) == 0 ? 10 : 0
            dice.state.withLock { $0.bad = bad; $0.refuse = refuse }
            say(nil, "host bad \(bad)% refuses \(refuse)%")
        case 61 ..< 65:
            let on = r.next(3) > 0
            online(p, on); say(p, "online \(on)")
        case 65 ..< 69:
            let full = r.next(2) == 0
            // Full, or taking nothing at all.
            let isShut = r.next(3) == 0
            p.device.log.failsWrites = full && isShut; p.device.log.isFull = full && !isShut
            say(p, "disk full \(full) \(isShut)"); if full { count(isShut ? "disk shut" : "disk full") }
        case 69 ..< 77:
            guard p.app != nil else { return }
            say(p, "killed"); count("kill")
            if r.next(3) == 0 { p.app?.store.persistNow() }
            await kill(p)
        case 77 ..< 84:
            guard p.app == nil else { return }
            let refused = r.next(4) == 0
            say(p, "launched\(refused ? ", its session refused" : "")"); count(refused ? "launch refused" : "launch")
            await launch(p, signedIn: !refused)
        case 84 ..< 88:
            guard let app = p.app else { return }
            let to = r.next(3) == 0 ? Self.other : V.me, forget = r.next(2) == 0
            // As the app: what a widget asked for goes in first.
            drainInbox(p)
            say(p, "out of \(app.store.did ?? "nobody")\(forget ? ", forgotten" : ""), in as \(to)"); count("account change")
            app.store.reset(forgetSnapshot: forget)
            if r.next(2) == 0 { await app.settle() }
            await signIn(p, to)
        case 88 ..< 91:
            let jump = [3_600_000, 6 * 3_600_000, -3_600_000, 86_400_000, 1_800_000][r.next(5)]
            pass(p, ms: jump); say(p, "clock \(jump / 60000) min"); count("clock")
        case 91 ..< 95:
            guard let app = p.app else { return }
            let kind = r.next(3)
            gates.append(services.hold { kind == 0 ? $0.kind == .read : $0.writes })
            say(nil, "hold a \(kind == 0 ? "read" : "write")")
            _ = app
        case 95 ..< 97:
            guard !gates.isEmpty else { return }
            gates.remove(at: r.next(gates.count)).open(r.next(3) == 0 ? URLError(.networkConnectionLost) : nil)
            say(nil, "let go")
        default:
            guard let app = p.app else { return }
            say(p, "refresh")
            Task { await app.store.refresh() }
        }
        for q in phones { pass(q, ms: [0, 1, 3, 260, 400][r.next(5)]) }
        if r.next(4) > 0 { for q in phones { await q.app?.settle() } }
        for q in phones where q.app?.store.did != nil { drainInbox(q) }
    }

    // MARK: The end

    func heal() async {
        say(nil, "heal")
        dice.state.withLock { $0.bad = 0; $0.refuse = 0 }
        for gate in gates { gate.open() }
        gates = []
        for p in phones {
            p.device.log.failsWrites = false
            p.device.log.isFull = false
            if p.app == nil { await launch(p) }
            online(p, true)
            await p.app!.settle()
        }
        for did in [Self.other, V.me] {
            for p in phones {
                let app = p.app!
                if app.store.did != did { app.store.reset(); await app.settle(); await signIn(p, did) }
                for _ in 0 ..< 3 { pass(p, ms: 6_000); await app.settle(); await app.store.refresh(); await app.settle(); drainInbox(p) }
                await app.store.flush(); await app.settle()
                if app.outbox.count(for: did) != 0 { problems.append("phone\(p.n) still holds \(app.outbox.ops(for: did).map(\.key))") }
            }
        }
        for p in phones { await p.app!.store.refresh(); await p.app!.settle() }
    }

    func check() {
        if phones.contains(where: { !$0.asked.isEmpty }) { problems.append("a widget's request never done") }
        let refused = dice.state.withLock { $0.refused }
        for did in [V.me, Self.other] {
            var held: [String: String] = [:], occurrences: [String: Set<String>] = [:]
            for space in did == V.me ? [nil, V.personal] : [nil] {
                for e in services.host.records(did: did, collection: V.ns + ".entry", space: space) {
                    let part = services.host.record(did: did, collection: V.ns + ".entryPart", rkey: e.rkey, space: V.personal)
                    held[e.rkey] = Self.words(e.value, hr: PartsWorld.value("hr", in: part?.value["fields"]))
                }
            }
            for o in services.host.records(did: did, collection: V.ns + ".checkin", space: nil) {
                occurrences[o.rkey] = Set((o.value["answered"]?.arrayValue ?? []).compactMap(\.stringValue))
            }
            for (key, k) in known where key.hasPrefix(did + "/") {
                let rkey = String(key.dropFirst(did.count + 1))
                if !k.excused.isEmpty || refused.contains(key) { count("excused"); continue }
                if rkey.hasPrefix("morning-") {
                    let want = k.last.values.reduce(into: Set()) { $0.formUnion($1) }
                    // Two devices' writes of one occurrence at the same moment: read, read, write, write.
                    if occurrences[rkey] != want, log.contains(where: { $0.hasSuffix("hold a write") }) { count("occurrence raced"); continue }
                    if occurrences[rkey] != want { problems.append("\(rkey): answered \(want), the host has \(occurrences[rkey] ?? [])") }
                    count("checked occurrences"); continue
                }
                let now = held[rkey] ?? "gone"
                if !k.last.values.contains(where: { $0.contains(now) }) { problems.append("\(key): the host has \(now), the phones wrote \(k.last)") }
                count("checked")
            }
            let entries = services.host.records(did: did, collection: V.ns + ".entry", space: nil)
            let sessions = Set(entries.compactMap { $0.value["startedAt"]?.stringValue })
            let running = services.host.record(did: did, collection: V.ns + ".timer", rkey: "self", space: nil)?.value["startedAt"]?.stringValue
            for (key, c) in clocks where key.hasPrefix(did + "/") && !c.over {
                let start = String(key.dropFirst(did.count + 1))
                if !sessions.contains(start), running != start { problems.append("the clock of \(start), phone\(c.phone)'s, is lost; one runs from \(running ?? "never")") }
                count("checked clocks")
            }
            for e in entries where e.value["startedAt"] == nil && known["\(did)/\(e.rkey)"] == nil { problems.append("\(did)/\(e.rkey): nobody wrote it") }
            guard did == V.me else { continue }
            for p in phones {
                var shown: [String: String] = [:]
                for rows in p.app!.store.entriesByTracker.values { for e in rows { shown[e.rkey] = words(e) } }
                for rkey in Set(shown.keys).union(held.keys) where shown[rkey] != held[rkey] {
                    problems.append("phone\(p.n) shows \(rkey) \(shown[rkey] ?? "gone"), the host has \(held[rkey] ?? "gone")")
                }
            }
        }
        for (k, v) in dice.state.withLock({ $0.answers }) { counts["host " + k, default: 0] += v }
    }
}

@MainActor @Suite struct ZZFinFuzz {
    @Test func run() async throws {
        let env = ProcessInfo.processInfo.environment
        let from = Int(env["FIN_FROM"] ?? "1")!, most = Int(env["FIN_COUNT"] ?? "100000")!, steps = Int(env["FIN_STEPS"] ?? "60")!, seconds = Int(env["FIN_SECONDS"] ?? "60")!
        let began = ContinuousClock.now
        var ran = 0, bad = 0, out = "", counts: [String: Int] = [:], distinct: Set<Int> = []
        for seed in from ..< from + most {
            if ContinuousClock.now - began > .seconds(seconds) { break }
            let b = FinBench(seed)
            for p in b.phones { await b.launch(p) }
            for _ in 0 ..< steps { await b.step() }
            await b.heal()
            b.check()
            ran += 1
            distinct.insert(b.log.hashValue)
            counts.merge(b.counts) { $0 + $1 }
            if !b.problems.isEmpty { bad += 1; if bad <= 6 { out += "== seed \(seed) \(b.zone)\n" + b.log.joined(separator: "\n") + "\nPROBLEMS\n" + b.problems.joined(separator: "\n") + "\n" } }
        }
        let summary = "ran \(ran) distinct \(distinct.count) bad \(bad)\n" + counts.sorted { $0.key < $1.key }.map { "  \($0.key): \($0.value)" }.joined(separator: "\n")
        try (summary + "\n" + out).write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-data/fuzz.txt", atomically: true, encoding: .utf8)
        print("FINFUZZ \(summary)")
    }
}
