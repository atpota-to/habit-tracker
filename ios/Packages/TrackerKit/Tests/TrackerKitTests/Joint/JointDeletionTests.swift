// NOT TO BE LANDED.
import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private func text(_ o: JSONObject?) -> String { o.map { OrderedText.of(.object($0)) } ?? "nil" }
enum OrderedText { static func of(_ v: JSONValue) -> String { (try? String(decoding: JSONEncoder().encode(v), as: UTF8.self)) ?? "?" } }

@MainActor @Suite(.serialized, .enabled(if: JointServer.origin != nil)) struct JointDeletionTests {
    static let a = "did:plc:aaaaaaaaaaaaaaaaaaaaaaaa", b = "did:plc:bbbbbbbbbbbbbbbbbbbbbbbb"
    let server = JointServer()

    func world(_ options: JSONObject = [:], cut: CutStore.Cut? = nil) async -> JointWorld {
        await server.ask("world", options)
        let world = JointWorld(server, cut: cut)
        await world.start()
        for did in [Self.b, Self.a] {
            world.device.clock.advance(seconds: 1)
            await world.signIn(did)
            #expect(world.auth.session?.did == did, "signed in: \(world.auth.authError.map { "\($0)" } ?? "-")")
            await world.settle { world.store.status == .ready }
            world.device.store.kv.setString("{}", forKey: "tracker-share-\(did)")
        }
        world.store.persistNow()
        await server.ask("mark")
        return world
    }

    struct Told { var note: DeletionNote?; var halts: [String] = []; var launches = 1; var world: JointWorld; var quiet = false }

    /// Someone who means it, until the done page is read.
    func person(_ first: JointWorld, patience: Int = 5, relaunch: Bool = true, log: Bool = false, onRunning: (() async -> Void)? = nil) async -> Told {
        var told = Told(world: first), tries = 0, launch = first === first ? 1 : 0
        for _ in 0 ..< 400 {
            let world = told.world, auth = world.auth, marks = auth.marks
            if world.life.isOver {
                guard relaunch else { return told }
                await server.ask("pressed", ["on": false])
                launch += 1
                told.launches += 1
                told.world = JointWorld(on: world.device, server, launch: launch)
                await told.world.start()
                continue
            }
            if let note = marks.note, marks.clearing == nil {
                told.note = note
                world.deletion.finish()
                await world.settle()
                return told
            }
            if auth.session?.did != Self.a, marks.stuck == nil, marks.clearing == nil {
                let state = await server.ask("state")
                if state["served"] == .bool(true), !world.device.store.kv.keys.contains(where: { $0.contains(Self.a) }) { told.quiet = true; return told }
                if world.device.tokens.token(for: Self.a) != nil { await auth.switchAccount(Self.a); await world.follow() } else { await world.signIn(Self.a) }
                await world.settle()
                continue
            }
            if auth.needsSignIn { await world.signIn(Self.a); if !marks.isFlagged(Self.a) { continue } }
            if !marks.isFlagged(Self.a), marks.stuck == nil {
                let known = await world.store.spacesKnown(of: Self.a, world.spaces)
                await server.ask("pressed")
                let refusal = await world.deletion.begin(DeletionFlag(handle: "a.test", total: 10, spaces: known, billing: []))
                if let refusal { told.halts.append("\(refusal)"); tries += 1; if tries > 12 { Issue.record("never begins \(told.halts)"); return told } }
                await world.settle()
                continue
            }
            world.deletion.attend()
            await onRunning?()
            let stage = world.deletion.stage
            if log { print("   ", stage) }
            switch stage {
            case .question:
                await server.ask("pressed")
                world.deletion.press(.goOn)
            case .halted(let halt):
                told.halts.append("\(halt)")
                tries += 1
                let has = world.deletion.buttons
                if tries > 25 { Issue.record("it is never done: \(told.halts)"); return told }
                if tries > patience, has.contains(.leaveRest) { world.deletion.press(.leaveRest) }
                else if has.contains(.signIn) { await world.deletion.signInJoint(world) }
                else if tries > patience, has.contains(.goOnWithoutSpaces) { world.deletion.press(.goOnWithoutSpaces) }
                else if has.contains(.tryAgain) { world.deletion.press(.tryAgain) }
                else { Issue.record("nothing to press at \(halt): \(has)"); return told }
            default:
                break
            }
            // Until it is anywhere else.
            for _ in 0 ..< 3000 {
                await world.settle()
                if world.life.isOver || (marks.note != nil && marks.clearing == nil) { break }
                if case .halted = world.deletion.stage { break }
                if world.deletion.stage == .question, auth.session?.did == Self.a { break }
                if auth.session?.did != Self.a, marks.clearing == nil { break }
            }
        }
        Issue.record("it never ends: \(told.world.deletion.stage) \(told.halts)")
        return told
    }

    /// What must be so once it ended.
    func ended(_ told: Told, all: Bool = true, _ what: String, _ sourceLocation: SourceLocation = #_sourceLocation) async {
        let check = await server.ask("check", ["all": .bool(all)])
        let problems = check["problems"]?.arrayValue?.compactMap(\.stringValue) ?? ["no check"]
        #expect(problems.isEmpty, "\(what): \(problems.joined(separator: "\n")) \(told.halts)", sourceLocation: sourceLocation)
        let world = told.world, kv = world.device.store.kv
        #expect(told.note != nil || told.quiet, "\(what): nothing said it was done", sourceLocation: sourceLocation)
        if all, let note = told.note { #expect(note.left.isNothing, "\(what): \(note.left)", sourceLocation: sourceLocation) }
        #expect(kv.keys.filter { $0.contains(Self.a) } == [], "\(what)", sourceLocation: sourceLocation)
        #expect(world.queued(Self.a).isEmpty && world.device.tokens.token(for: Self.a) == nil, "\(what): the queue or the token", sourceLocation: sourceLocation)
        #expect(!FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.a).path), "\(what): the snapshot", sourceLocation: sourceLocation)
        #expect(kv.keys.contains("tracker-share-\(Self.b)") && world.device.tokens.token(for: Self.b) != nil, "\(what): the other account's here", sourceLocation: sourceLocation)
        #expect(world.auth.session?.did == Self.b, "\(what): it goes on as the other account", sourceLocation: sourceLocation)
        if !problems.isEmpty { print(OrderedText.of(await server.ask("state")["calls"] ?? .null).replacingOccurrences(of: "\",\"", with: "\n")) }
    }

    @Test func straight() async {
        let world = await world(["every": true])
        let told = await person(world, log: true)
        await ended(told, "straight")
        print("halts", told.halts, "note", told.note.map { "\($0)" } ?? "nil")
        print("requests of the app:", told.world.life.asked)
    }

    nonisolated static let env = ProcessInfo.processInfo.environment
    static func range(_ upTo: Int) -> [Int] {
        let step = Int(env["STEP"] ?? "1")!, from = Int(env["FROM"] ?? "1")!, to = min(upTo, Int(env["TO"] ?? "100000")!)
        return from > to ? [] : Array(stride(from: from, through: to, by: step))
    }

    /// The app is closed at every request of the deletion, before it goes and with its answer on the way.
    @Test(.enabled(if: env["JOB"] == "kill")) func kill() async {
        var told = 0, most = 0
        for n in Self.range(400) {
            for after in [false, true] {
                let cut = CutStore.Cut(), world = await world(cut: cut)
                world.life.end(at: n, after: after)
                let out = await person(world)
                most = max(most, out.launches)
                await ended(out, "closed \(after ? "after" : "before") request \(n)")
                if out.launches > 1 { told += 1 }
            }
            if told == 0 || (n > 40 && told < n) { break }
        }
        print("SUM closed", told, "times; most launches", most)
    }

    @Test(.enabled(if: env["JOB"] == "fault")) func fault() async {
        let kinds = (Self.env["KINDS"] ?? "drop,lost,mute,429,500,400,html,portal,ended,reauth,host:drop,host:lost,host:502,host:html,host:500,host:429,host:400,host:404,host:408,host:ours,host:{},db:500,db:lost,db:down").split(separator: ",").map(String.init)
        let last = Int(Self.env["LAST"] ?? "1")!
        var ran = 0, halts: [String: Int] = [:]
        for n in Self.range(66) {
            for kind in kinds {
                let world = await world()
                await server.ask("fault", ["n": .int(n), "kind": .string(kind), "last": .int(last)])
                let out = await person(world)
                await ended(out, "\(kind) at \(n), \(last) times")
                ran += 1
                for h in out.halts { halts[h, default: 0] += 1 }
            }
        }
        print("SUM faults", ran, "halts", halts)
    }

    /// The host says it at some request: the person leaves the rest.
    @Test(.enabled(if: env["JOB"] == "away")) func away() async {
        for how in ["RepoDeactivated", "RepoTakendown", "RepoSuspended", "RepoNotFound"] {
            for at in [0, 3, 12, 20, 30, 40] {
                let world = await world()
                var seen = 0
                if at == 0 { await server.ask("away", ["how": .string(how)]) }
                else { await server.ask("fault", ["n": .int(at), "kind": .string("away:\(how)"), "last": 1]) }
                let out = await person(world, patience: 1)
                seen += 1
                await server.ask("away")
                await ended(out, all: false, "\(how) from \(at)")
                let left = await server.ask("check", ["all": false])["left"]
                print("told", how, at, out.halts, out.note.map { "\($0.left)" } ?? "-", OrderedText.of(left ?? .null))
                if let note = out.note, note.left.isNothing { #expect(left?.arrayValue?.isEmpty == true, "it says all is gone, \(how) \(at)") }
            }
        }
    }

    /// This device has a queue, and another one deletes the account meanwhile.
    @Test(.enabled(if: env["JOB"] == "old")) func anOldDevice() async {
        for relaunched in [false, true] {
            let world = await world()
            await world.setOnline(false)
            world.create(.number, "late")
            await world.settle()
            #expect(world.queued(Self.a).count == 1)
            await server.ask("pressed")
            await server.ask("elsewhere")
            await server.ask("pressed", ["on": false])
            var now = world
            if relaunched {
                world.device.reach.set(true)
                now = JointWorld(on: world.device, server, launch: 1)
                await now.start()
            } else { await world.setOnline(true) }
            for _ in 0 ..< 200 { await now.settle() }
            let state = await server.ask("state")
            #expect(state["count"] == 0, "nothing was written")
            print("told", relaunched, now.toasts.toasts.map { "\($0)" }, now.auth.session?.did ?? "-", "queued", now.queued(Self.a), "keys", now.device.store.kv.keys.filter { $0.contains(Self.a) })
            #expect(now.auth.session?.did == Self.b)
            #expect(now.queued(Self.a).isEmpty && now.device.tokens.token(for: Self.a) == nil && !now.device.store.kv.keys.contains { $0.contains(Self.a) })
        }
    }

    /// The reference host's limit, with more than two hours of records.
    @Test(.enabled(if: env["JOB"] == "limit")) func limit() async {
        let world = await world(["records": ["entry": 12000, "number": 3], "limit": 5000])
        let from = world.device.clock.now()
        let out = await person(world)
        await ended(out, "the limit")
        let calls = await server.ask("state")["calls"]?.arrayValue?.compactMap(\.stringValue) ?? []
        print("told", out.halts, "hours", world.device.clock.now().timeIntervalSince(from) / 3600, "refused", calls.filter { $0.contains(" 429 ") }.count, "calls", calls.count)
    }

    /// Records of an early version, and an odd one the sign-in may not touch.
    @Test(.enabled(if: env["JOB"] == "foreign")) func foreign() async {
        let world = await world(["every": true, "foreign": true])
        let out = await person(world)
        await ended(out, all: false, "a stranger")
        let page = out.note.map { AccountDeletionWords.donePage($0, store: .unknown, next: nil, now: world.device.clock.now(), locale: Locale(identifier: "en_US"), cal: JSCalendar(timeZone: .gmt)) }
        print("told", out.halts, out.note.map { "\($0.left)" } ?? "-", page.map { "\($0.title) \($0.left)" } ?? "-")
    }
}

extension AccountDeletionModel {
    @MainActor func signInJoint(_ world: JointWorld) async {
        world.web.did = JointDeletionTests.a
        await signIn()
        await world.follow()
    }
}
