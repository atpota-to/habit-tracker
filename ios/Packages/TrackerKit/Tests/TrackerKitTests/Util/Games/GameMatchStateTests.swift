import Foundation
import Testing
import TrackerKit

/// 12 §8.4, §13: `GameMatchState`, the state and words of
/// `hooks/useGameMatch.js` and `game/GameFoot.jsx`: one write at a time, the
/// one held discard Undo per tracker, the toasts' words and the foot's,
/// against the spec's words and what the web's own hook and foot did
/// (`js-page-state-match.json`), the sequences replayed through the order
/// of calls `GameMatchState.swift`'s header gives the view model.
@Suite struct GameMatchStateTests {
    private typealias X = JSPageStateFixture
    private typealias F = JSAnalyticsFixture

    private static let uri = "at://did:plc:test/to.atpota.tracker.game/g1"

    private static func game(_ value: JSONObject, rkey: String = "g1") -> TrackerRef {
        JSGoalsFixture.tracker("game", value, rkey: rkey)
    }

    private static func match(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static let scrabble = game([
        "name": "Scrabble", "format": "versus", "resultMode": "derived",
        "roundFields": [["key": "pts", "label": "Points", "type": "number", "scale": 0]],
        "scoring": ["key": "pts", "aggregation": "sum", "direction": "high"],
    ])

    private static func points(_ mine: Int, _ theirs: Int? = nil) -> JSONValue {
        var round: JSONObject = ["index": 0, "fields": [["key": "pts", "value": .int(mine)]]]
        if let theirs { round["oppFields"] = [["key": "pts", "value": .int(theirs)]] }
        return .object(round)
    }

    // MARK: - One write at a time

    @Test func aSecondWriteWhileOneRunsIsRefused() {
        var state = GameMatchState()
        #expect(!state.busy)
        #expect(state.startWrite() && state.busy)
        #expect(!state.startWrite() && state.busy)
        state.finishWrite()
        #expect(!state.busy && state.startWrite())
    }

    // MARK: - The one held discard Undo per tracker

    @Test func oneDiscardUndoIsHeldPerTracker() {
        var state = GameMatchState()
        #expect(state.forgetDiscard(Self.uri) == nil)
        state.holdDiscard(Self.uri, toast: 4)
        state.holdDiscard("at://other", toast: 5)
        #expect(state.forgetDiscard(Self.uri) == 4)
        #expect(state.forgetDiscard(Self.uri) == nil)
        #expect(state.forgetDiscard("at://other") == 5)
        #expect(state.forgetDiscard(nil) == nil && state.forgetDiscard("") == nil)
    }

    @Test func undoAndTheTimerLetItGo() {
        var state = GameMatchState()
        state.holdDiscard(Self.uri, toast: 1)
        state.discardUndone(Self.uri)
        #expect(state.discardToasts.isEmpty)
        // A newer toast outlives the older one's timer.
        state.holdDiscard(Self.uri, toast: 2)
        state.holdDiscard(Self.uri, toast: 3)
        state.discardExpired(Self.uri, toast: 2)
        #expect(state.discardToasts == [Self.uri: 3])
        state.discardExpired(Self.uri, toast: 3)
        #expect(state.discardToasts.isEmpty)
        #expect(GameMatchState.discardHold == .milliseconds(6000))
    }

    // MARK: - The matches

    @Test func theMatchInPlayAndTheCurrentOne() {
        let done = Self.match("m0", ["date": "2026-10-17", "createdAt": "2026-10-17T19:00:00Z", "endedAt": "x", "rounds": []])
        let live = Self.match("m1", ["date": "2026-10-18", "createdAt": "2026-10-18T19:00:00Z", "rounds": []])
        #expect(GameMatchState.live([done, live])?.rkey == "m1")
        #expect(GameMatchState.live([done]) == nil)
        #expect(GameMatchState.current([done, live], Self.match("m0", [:]))?.value["endedAt"] == "x")
        #expect(GameMatchState.current([done], live) == nil && GameMatchState.current([done], nil) == nil)
    }

    @Test func theRoundADeleteTakesOut() {
        let rounds: [JSONValue] = [["index": 2, "fields": []], ["index": "0", "fields": [["key": "a", "value": 1]]], ["fields": []], 5, .null]
        let m = Self.match("m1", ["rounds": .array(rounds)])
        // In play order: "0" and the two with none (as 0) and 5 and null (as 0), then 2.
        #expect(GameMatchState.removedRound(m, index: 0)?.json == rounds[1])
        #expect(GameMatchState.removedRound(m, index: 1)?.json == rounds[2])
        // 5 is a round to the JS (truthy), an empty one; null is none.
        #expect(GameMatchState.removedRound(m, index: 2)?.json == [:])
        #expect(GameMatchState.removedRound(m, index: 3) == nil)
        #expect(GameMatchState.removedRound(m, index: 4)?.json == rounds[0])
        #expect(GameMatchState.removedRound(m, index: 5) == nil && GameMatchState.removedRound(m, index: -1) == nil)
        #expect(GameMatchState.removedRound(nil, index: 0) == nil)
    }

    @Test func undoPutsTheRoundBackInItsPlace() {
        let removed = GameRound(raw: ["index": 1, "fields": [["key": "pts", "value": 11]]])
        let now = Self.match("m1", ["rounds": [["index": 0, "fields": [["key": "pts", "value": 10]]], ["index": 1, "fields": [["key": "pts", "value": 12]]]]])
        #expect(GameMatchState.restoreOps(now, removed: removed, index: 1) == [
            .edit(index: 1, round: GameRound(raw: ["fields": [["key": "pts", "value": 11]]])),
            .add(round: GameRound(raw: ["fields": [["key": "pts", "value": 12]]])),
        ])
    }

    // MARK: - The words (12 §8.4)

    @Test func theToastsWords() {
        #expect(GameMatchState.discardedWords == ToastWords("Match discarded", .info, ttl: .milliseconds(6000), action: "Undo"))
        #expect(GameMatchState.roundDeletedWords(index: 2) == ToastWords("Round 3 deleted", .info, ttl: .milliseconds(6000), action: "Undo"))
    }

    @Test func howAMatchEnded() {
        let locale = X.enUS
        let won = Self.match("m1", ["rounds": .array([Self.points(112, 98)]), "opponent": "Sam", "result": "win"])
        #expect(GameMatchState.endWords(Self.scrabble, won, locale: locale) == ToastWords("Won 112 to 98 against Sam", .success, ttl: .milliseconds(3500)))
        let solo = Self.game(["format": "solo", "roundFields": [["key": "pts", "type": "number"]], "scoring": ["key": "pts", "aggregation": "sum"]])
        #expect(GameMatchState.endWords(solo, Self.match("m1", ["rounds": .array([Self.points(72)])]), locale: locale).message == "Match over, 72")
        #expect(GameMatchState.endWords(solo, Self.match("m1", ["rounds": []]), locale: locale).message == "Match over")
        // The opponent only beside a result; a result with no word is left out.
        #expect(GameMatchState.endWords(Self.scrabble, Self.match("m1", ["rounds": .array([Self.points(3, 4)]), "opponent": " Ada "]), locale: locale).message == "Match over, 3 to 4")
        #expect(GameMatchState.endWords(Self.scrabble, Self.match("m1", ["rounds": .array([Self.points(3, 4)]), "opponent": "Ada", "result": "forfeit"]), locale: locale).message == "3 to 4 against Ada")
        #expect(GameMatchState.endWords(Self.scrabble, nil, locale: locale).message == "Match over")
    }

    @Test func theFootsWords() {
        let live = Self.match("m1", ["rounds": .array([Self.points(12, 9)]), "opponent": "Sam"])
        #expect(GameMatchState.endLabel(Self.scrabble, live) == "End as a win")
        #expect(GameMatchState.endLabel(Self.scrabble, Self.match("m1", ["rounds": .array([Self.points(1, 9)])])) == "End as a loss")
        #expect(GameMatchState.endLabel(Self.scrabble, Self.match("m1", ["rounds": .array([Self.points(9, 9)])])) == "End as a draw")
        let manual = Self.game(["name": "Chess", "format": "versus", "resultMode": "manual"])
        #expect(GameMatchState.endAsks(manual) && !GameMatchState.endAsks(Self.scrabble))
        #expect(GameMatchState.endLabel(manual, live) == "End the match")
        #expect(GameMatchState.endSheetLine(Self.scrabble, live, locale: X.enUS) == "12 to 9 against Sam")
        #expect(GameMatchState.endSheetLine(manual, Self.match("m1", ["opponent": "  "]), locale: X.enUS) == nil)
        #expect(GameMatchState.playingLine(live) == "A match against Sam is in play.")
        #expect(GameMatchState.playingLine(Self.match("m1", ["opponent": "Them"])) == "A match is in play.")
        #expect(GameMatchState.playingLine(Self.match("m1", [:])) == "A match is in play.")
        #expect(GameMatchState.playingLine(nil) == "")
        #expect(GameMatchState.logPastLabel(manual) == "Log a past one: a match of Chess")
        #expect(GameMatchState.logPastLabel(Self.game([:])) == "Log a past one: a match of the game")
    }

    // MARK: - The web's own

    @Test func endsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-match")
        let games = try F.list(fixture["games"]).map { try X.tracker($0) }
        var rows = Mismatches()
        for row in try F.rows(fixture["end"]) {
            let t = games[try F.int(row["g"])]
            let want = try X.toast(row["toast"])
            let got = try F.bool(row["ok"]) ? GameMatchState.endWords(t, try X.entry(row["done"]), locale: X.enUS) : nil
            rows.check(X.line(got), X.line(want), "end \(row)")
        }
        rows.report("useGameMatch.end")
        X.note("useGameMatch.end", rows)
    }

    @Test func deletesRoundsAsTheWeb() throws {
        let fixture = try X.load("js-page-state-match")
        var rows = Mismatches()
        for row in try F.rows(fixture["rounds"]) {
            let before = try X.entry(row["before"])
            let index = try F.int(row["index"])
            let removed = GameMatchState.removedRound(before, index: index)
            let toast = try F.bool(row["ok"]) && removed != nil ? GameMatchState.roundDeletedWords(index: index) : nil
            rows.check(X.line(toast), X.line(try X.toast(row["toast"])), "toast \(row)")
            var ops: JSONValue = .null
            if let removed, toast != nil {
                ops = .array(try X.entry(row["now"]).map { GameMatchState.restoreOps($0, removed: removed, index: index).map(Self.json) } ?? [])
            }
            rows.check(ops, row["ops"] ?? .null, "ops \(row)")
        }
        rows.report("useGameMatch.deleteRound")
        X.note("useGameMatch.deleteRound", rows)
    }

    @Test func theFootAsTheWeb() throws {
        let fixture = try X.load("js-page-state-match")
        let games = try F.list(fixture["games"]).map { try X.tracker($0) }
        var rows = Mismatches()
        for row in try F.rows(fixture["foot"]) {
            let t = games[try F.int(row["g"])]
            let live = GameMatchState.live(try X.entries(row["entries"]))
            let at = "foot \(row)"
            rows.check(live?.rkey, row["live"]?.stringValue, at)
            rows.check(live.map { GameMatchState.endLabel(t, $0) } ?? "Start a match", try F.string(row["primary"]), at)
            rows.check(live == nil ? GameMatchState.logPastLabel(t) : nil, row["past"]?.stringValue, at)
            rows.check(GameMatchState.playingLine(live), try F.string(row["status"]), at)
            rows.check(live.flatMap { GameMatchState.endSheetLine(t, $0, locale: X.enUS) }, row["endSheet"]?.stringValue, at)
        }
        rows.report("GameFoot")
        X.note("GameFoot", rows)
    }

    @Test func sequencesAsTheWeb() throws {
        let fixture = try X.load("js-page-state-match")
        let games = try F.list(fixture["games"]).map { try X.tracker($0) }
        var rows = Mismatches()
        for (n, seq) in try F.rows(fixture["sequences"]).enumerated() {
            var page = Page(tracker: games[1])
            let after = try F.rows(seq["after"])
            for (i, step) in try F.rows(seq["steps"]).enumerated() {
                try page.run(step, at: i)
                let want = after[i]
                let at = "sequence \(n) step \(i) \(step)"
                rows.check(JSONValue.array(page.answers), want["answers"] ?? .null, at)
                rows.check(page.state.busy, try F.bool(want["busy"]), at)
                rows.check(page.pushed, try F.list(want["pushed"]).map { try F.int($0) }, at)
                rows.check(page.dismissed, try F.list(want["dismissed"]).map { try F.int($0) }, at)
                rows.check(page.calls, try F.list(want["calls"]).map { try F.string($0) }, at)
                page.answers = []
                page.calls = []
            }
            while !page.held.isEmpty { page.release() }
            rows.check(page.toasts.map(X.line), try F.list(seq["toasts"]).map { X.line(try X.toast($0)) }, "sequence \(n) toasts")
        }
        rows.report("useGameMatch sequences")
        X.note("useGameMatch sequences", rows)
    }

    private static func json(_ op: RoundRestoreOp) -> JSONValue {
        switch op {
        case let .edit(index, round): ["op": "edit", "index": .int(index), "round": round.json]
        case let .add(round): ["op": "add", "round": round.json]
        }
    }

    // MARK: - A page, as GameMatchState.swift's header has the view model drive it

    /// One game tracker's page: its matches as a store stand-in holds them
    /// (as the exporter's: a write to a match that is gone is refused), the
    /// toasts pushed and dismissed, a clock for the discard timer, and the
    /// writes held open until released.
    private struct Page {
        let tracker: TrackerRef
        var state = GameMatchState()
        let live = GameMatchStateTests.match("m1", ["trackerKind": "game", "date": "2026-10-18", "createdAt": "2026-10-18T19:00:00.000Z", "rounds": []])
        var entries: [EntryRef]
        var nextToast = 1
        var toasts: [ToastWords] = []
        var pushed: [Int] = []
        var dismissed: [Int] = []
        /// The discard toasts, with the match each one's Undo puts back.
        var discarded: [Int: EntryRef] = [:]
        var now = 0
        var timers: [(at: Int, order: Int, toast: Int)] = []
        var timerCount = 0
        var held: [Write] = []
        var answers: [JSONValue] = []
        var calls: [String] = []

        enum Write {
            case start(step: Int)
            case add(step: Int, ok: Bool)
            case end(step: Int, ok: Bool)
            case discard(step: Int, kept: EntryRef)
        }

        init(tracker: TrackerRef) {
            self.tracker = tracker
            entries = [live]
        }

        mutating func run(_ step: JSONObject, at place: Int) throws {
            let hold = step["hold"] == .bool(true)
            switch try JSAnalyticsFixture.string(step["do"]) {
            case "start":
                guard state.startWrite() else { return refuse(place) }
                if let id = state.forgetDiscard(tracker.uri) { dismissed.append(id) }
                calls.append("startGameSession")
                write(.start(step: place), hold: hold)
            case "add":
                guard state.startWrite() else { return refuse(place) }
                calls.append("addGameRound")
                write(.add(step: place, ok: there), hold: hold)
            case "end":
                guard state.startWrite() else { return refuse(place) }
                calls.append("endGameSession")
                write(.end(step: place, ok: there), hold: hold)
            case "discard":
                guard state.startWrite() else { return refuse(place) }
                let session = step["gone"] == .bool(true) ? GameMatchStateTests.match("gone", [:]) : live
                guard let kept = GameMatchState.current(entries, session) else {
                    state.finishWrite()
                    return answers.append(["step": .int(place), "answer": ["ok": false]])
                }
                calls.append("deleteGameSession")
                entries.removeAll { $0.rkey == kept.rkey }
                write(.discard(step: place, kept: kept), hold: hold)
            case "drop":
                if let id = state.forgetDiscard(tracker.uri) { dismissed.append(id) }
            case "undo":
                let id = try JSAnalyticsFixture.int(step["toast"])
                guard let kept = discarded[id], pushed.contains(id), !dismissed.contains(id) else { return }
                state.discardUndone(tracker.uri)
                calls.append("restoreEntry")
                entries = [kept]
            case "release":
                release()
            case "advance":
                advance(try JSAnalyticsFixture.int(step["ms"]))
            default:
                Issue.record("a step \(step)")
            }
        }

        private var there: Bool {
            entries.contains { $0.rkey == live.rkey }
        }

        private mutating func refuse(_ place: Int) {
            answers.append(["step": .int(place), "answer": ["ok": false]])
        }

        private mutating func write(_ w: Write, hold: Bool) {
            if hold { held.append(w) } else { finish(w) }
        }

        mutating func release() {
            guard !held.isEmpty else { return }
            finish(held.removeFirst())
        }

        /// The write has answered: what the hook does after its `await`.
        private mutating func finish(_ w: Write) {
            switch w {
            case let .start(step):
                answers.append(["step": .int(step), "answer": ["ok": true, "rkey": "m2"]])
            case let .add(step, ok):
                answers.append(["step": .int(step), "answer": ["ok": .bool(ok)]])
            case let .end(step, ok):
                if ok { push(GameMatchState.endWords(tracker, GameMatchState.current(entries, live), locale: JSPageStateFixture.enUS)) }
                answers.append(["step": .int(step), "answer": ["ok": .bool(ok)]])
            case let .discard(step, kept):
                if let id = state.forgetDiscard(tracker.uri) { dismissed.append(id) }
                let id = push(GameMatchState.discardedWords)
                discarded[id] = kept
                state.holdDiscard(tracker.uri, toast: id)
                timerCount += 1
                timers.append((now + 6000, timerCount, id))
                answers.append(["step": .int(step), "answer": ["ok": true]])
            }
            state.finishWrite()
        }

        @discardableResult
        private mutating func push(_ words: ToastWords) -> Int {
            let id = nextToast
            nextToast += 1
            toasts.append(words)
            pushed.append(id)
            return id
        }

        private mutating func advance(_ ms: Int) {
            let until = now + ms
            while let due = timers.filter({ $0.at <= until }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
                timers.removeAll { $0.order == due.order }
                now = due.at
                state.discardExpired(tracker.uri, toast: due.toast)
            }
            now = until
        }
    }
}
