import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias X = JSLevelingDatasetFixture
private typealias G = JSGamesFixture

/// utils/cricket.js (04 §2.19.1): the rows of 04 §5.18 that are its own
/// (check-timeprojgame's cricket match), the reading of a record the JS
/// reads more widely, then every row of `js-games-cricket.json`, which
/// holds what the web's own cricket.js answered for matches played turn by
/// turn. The grid and the turn's words are gameScorecard.js's, in
/// `GameScorecardTests`.
@Suite struct CricketTests {
    private static func cell(_ key: String, _ value: JSONValue) -> JSONValue {
        ["key": .string(key), "value": value]
    }

    private static func turn(_ index: JSONValue?, mine: [JSONValue] = [], opp: [JSONValue]? = nil) -> JSONValue {
        var round: JSONObject = ["fields": .array(mine)]
        if let index { round["index"] = index }
        if let opp { round["oppFields"] = .array(opp) }
        return .object(round)
    }

    private static func match(_ rounds: [JSONValue]) -> EntryValue {
        EntryValue(raw: ["rounds": .array(rounds)])
    }

    /// check-timeprojgame's match: three marks on 20 and one on 19, the
    /// other side two on 20, then a fourth on 20 while they are open on it.
    static let bench = match([
        turn(0, mine: [cell("n20", 3), cell("n19", 1)]),
        turn(1, opp: [cell("n20", 2)]),
        turn(2, mine: [cell("n20", 1)]),
    ])

    // MARK: - 04 §5.18

    @Test func theBenchMatch() {
        let state = Cricket.state(Self.bench)
        #expect(state.mine.marks["n20"] == 3)
        #expect(state.mine.marks["n19"] == 1)
        #expect(state.mine.points == 20)
        #expect(state.mine.closedCount == 1)
        #expect(!state.mine.allClosed)
        #expect(state.opp.marks["n20"] == 2)
        #expect(state.opp.points == 0)
        #expect(state.keys == Cricket.keys)
        #expect(Cricket.deriveResult(Self.bench) == .win)
        #expect(!Cricket.decided(Self.bench))
    }

    @Test func nothingClosedNoResult() {
        #expect(Cricket.deriveResult(Self.match([Self.turn(0, mine: [Self.cell("n20", 2)])])) == nil)
        #expect(Cricket.deriveResult(Self.match([])) == nil)
        #expect(Cricket.deriveResult(EntryValue()) == nil)
    }

    @Test func glyphsAndFaceValues() {
        #expect([0, 1, 2, 3, 7].map(Cricket.markGlyph) == ["", "\u{2571}", "\u{2715}", "\u{2298}", "\u{2298}"])
        #expect(Cricket.markGlyph(-2) == "")
        #expect(Cricket.faceValue("n17") == 17)
        #expect(Cricket.faceValue("bull") == 25)
        #expect(Cricket.faceValue("x") == 0)
        #expect(Cricket.targets == [20, 19, 18, 17, 16, 15])
        #expect(Cricket.keys == ["n20", "n19", "n18", "n17", "n16", "n15", "bull"])
        #expect(Cricket.marksToClose == 3)
    }

    // MARK: - The rules

    @Test func aMarkPastTheThirdScoresOnlyWhileTheOtherIsOpen() {
        // They close 20 first; then four on 20 close it for me and score nothing.
        let closed = Self.match([Self.turn(0, opp: [Self.cell("n20", 3)]), Self.turn(1, mine: [Self.cell("n20", 4)])])
        #expect(Cricket.state(closed).mine.points == 0)
        // The other way round: one past the third on an open 20 scores 20, the bull 25 a mark.
        let open = Self.match([Self.turn(0, mine: [Self.cell("n20", 4), Self.cell("bull", 5)])])
        #expect(Cricket.state(open).mine.points == 20 + 2 * 25)
        // Within a round the player's turn comes first: their close does not stop it.
        let both = Self.match([Self.turn(0, mine: [Self.cell("n20", 5)], opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(both).mine.points == 40)
        #expect(Cricket.state(both).opp.points == 0)
    }

    @Test func theWinCondition() {
        let all = Cricket.keys.map { Self.cell($0, 3) }
        // All closed and level: decided, and a win (the other has closed nothing).
        let mineAll = Self.match([Self.turn(0, mine: all)])
        #expect(Cricket.decided(mineAll))
        #expect(Cricket.deriveResult(mineAll) == .win)
        #expect(Cricket.state(mineAll).mine.allClosed)
        // Both all closed with level points: a draw.
        let level = Self.match([Self.turn(0, mine: all), Self.turn(1, opp: all)])
        #expect(Cricket.deriveResult(level) == .draw)
        // All closed but behind on points: not won; the leader takes it when called early.
        let behind = Self.match([Self.turn(0, opp: [Self.cell("n20", 5)]), Self.turn(1, mine: all)])
        #expect(!Cricket.decided(behind))
        #expect(Cricket.deriveResult(behind) == .loss)
    }

    @Test func turnsInIndexOrder() {
        // Out of order in the record: their close on 20 (index 0) comes first,
        // so my five on 20 (index 1) score nothing.
        let shuffled = Self.match([Self.turn(1, mine: [Self.cell("n20", 5)]), Self.turn(0, opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(shuffled).mine.points == 0)
        // A round with no index, null or "0" sorts at 0, before index 1, and ties keep their order.
        let loose = Self.match([Self.turn(1, mine: [Self.cell("n20", 4)]), Self.turn(nil, opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(loose).mine.points == 0)
        let text = Self.match([Self.turn(1, mine: [Self.cell("n20", 4)]), Self.turn("0", opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(text).mine.points == 0)
        let null = Self.match([Self.turn(1, mine: [Self.cell("n20", 4)]), Self.turn(.null, opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(null).mine.points == 0)
        // Narrower than the JS: an index that is no number sorts as 0 too.
        let junk = Self.match([Self.turn(1, mine: [Self.cell("n20", 4)]), Self.turn("x", opp: [Self.cell("n20", 3)])])
        #expect(Cricket.state(junk).mine.points == 0)
    }

    @Test func cellsReadAsTheJSReadsThem() {
        // Number(x) || 0, floored, at least 0: "2" is 2, 2.7 is 2, true is 1, [2] is 2, -1 is nothing.
        let read = Self.match([Self.turn(0, mine: [Self.cell("n20", "2"), Self.cell("n19", 2.7), Self.cell("n18", true), Self.cell("n17", [2]),
                                                   Self.cell("n16", -1), Self.cell("n15", "x"), Self.cell("bull", .null)])])
        let state = Cricket.state(read)
        #expect(Cricket.keys.map { state.mine.marks[$0] ?? -1 } == [2, 2, 1, 2, 0, 0, 0])
        // A cell for no target, with no key, or keyed by a member of Object.prototype changes nothing.
        let junk = Self.match([Self.turn(0, mine: [Self.cell("n14", 3), ["value": 3], Self.cell("constructor", 4), Self.cell("Bull", 3), .null, 5])])
        #expect(Cricket.state(junk) == Cricket.state(Self.match([])))
        // A key that is no string reads no target (the JS reads ["n20"] as n20: narrower on purpose).
        #expect(Cricket.state(Self.match([Self.turn(0, mine: [["key": ["n20"], "value": 3]])])).mine.closedCount == 0)
        // Rounds, fields and oppFields that are not lists are empty.
        #expect(Cricket.state(EntryValue(raw: ["rounds": "n20"])) == Cricket.state(Self.match([])))
        #expect(Cricket.state(Self.match([["index": 0, "fields": "x", "oppFields": 5]])) == Cricket.state(Self.match([])))
    }

    @Test func pointsPastAnInt() {
        // A record's integer of marks times a face value can pass what an Int holds; the JS holds a double.
        let huge = Self.match([Self.turn(0, mine: [Self.cell("n20", .int(Int.max))])])
        #expect(Cricket.state(huge).mine.points == (Double(Int.max) - 3) * 20)
        let infinite = Self.match([Self.turn(0, mine: [Self.cell("bull", "Infinity")])])
        #expect(Cricket.state(infinite).mine.points == .infinity)
        #expect(Cricket.state(infinite).mine.marks["bull"] == 3)
        #expect(Cricket.deriveResult(infinite) == .win)
    }

    @Test func faceValueReadsAsNumberDoes() {
        #expect(Cricket.faceValue("n2.5") == 2.5)
        #expect(Cricket.faceValue("n0x10") == 16)
        #expect(Cricket.faceValue("n 7 ") == 7)
        #expect(Cricket.faceValue("nInfinity") == 0)
        #expect(Cricket.faceValue("n") == 0)
        #expect(Cricket.faceValue("") == 0)
        #expect(Cricket.faceValue("nn20") == 0)
        #expect(Cricket.faceValue("20") == 20)
        // The JS cuts the first code unit, so an n with a combining mark is still cut.
        #expect(Cricket.faceValue("n\u{303}20") == 0)
    }

    // MARK: - The web's own answers

    @Test func everyFixtureRow() throws {
        let fixture = try G.load("js-games-cricket")
        var m = Mismatches()

        m.checkJSON(.array(Cricket.targets.map { .int($0) }), fixture["targets"], "CRICKET_TARGETS")
        m.checkJSON(.array(Cricket.keys.map(JSONValue.string)), fixture["keys"], "CRICKET_KEYS")
        m.check(Cricket.marksToClose, try F.int(fixture["marksToClose"]), "MARKS_TO_CLOSE")
        for row in try F.lists(fixture["face"]) {
            let key = try F.string(row[0])
            m.checkJSON(G.num(Cricket.faceValue(key)), row[1], "faceValue(\(key))")
        }
        for row in try F.lists(fixture["glyphs"]) {
            let count = try F.int(row[0])
            m.checkText(Cricket.markGlyph(count), try F.string(row[1]), "markGlyph(\(count))")
        }

        for (at, match) in try F.rows(fixture["matches"]).enumerated() {
            let rounds = try F.list(match["rounds"])
            for (k, step) in try F.lists(match["steps"]).enumerated() {
                let session = EntryValue(raw: ["rounds": .array(Array(rounds.prefix(k)))])
                let state = Cricket.state(session)
                let name = "match \(at) after \(k) rounds"
                m.checkJSON(Self.side(state.mine), step[0], "\(name) mine")
                m.checkJSON(Self.side(state.opp), step[1], "\(name) opp")
                m.check(Cricket.decided(session), try F.bool(step[2]), "\(name) cricketDecided")
                m.check(Cricket.deriveResult(session)?.rawValue, step[3].stringValue, "\(name) deriveCricketResult")
                m.check(state.keys, Cricket.keys, "\(name) keys")
            }
        }
        m.report("cricket.js")
        G.note("cricket.js", m)
        #expect(m.checked > 2000, "the cricket fixture has lost rows (\(m.checked) checked)")
    }

    /// A side as the exporter writes one: [marks on n20 … bull, points,
    /// closedCount, allClosed].
    private static func side(_ s: CricketSide) -> JSONValue {
        [.array(Cricket.keys.map { .int(s.marks[$0] ?? -1) }), G.num(s.points), .int(s.closedCount), .bool(s.allClosed)]
    }
}
