// A game's scorecard and its presets: `src/utils/gameScorecard.js` and
// `src/constants/gamePresets.js` (docs/ios/port/04-utils-core.md §2.19.3,
// §2.19.4, §3.9, vectors §5.18; check-timeprojgame's games groups). The rows
// marked Node were computed by Node 22 from the web modules as they are
// (K2.4's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GameScorecardTests {
    typealias F = GameFixtures
    static let en = Locale(identifier: "en_US")
    static let sc = Scorecard(locale: en)
    static let points = Scorecard.roundFields(F.night)
    static let hole = Scorecard.roundFields(F.golf)

    static func round(_ raw: JSONObject) -> GameRound { GameRound(raw: raw) }
    static func cell(_ key: String, _ value: Int) -> JSONValue { ["key": .string(key), "value": .int(value)] }
    static func value(_ e: EntryRef) -> EntryValue { EntryValue(raw: e.value) }

    // MARK: The round form

    @Test func aRoundAgainstSomeone() {
        let f = Self.points
        #expect(Scorecard.blankRound(f) == RoundDraft(mine: ["points": .text("")], opp: ["points": .text("")]))
        #expect(Scorecard.roundFromDraft(f, Scorecard.blankRound(f), locale: Self.en) == nil)
        let both = RoundDraft(mine: ["points": .text("44")], opp: ["points": .text("38")])
        #expect(Scorecard.roundFromDraft(f, both, locale: Self.en)
            == Self.round(["fields": [Self.cell("points", 44)], "oppFields": [Self.cell("points", 38)]]))
        #expect(Scorecard.roundFromDraft(f, RoundDraft(mine: ["points": .text("44")], opp: ["points": .text("")]), locale: Self.en)
            == Self.round(["fields": [Self.cell("points", 44)]]))
        #expect(Scorecard.roundFromDraft(f, both, versus: false, locale: Self.en) == Self.round(["fields": [Self.cell("points", 44)]]))
        // Theirs alone still makes a round, with nothing on my side.
        #expect(Scorecard.roundFromDraft(f, RoundDraft(opp: ["points": .text("38")]), locale: Self.en)
            == Self.round(["fields": [], "oppFields": [Self.cell("points", 38)]]))
        #expect(Scorecard.roundErrors(f, RoundDraft(mine: ["points": .text("abc")], opp: ["points": .text("3")]), locale: Self.en)
            == RoundErrors(mine: ["points"], opp: []))
    }

    @Test func aHoleOfGolf() throws {
        let f = Self.hole
        let typed: [String: RowDraftValue] = ["hole": .text("3"), "strokes": .text("4,5"), "note": .text(" Windy "),
                                              "water": .flag(true)]
        let made = try #require(Scorecard.roundFromDraft(f, RoundDraft(mine: typed), versus: false, locale: Self.en))
        #expect(made == Self.round(["fields": [Self.cell("hole", 3), Self.cell("strokes", 45),
                                               ["key": "note", "text": "Windy"], Self.cell("water", 1)]]))
        #expect(Scorecard.roundToDraft(f, made).mine
            == ["hole": .text("3"), "strokes": .text("4.5"), "note": .text("Windy"), "water": .flag(true)])
        #expect(Self.sc.sideWords(f, made.fields) == "Hole 3 · Strokes 4.5 · Note Windy · In the water")
        #expect(Scorecard.blankRound(f).mine["water"] == .flag(false))
        #expect(Scorecard.roundToDraft(f, nil)
            == RoundDraft(mine: Scorecard.blankRound(f).mine, opp: Scorecard.blankRound(f).opp))
    }

    @Test func typedNumbers() {
        for (raw, want) in [("7.5", 7.5), ("", nil), ("1e3", nil),
                            // Node: one decimal comma, grouped as English does, no plus.
                            ("1,500", 1500), ("12,000", 12000), ("1,500,000", 1_500_000),
                            ("7,5", 7.5), ("1,2,3", nil), (".5", 0.5), ("5.", nil), ("-4", -4), ("+4", nil), (" 12 ", 12),
                            ("٣", nil), ("-", nil), (".", nil), ("1.2.3", nil),
                            (String(repeating: "9", count: 400), nil)] as [(String, Double?)] {
            #expect(Scorecard.parseNumber(.text(raw), locale: Self.en, places: 1) == want, "\(raw.prefix(8))")
        }
        #expect(Scorecard.parseNumber(nil, locale: Self.en) == nil && Scorecard.parseNumber(.flag(true), locale: Self.en) == nil)
    }

    /// Node: a rating is stored whole whatever its scale, a duration at its
    /// own, a choice as picked, and a text up to 300 units.
    @Test func everyColumnType() throws {
        let f = [FieldDef(raw: ["key": "a", "label": "A", "type": "rating", "scale": 2]),
                 FieldDef(raw: ["key": "b", "label": "B", "type": "duration", "scale": 1]),
                 FieldDef(raw: ["key": "c", "label": "C", "type": "choice"]),
                 FieldDef(raw: ["key": "t", "label": "T", "type": "text"])]
        let long = " " + String(repeating: "x", count: 400)
        let made = try #require(Scorecard.roundFromDraft(f, RoundDraft(mine: [
            "a": .text("4.5"), "b": .text("1.25"), "c": .text(" Red "), "t": .text(long)]), locale: Self.en))
        #expect(made.raw["fields"] == [Self.cell("a", 5), Self.cell("b", 13), ["key": "c", "choice": " Red "],
                                       ["key": "t", "text": .string(String(repeating: "x", count: 300))]])
        let stored = Self.round(["fields": [Self.cell("a", 4), Self.cell("b", 15), ["key": "c", "choice": "Red"]],
                                 "oppFields": .null])
        let blank: [String: RowDraftValue] = ["a": .text(""), "b": .text(""), "c": .text(""), "t": .text("")]
        #expect(Scorecard.roundToDraft(f, stored)
            == RoundDraft(mine: ["a": .text("4"), "b": .text("1.5"), "c": .text("Red"), "t": .text("")], opp: blank))
        // Only a number, a rating or a duration can be wrong, and only on a side that is asked.
        let wrong = RoundDraft(mine: ["a": .text("x"), "b": .text(" "), "c": .text("x"), "t": .text("x")],
                               opp: ["a": .text("x")])
        #expect(Scorecard.roundErrors(f, wrong, versus: false, locale: Self.en) == RoundErrors(mine: ["a"], opp: []))
        #expect(Scorecard.roundErrors(f, wrong, locale: Self.en) == RoundErrors(mine: ["a"], opp: ["a"]))
    }

    @Test func aSideInWords() {
        let one = [FieldDef(raw: ["key": "p", "label": "Points", "type": "number", "unit": "pts"])]
        #expect(Self.sc.sideWords(one, [FieldValue(raw: ["key": "p", "value": 1234])]) == "1,234 pts") // Node
        #expect(Self.sc.sideWords(one, []) == "" && Self.sc.sideWords(one, nil) == "")
        let two = [FieldDef(raw: ["key": "p", "label": "Points", "type": "number"]),
                   FieldDef(raw: ["key": "w", "label": "W", "type": "toggle"])]
        // Node: a cell with no value reads 0; a yes or no that is off says nothing.
        #expect(Self.sc.sideWords(two, [FieldValue(raw: ["key": "p"]), FieldValue(raw: ["key": "w", "value": 0])])
            == "Points 0")
    }

    // MARK: A match

    static let sam = F.match("m", [F.round(0, "points", 44, 38), F.round(1, "points", 29, 35)], ["opponent": "Sam"])

    @Test func totalsAndRounds() {
        #expect(Self.sc.matchTotals(F.night, Self.value(Self.sam))
            == MatchTotals(mine: 73, opp: 73, mineText: "73", oppText: "73", line: "73 to 73"))
        let rows = Self.sc.roundRows(F.night, Self.value(Self.sam))
        #expect(rows.map(\.n) == [1, 2] && rows.map(\.index) == [0, 1])
        #expect(rows.map(\.mine) == ["44", "29"] && rows.map(\.opp) == ["38", "35"])
        #expect(rows[1].round.oppFields?.first?.value == 35)
        #expect(Scorecard.matchHead(F.night, Self.value(Self.sam)) == "vs Sam")
        #expect(Scorecard.oppName(Self.value(Self.sam)) == "Sam")
        #expect(Scorecard.oppName(Self.value(F.match("x", []))) == "Them")
        #expect(Scorecard.matchHead(F.golf, Self.value(F.match("g", []))) == "Solo")
        #expect(Scorecard.matchHead(F.night, nil) == "Against someone")
        #expect(Scorecard.totalUnit(F.night) == "points" && Scorecard.totalUnit(F.cricket) == "points")
        // Node: nothing to add up, solo, a count, and cricket's points.
        #expect(Self.sc.matchTotals(F.night, nil) == MatchTotals(mine: nil, opp: nil, mineText: "", oppText: "", line: ""))
        let golf = F.match("g", [["index": 0, "fields": [Self.cell("strokes", 45)]]])
        #expect(Self.sc.matchTotals(F.golf, Self.value(golf)).line == "4.5")
        let count = F.tracker(["scoring": ["aggregation": "count"], "format": "versus"])
        #expect(Self.sc.matchTotals(count, Self.value(F.match("c", [[:], [:]]))).line == "2 to 2")
        #expect(Scorecard.totalUnit(count) == "rounds" && Scorecard.totalUnit(F.golf) == "strokes")
        #expect(Self.sc.matchTotals(F.cricket, CricketTests.bench).line == "20 to 0")
        #expect(Self.sc.roundRows(F.night, nil) == [])
    }

    /// Node: a turn reads its marks, and rounds go by index, one with none
    /// taking its place in the list.
    @Test func turnsAsRows() {
        let turns: JSONObject = ["rounds": [
            ["index": 4, "fields": [Self.cell("n20", 2), Self.cell("bull", 1), Self.cell("zz", 2)]],
            ["oppFields": [Self.cell("n15", 3)]]]]
        let rows = Self.sc.roundRows(F.cricket, EntryValue(raw: turns))
        #expect(rows.map(\.index) == [0, 4] && rows.map(\.n) == [1, 2])
        #expect(rows.map(\.mine) == ["", "20 ×2 · Bull ×1"] && rows.map(\.opp) == ["15 ×3", ""])
    }

    // MARK: Cricket's grid

    @Test func theGrid() throws {
        let grid = Scorecard.cricketGrid(CricketTests.bench, pending: ["n19": 2])
        #expect(grid.rows.map(\.label) == ["20", "19", "18", "17", "16", "15", "Bull"])
        let r20 = grid.rows[0], r19 = grid.rows[1]
        #expect(r20.mine == .init(marks: 3, glyph: "⊘", closed: true, words: "Closed"))
        #expect(r20.opp == .init(marks: 2, glyph: "✕", closed: false, words: "2 marks"))
        #expect(r20.scores && r20.pending == 0)
        #expect(r19.pending == 2 && r19.mine == .init(marks: 1, glyph: "╱", closed: false, words: "1 mark"))
        #expect(grid.mine == .init(points: 20, closed: 1, allClosed: false))
        #expect(grid.opp == .init(points: 0, closed: 0, allClosed: false))
        // Node: for the other thrower it is my marks that say what scores.
        #expect(Scorecard.cricketGrid(CricketTests.bench, pending: [:], thrower: .opp).rows.map(\.scores)
            == [false, true, true, true, true, true, true])
        #expect(Scorecard.cricketGrid(nil, pending: ["bull": -1]).rows.allSatisfy { $0.pending == 0 && $0.scores })
    }

    @Test func cricketWords() {
        #expect(Scorecard.pendingWords(["n20": 2, "bull": 1]) == "20 ×2 and Bull ×1")
        #expect(Scorecard.pendingWords(["bull": 1, "n15": 3, "n20": 2, "n19": 0]) == "20 ×2, 15 ×3 and Bull ×1")
        #expect(Scorecard.pendingWords(["n17": 1]) == "17 ×1" && Scorecard.pendingWords([:]) == "")
        #expect(Scorecard.cricketTurnWords([FieldValue(raw: ["key": "n17", "value": 2])]) == "17 ×2")
        #expect(Scorecard.cricketTurnWords([]) == "" && Scorecard.cricketTurnWords(nil) == "")
        #expect([0, 5, 1, 2, 3, -1].map(Scorecard.marksWords)
            == ["No marks", "Closed", "1 mark", "2 marks", "Closed", "No marks"])
    }

    // MARK: The record

    static func ended(_ rkey: String, _ opp: String, _ a: Int, _ b: Int, _ result: String) -> EntryRef {
        F.match(rkey, [F.round(0, "points", a, b)], ["opponent": .string(opp), "endedAt": "x", "result": .string(result)])
    }
    static let nights = [ended("1", "Sam", 131, 108, "win"), ended("2", "Ada", 66, 85, "loss"),
                         ended("3", "Sam", 70, 70, "draw"), F.match("live", [], ["opponent": "Sam"])]

    @Test func recordAndHeadToHead() {
        let rows = Self.sc.recordRows(F.night, Self.nights)
        #expect(rows.map(\.label) == ["Played", "Won, lost, drew", "Won", "Best"])
        #expect(rows.map(\.value) == ["3", "1–1–1", "50%", "131 points"])
        #expect(Self.sc.recordRows(F.night, [F.match("live", [])]) == [])
        let h = Self.sc.headToHeadRows(F.night, Self.nights)
        #expect(h == [RecordRow(label: "vs Sam", value: "1–0–1", games: 2), RecordRow(label: "vs Ada", value: "0–1", games: 1)])
        // Node: a low game, ended with no result.
        let golf = F.tracker(["format": "solo", "scoring": ["key": "s", "direction": "low"],
                              "roundFields": [["key": "s", "label": "Strokes"]]])
        #expect(Self.sc.recordRows(golf, [F.entry("a", ["endedAt": "x", "rounds": [["fields": [Self.cell("s", 72)]]]])])
            == [RecordRow(label: "Played", value: "1"), RecordRow(label: "Best (lowest)", value: "72 strokes")])
    }

    @Test func opponentsNamedBefore() {
        let dated = Self.nights.enumerated().map { i, e in
            F.entry(e.rkey, e.value.merging(["startedAt": .string("2026-10-1\(i)T10:00:00Z")]) { $1 })
        }
        #expect(Scorecard.recentOpponents(dated) == ["Sam", "Ada"])
        // Node: four at most, trimmed; `createdAt` stands in; a name once whatever its case.
        let six = (1 ... 6).map { F.entry("e\($0)", ["opponent": .string(" P\($0) "), "createdAt": .string("2026-10-0\($0)")]) }
        #expect(Scorecard.recentOpponents(six) == ["P6", "P5", "P4", "P3"])
        #expect(Scorecard.recentOpponents([F.entry("a", ["opponent": "Zoë", "startedAt": "2"]),
                                           F.entry("b", ["opponent": "ZOË", "startedAt": "1"]),
                                           F.entry("c", ["opponent": "  ", "startedAt": "3"])], limit: 2) == ["Zoë"])
    }

    // MARK: A deleted round

    @Test func puttingARoundBack() {
        let a = Self.round(["index": 0, "fields": [Self.cell("p", 1)]])
        let b = Self.round(["index": 1, "fields": [Self.cell("p", 2)]])
        let c = Self.round(["index": 1, "fields": [Self.cell("p", 3)]])
        func body(_ v: Int) -> GameRound { Self.round(["fields": [Self.cell("p", v)]]) }
        #expect(Scorecard.restoreRoundOps(current: [a, c], removed: b, index: 1)
            == [.edit(index: 1, round: body(2)), .add(round: body(3))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: 1) == [.add(round: body(2))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: nil, index: 0) == [])
        // Node: a round like its neighbour needs no edit; past the end or nowhere is the end; no
        // cell without a key, theirs kept.
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: 0)
            == [.edit(index: 0, round: body(2)), .add(round: body(1))])
        #expect(Scorecard.restoreRoundOps(current: [a, a], removed: a, index: 0) == [.add(round: body(1))])
        #expect(Scorecard.restoreRoundOps(current: [], removed: b, index: -2) == [.add(round: body(2))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: nil) == [.add(round: body(2))])
        let messy = Self.round(["index": 1, "fields": [Self.cell("p", 2), ["value": 3], .null],
                                "oppFields": [Self.cell("p", 4)]])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: messy, index: 9)
            == [.add(round: Self.round(["fields": [Self.cell("p", 2)], "oppFields": [Self.cell("p", 4)]]))])
    }

    // MARK: Settings

    @Test func locks() {
        #expect(!Scorecard.gameLocks(F.night, count: 0).format && Scorecard.gameLocks(F.night, count: 3).format)
        #expect(Scorecard.gameLocks(F.cricket, count: 2).cricket && !Scorecard.gameLocks(F.night, count: 2).cricket)
        #expect(Scorecard.gameLocks(F.night, count: 1).words == "Fixed once you play: 1 match is scored this way.")
        #expect(Scorecard.gameLocks(F.night, count: 2).words == "Fixed once you play: 2 matches are scored this way.")
        #expect(Scorecard.gameLocks(F.night, count: -1) == GameLocks(count: 0, format: false, cricket: false, words: ""))
    }

    @Test func whoDecides() {
        #expect(Scorecard.resultModes(format: "solo").map(\.value) == ["manual", "none"])
        let versus = Scorecard.resultModes(format: "versus")
        #expect(versus.map(\.value) == ["derived", "manual", "none"])
        #expect(versus.map(\.label) == ["The scores", "I pick it", "No result"])
        #expect(versus.allSatisfy { $0.label.count <= 10 })
        #expect(Scorecard.results.map(\.value) == [.win, .loss, .draw] && Scorecard.results.map(\.label) == ["Won", "Lost", "Drew"])
        #expect(Scorecard.draftResultMode(format: "solo", resultMode: "derived") == "manual")
        #expect(Scorecard.draftResultMode(format: "versus", resultMode: nil) == "derived")
        #expect(Scorecard.draftResultMode(format: "solo", resultMode: nil) == "none") // Node
        #expect(Scorecard.draftResultMode(format: nil, resultMode: "odd") == "derived") // Node
        #expect(Scorecard.draftResultMode(format: "versus", resultMode: "") == "derived")
        let words = versus.map(\.label) + Scorecard.results.map(\.label) + [Scorecard.gameLocks(F.night, count: 2).words]
        #expect(words.allSatisfy { !$0.contains("—") })
    }

    @Test func whatAScoreAddsUp() {
        let golf = GamePresets.toDraftRoundFields(Self.hole, makeId: { "i" })
        #expect(Scorecard.scoreFieldOptions(golf).map(\.value) == ["hole", "strokes"])
        #expect(Scorecard.scoreFieldOptions(golf).map(\.label) == ["Hole", "Strokes"])
        // Node: a new column goes by the key its name will give it.
        let rows = [FieldDraftRow(id: "1", label: "Sets won"), FieldDraftRow(id: "2", label: "Sets won", type: "rating"),
                    FieldDraftRow(id: "3", label: " "), FieldDraftRow(id: "4", label: "N", type: "text")]
        #expect(Scorecard.scoreFieldOptions(rows).map(\.value) == ["sets_won", "sets_won_2"])
    }

    // MARK: The presets (§2.19.4)

    @Test func theCatalogue() throws {
        let all = GamePresets.templates
        #expect(all.map(\.id) == ["custom", "darts", "racket", "cards", "golf"])
        #expect(all.map(\.label) == ["Custom", "Darts", "Racket sports", "Card / board", "Golf"])
        #expect(all.map(\.blurb) == ["Build your own scorecard", "501, Cricket & more", "Tennis, table tennis…",
                                     "Points-based games", "Strokes vs par"])
        #expect(all.compactMap(\.variants).flatMap { $0 }.map(\.id)
            == ["darts-501", "darts-301", "darts-cricket", "darts-atc", "tennis", "tabletennis", "pickleball", "badminton",
                "rummy", "cribbage", "cards-generic", "golf-18", "golf-9"])
        #expect(all.allSatisfy { ($0.config == nil) == ($0.variants != nil) })
        func variant(_ id: String) throws -> GameVariant {
            try #require(all.compactMap(\.variants).flatMap { $0 }.first { $0.id == id })
        }
        #expect(try variant("darts-cricket").blurb == "Close 15–20 + bull")
        #expect(try variant("darts-atc").blurb == "Hit 1→20 in order")

        // Every use of a template makes ids of its own.
        var n = 0
        let next = { () -> String in n += 1; return "id\(n)" }
        let makeCustom = try #require(all[0].config)
        let custom = makeCustom(next)
        #expect(custom == GameConfigDraft(
            format: .versus, roundFields: [FieldDraftRow(id: "id1", key: "score", label: "Score")],
            scoring: ScoringRule(raw: ["key": "score", "aggregation": "sum", "direction": "high"]), resultMode: .derived))
        #expect(makeCustom(next).roundFields[0].id == "id2")

        let clock = try variant("darts-atc").config(next)
        #expect(clock.scoring?.raw == ["key": "number", "aggregation": "last", "direction": "high"])
        #expect(clock.roundFields.map(\.label) == ["Number reached"])

        let golf = try variant("golf-9").config(next)
        #expect(golf.format == .solo && golf.resultMode == GameResultMode.none && golf.entryMode == nil)
        #expect(golf.roundFields.map(\.key) == ["hole", "strokes", "par"])
        #expect(golf.rollups.map(\.raw) == [["key": "vspar", "label": "vs Par", "expr": "strokes - par"]])
        #expect(golf.scoring?.raw == ["key": "strokes", "aggregation": "sum", "direction": "low"])

        let cricket = try variant("darts-cricket").config(next)
        #expect(cricket.entryMode == .cricket && cricket.scoring == nil && cricket.resultMode == .derived)
        #expect(cricket.roundFields.map(\.key) == Cricket.keys)
        #expect(cricket.roundFields.map(\.label) == ["20", "19", "18", "17", "16", "15", "Bull"])
        #expect(Set(cricket.roundFields.map(\.id)).count == 7)
        #expect(cricket.roundFields.allSatisfy { $0.type == "number" && $0.scale == 0 && $0.rating == FieldRating() })
    }

    @Test func storedColumnsAsRows() {
        let rows = GamePresets.toDraftRoundFields([
            FieldDef(raw: ["key": "a", "label": "A", "type": "rating", "min": 0, "max": 7, "labels": ["x", "y"], "required": true]),
            FieldDef(raw: ["id": "kept", "scale": 2, "unit": "m", "vocabulary": ["p"]]),
            FieldDef(raw: ["rating": ["min": 2, "max": 3, "labels": ["l"]], "min": 9]),
        ], makeId: { "new" })
        #expect(rows == [
            FieldDraftRow(id: "new", key: "a", label: "A", type: "rating",
                          rating: FieldRating(min: 0, max: 7, labels: ["x", "y"]), required: true),
            FieldDraftRow(id: "kept", unit: "m", scale: 2, vocabulary: ["p"]),
            FieldDraftRow(id: "new", rating: FieldRating(min: 2, max: 3, labels: ["l"])),
        ])
    }
}
