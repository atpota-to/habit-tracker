import Foundation
import Testing
import TrackerKit

private typealias F = JSAnalyticsFixture
private typealias G = JSGamesFixture

/// utils/gameScorecard.js and constants/gamePresets.js (04 §2.19.3,
/// §2.19.4): the rows of 04 §5.18 that are theirs (check-timeprojgame's
/// games groups), what they read of a record, then every row of
/// `js-games-form.json` and `js-games-presets.json`, and the scorecard's
/// rows of `js-games-matches.json`, `js-games-matches-de.json` and
/// `js-games-cricket.json`, which hold what the web's own modules answered.
@Suite struct GameScorecardTests {
    private static let card = Scorecard(locale: G.enUS)

    private static func tracker(_ value: JSONObject) -> TrackerRef {
        JSGoalsFixture.tracker("game", value, rkey: "t")
    }

    private static func entry(_ rkey: String, _ value: JSONObject) -> EntryRef {
        JSSmallFixture.record(.entry, rkey: rkey, value: value)
    }

    private static func cell(_ key: String, _ value: JSONValue) -> JSONValue {
        ["key": .string(key), "value": value]
    }

    // check-timeprojgame's NIGHT, GOLF and DARTS.
    static let night = GameTests.night
    static let golf = tracker([
        "name": "Golf", "format": "solo",
        "roundFields": [
            ["key": "hole", "label": "Hole", "type": "number", "scale": 0], ["key": "strokes", "label": "Strokes", "type": "number", "scale": 1],
            ["key": "note", "label": "Note", "type": "text"], ["key": "water", "label": "In the water", "type": "toggle"],
        ],
        "scoring": ["key": "strokes", "aggregation": "sum", "direction": "low"],
    ])
    static let darts = GameTests.cricket

    /// The bench's `match(rkey, rounds, extra)`.
    private static func match(_ rkey: String, _ rounds: [JSONValue], _ extra: JSONObject = [:]) -> EntryRef {
        var value: JSONObject = ["rounds": .array(rounds), "startedAt": "2026-10-18T19:40:00.000Z", "createdAt": "2026-10-18T19:40:00.000Z"]
        value.merge(extra) { _, new in new }
        return entry(rkey, value)
    }

    private static func pointsRound(_ index: Int, _ a: Int, _ b: Int) -> JSONValue {
        ["index": .int(index), "fields": [cell("points", .int(a))], "oppFields": [cell("points", .int(b))]]
    }

    private static func json(_ round: GameRound?) -> JSONValue {
        round.map { .object($0.raw) } ?? .null
    }

    // MARK: - 04 §5.18: the round form

    @Test func theRoundForm() {
        let f = Scorecard.roundFields(Self.night)
        let blank = Scorecard.blankRound(f)
        #expect(blank == RoundDraft(mine: ["points": .text("")], opp: ["points": .text("")]))
        #expect(Scorecard.roundFromDraft(f, blank) == nil)
        let both = RoundDraft(mine: ["points": .text("44")], opp: ["points": .text("38")])
        #expect(Self.json(Scorecard.roundFromDraft(f, both)) == ["fields": [Self.cell("points", 44)], "oppFields": [Self.cell("points", 38)]])
        let emptyOpp = RoundDraft(mine: ["points": .text("44")], opp: ["points": .text("")])
        #expect(Self.json(Scorecard.roundFromDraft(f, emptyOpp)) == ["fields": [Self.cell("points", 44)]])
        #expect(Self.json(Scorecard.roundFromDraft(f, both, versus: false)) == ["fields": [Self.cell("points", 44)]])
        let bad = RoundDraft(mine: ["points": .text("abc")], opp: ["points": .text("3")])
        #expect(Scorecard.roundErrors(f, bad) == RoundErrors(mine: ["points"], opp: []))
    }

    @Test func golfThroughTheForm() throws {
        let g = Scorecard.roundFields(Self.golf)
        let draft = RoundDraft(mine: ["hole": .text("3"), "strokes": .text("4,5"), "note": .text(" Windy "), "water": .flag(true)])
        let round = try #require(Scorecard.roundFromDraft(g, draft, versus: false))
        // Scaled at the column's precision ("4,5" is 4.5), text trimmed, a ticked toggle is 1.
        #expect(Self.json(round) == ["fields": [Self.cell("hole", 3), Self.cell("strokes", 45), ["key": "note", "text": "Windy"], Self.cell("water", 1)]])
        #expect(Scorecard.roundToDraft(g, round).mine == ["hole": .text("3"), "strokes": .text("4.5"), "note": .text("Windy"), "water": .flag(true)])
        #expect(Self.card.sideWords(g, round.fields) == "Hole 3 \u{B7} Strokes 4.5 \u{B7} Note Windy \u{B7} In the water")
    }

    @Test func numbersParsePlainly() {
        #expect(Scorecard.parseNumber(.text("7.5")) == 7.5)
        #expect(Scorecard.parseNumber(.text("")) == nil)
        #expect(Scorecard.parseNumber(.text("1e3")) == nil)
        // The first comma is a point; no plus, no exponent, a digit last.
        #expect(Scorecard.parseNumber(.text(" 7,5 ")) == 7.5)
        #expect(Scorecard.parseNumber(.text("1,000,5")) == nil)
        #expect(Scorecard.parseNumber(.text("+2")) == nil)
        #expect(Scorecard.parseNumber(.text("5.")) == nil)
        #expect(Scorecard.parseNumber(.text("-.5")) == -0.5)
        #expect(Scorecard.parseNumber(.text("\u{661}\u{662}")) == nil)
        #expect(Scorecard.parseNumber(.flag(true)) == nil)
        #expect(Scorecard.parseNumber(nil) == nil)
    }

    // MARK: - 04 §5.18: a match

    @Test func aMatchReadsTotalsAndRounds() {
        let m = Self.match("m", [Self.pointsRound(0, 44, 38), Self.pointsRound(1, 29, 35)], ["opponent": "Sam"])
        let totals = Self.card.matchTotals(Self.night, m.entry)
        #expect(totals.mine == 73)
        #expect(totals.opp == 73)
        #expect(totals.line == "73 to 73")
        #expect(Self.card.roundRows(Self.night, m.entry).map { "\($0.n) \($0.mine) \($0.opp)" } == ["1 44 38", "2 29 35"])
        #expect(Scorecard.matchHead(Self.night, m.entry) == "vs Sam")
        #expect(Scorecard.oppName(m.entry) == "Sam")
        #expect(Scorecard.oppName(Self.match("x", []).entry) == "Them")
        #expect(Scorecard.matchHead(Self.golf, Self.match("g", []).entry) == "Solo")
        #expect(Scorecard.totalUnit(Self.night) == "points")
        #expect(Scorecard.totalUnit(Self.darts) == "points")
    }

    /// The bench's `won(rkey, opp, a, b)`, started on 10 + `day` October.
    private static func won(_ rkey: String, _ opp: String, _ a: Int, _ b: Int, _ day: Int) -> EntryRef {
        match(rkey, [["index": 0, "fields": [cell("points", .int(a))], "oppFields": [cell("points", .int(b))]]],
              ["opponent": .string(opp), "endedAt": "x", "result": .string(a > b ? "win" : a < b ? "loss" : "draw"),
               "startedAt": .string("2026-10-1\(day)T10:00:00Z")])
    }

    @Test func theRecordAndHeadToHead() {
        let entries = [Self.won("1", "Sam", 131, 108, 0), Self.won("2", "Ada", 66, 85, 1), Self.won("3", "Sam", 70, 70, 2),
                       Self.match("live", [], ["opponent": "Sam", "startedAt": "2026-10-13T10:00:00Z"])]
        let rows = Self.card.recordRows(Self.night, entries)
        #expect(rows.map(\.label) == ["Played", "Won, lost, drew", "Won", "Best"])
        // The match in play is not played yet.
        #expect(rows.map(\.value) == ["3", "1\u{2013}1\u{2013}1", "50%", "131 points"])
        #expect(Self.card.recordRows(Self.night, [Self.match("live", [])]).isEmpty)
        let h = Self.card.headToHeadRows(Self.night, entries)
        #expect(h.first == RecordRow(label: "vs Sam", value: "1\u{2013}0\u{2013}1", games: 2))
        // Opponents, the most recent first, each once.
        #expect(Scorecard.recentOpponents(entries) == ["Sam", "Ada"])
    }

    @Test func aDeletedRoundPutBack() {
        let a = GameRound(raw: ["index": 0, "fields": [Self.cell("p", 1)]])
        let b = GameRound(raw: ["index": 1, "fields": [Self.cell("p", 2)]])
        let c = GameRound(raw: ["index": 1, "fields": [Self.cell("p", 3)]])
        let body = { (r: GameRound) in GameRound(raw: ["fields": r.raw["fields"] ?? []]) }
        // Edit in place from its index, then append.
        #expect(Scorecard.restoreRoundOps(current: [a, c], removed: b, index: 1) == [.edit(index: 1, round: body(b)), .add(round: body(c))])
        // The last round: an append.
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: 1) == [.add(round: body(b))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: nil, index: 0).isEmpty)
        // No index, or one past the end, puts it last; one below 0 first.
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: nil) == [.add(round: body(b))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: 9) == [.add(round: body(b))])
        #expect(Scorecard.restoreRoundOps(current: [a], removed: b, index: -3) == [.edit(index: 0, round: body(b)), .add(round: body(a))])
    }

    /// The JS tells two rounds apart by their JSON texts, code unit by code
    /// unit, so a neighbour that spells a cell the other way (`é`, or `e`
    /// and U+0301) is written again in its own spelling. The answers are
    /// `restoreRoundOps` of `gameScorecard.js`, run with node; Swift's `==`
    /// calls the two spellings one round, which left the neighbour in the
    /// deleted round's spelling.
    @Test func aRoundSpelledTheOtherWayIsWrittenAgain() {
        let nfc = "caf\u{E9}", nfd = "cafe\u{301}"
        let pairs: [(JSONValue, JSONValue)] = [
            (["key": "c", "choice": .string(nfc)], ["key": "c", "choice": .string(nfd)]),
            (["key": .string(nfc), "value": 1], ["key": .string(nfd), "value": 1]),
        ]
        func text(_ ops: [RoundRestoreOp]) -> String {
            OrderedJSON(.array(ops.map {
                switch $0 {
                case let .edit(index, round): ["edit", .int(index), round.json]
                case let .add(round): ["add", round.json]
                }
            })).stringify()
        }
        func body(_ cell: JSONValue) -> JSONValue { ["fields": [cell]] }
        for (first, second) in pairs {
            // The first deleted: the second, now at 0, is written back as it is spelled.
            let one = Scorecard.restoreRoundOps(current: [GameRound(raw: ["index": 0, "fields": [second]])],
                                                removed: GameRound(raw: ["index": 0, "fields": [first]]), index: 0)
            let wantOne = OrderedJSON([["edit", 0, body(first)], ["add", body(second)]]).stringify()
            #expect(text(one).utf8.elementsEqual(wantOne.utf8), "\(text(one)) against \(wantOne)")
            // The second deleted: the first is left as it is.
            let two = Scorecard.restoreRoundOps(current: [GameRound(raw: ["index": 0, "fields": [first]])],
                                                removed: GameRound(raw: ["index": 1, "fields": [second]]), index: 1)
            let wantTwo = OrderedJSON([["add", body(second)]]).stringify()
            #expect(text(two).utf8.elementsEqual(wantTwo.utf8), "\(text(two)) against \(wantTwo)")
        }
    }

    // MARK: - 04 §5.18: settings

    @Test func whatSettingsHoldOnceMatchesExist() {
        #expect(!Scorecard.gameLocks(Self.night, count: 0).format)
        #expect(Scorecard.gameLocks(Self.night, count: 3).format)
        #expect(Scorecard.gameLocks(Self.darts, count: 2).cricket)
        #expect(!Scorecard.gameLocks(Self.night, count: 2).cricket)
        #expect(Scorecard.gameLocks(Self.night, count: 1).words == "Fixed once you play: 1 match is scored this way.")
        #expect(Scorecard.gameLocks(Self.night, count: 2).words == "Fixed once you play: 2 matches are scored this way.")
        #expect(Scorecard.gameLocks(Self.night).words == "")
        #expect(Scorecard.gameLocks(Self.night, count: -4).count == 0)
    }

    @Test func resultModesAndTheDraftsMode() {
        #expect(Scorecard.resultModes(format: "solo").map(\.value) == ["manual", "none"])
        #expect(Scorecard.resultModes().map(\.value) == ["derived", "manual", "none"])
        #expect(Scorecard.draftResultMode(format: "solo", resultMode: "derived") == "manual")
        #expect(Scorecard.draftResultMode(format: "versus", resultMode: nil) == "derived")
        #expect(Scorecard.draftResultMode(format: "solo", resultMode: nil) == "none")
        #expect(Scorecard.draftResultMode(format: nil, resultMode: "") == "derived")
        // Who decides fits a third of a phone row.
        #expect(Scorecard.resultModes(format: "versus").allSatisfy { $0.label.count <= 10 })
        #expect(Scorecard.results.map(\.label) == ["Won", "Lost", "Drew"])
        #expect(Scorecard.results.map(\.value) == [.win, .loss, .draw])
    }

    @Test func aScoreAddsUpFromANumberColumn() {
        let rows = DatasetSchema.fieldsToRows(Self.golf.tracker.roundFields ?? []) { "id" }
        #expect(Scorecard.scoreFieldOptions(rows).map(\.value) == ["hole", "strokes"])
        #expect(Scorecard.scoreFieldOptions(rows).map(\.label) == ["Hole", "Strokes"])
    }

    @Test func plainWordsNoEmDashes() {
        var words = [Scorecard.gameLocks(Self.night, count: 2).words]
        words += Scorecard.resultModes(format: "versus").map(\.label) + Scorecard.results.map(\.label)
        #expect(words.allSatisfy { !$0.contains("\u{2014}") })
        #expect(words.allSatisfy { $0.firstMatch(of: /(?i)\b(substrate|scorecard|milestone|inputMethod)\b/) == nil })
    }

    // MARK: - 04 §5.18: cricket

    @Test func theCricketGrid() throws {
        let grid = Scorecard.cricketGrid(CricketTests.bench, pending: ["n19": 2], thrower: .mine)
        let r20 = try #require(grid.rows.first { $0.key == "n20" })
        let r19 = try #require(grid.rows.first { $0.key == "n19" })
        // 20 down to 15, then the bull.
        #expect(grid.rows.count == 7)
        #expect(grid.rows.last?.label == "Bull")
        #expect(r20.mine.closed)
        #expect(r20.mine.words == "Closed")
        #expect(r20.opp.words == "2 marks")
        #expect(r20.mine.glyph == "\u{2298}")
        // The turn in progress shows on its number.
        #expect(r19.pending == 2)
        #expect(r19.mine.words == "1 mark")
        // A fourth mark on an open 20 scores 20.
        #expect(grid.mine.points == 20)
        #expect(grid.mine.closed == 1)
        // Still scoring on 20 while they are open on it.
        #expect(r20.scores)
        // With them throwing, it is my marks that decide.
        #expect(!(Scorecard.cricketGrid(CricketTests.bench, thrower: .opp).rows.first?.scores ?? true))
        #expect(Scorecard.cricketGrid(nil).rows.allSatisfy { $0.mine.marks == 0 && $0.scores })
    }

    @Test func cricketInWords() {
        #expect(Scorecard.pendingWords(["n20": 2, "bull": 1]) == "20 \u{D7}2 and Bull \u{D7}1")
        #expect(Scorecard.pendingWords(["n20": 1, "n19": 1, "bull": 1]) == "20 \u{D7}1, 19 \u{D7}1 and Bull \u{D7}1")
        #expect(Scorecard.pendingWords([:]) == "")
        #expect(Scorecard.cricketTurnWords([FieldValue(raw: ["key": "n17", "value": 2])]) == "17 \u{D7}2")
        #expect(Scorecard.cricketTurnWords(nil) == "")
        #expect(Scorecard.marksWords(0) == "No marks")
        #expect(Scorecard.marksWords(5) == "Closed")
        #expect(Scorecard.marksWords(1) == "1 mark")
        #expect(Scorecard.marksWords(-1) == "No marks")
    }

    // MARK: - What it reads of a record

    @Test func aColumnNeedsAKeyThatIsAString() {
        let t = Self.tracker(["roundFields": [["key": "a", "label": "A"], ["label": "No key"], ["key": "", "label": "Empty"], ["key": 5, "label": "Five"]]])
        // Narrower than the JS, which keeps the column keyed 5.
        #expect(Scorecard.roundFields(t).map { $0.raw["key"]?.stringValue } == ["a"])
    }

    @Test func aColumnWithNoTypeIsANumberAtScale0() throws {
        let f = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "x", "label": "X", "scale": 2], ["key": "y", "label": "Y", "type": "banana", "scale": 2]]]))
        let round = try #require(Scorecard.roundFromDraft(f, RoundDraft(mine: ["x": .text("1.5"), "y": .text("2.5")])))
        // Math.round(1.5) and Math.round(2.5): the scale is a number's or a duration's only.
        #expect(Self.json(round) == ["fields": [Self.cell("x", 2), Self.cell("y", 3)]])
        // And a typed word is not caught, since only a number, a rating and a duration are checked.
        #expect(Scorecard.roundErrors(f, RoundDraft(mine: ["x": .text("abc")])) == RoundErrors(mine: [], opp: []))
    }

    @Test func aFlagWhereTextGoes() throws {
        let f = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "n", "label": "N", "type": "text"], ["key": "p", "label": "P", "type": "number"]]]))
        let draft = RoundDraft(mine: ["n": .flag(false), "p": .flag(true)])
        // String(false) is "false": not blank, so it is text, and in a number column a word that is no number.
        #expect(Self.json(Scorecard.roundFromDraft(f, draft)) == ["fields": [["key": "n", "text": "false"]]])
        #expect(Scorecard.roundErrors(f, draft).mine == ["p"])
    }

    @Test func textIsCutAt300Units() throws {
        let f = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "n", "label": "N", "type": "text"]]]))
        let long = String(repeating: "\u{1F600}", count: 160)
        let round = try #require(Scorecard.roundFromDraft(f, RoundDraft(mine: ["n": .text("  " + long)])))
        #expect(round.fields?.first?.text == String(repeating: "\u{1F600}", count: 150))
    }

    @Test func aFigurePastAnIntIsTheDoubleItIs() throws {
        let f = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "p", "label": "P", "type": "number", "scale": 6]]]))
        let round = try #require(Scorecard.roundFromDraft(f, RoundDraft(mine: ["p": .text(String(repeating: "9", count: 25))])))
        guard case .double(let stored)? = round.fields?.first?.raw["value"] else {
            Issue.record("a figure past an Int is not kept as a double: \(String(describing: round.fields?.first?.raw["value"]))")
            return
        }
        #expect(stored > 9.9e30 && stored < 1.1e31)
    }

    @Test func roundRowsKeepAnIndexOrTheirPlace() {
        let m = Self.match("m", [["index": 3, "fields": [Self.cell("points", 1)]], ["fields": [Self.cell("points", 2)]], ["index": "2", "fields": [Self.cell("points", 4)]]])
        let rows = Self.card.roundRows(Self.night, m.entry)
        // In play order: no index (0), "2" (2), 3; "2" is no whole number, so its place stands.
        #expect(rows.map(\.mine) == ["2", "4", "1"])
        #expect(rows.map(\.index) == [0, 1, 3])
        #expect(rows.map(\.n) == [1, 2, 3])
    }

    @Test func sideWordsOfOneColumnCarryItsUnit() {
        let one = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "p", "label": "Points", "type": "number", "unit": "pts"]]]))
        #expect(Self.card.sideWords(one, [FieldValue(raw: ["key": "p", "value": 24])]) == "24 pts")
        let two = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "p", "label": "Points", "type": "number", "unit": "pts"],
                                                                      ["key": "w", "label": "Wet", "type": "toggle", "unit": "x"]]]))
        // With two columns each has its name, and a toggle its name alone, never a unit.
        #expect(Self.card.sideWords(two, [FieldValue(raw: ["key": "p", "value": 24]), FieldValue(raw: ["key": "w", "value": 1])]) == "Points 24 \u{B7} Wet")
        // A label that is missing reads as the JS prints it.
        let unnamed = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "p", "type": "number"], ["key": "q", "type": "number"]]]))
        #expect(Self.card.sideWords(unnamed, [FieldValue(raw: ["key": "p", "value": 1])]) == "undefined 1")
    }

    // `Number(fv.value) >= 1` in sideDraft and sideWords: another client
    // can write a yes or no as any number, and below 1 it is no. The
    // answers are what the web's module printed for each value.
    @Test(arguments: [
        (JSONValue.double(0.5), false), (.string("0.5"), false), (.int(-1), false), (.double(0.999), false), (.string("x"), false), (.null, false),
        (.int(1), true), (.double(1.5), true), (.string("2"), true), (.bool(true), true),
    ])
    func aYesIsOneOrMore(value: JSONValue, yes: Bool) {
        let fields = Scorecard.roundFields(Self.tracker(["roundFields": [["key": "p", "label": "P", "type": "number"],
                                                                         ["key": "w", "label": "Won", "type": "toggle"]]]))
        let round = GameRound(raw: ["fields": [Self.cell("p", 3), Self.cell("w", value)], "oppFields": [Self.cell("w", value)]])
        let draft = Scorecard.roundToDraft(fields, round)
        #expect(draft.mine == ["p": .text("3"), "w": .flag(yes)])
        #expect(draft.opp == ["p": .text(""), "w": .flag(yes)])
        #expect(Self.card.sideWords(fields, round.fields) == (yes ? "P 3 \u{B7} Won" : "P 3"))
        let toggleOnly = Array(fields.suffix(1))
        #expect(Self.card.sideWords(toggleOnly, round.oppFields) == (yes ? "Won" : ""))
    }

    @Test func recentOpponentsAtEveryLimit() {
        let entries = [Self.match("a", [], ["opponent": " Sam ", "startedAt": "2026-10-12T10:00:00Z"]), Self.match("b", [], ["opponent": "sam", "startedAt": "2026-10-11T10:00:00Z"]),
                       Self.match("c", [], ["opponent": "Ada", "startedAt": "2026-10-10T10:00:00Z"]), Self.match("d", [], ["startedAt": "2026-10-13T10:00:00Z"])]
        #expect(Scorecard.recentOpponents(entries) == ["Sam", "Ada"])
        #expect(Scorecard.recentOpponents(entries, limit: 1) == ["Sam"])
        // The JS checks the limit after it has looked at a match: 0 still looks at the first.
        #expect(Scorecard.recentOpponents(entries, limit: 0) == [])
        #expect(Scorecard.recentOpponents(Array(entries.prefix(1)), limit: 0) == ["Sam"])
    }

    // MARK: - The web's own answers: the round form

    @Test func everyFormRow() throws {
        let fixture = try G.load("js-games-form")
        var m = Mismatches()

        m.checkJSON(.array(Scorecard.results.map { ["value": .string($0.value.rawValue), "label": .string($0.label)] }), fixture["results"], "RESULTS")
        for row in try F.lists(fixture["resultModes"]) {
            let format = try F.string(row[0])
            m.checkJSON(Self.options(Scorecard.resultModes(format: format)), row[1], "resultModes(\(format))")
        }
        for row in try F.lists(fixture["draftModes"]) {
            let (format, mode) = (row[0].stringValue, row[1].stringValue)
            m.checkText(Scorecard.draftResultMode(format: format, resultMode: mode), try F.string(row[2]),
                        "draftResultMode(\(format ?? "undefined"), \(mode ?? "undefined"))")
        }
        for row in try F.lists(fixture["parse"]) {
            let raw = Self.draftValue(row[0])
            m.checkJSON(G.num(Scorecard.parseNumber(raw)), row[1], "parseNumber(\(String(describing: row[0])))")
        }

        let forms = try F.rows(fixture["forms"])
        var columnsAt: [[FieldDef]] = []
        for (at, form) in forms.enumerated() {
            let fields = Scorecard.roundFields(Self.tracker(["roundFields": form["roundFields"] ?? .null]))
            columnsAt.append(fields)
            m.checkJSON(G.json(Scorecard.blankRound(fields)), form["blank"], "form \(at) blankRound")
            for (d, row) in try F.rows(form["drafts"]).enumerated() {
                let draft = try G.draft(row["draft"])
                for (versus, side) in [(true, "versus"), (false, "solo")] {
                    let want = try F.object(row[side])
                    let name = "form \(at) draft \(d) \(side)"
                    let round = Scorecard.roundFromDraft(fields, draft, versus: versus)
                    m.checkJSON(Self.json(round), want["round"], "\(name) roundFromDraft")
                    let errors = Scorecard.roundErrors(fields, draft, versus: versus)
                    m.checkJSON(["mine": .array(errors.mine.map(JSONValue.string)), "opp": .array(errors.opp.map(JSONValue.string))], want["errors"], "\(name) roundErrors")
                    m.checkJSON(round.map { G.json(Scorecard.roundToDraft(fields, $0)) } ?? .null, want["back"], "\(name) roundToDraft")
                    let words: JSONValue = round.map { [.string(Self.card.sideWords(fields, $0.fields)), .string(Self.card.sideWords(fields, $0.oppFields))] } ?? .null
                    m.checkJSON(words, want["words"], "\(name) sideWords")
                }
            }
        }
        for (i, row) in try F.rows(fixture["stored"]).enumerated() {
            let fields = columnsAt[try F.int(row["at"])]
            let round = try #require(G.round(row["round"]))
            m.checkJSON(G.json(Scorecard.roundToDraft(fields, round)), row["back"], "stored \(i) roundToDraft")
            m.checkJSON([.string(Self.card.sideWords(fields, round.fields)), .string(Self.card.sideWords(fields, round.oppFields))], row["words"], "stored \(i) sideWords")
        }
        for (i, row) in try F.rows(fixture["restores"]).enumerated() {
            let current = try F.list(row["current"]).map { GameRound(raw: try F.object($0)) }
            let ops = Scorecard.restoreRoundOps(current: current, removed: G.round(row["removed"]), index: row["index"]?.intValue)
            let got: [JSONValue] = ops.map {
                switch $0 {
                case .edit(let index, let round): ["edit", .int(index), .object(round.raw)]
                case .add(let round): ["add", .object(round.raw)]
                }
            }
            m.checkJSON(.array(got), row["ops"], "restore \(i)")
        }
        for (i, row) in try F.rows(fixture["scoreOptions"]).enumerated() {
            let rows = try F.rows(row["rows"]).map(Self.draftRow)
            m.checkJSON(Self.options(Scorecard.scoreFieldOptions(rows)), row["options"], "scoreOptions \(i)")
        }
        m.report("the round form")
        G.note("the round form", m)
        #expect(m.checked > 1200, "the form fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - The web's own answers: matches and cricket

    @Test func everyMatchRow() throws {
        let fixture = try G.load("js-games-matches")
        var m = Mismatches()
        for (at, row) in try F.rows(fixture["cases"]).enumerated() {
            let t = try G.tracker(row["tracker"])
            let entries = try G.entries(row["entries"])
            let name = "case \(at) (\(t.rkey))"
            m.checkText(Scorecard.totalUnit(t), try F.string(row["totalUnit"]), "\(name) totalUnit")
            m.check(Scorecard.isVersus(t), try F.bool(row["versus"]), "\(name) isVersus")
            m.check(Scorecard.isCricket(t), try F.bool(row["cricket"]), "\(name) isCricket")
            let fields = Scorecard.roundFields(t)
            m.checkJSON(.array(fields.map { $0.raw["key"] ?? .null }), row["roundFields"], "\(name) roundFieldsOf")
            m.checkJSON(G.json(Scorecard.blankRound(fields)), row["blank"], "\(name) blankRound")
            for lock in try F.lists(row["locks"]) {
                let asked = try F.int(lock[0])
                let l = Scorecard.gameLocks(t, count: asked)
                m.checkJSON([.int(l.count), .bool(l.format), .bool(l.cricket), .string(l.words)], .array(Array(lock.dropFirst())), "\(name) gameLocks(\(asked))")
            }
            let none = try F.list(row["noSession"])
            m.checkJSON(Self.totals(Self.card.matchTotals(t, nil)), none[1], "\(name) matchTotals of none")
            m.checkText(Scorecard.matchHead(t, nil), try F.string(none[2]), "\(name) matchHead of none")
            m.checkText(Scorecard.oppName(nil), try F.string(none[3]), "\(name) oppName of none")
            m.checkJSON(Self.rows(Self.card.roundRows(t, nil)), none[4], "\(name) roundRows of none")

            m.checkJSON(.array(Self.card.recordRows(t, entries).map { [.string($0.label), .string($0.value)] }), row["recordRows"], "\(name) recordRows")
            m.checkJSON(.array(Self.card.headToHeadRows(t, entries).map { [.string($0.label), .string($0.value), $0.games.map(JSONValue.int) ?? .null] }),
                        row["headToHeadRows"], "\(name) headToHeadRows")
            for (limit, want) in zip([4, 1, 0, 10], try F.list(row["opponents"])) {
                m.checkJSON(.array(Scorecard.recentOpponents(entries, limit: limit).map(JSONValue.string)), want, "\(name) recentOpponents(\(limit))")
            }
            for (index, match) in try F.rows(row["matches"]).enumerated() {
                let e = entries[index]
                let mname = "\(name) match \(index)"
                m.checkText(Scorecard.matchHead(t, e.entry), try F.string(match["head"]), "\(mname) matchHead")
                m.checkText(Scorecard.oppName(e.entry), try F.string(match["oppName"]), "\(mname) oppName")
                m.checkJSON(Self.rows(Self.card.roundRows(t, e.entry), wanting: match["rows"]), match["rows"], "\(mname) roundRows")
                for (k, step) in try F.lists(match["steps"]).enumerated() {
                    m.checkJSON(Self.totals(Self.card.matchTotals(t, G.prefix(e, k).entry)), step[0], "\(mname) after \(k) rounds matchTotals")
                }
            }
        }
        m.report("gameScorecard.js over matches")
        G.note("gameScorecard.js over matches", m)
        #expect(m.checked > 1500, "the matches fixture has lost rows (\(m.checked) checked)")
    }

    @Test func everyMatchRowInGerman() throws {
        let fixture = try G.load("js-games-matches")
        let german = try G.load("js-games-matches-de")
        let card = Scorecard(locale: G.deDE)
        var m = Mismatches()
        for (at, (row, want)) in zip(try F.rows(fixture["cases"]), try F.rows(german["cases"])).enumerated() {
            let t = try G.tracker(row["tracker"])
            let entries = try G.entries(row["entries"])
            m.checkJSON(.array(card.recordRows(t, entries).map { [.string($0.label), .string($0.value)] }), want["recordRows"], "case \(at) recordRows")
            for (index, match) in try F.rows(want["matches"]).enumerated() {
                let e = entries[index]
                m.checkJSON(Self.rows(card.roundRows(t, e.entry), wanting: match["rows"]), match["rows"], "case \(at) match \(index) roundRows")
                for (k, step) in try F.lists(match["steps"]).enumerated() {
                    m.checkJSON(Self.totals(card.matchTotals(t, G.prefix(e, k).entry)), step[0], "case \(at) match \(index) after \(k) matchTotals")
                }
            }
        }
        m.report("gameScorecard.js in de-DE")
        G.note("gameScorecard.js in de-DE", m)
    }

    @Test func everyCricketRow() throws {
        let fixture = try G.load("js-games-cricket")
        var m = Mismatches()
        for row in try F.lists(fixture["marksWords"]) {
            let n = try F.int(row[0])
            m.checkText(Scorecard.marksWords(n), try F.string(row[1]), "marksWords(\(n))")
        }
        for row in try F.lists(fixture["pendingWords"]) {
            let pending = try Self.pending(row[0])
            m.checkText(Scorecard.pendingWords(pending), try F.string(row[1]), "pendingWords(\(pending))")
        }
        for (i, row) in try F.lists(fixture["turnWords"]).enumerated() {
            m.checkText(Scorecard.cricketTurnWords(G.cells(row[0])), try F.string(row[1]), "turnWords \(i)")
        }
        for (at, match) in try F.rows(fixture["matches"]).enumerated() {
            let rounds = try F.list(match["rounds"])
            let session = EntryValue(raw: ["rounds": .array(rounds)])
            for (k, turn) in try F.lists(match["turns"]).enumerated() {
                let round = rounds[k].objectValue
                m.checkJSON([.string(Scorecard.cricketTurnWords(G.cells(round?["fields"]))), .string(Scorecard.cricketTurnWords(G.cells(round?["oppFields"])))],
                            .array(turn), "match \(at) turn \(k) cricketTurnWords")
            }
            let want = try F.object(match["grid"])
            let thrower: MatchSide = try F.string(want["thrower"]) == "opp" ? .opp : .mine
            let grid = Scorecard.cricketGrid(session, pending: try Self.pending(want["pending"]), thrower: thrower)
            let rows: [JSONValue] = grid.rows.map {
                [.string($0.key), .string($0.label), .int($0.mine.marks), .string($0.mine.glyph), .bool($0.mine.closed), .string($0.mine.words),
                 .int($0.opp.marks), .string($0.opp.glyph), .bool($0.opp.closed), .string($0.opp.words), .int($0.pending), .bool($0.scores)]
            }
            m.checkJSON(.array(rows), want["rows"], "match \(at) cricketGrid rows")
            m.checkJSON([G.num(grid.mine.points), .int(grid.mine.closed), .bool(grid.mine.allClosed)], want["mine"], "match \(at) cricketGrid mine")
            m.checkJSON([G.num(grid.opp.points), .int(grid.opp.closed), .bool(grid.opp.allClosed)], want["opp"], "match \(at) cricketGrid opp")
        }
        m.report("gameScorecard.js's cricket")
        G.note("gameScorecard.js's cricket", m)
        #expect(m.checked > 500, "the cricket fixture has lost rows (\(m.checked) checked)")
    }

    // MARK: - The web's own answers: the presets

    @Test func everyPresetRow() throws {
        let fixture = try G.load("js-games-presets")
        var m = Mismatches()
        let templates = try F.rows(fixture["templates"])
        m.check(GamePresets.templates.count, templates.count, "GAME_TEMPLATES count")
        for (t, want) in zip(GamePresets.templates, templates) {
            m.checkJSON(["id": .string(t.id), "label": .string(t.label), "blurb": .string(t.blurb)],
                        ["id": want["id"] ?? .null, "label": want["label"] ?? .null, "blurb": want["blurb"] ?? .null], "template \(t.id)")
            if let config = t.config {
                let minter = G.Minter()
                m.checkJSON(G.json(config(minter.next)), want["config"], "template \(t.id) config")
            } else {
                m.check(want["config"] == nil, true, "template \(t.id) has no config")
            }
            let variants = try want["variants"].map { try F.rows($0) } ?? []
            m.check((t.variants ?? []).map(\.id), try variants.map { try F.string($0["id"]) }, "template \(t.id) variants")
            for (v, vwant) in zip(t.variants ?? [], variants) {
                m.checkJSON(["label": .string(v.label), "blurb": .string(v.blurb)], ["label": vwant["label"] ?? .null, "blurb": vwant["blurb"] ?? .null], "variant \(v.id)")
                let minter = G.Minter()
                m.checkJSON(G.json(v.config(minter.next)), vwant["config"], "variant \(v.id) config")
            }
        }
        for (i, row) in try F.rows(fixture["rows"]).enumerated() {
            let minter = G.Minter()
            let rows = GamePresets.toDraftRoundFields(G.columns(row["fields"]), makeId: minter.next)
            m.checkJSON(.array(rows.map(G.json)), row["rows"], "rows \(i) toDraftRoundFields")
            m.checkJSON(.array(DatasetSchema.serializeFields(rows).map(\.json)), row["serialized"], "rows \(i) serializeFields")
            m.checkJSON(.array(rows.map { .string(DatasetSchema.detailOf($0)) }), row["details"], "rows \(i) detailOf")
        }
        m.report("gamePresets.js")
        G.note("gamePresets.js", m)
        #expect(m.checked > 80, "the presets fixture has lost rows (\(m.checked) checked)")
    }

    @Test func aTemplateMakesFreshRows() throws {
        let custom = try #require(GamePresets.templates.first?.config)
        let minter = G.Minter()
        let first = custom(minter.next)
        let second = custom(minter.next)
        #expect(first.roundFields.map(\.id) == ["#1"])
        #expect(second.roundFields.map(\.id) == ["#2"])
        let cricket = try #require(GamePresets.templates.first { $0.id == "darts" }?.variants?.first { $0.id == "darts-cricket" })
        let made = cricket.config(G.Minter().next)
        #expect(made.entryMode == .cricket)
        #expect(made.scoring == nil)
        #expect(made.roundFields.map(\.key) == Cricket.keys)
        #expect(made.roundFields.map(\.id) == (1...7).map { "#\($0)" })
    }

    // MARK: - Helpers

    private static func options(_ list: [GameOption<String>]) -> JSONValue {
        .array(list.map { ["value": .string($0.value), "label": .string($0.label)] })
    }

    private static func totals(_ t: MatchTotals) -> JSONValue {
        [G.num(t.mine), G.num(t.opp), .string(t.mineText), .string(t.oppText), .string(t.line)]
    }

    /// Round rows as the exporter writes them. Where the JS's `index` is not
    /// a whole number (the record's own, handed on as it is), the port's is
    /// the round's place, and the JS's is put in for comparing.
    private static func rows(_ list: [RoundRow], wanting want: JSONValue? = nil) -> JSONValue {
        let theirs = want?.arrayValue ?? []
        return .array(list.enumerated().map { i, r in
            var index: JSONValue = .int(r.index)
            if i < theirs.count, let jsIndex = theirs[i].arrayValue?.first, jsIndex.intValue == nil, r.index == r.n - 1 { index = jsIndex }
            return [index, .int(r.n), .string(r.mine), .string(r.opp)]
        })
    }

    private static func draftValue(_ value: JSONValue) -> RowDraftValue? {
        switch value {
        case .string(let text): .text(text)
        case .bool(let flag): .flag(flag)
        default: nil
        }
    }

    private static func pending(_ value: JSONValue?) throws -> [String: Int] {
        try F.object(value).mapValues { try F.int($0) }
    }

    /// An editor row from the JS's JSON.
    private static func draftRow(_ row: JSONObject) throws -> FieldDraftRow {
        let rating = row["rating"]?.objectValue ?? [:]
        return FieldDraftRow(
            id: try F.string(row["id"]), key: try F.string(row["key"]), label: try F.string(row["label"]), type: try F.string(row["type"]),
            unit: try F.string(row["unit"]), scale: row["scale"] ?? 0,
            rating: FieldDraftRating(min: rating["min"] ?? 1, max: rating["max"] ?? 5, labels: (rating["labels"]?.arrayValue ?? []).compactMap(\.stringValue)),
            vocabulary: (row["vocabulary"]?.arrayValue ?? []).compactMap(\.stringValue), required: try F.bool(row["required"]))
    }
}
