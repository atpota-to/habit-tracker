// SCRATCH (fin-hostile), never committed: the whole app over records an attacker wrote.
import Foundation
import SwiftUI
import Synchronization
import Testing
@testable import TrackerKit
import UIKit
@testable import Tracker

nonisolated struct Rng {
    var s: UInt32
    init(_ seed: Int) { s = UInt32(truncatingIfNeeded: seed &* 2654435761 &+ 97) }
    mutating func next() -> UInt32 {
        s = s &+ 0x6D2B79F5
        var t = s
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ ((t ^ (t >> 7)) &* (t | 61))
        return t ^ (t >> 14)
    }
    mutating func int(_ n: Int) -> Int { n <= 0 ? 0 : Int(next()) % n }
    mutating func chance(_ p: Double) -> Bool { Double(next()) / 4294967296 < p }
    mutating func pick<T>(_ a: [T]) -> T { a[int(a.count)] }
}

nonisolated enum Hostile {
    static let zalgo = "Z" + String(repeating: "\u{0301}\u{0323}\u{0489}", count: 200)
    static let family = String(repeating: "👩‍👩‍👧‍👦", count: 300)
    static let strings: [String] = [
        "", " ", "\u{200B}", "\u{2060}\u{FEFF}", "\u{202E}gnihtemos", "\u{2067}abc\u{202E}def", zalgo, family, "\n\n\n\n\n\n\n\n\n\n\n\n",
        String(repeating: "W", count: 3000), String(repeating: "long word ", count: 3000), String(repeating: "\n", count: 5000),
        "null", "undefined", "NaN", "Infinity", "-1", "0", "1e400", "9999999999999999999999", "0x10", "%@%@%n%s", "%d%d%d", "[a](https://evil.example)", "**b**",
        "9999-12-31", "0000-01-01", "0001-01-01", "2026-02-30", "-000001-01-01T00:00:00.000Z", "+275760-09-13T00:00:00.000Z", "+275760-09-13T00:00:00.001Z",
        "-271821-04-20T00:00:00.000Z", "9999-12-31T23:59:59.999Z", "0000-01-01T00:00:00Z", "1970-01-01T00:00:00Z", "2026-10-18", "2026-10-18T09:00:00Z", "2026-10-18T09:00:00", "2100-01-01", "1900-01-01", "2026-13-45T99:99:99Z",
        "at://", "at://did:plc:x", "at://did:plc:x/y/z", "at://did:plc:x/space/to.atpota.tracker.group/x", "at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/a",
        "javascript:alert(1)", "https://evil.example/a?b=c#d", "http://localhost/", "file:///etc/passwd", "did:web:localhost%3A80", "handle.invalid", "xn--80ak6aa92e.com",
        "number", "time", "list", "dataset", "game", "project", "streak", "reach", "range", "limit", "sum", "mean", "latest", "max", "min", "day", "week", "month", "year", "all", "rolling", "daily", "weekly", "monthly", "yearly",
        "public", "unlisted", "private", "nobody", "mutuals", "toggle", "counter", "value", "rating", "clock", "note", "choice", "form", "workout", "run", "ride", "swim", "cricket", "versus", "solo", "derived", "manual", "distance", "mass", "temperature", "duration", "text", "field", "rollup", "count", "heatmap", "stat", "line", "area", "bar",
        "a * b / 0", "((((((((((1))))))))))", "reps ** weight", "1/0", "-", "reps * weight", "??~~~@@@@", String(repeating: "_p~iF~ps|U", count: 700), String(repeating: "~", count: 5000), "\u{0000}abc", "\u{FFFD}", "ﷺﷺﷺﷺ", "مرحبا بالعالم", "עברית",
    ]
    static let numbers: [JSONValue] = [
        .int(0), .int(-1), .int(1), .int(2), .int(7), .int(100), .int(Int.max), .int(Int.min), .int(Int.max - 1), .int(9_007_199_254_740_991), .int(-9_007_199_254_740_991), .int(1 << 53), .int(1 << 62), .int(1_000_000_000_000), .int(100_000), .int(86400), .int(2_147_483_648), .int(4_294_967_296),
        .double(0.5), .double(1e308), .double(-1e308), .double(1e19), .double(-1e19), .double(5e-324), .double(1.5e15), .double(9.3e18), .double(-0.5), .double(3.14159),
    ]
    static func deep(_ n: Int) -> JSONValue {
        var v: JSONValue = .int(1)
        for i in 0..<n { v = i % 2 == 0 ? .array([v]) : .object(["a": v]) }
        return v
    }

    static func value(_ r: inout Rng, was: JSONValue?) -> JSONValue {
        let k = r.int(100)
        // Mostly the same type, so the readers go on past their guards.
        if k < 70, let was {
            switch was {
            case .string(let s):
                switch r.int(6) {
                case 0: return .string(s + r.pick(strings))
                case 1: return .string(String(s.dropLast(r.int(max(1, s.count)))))
                default: return .string(r.pick(strings))
                }
            case .int, .double: return r.pick(numbers)
            case .bool(let b): return .bool(!b)
            case .array(let a):
                switch r.int(6) {
                case 0: return .array([])
                case 1: return .array(a + a)
                case 2: return .array((0..<min(20, 3000 / max(1, a.count))).flatMap { _ in a })
                case 3: return .array(a.reversed())
                case 4: return .array(a.dropFirst(1) + [value(&r, was: a.first)])
                default: return .array(a.map { _ in value(&r, was: a.first) })
                }
            case .object(let o):
                guard let key = o.keys.sorted().dropFirst(r.int(o.count)).first else { return .object(["": .null]) }
                var o = o
                o[key] = value(&r, was: o[key])
                return .object(o)
            case .null: break
            }
        }
        switch r.int(12) {
        case 0: return .null
        case 1: return .bool(r.chance(0.5))
        case 2, 3, 4: return r.pick(numbers)
        case 5, 6, 7: return .string(r.pick(strings))
        case 8: return .array([])
        case 9: return .object([:])
        case 10: return .array((0..<5).map { _ in .string(r.pick(strings)) })
        default: return deep(1 + r.int(400))
        }
    }

    /// One change somewhere in the tree.
    static func change(_ v: inout JSONValue, _ r: inout Rng, depth: Int = 0) {
        switch v {
        case .object(var o) where !o.isEmpty && (depth == 0 || r.chance(0.75)):
            let keys = o.keys.sorted()
            let key = r.pick(keys)
            v = .null
            if r.chance(0.12) {
                o[key] = nil
            } else if r.chance(0.04) {
                o[r.pick(keys)] = o[key]
            } else if var inner = o[key] {
                change(&inner, &r, depth: depth + 1)
                o[key] = inner
            }
            v = .object(o)
        case .array(var a) where !a.isEmpty && r.chance(0.8):
            let i = r.int(a.count)
            v = .null
            change(&a[i], &r, depth: depth + 1)
            v = .array(a)
        default:
            v = value(&r, was: v)
        }
    }

    /// A fixture's file with its records changed.
    static func fixture(_ data: Data, _ r: inout Rng, rate: Double, entryRate: Double, spare: Set<String>) throws -> Data {
        guard case .object(var file) = try TrackerJSON.decode(data), case .array(var repos)? = file["repos"] else { return data }
        file["repos"] = nil
        for i in repos.indices {
            guard case .object(var repo) = repos[i], case .array(var cols)? = repo["collections"] else { continue }
            for c in cols.indices {
                guard case .object(var col) = cols[c], case .array(var rows)? = col["rows"], let nsid = col["nsid"]?.stringValue,
                      !spare.contains(nsid) else { continue }
                let p = nsid.hasSuffix(".entry") || nsid.hasSuffix(".checkin") ? entryRate : rate
                for k in rows.indices where r.chance(p) {
                    guard case .array(var row) = rows[k], row.count > 1 else { continue }
                    for _ in 0...r.int(3) { change(&row[1], &r) }
                    if row[1].objectValue == nil { row[1] = .object([:]) }
                    rows[k] = .array(row)
                }
                col["rows"] = .array(rows)
                cols[c] = .object(col)
            }
            repo["collections"] = .array(cols)
            repos[i] = .object(repo)
        }
        file["repos"] = .array(repos)
        return try TrackerJSON.encode(.object(file))
    }
}

/// The preview's network with some of its answers changed.
nonisolated struct HostileTransport: HTTPTransport {
    let inner: any HTTPTransport
    let seed: Int
    let rate: Double
    let at = Counter()
    final class Counter: Sendable { let n = Mutex(0); func next() -> Int { n.withLock { $0 += 1; return $0 } } }

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        var answer = try await inner.send(request)
        if request.url.path.contains("/oauth/session") { return answer }
        var r = Rng(seed &* 7919 &+ at.next())
        guard rate > 0, r.chance(rate), var json = try? TrackerJSON.decode(answer.body) else { return answer }
        for _ in 0...r.int(8) { Hostile.change(&json, &r) }
        if r.chance(0.05) { answer.body = Data("<html>502</html>".utf8); return answer }
        answer.body = (try? TrackerJSON.encode(json)) ?? answer.body
        return answer
    }
}

nonisolated final class Watch: Sendable {
    struct State { var place = ""; var pinged = Date(); var answered = true; var worst = 0.0 }
    let state = Mutex(State())
    let log: FileHandle
    init(_ path: String) {
        FileManager.default.createFile(atPath: path, contents: nil)
        log = FileHandle(forWritingAtPath: path)!
        Thread.detachNewThread { [self] in
            while true {
                usleep(20_000)
                let late: (Double, String)? = state.withLock { s in
                    guard s.answered else {
                        let t = Date().timeIntervalSince(s.pinged)
                        s.worst = max(s.worst, t)
                        return t > 25 ? (t, s.place) : nil
                    }
                    s.answered = false; s.pinged = Date()
                    DispatchQueue.main.async { [self] in
                        state.withLock { s in s.answered = true; s.worst = max(s.worst, Date().timeIntervalSince(s.pinged)) }
                    }
                    return nil
                }
                if let late { say("HANG \(late.1) \(late.0)"); abort() }
            }
        }
    }
    func say(_ s: String) { try? log.write(contentsOf: Data((s + "\n").utf8)) }
    func enter(_ place: String) {
        state.withLock { $0.place = place; $0.worst = 0 }
        say("> \(place)")
    }
    func leave() {
        let (place, worst) = state.withLock { ($0.place, $0.worst) }
        if worst > 0.7 { say("SLOW \(place) \(String(format: "%.2f", worst))") }
    }
}

@MainActor @Suite(.serialized) struct HostileFuzzTests {
    nonisolated static let env = ProcessInfo.processInfo.environment

    @Test(.enabled(if: env["FUZZ_FROM"] != nil)) func crawl() async throws {
        let env = Self.env
        let from = Int(env["FUZZ_FROM"] ?? "") ?? 1, to = from + (Int(env["FUZZ_N"] ?? "") ?? 1)
        let watch = Watch(env["FUZZ_LOG"] ?? "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-hostile/crawl-\(from).log")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let end = Date().addingTimeInterval(Double(env["FUZZ_SECONDS"] ?? "") ?? 300)
        UIView.setAnimationsEnabled(false)
        for seed in from..<to where Date() < end {
            try await one(seed, scene, watch)
        }
        watch.say("DONE")
    }

    private func one(_ seed: Int, _ scene: UIWindowScene, _ watch: Watch) async throws {
        var r = Rng(seed)
        let variant = r.pick(["default", "evening", "workouts", "routes", "metrics", "private-fields", "measured", "library", "journal", "areas", "dashboards", "pace", "connected", "depth"])
        let ownToo = r.chance(0.45), answers = r.chance(0.4) ? 0.25 : 0.0, visitor = r.chance(0.15)
        let spare: Set<String> = r.chance(0.9) ? ["to.atpota.tracker.preferences"] : []
        watch.enter("\(seed) world \(variant) own=\(ownToo) answers=\(answers) visitor=\(visitor)")
        var paths: [String] = []
        let args = PreviewArguments(visitor ? "signed-out" : variant, social: true, spaces: r.chance(0.5) ? .on : .unset, unread: true)
        var fr = Rng(seed &+ 5_000_000)
        var world: PreviewWorld?
        // A changed row may break the fixture's own maker, which no attacker reaches: then the next seed.
        do {
            world = try PreviewWorld(args, timeZone: TimeZone(identifier: "Europe/London")!) { name in
                let url = Bundle.main.url(forResource: name, withExtension: nil)!
                var data = try Data(contentsOf: url)
                if name == "fixture-people.json" {
                    data = try Hostile.fixture(data, &fr, rate: 0.5, entryRate: 0.25, spare: spare)
                    if case .object(let file) = try TrackerJSON.decode(data) { paths += Self.addresses(file, &fr) }
                } else if name == "fixture-default.json", ownToo {
                    data = try Hostile.fixture(data, &fr, rate: 0.3, entryRate: 0.1, spare: spare)
                }
                return data
            }
        } catch { watch.say("no world \(seed): \(error)"); return }
        guard let world else { return }
        let transport = HostileTransport(inner: world.transport, seed: seed, rate: answers)
        let container = AppContainer(AppContainer.Parts(
            config: world.config, transport: transport, tokens: world.tokens, web: world.authenticator, kv: world.kv,
            clock: world.clock, ids: world.ids, connectivity: world.connectivity, isKnownOffline: { false }, outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)),
            snapshots: SnapshotCache(files: world.files), storeServices: world.services,
            images: PreviewImages.session(transport), notifications: PreviewNotifications(.granted), files: world.files))
        let scope = r.pick(["following", "all", "discover"])
        container.kv.setString(scope, forKey: FriendsScope.key)
        watch.leave()
        watch.enter("\(seed) start")
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.isHidden = false
        Task { await container.start() }
        for _ in 0..<80 where !(container.store.loadedAt != nil || (visitor && container.auth.isReady)) { try await Task.sleep(for: .milliseconds(25)) }
        watch.leave()
        if !visitor {
            var own = ["/", "/friends", "/friends/groups", "/notifications", "/achievements", "/leaderboard", "/profile", "/settings", "/settings/blocked", "/settings/spaces", "/settings/invites",
                       "/trackers", "/trackers?group=folder", "/trackers/board", "/check-ins", "/check-ins/morning", "/check-in/evening", "/check-in/evening/done", "/check-in/morning/done", "/trackers/new/all", "/friends/groups/new", "/profile/edit"]
            for t in container.store.trackers {
                guard let p = Permalinks.recordPath(forUri: t.uri) else { continue }
                own += [p, p + "/history", p + "/edit", p + "/edit/goal", p + "/edit/metrics", p + "/edit/log", p + "/edit/sharing"]
            }
            for f in container.store.folders { if let p = Permalinks.recordPath(forUri: f.uri) { own.append(p) } }
            for f in container.store.challenges { own.append(Paths.challengePath(f.uri)) }
            for d in container.store.dashboards { own.append("/trackers/board?board=\(d.rkey)") }
            for s in container.spaces.groups { own.append(Paths.groupPagePath(s.uri)) }
            // Half of the account's pages each time.
            paths = own.filter { _ in ownToo || r.chance(0.35) } + paths
        }
        for path in paths {
            watch.enter("\(seed) \(path)")
            container.router.open(address: path)
            try await Task.sleep(for: .milliseconds(140))
            for scroll in Self.scrolls(window) {
                let bottom = scroll.contentSize.height - scroll.bounds.height
                guard bottom > 0, bottom.isFinite else { continue }
                for step in 1...3 {
                    scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: min(bottom, Double(step) * scroll.bounds.height * 0.9)), animated: false)
                    try await Task.sleep(for: .milliseconds(25))
                }
            }
            if r.chance(0.12), !visitor, let t = container.store.trackers.randomElement() {
                container.router.overlays.openLogSheet(trackerUri: t.uri)
                try await Task.sleep(for: .milliseconds(150))
                for o in container.router.overlays.open { container.router.overlays.close(o.id) }
            }
            watch.leave()
        }
        window.isHidden = true
        window.rootViewController = nil
        try await Task.sleep(for: .milliseconds(30))
    }

    static func scrolls(_ view: UIView) -> [UIScrollView] {
        var out: [UIScrollView] = [], next: [UIView] = [view]
        while let v = next.popLast() {
            if let s = v as? UIScrollView { out.append(s) }
            next += v.subviews
        }
        return out
    }

    /// Other people's pages.
    nonisolated static func addresses(_ file: JSONObject, _ r: inout Rng) -> [String] {
        var out: [String] = []
        for repo in (file["repos"]?.arrayValue ?? []).prefix(12) {
            guard let did = repo.objectValue?["did"]?.stringValue else { continue }
            if r.chance(0.5) { out.append("/profile/\(did)" + r.pick(["", "/checkins", "/check-ins", "/badges", "/followers", "/following"])) }
            for col in repo.objectValue?["collections"]?.arrayValue ?? [] {
                guard let nsid = col.objectValue?["nsid"]?.stringValue, let rows = col.objectValue?["rows"]?.arrayValue else { continue }
                let p = nsid.hasSuffix(".entry") ? 0.02 : nsid.hasSuffix(".follow") || nsid.hasSuffix(".like") ? 0 : 0.5
                for row in rows where r.chance(p) {
                    guard let rkey = row.arrayValue?.first?.stringValue else { continue }
                    if nsid.hasSuffix(".challenge") { out.append("/challenge/\(did)/\(rkey)") }
                    if nsid.hasSuffix(".entry") { out.append("/activity/\(did)/\(rkey)") }
                    if [".number", ".time", ".list", ".dataset", ".game", ".project", ".folder"].contains(where: nsid.hasSuffix) { out.append("/profile/\(did)/\(nsid)/\(rkey)") }
                }
            }
        }
        return Array(out.prefix(45))
    }
}
