import Foundation
import Testing
import TrackerKit

/// check-shell's `overlays` group and 11 §2.8, then every script of
/// `js-shell-words.json`'s `overlays`, replayed step by step.
@Suite struct OverlayQueueTests {
    private typealias Queue = OverlayQueue<String>

    private static func holds(_ path: String, open: Int = 0) -> Bool {
        OverlayRules.holdsCompose(path: path, openCount: open)
    }

    // MARK: check-shell

    @Test func storeAndHoldsCompose() {
        var queue = Queue()
        // Held during the check-in's cards, with a trailing slash too; not on the summary.
        #expect(Self.holds("/check-in/evening"))
        #expect(Self.holds("/check-in/evening/"))
        #expect(!Self.holds("/check-in/evening/done"))
        // Not on Home, nor in another flow.
        #expect(!Self.holds("/"))
        #expect(!Self.holds("/trackers/new"))
        // Requests are queued.
        queue.hold(.compose, "a")
        queue.hold(.compose, "b")
        #expect(queue.held.count == 2)
        #expect(queue.open.isEmpty)
        // Released oldest first.
        let id = queue.releaseHeld()
        #expect(id == "ov1")
        #expect(queue.open.first?.payload == "a")
        // Another overlay holds the next.
        #expect(queue.holdsCompose(route: nil))
        #expect(Self.holds("/", open: queue.open.count))
        #expect(!queue.isBusy)
        // A draft makes it busy.
        queue.setBusy("ov1", true)
        #expect(queue.isBusy)
        queue.close("ov1")
        #expect(!queue.isBusy)
        #expect(queue.open.isEmpty)
        // The second follows.
        #expect(queue.releaseHeld() == "ov2")
        #expect(queue.open.first?.payload == "b")
        queue.closeAll()
        // Nothing left.
        #expect(queue.releaseHeld() == nil)
        // An overlay opened now is open at once, under an id of its own.
        let opened = queue.open(.compose, "now")
        #expect(opened == "ov3")
        #expect(queue.open.contains { $0.id == opened })
        // Closing an unknown id changes nothing.
        queue.close("nope")
        #expect(queue.open.count == 1)
        queue.closeAll()
        #expect(queue.open.isEmpty && queue.held.isEmpty)
    }

    /// 11 §2.8: the cards hold the composer, by the flow on screen. The
    /// rule is asked with no payload type named: it is not the queue's.
    @Test func holdsComposeByRoute() {
        #expect(OverlayRules.holdsCompose(route: .checkin, openCount: 0))
        #expect(!OverlayRules.holdsCompose(route: .summary, openCount: 0))
        #expect(!OverlayRules.holdsCompose(route: .form, openCount: 0))
        #expect(!OverlayRules.holdsCompose(route: nil, openCount: 0))
        #expect(OverlayRules.holdsCompose(route: nil, openCount: 1))
        #expect(OverlayRules.holdsCompose(route: .summary, openCount: 2))
        // A queue of any payload asks the same rule with what it has open.
        var units = OverlayQueue<Int>()
        #expect(units.holdsCompose(route: .checkin))
        #expect(!units.holdsCompose(route: .summary))
        units.open(.log, 1)
        #expect(units.holdsCompose(route: .summary))
        // A check-in's setup is not its cards.
        #expect(!Self.holds("/check-ins/evening"))
        #expect(!Self.holds("/check-in"))
    }

    @Test func kinds() {
        #expect(OverlayKind.allCases.map(\.rawValue) == ["compose", "log", "report"])
        // Every kind drawn today writes or acts as the account.
        for kind in OverlayKind.allCases {
            #expect(kind.needsAccount, "\(kind.rawValue)")
        }
    }

    /// OverlayHost's effects: a held overlay opens at the first moment
    /// nothing holds it.
    @Test func settleReleasesTheOldestHeld() {
        var queue = Queue()
        queue.hold(.compose, "a")
        queue.hold(.compose, "b")
        // The check-in's cards are up: both wait.
        queue.settle(route: .checkin, signedOut: false)
        #expect(queue.open.isEmpty)
        #expect(queue.held.map(\.payload) == ["a", "b"])
        // The summary counts as the end: the first opens, and holds the second.
        queue.settle(route: .summary, signedOut: false)
        #expect(queue.open.map(\.payload) == ["a"])
        #expect(queue.held.map(\.payload) == ["b"])
        queue.settle(route: .summary, signedOut: false)
        #expect(queue.open.map(\.payload) == ["a"])
        // It closes: the second follows.
        queue.close("ov1")
        queue.settle(route: nil, signedOut: false)
        #expect(queue.open.map(\.payload) == ["b"])
        #expect(queue.held.isEmpty)
        // A log sheet open now does not move for a composer asked for after it.
        queue.open(.log, "log")
        queue.hold(.compose, "c")
        queue.settle(route: nil, signedOut: false)
        #expect(queue.open.map(\.payload) == ["b", "log"])
        #expect(queue.held.map(\.payload) == ["c"])
    }

    /// Signed out, none of the kinds drawn today opens: one asked for is
    /// closed at once, and the held ones are released and closed too.
    @Test func settleSignedOutClosesEverything() {
        var queue = Queue()
        queue.open(.log, "log")
        queue.open(.report, "report")
        queue.hold(.compose, "a")
        queue.hold(.compose, "b")
        queue.settle(route: nil, signedOut: true)
        #expect(queue.open.isEmpty)
        #expect(queue.held.isEmpty)
        // The counter does not start again.
        #expect(queue.open(.log, "next") == "ov5")
        // On a check-in's address the held ones stay held, as on the web; the open ones still go.
        var held = Queue()
        held.open(.log, "log")
        held.hold(.compose, "a")
        held.settle(route: .checkin, signedOut: true)
        #expect(held.open.isEmpty)
        #expect(held.held.map(\.payload) == ["a"])
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var overlays: [[Step]]

        struct Step: Decodable {
            var op: String
            var kind: String?
            var payload: String?
            var id: String?
            var busy: Bool?
            var path: String?
            var r: Answer?
            var open: [Shown]
            var held: [Shown]
            var anyBusy: Bool
        }
        struct Shown: Decodable, Equatable { var id: String; var kind: String; var payload: String; var busy: Bool }

        /// What a call answered: an id, or whether the composer is held.
        /// A call that answers nothing, and a release with nothing held
        /// (null), have none.
        enum Answer: Decodable, Equatable {
            case id(String), flag(Bool)

            init(from decoder: any Decoder) throws {
                let value = try decoder.singleValueContainer()
                if let flag = try? value.decode(Bool.self) {
                    self = .flag(flag)
                } else {
                    self = .id(try value.decode(String.self))
                }
            }
        }
    }

    private static func shown(_ overlays: [QueuedOverlay<String>]) -> [Fixture.Shown] {
        overlays.map { Fixture.Shown(id: $0.id, kind: $0.kind.rawValue, payload: $0.payload, busy: $0.busy) }
    }

    private struct Addresses: Decodable {
        var addresses: [Address]

        /// `holds` is written only where it is true.
        struct Address: Decodable { var p: String; var holds: Bool? }
    }

    /// With nothing open, only the check-in's cards hold the composer:
    /// overlays.js#holdsCompose over every address of `js-shell-paths.json`.
    @Test func holdsComposeMatchesJS() throws {
        let fixture: Addresses = try JSShellFixture.load("js-shell-paths")
        var rows = Mismatches()
        var held = 0
        for row in fixture.addresses {
            if row.holds == true { held += 1 }
            rows.check(OverlayRules.holdsCompose(path: row.p, openCount: 0), row.holds ?? false, "holdsCompose(\(JSShellFixture.show(row.p)))")
        }
        rows.report("OverlayRules.holdsCompose")
        #expect(held >= 5, "the addresses that are a check-in's cards")
    }

    @Test func scriptsMatchJS() throws {
        let fixture: Fixture = try JSShellFixture.load("js-shell-words")
        var rows = Mismatches()
        var ops: [String: Int] = [:]
        for (number, script) in fixture.overlays.enumerated() {
            var queue = Queue()
            for (index, step) in script.enumerated() {
                let name = "script \(number), step \(index) (\(step.op))"
                ops[step.op, default: 0] += 1
                var answer: Fixture.Answer?
                switch step.op {
                case "open":
                    let kind = try #require(step.kind.flatMap(OverlayKind.init(rawValue:)), "\(name): no kind")
                    answer = .id(queue.open(kind, try #require(step.payload)))
                case "hold":
                    let kind = try #require(step.kind.flatMap(OverlayKind.init(rawValue:)), "\(name): no kind")
                    answer = .id(queue.hold(kind, try #require(step.payload)))
                case "compose":
                    // overlays.js#composeHandler: every composer request is held.
                    queue.hold(.compose, try #require(step.payload))
                case "release":
                    answer = queue.releaseHeld().map { .id($0) }
                case "close":
                    queue.close(try #require(step.id))
                case "busy":
                    queue.setBusy(try #require(step.id), try #require(step.busy as Bool?))
                case "holds":
                    let path = try #require(step.path)
                    answer = .flag(queue.holdsCompose(route: RouteParser.flowOf(path)))
                    rows.check(OverlayRules.holdsCompose(path: path, openCount: queue.open.count), queue.holdsCompose(route: RouteParser.flowOf(path)), "\(name): the two spellings")
                case "closeAll":
                    queue.closeAll()
                default:
                    Issue.record("\(name): a step this suite does not know")
                }
                rows.check(answer, step.r, "\(name): the answer")
                rows.check(Self.shown(queue.open), step.open, "\(name): open")
                rows.check(Self.shown(queue.held), step.held, "\(name): held")
                rows.check(queue.isBusy, step.anyBusy, "\(name): busy")
            }
        }
        rows.report("OverlayQueue")
        for op in ["open", "hold", "compose", "release", "close", "busy", "holds", "closeAll"] {
            #expect(ops[op, default: 0] >= 3, "\(op) steps")
        }
    }
}
