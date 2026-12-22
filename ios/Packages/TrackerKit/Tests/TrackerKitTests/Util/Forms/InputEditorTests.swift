// InputEditor against `src/screens/tracker/settings/InputFields.jsx`
// (docs/ios/port/12-screens-trackers.md §10.5): the input switch, a rating's
// range and words, and the unit's example.

import Testing
@testable import TrackerKit

@Suite struct InputEditorTests {
    static let amount = TrackerDraft(#"{"substrate":"number","inputMethod":"value","goal":{"type":"reach","targetValue":5},"config":{"scale":2,"dimension":"distance","unitPick":"km","unit":"km"}}"#)

    @Test func anotherInput() {
        let count = InputEditor.logged(Self.amount, as: .counter)
        #expect(count.inputMethod == .counter && count.goal == nil)
        #expect(count.config.scale == 0 && count.config.dimension == nil && count.config.unitPick == nil && count.config.unit == "km")
        #expect(count.config.rating == nil)
        #expect(InputEditor.logged(Self.amount, as: .rating).config.rating == RatingDraft(min: 1, max: 5, labels: []))
        // A range set before is kept.
        let seven = TrackerDraft(#"{"substrate":"number","inputMethod":"value","config":{"rating":{"min":0,"max":7,"labels":["Low"]}}}"#)
        #expect(InputEditor.logged(seven, as: .rating).config.rating == RatingDraft(min: 0, max: 7, labels: ["Low"]))
        // An amount keeps its precision and what it measures.
        #expect(InputEditor.logged(Self.amount, as: .value).config == Self.amount.config)
    }

    /// Vector `s4.mjs`: an amount made a count keeps its metrics, their
    /// targets gone; a rating takes none.
    @Test func itsMetrics() {
        var d = Self.amount
        d.metrics = FormsFixture.metrics(FormsFixture.runMetrics)
        #expect(InputEditor.logged(d, as: .counter).metrics?.count == 3)
        #expect(FormsFixture.target(FormsFixture.byKey(InputEditor.logged(d, as: .counter).metrics, "longest-day")) == nil)
        #expect(FormsFixture.target(FormsFixture.byKey(InputEditor.logged(d, as: .counter).metrics, "days")) == 12)
        #expect(InputEditor.logged(d, as: .rating).metrics == [])
        #expect(InputEditor.logged(d, as: .toggle).metrics == [])
        // None stays none.
        #expect(InputEditor.logged(Self.amount, as: .toggle).metrics == nil)
    }

    @Test func aRatingsRange() {
        var r = InputEditor.Rating(nil)
        #expect(r.min == 1 && r.max == 5 && r.answers == [1, 2, 3, 4, 5])
        #expect(r.lowest == 0 ... 9 && r.highest == 2 ... 10)
        // Raising the lowest keeps the highest above it.
        r.setLowest(7)
        #expect(r.max == 8 && r.answers == [7, 8] && r.highest == 8 ... 10)
        r.setLowest(9)
        #expect(r.max == 10 && r.highest == 10 ... 10)
        r.setLowest(0)
        r.setHighest(10)
        #expect(r.answers.count == 11 && r.lockedTitle == "From 0 to 10")
        // Another client's wide range names sixteen.
        #expect(InputEditor.Rating(RatingDraft(min: 0, max: 40)).answers.count == 16)
        #expect(InputEditor.Rating(RatingDraft(min: 5, max: 2)).answers.isEmpty)
        #expect(InputEditor.Rating.answerLabel(3) == "Answer 3")
    }

    /// A range another client wrote as words has no ends to step between:
    /// its settings open on 1 to 5, as the web's do.
    @Test func aRangeThatIsNoNumbers() {
        let ranges: [(JSONObject, Double, Double)] = [
            (["min": "low", "max": 5], 1, 5), (["min": 2, "max": "high"], 2, 5), (["min": [:], "max": [1, 2]], 1, 5),
        ]
        for (range, min, max) in ranges {
            let t = TrackerRef(uri: "at://did:plc:me/to.atpota.tracker.number/mood", rkey: "mood", collection: "to.atpota.tracker.number",
                               value: ["name": "Mood", "inputMethod": "rating", "rating": .object(range)])
            let r = InputEditor.Rating(TrackerSettingsDraft(t, viewer: FormsFixture.metric, cal: FormsFixture.cal).draft.config.rating)
            #expect(r.min == min && r.max == max, "\(range)")
            #expect(r.highest == min + 1 ... 10, "\(range)")
        }
        let endless = InputEditor.Rating(RatingDraft(min: -.infinity, max: .infinity))
        #expect(endless.answers == [1, 2, 3, 4, 5] && endless.highest == 2 ... 10)
    }

    @Test func aRatingsWords() {
        var r = InputEditor.Rating(RatingDraft(min: 1, max: 3, labels: ["Bad"]))
        #expect(r.word(0) == "Bad" && r.word(2).isEmpty)
        r.setWord(2, "Good")
        #expect(r.draft == RatingDraft(min: 1, max: 3, labels: ["Bad", "", "Good"]))
    }

    @Test func theUnitsExample() {
        #expect(InputEditor.unitExample(FormsFixture.pick(.count)) == "glasses")
        #expect(InputEditor.unitExample(FormsFixture.pick(.amount)) == "km")
        var posts = FormsFixture.pick(.auto)
        posts.connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])
        #expect(InputEditor.unitExample(posts) == "posts")
        #expect(InputEditor.polarities.map(\.label) == ["To do", "To stop"])
    }
}
