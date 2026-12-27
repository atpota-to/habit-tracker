// GameEditor against `src/screens/tracker/settings/GameEditor.jsx`
// (docs/ios/port/12-screens-trackers.md §10.5.4).

import Testing
@testable import TrackerKit

@Suite struct GameEditorTests {
    static func config(_ text: String) -> DraftConfig { DraftConfig(js: StoreVectors.object(text)) }

    static func started(_ id: String) -> DraftConfig? {
        var n = 0
        return GameEditor.start(from: id) { n += 1; return "r\(n)" }
    }

    static let two = #"{"format":"versus","resultMode":"derived","roundFields":[{"id":"a","key":"legs","label":"Legs"},{"id":"b","key":"points","label":"Points"}],"scoring":{"key":"points","aggregation":"last","direction":"low"}}"#

    static func key(_ c: DraftConfig) -> String? { c.scoring?.raw["key"]?.stringValue }

    @Test func whatToStartFrom() {
        #expect(GameEditor.templates.map(\.label) == [
            "Custom", "Darts: 501", "Darts: 301", "Darts: Cricket", "Darts: Around the Clock", "Racket sports: Tennis",
            "Racket sports: Table tennis", "Racket sports: Pickleball", "Racket sports: Badminton", "Card / board: Rummy",
            "Card / board: Cribbage", "Card / board: Generic points", "Golf: 18 holes", "Golf: 9 holes",
        ])
        #expect(GameEditor.templates.first?.value == GameEditor.custom)
        #expect(Self.started("chess") == nil && Self.started("darts") == nil)
        for t in GameEditor.templates { #expect(Self.started(t.value) != nil) }
    }

    @Test func aTemplatesScorecard() throws {
        let golf = try #require(Self.started("golf-9"))
        #expect(golf.format == .solo && golf.resultMode == GameResultMode.none && golf.entryMode == nil)
        #expect(golf.roundFields?.map(\.label) == ["Hole", "Strokes", "Par"])
        #expect(golf.rollups?.map(\.expr) == ["strokes - par"] && golf.rollups?.first?.id.isEmpty == false)
        #expect(Self.key(golf) == "strokes" && GameEditor(golf).winner == .low)
        let cricket = try #require(Self.started("darts-cricket"))
        #expect(cricket.entryMode == "cricket" && cricket.roundFields?.count == 7 && cricket.scoring == nil && cricket.rollups == nil)
        #expect(!GameEditor(cricket).asksWhoWins)
        #expect(GameEditor(cricket).playedWords == "Darts cricket, against someone")
    }

    /// The pick stays with the draft, so it is still there after another step
    /// or section, and is never written.
    @Test func whatItStartedFromIsKept() throws {
        #expect(GameEditor(DraftConfig()).template == GameEditor.custom)
        let golf = try #require(Self.started("golf-9")), editor = GameEditor(golf)
        #expect(editor.template == "golf-9")
        #expect(GameEditor(editor.columns(Array((golf.roundFields ?? []).dropLast()))).template == "golf-9")
        #expect(GameEditor(editor.played(.versus)).template == "golf-9")
        let custom = try #require(Self.started(GameEditor.custom))
        #expect(GameEditor(custom).template == GameEditor.custom)
        var draft = FormsFixture.pick(.game)
        draft.config = golf
        let written = FormsFixture.built(draft)
        #expect(written["roundFields"] != nil && !written.keys.contains("templateId"))
    }

    /// The scores can't decide a solo game.
    @Test func played() {
        let e = GameEditor(Self.config(Self.two))
        #expect(e.format == .versus && e.playedWords == "Against someone" && e.decider == "derived")
        let solo = e.played(.solo)
        #expect(solo.format == .solo && solo.resultMode == .manual)
        #expect(GameEditor(solo).playedWords == "On my own")
        #expect(GameEditor(solo).deciders.map(\.label) == ["I pick it", "No result"])
        // Back again keeps the choice made.
        #expect(GameEditor(solo).played(.versus).resultMode == .manual)
        #expect(e.deciders.map(\.label) == ["The scores", "I pick it", "No result"])
    }

    @Test func theScoredColumn() {
        let e = GameEditor(Self.config(Self.two)), rows = e.config.roundFields ?? []
        #expect(e.scoreRow == .choose(value: "points", options: [SelectOption("legs", "Legs"), SelectOption("points", "Points")]))
        // It keeps its place while it is there, its rule with it.
        #expect(Self.key(e.columns(Array(rows.reversed()))) == "points")
        let left = e.columns([rows[0]])
        #expect(Self.key(left) == "legs" && left.scoring?.direction == .low)
        #expect(GameEditor(left).scoreRow == nil)
        // Nothing to add up, nothing scored.
        var words = rows[0]
        words.type = "text"
        #expect(e.columns([words]).scoring == nil && !GameEditor(e.columns([words])).asksWhoWins)
        #expect(e.columns([]).scoring == nil)
        #expect(e.scores(with: "legs").scoring?.raw == ["key": "legs", "aggregation": "last", "direction": "low"])
    }

    @Test func whoWins() {
        let e = GameEditor(Self.config(Self.two))
        #expect(e.asksWhoWins && e.winner == .low)
        #expect(e.wins(.high).scoring?.raw["direction"] == "high")
        #expect(Self.key(e.wins(.high)) == "points")
        // With no rule yet it is the first column that adds up.
        let bare = GameEditor(Self.config(#"{"roundFields":[{"id":"a","key":"on","label":"On","type":"toggle"},{"id":"b","key":"pts","label":"Points"}]}"#))
        #expect(bare.winner == .high)
        #expect(bare.wins(.low).scoring?.raw == ["key": "pts", "aggregation": "sum", "direction": "low"])
        let none = GameEditor(DraftConfig())
        #expect(none.wins(.low) == DraftConfig())
    }

    /// Once matches exist the scored column can't go, and it says why.
    @Test func theLocks() {
        let c = Self.config(Self.two)
        #expect(GameEditor(c, matches: 0, storedKeys: ["legs", "points"]).keptKey == nil)
        let one = GameEditor(c, matches: 1, storedKeys: ["legs", "points"])
        #expect(one.keptKey == "points")
        #expect(one.scoreRow == .fixed(name: "Points", note: "Fixed once you play: 1 match is scored with it."))
        #expect(GameEditor(c, matches: 3, storedKeys: ["points"]).scoreRow == .fixed(name: "Points", note: "Fixed once you play: 3 matches are scored with it."))
        // One not stored yet can still go.
        #expect(GameEditor(c, matches: 3, storedKeys: ["legs"]).keptKey == nil)
        // One column: nothing to choose or remove.
        let single = Self.config(#"{"roundFields":[{"id":"b","key":"points","label":"Points"}],"scoring":{"key":"points"}}"#)
        #expect(GameEditor(single, matches: 3, storedKeys: ["points"]).scoreRow == nil)
    }
}
