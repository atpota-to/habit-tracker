// SCRATCH (rv-st3), never committed: rows with a private column, written,
// edited, refused, cut short and killed at any request, then healed; the
// rules no write may ever break, and what the host ends with.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct Mulberry { // mulberry32
    var a: UInt32
    init(_ seed: Int) { a = UInt32(truncatingIfNeeded: seed) }
    mutating func next() -> Double {
        a = a &+ 0x6D2B79F5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return Double(t ^ (t >> 14)) / 4294967296
    }
    mutating func int(_ n: Int) -> Int { Int(next() * Double(n)) }
    mutating func chance(_ p: Double) -> Bool { next() < p }
    mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
}

@MainActor final class CrashBench {
    typealias V = StoreVectors
    enum Typed: Equatable { case value(Int), cleared, unknown }
    struct Version { var km: Int; var hr: Typed; var wt: Typed }

    static let ride = V.uri("dataset", "ride")
    static let cols = [V.ns + ".dataset", V.ns + ".entry", V.ns + ".entryPart", V.ns + ".folder", V.ns + ".folderPart", V.ns + ".number"]

    var device = StoreWorld.Device()
    var app: StoreWorld
    var launches = 0
    var rng: Mulberry
    var log: [String] = []
    var calls: [FakeStoreServices.Call] = []
    var versions: [String: [Version]] = [:]
    var deleted: Set<String> = []
    var everCleared: Set<String> = []       // rkey/key
    var lastDeleted: RepoRecord?
    var nextValue = 1
    var refusals = 0, ambiguous = 0, kills = 0, offs = 0
    var wtFlipped = false
    var problems: [String] = []

    var store: TrackerStore { app.store }

    init(seed: Int) {
        rng = Mulberry(seed)
        app = StoreWorld(on: device)
    }

    func seedHost() {
        let form = PartsWorld.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private"), ("wt", "Weight", "private")])
        app.host.put(form, did: V.me, collection: V.ns + ".dataset", rkey: "ride")
        for (i, r) in ["r1", "r2"].enumerated() {
            let v = fresh(), h = fresh(hr: true), w = fresh(wt: true)
            app.host.put(PartsWorld.entry([("km", v)], on: "2026-10-0\(i + 1)"), did: V.me, collection: V.ns + ".entry", rkey: r)
            app.host.put(PartsWorld.part(r, [("hr", h), ("wt", w)]), did: V.me, collection: V.ns + ".entryPart", rkey: r, space: V.personal)
            versions[r] = [Version(km: v, hr: .value(h), wt: .value(w))]
        }
    }

    func fresh(hr: Bool = false, wt: Bool = false) -> Int {
        nextValue += 1
        return (hr ? 7_000_000 : wt ? 8_000_000 : 0) + nextValue
    }

    enum Spaces: CaseIterable { case ready, checking, noAnswer, off }
    func spaces(_ k: Spaces) {
        app.spaces.update {
            $0.status = switch k { case .ready: .ready; case .checking: .checking; case .noAnswer, .off: .unsupported }
            $0.supported = k == .ready
            $0.reason = k == .off ? .pds : nil
            $0.personal = k == .ready ? V.personal : nil
        }
    }
    func online(_ on: Bool) { app.network.isOnline = on; app.sync.set(online: on) }

    func signIn(_ k: Spaces, online on: Bool) async {
        spaces(k); online(on)
        await app.signIn()
    }

    var tracker: RepoRecord { store.currentTracker(Self.ride) ?? RepoRecord(uri: Self.ride, rkey: "ride", collection: "\(V.ns).dataset", value: [:]) }

    // the host's rules
    struct Rule: Sendable { var entry: Int?; var space: Int?; var lose: Bool = false; var parts = false }
    func rule(_ r: Rule) {
        app.services.fail { call in
            if call.writes, call.space == nil, let s = r.entry { return StoreWorld.error(s, s < 500 ? "InvalidRecord" : "Bad gateway") }
            if call.writes, call.space != nil, let s = r.space { return StoreWorld.error(s, "Bad gateway") }
            if !call.writes, call.space != nil, r.parts, call.collection.hasSuffix("Part") { return StoreWorld.error(502, "Bad gateway") }
            return nil
        }
        app.services.loseAnswers { call in r.lose && call.space == nil ? StoreWorld.error(502, "Bad gateway") : nil }
    }

    // MARK: user actions

    func shown(_ key: String, _ row: RepoRecord) -> Typed {
        if store.privateInputLocks(for: tracker, row: row)[key] != nil { return .unknown }
        if let v = PartsWorld.value(key, in: row.value["fields"]) { return .value(v) }
        return .unknown
    }

    func act() {
        app.clock.advance(ms: 5)
        let rows = store.entries(for: Self.ride)
        switch rng.int(12) {
        case 0, 1, 2:
            let km = fresh(), hr = fresh(hr: true), wt = fresh(wt: true)
            let withHr = rng.chance(0.85)
            var cells: [(String, Int)] = [("km", km)]
            if withHr { cells.append(("hr", hr)) }
            cells.append(("wt", wt))
            let locks = store.privateInputLocks(for: tracker, row: nil)
            let got = store.addRow(tracker, fields: PartsWorld.cells(cells), date: "2026-10-1\(rng.int(8))")
            guard got.ok, let r = got.rkey else { log.append("add failed"); return }
            versions[r] = [Version(km: km, hr: !withHr ? .cleared : locks["hr"] == nil ? .value(hr) : .cleared, wt: locks["wt"] == nil ? .value(wt) : .cleared)]
            log.append("add \(r) km\(km) hr\(withHr ? hr : 0) wt\(wt) locks \(locks.keys)")
        case 3, 4, 5, 6, 7:
            guard !rows.isEmpty else { return }
            let row = rng.pick(rows), km = fresh()
            var v = Version(km: km, hr: shown("hr", row), wt: shown("wt", row))
            let locks = store.privateInputLocks(for: tracker, row: row)
            var cells: [(String, Int)] = [("km", km)]
            func column(_ key: String, _ typed: inout Typed) {
                let what = rng.int(4)
                if locks[key] != nil {
                    if what == 0 { cells.append((key, fresh(hr: key == "hr", wt: key == "wt"))) }
                    typed = .unknown
                    return
                }
                switch what {
                case 0: let x = fresh(hr: key == "hr", wt: key == "wt"); cells.append((key, x)); typed = .value(x)
                case 1: typed = .cleared; everCleared.insert("\(row.rkey)/\(key)")
                default: if case .value(let x) = typed { cells.append((key, x)) } else { typed = .cleared; everCleared.insert("\(row.rkey)/\(key)") }
                }
            }
            column("hr", &v.hr); column("wt", &v.wt)
            let got = store.editRow(tracker, entry: row, fields: PartsWorld.cells(cells), note: rng.chance(0.3) ? .some("n\(km)") : nil)
            log.append("edit \(row.rkey) \(cells) ok \(got.ok) locks \(locks.keys)")
            if got.ok { versions[row.rkey, default: []].append(v) }
        case 8:
            guard !rows.isEmpty else { return }
            let row = rng.pick(rows)
            store.deleteRow(tracker, entry: row)
            lastDeleted = row; deleted.insert(row.rkey)
            log.append("delete \(row.rkey)")
        case 9:
            guard let row = lastDeleted else { return }
            store.restoreEntry(tracker, entry: row)
            deleted.remove(row.rkey); lastDeleted = nil
            log.append("undo \(row.rkey)")
        case 10:
            guard !rows.isEmpty else { return }
            let row = rng.pick(rows)
            store.setEntryVisibility(tracker, entry: row, visibility: rng.chance(0.5) ? .unlisted : .public)
            log.append("flip \(row.rkey)")
        default:
            guard flips else { return }
            wtFlipped = true
            let to = rng.chance(0.5) ? "public" : "private"
            let fields = (tracker.value["fields"]?.arrayValue ?? []).map { field -> JSONValue in
                guard var field = field.objectValue, field["key"] == .string("wt") else { return field }
                field["visibility"] = .string(to)
                return .object(field)
            }
            guard !fields.isEmpty else { return }
            store.updateTracker(tracker, ["fields": .set(.array(fields))])
            log.append("wt \(to)")
        }
    }
    var flips = false

    // MARK: passes

    func collect() { calls += app.services.calls; app.services.forgetCalls() }

    func pass() async { online(true); await store.flush(); await app.settle(); collect() }

    /// A pass whose nth write is held.
    func heldPass() async -> (gate: FakeStoreServices.Gate, call: FakeStoreServices.Call?, n: Int)? {
        let n = rng.int(4)
        let box = Box(count: 0)
        let gate = app.services.hold { call in
            guard call.writes else { return false }
            return box.hit(call, n)
        }
        online(true)
        let store = store
        Task { await store.flush() }
        await app.settle()
        if gate.isWaiting { return (gate, box.call, n) }
        box.cancel()
        return nil
    }
    final class Box: Sendable {
        private let state: Mutex<(Int, FakeStoreServices.Call?)>
        init(count: Int) { state = Mutex((count, nil)) }
        func cancel() { state.withLock { $0.0 = 1_000_000 } }
        func hit(_ call: FakeStoreServices.Call, _ n: Int) -> Bool {
            state.withLock { s in
                defer { s.0 += 1 }
                if s.0 == n { s.1 = call; return true }
                return false
            }
        }
        var call: FakeStoreServices.Call? { state.withLock { $0.1 } }
    }

    func land(_ call: FakeStoreServices.Call, on host: PreviewStoreServices) {
        if call.kind == .put, let r = call.record { host.put(r, did: call.did, collection: call.collection, rkey: call.rkey ?? "", space: call.space) }
        else { host.remove(did: call.did, collection: call.collection, rkey: call.rkey ?? "", space: call.space) }
    }

    /// The process gone, whatever it was doing: only what is on the phone and the host stays.
    func kill(landing: FakeStoreServices.Call?, cut: Int, freshSnapshot: Bool) async {
        kills += 1
        launches += 1
        collect()
        if freshSnapshot { app.snapshots.persistNow() }
        let next = StoreWorld.Device()
        var lines = device.log.lines
        lines.removeLast(min(cut, lines.count))
        next.log.data = Data((lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n")).utf8)
        try? FileManager.default.createDirectory(at: next.files.root, withIntermediateDirectories: true)
        let from = device.files.snapshot(did: V.me), to = next.files.snapshot(did: V.me)
        if FileManager.default.fileExists(atPath: from.path) {
            try? FileManager.default.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: from, to: to)
        }
        let old = app
        let now = ISOTime.string(old.clock.now())
        app = StoreWorld(on: next, now: now, launch: launches)
        for space in [nil, V.personal, V.group] as [String?] {
            for c in Self.cols {
                for r in old.host.records(did: V.me, collection: c, space: space) { app.host.put(r.value, did: V.me, collection: c, rkey: r.rkey, space: space) }
            }
        }
        if let landing { land(landing, on: app.host) }
        device = next
        app.clock.advance(ms: 5)
        lastDeleted = nil
        log.append("KILL landing \(landing.map { "\($0.kind) \($0.collection.split(separator: ".").last!)/\($0.rkey ?? "")" } ?? "-") cut \(cut) fresh \(freshSnapshot)")
    }

    func step() async {
        switch rng.int(10) {
        case 0, 1, 2, 3: act()
        case 4:
            online(false); log.append("offline")
        case 5:
            let r: Rule = switch rng.int(6) {
            case 0: Rule(entry: 400); case 1: Rule(entry: 502); case 2: Rule(space: 503); case 3: Rule(lose: true); case 4: Rule(entry: 400, parts: true); default: Rule() }
            rule(r)
            if r.entry == 400 { refusals += 1 }
            if r.entry == 502 || r.lose { ambiguous += 1 }
            log.append("pass \(r)")
            await pass()
            rule(Rule())
        case 6:
            log.append("reload")
            online(true); await store.load(); await app.settle(); collect()
        case 7:
            // Something done while a write is out, then its answer.
            guard let held = await heldPass() else { log.append("held none"); collect(); return }
            log.append("held \(held.call.map { "\($0.kind) \($0.collection.split(separator: ".").last!)/\($0.rkey ?? "")" } ?? "?")")
            act()
            let isPart = held.call?.space != nil
            switch rng.int(3) {
            case 0: held.gate.open(); log.append("ok")
            case 1:
                if isPart { held.gate.open(StoreWorld.error(503)); log.append("503") }
                else { refusals += 1; held.gate.open(StoreWorld.error(400)); log.append("400") }
            default:
                ambiguous += 1
                if let c = held.call { land(c, on: app.host) }
                held.gate.open(StoreWorld.error(502)); log.append("lost")
            }
            await app.settle(); collect()
        case 8:
            // Killed at a write, taken by the host or not.
            var landing: FakeStoreServices.Call?, cut = 0
            if rng.chance(0.75), let held = await heldPass() {
                ambiguous += 1
                if rng.chance(0.5) { landing = held.call }
                if held.n > 0, rng.chance(0.3) { cut = 1 }
            } else { online(false) }
            await kill(landing: landing, cut: cut, freshSnapshot: rng.chance(0.5))
            let k = rng.chance(0.6) ? Spaces.ready : rng.pick(Spaces.allCases)
            if k != .ready { offs += 1 }
            let on = rng.chance(0.5)
            log.append("launch \(k) online \(on)")
            await signIn(k, online: on); collect()
        default:
            let k = rng.chance(0.6) ? Spaces.ready : rng.pick(Spaces.allCases)
            let on = rng.chance(0.5)
            log.append("sign out and in \(k) online \(on)")
            store.reset(); lastDeleted = nil
            await signIn(k, online: on); collect()
        }
    }

    func heal() async {
        rule(Rule())
        spaces(.ready)
        for _ in 0 ..< 3 {
            await pass()
            await store.load(); await app.settle(); collect()
        }
        await pass()
    }

    func check() {
        for call in calls where call.writes {
            if call.did != V.me { problems.append("did \(call.did)") }
            let text = "\(call.record ?? [:])"
            if call.space == nil {
                if text.contains("/space/") { problems.append("space uri public \(call.collection)/\(call.rkey ?? "")") }
                if call.collection.hasSuffix("Part") { problems.append("part public") }
                if call.collection.hasSuffix(".entry"), let f = call.record?["fields"] {
                    if PartsWorld.value("hr", in: f) != nil { problems.append("hr public \(call.rkey ?? "")") }
                    if !wtFlipped, PartsWorld.value("wt", in: f) != nil { problems.append("wt public \(call.rkey ?? "")") }
                }
            } else if call.space != V.personal { problems.append("space \(call.space!)") }
        }
        if !app.queued.isEmpty { problems.append("left \(app.queuedKeys)") }
        for (r, vs) in versions {
            let entry = app.host.record(did: V.me, collection: V.ns + ".entry", rkey: r)?.value
            let part = app.host.record(did: V.me, collection: V.ns + ".entryPart", rkey: r, space: V.personal)?.value
            let row = store.entry(r, of: Self.ride)
            guard let entry else {
                if !deleted.contains(r), refusals == 0 { problems.append("entry gone \(r)") }
                if row != nil { problems.append("row shown, host has none \(r)") }
                continue
            }
            guard let row else { problems.append("host has it, not shown \(r)"); continue }
            let km = PartsWorld.value("km", in: entry["fields"])
            guard let v = vs.last(where: { $0.km == km }) else { problems.append("km \(km ?? -1) never typed \(r)"); continue }
            let isPlain = refusals == 0 && ambiguous == 0 && kills == 0
            if deleted.contains(r), refusals == 0 { problems.append("deleted but on host \(r)") }
            if refusals == 0, vs.last!.km != km { problems.append("not the last edit \(r): \(km ?? -1) of \(vs.map(\.km))") }
            for (key, typed) in [("hr", v.hr), ("wt", v.wt)] {
                if key == "wt", wtFlipped { 
                    let p = PartsWorld.value(key, in: part?["fields"]) ?? PartsWorld.value(key, in: entry["fields"])
                    if case .value = typed, p == nil { problems.append("LOST wt(flipped) \(r)") }
                    continue
                }
                let p = PartsWorld.value(key, in: part?["fields"])
                let shown = PartsWorld.value(key, in: row.value["fields"])
                if shown != p { problems.append("shown \(shown ?? -1) host \(p ?? -1) \(key) \(r)") }
                switch typed {
                case .value(let x):
                    if p == nil { problems.append("LOST \(key) \(r) typed \(x)") }
                    else if p != x { problems.append((refusals + ambiguous + kills == 0 ? "WRONG " : "other ") + "\(key) \(r) typed \(x) host \(p!)") }
                case .cleared: if p != nil { problems.append((isPlain ? "WRONG " : "stale ") + "\(key) \(r) cleared, host \(p!)") }
                case .unknown: if p == nil, !everCleared.contains("\(r)/\(key)"), vs.contains(where: { if key == "hr" { if case .value = $0.hr { true } else { false } } else { if case .value = $0.wt { true } else { false } } }) { problems.append("LOST? \(key) \(r)") }
                }
            }
        }
    }
}

@MainActor @Suite struct ZZRvSt3CrashTests {
    @Test func crashes() async {
        let env = ProcessInfo.processInfo.environment
        let from = Int(env["RV_FROM"] ?? "1") ?? 1, n = Int(env["RV_N"] ?? "300") ?? 300, only = Int(env["RV_ONLY"] ?? "")
        let flips = env["RV_FLIPS"] == "1"
        var tally: [String: Int] = [:], first: [String: Int] = [:], distinct: Set<String> = []
        let start = Date()
        var ran = 0
        for seed in only.map({ [$0] }) ?? Array(from ..< from + n) {
            if Date().timeIntervalSince(start) > 80 { break }
            ran += 1
            let bench = CrashBench(seed: seed)
            bench.flips = flips
            bench.seedHost()
            await bench.signIn(.ready, online: true)
            let steps = 4 + bench.rng.int(12)
            for _ in 0 ..< steps { await bench.step() }
            await bench.heal()
            bench.check()
            distinct.insert(bench.log.joined(separator: "|"))
            for p in Set(bench.problems.map { $0.split(separator: " ").prefix($0.hasPrefix("LOST") || $0.hasPrefix("WRONG") || $0.hasPrefix("other") || $0.hasPrefix("stale") ? 2 : 2).joined(separator: " ") }) {
                tally[p, default: 0] += 1
                if first[p] == nil { first[p] = seed }
            }
            if only != nil { print("RV " + bench.log.joined(separator: "\nRV ")); print("RV problems \(bench.problems)") }
        }
        print("RV ran \(ran) distinct \(distinct.count) in \(Int(Date().timeIntervalSince(start)))s")
        for (k, v) in tally.sorted(by: { $0.key < $1.key }) { print("RV \(v)x \(k) first \(first[k]!)") }
    }
}
