// docs/ios/port/11-screens-home-checkin.md §9.1 and 22 §11.2: a typed idea with
// the shape its words suggest in place of a yes or no, and what Finish makes of
// it.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunShapeTests {
    let cal = IdeaSpecTests.cal, now = IdeaSpecTests.now

    func shaped(_ typed: String, _ shape: IdeaShape) throws -> FirstRunIdea? {
        IdeaSpec.idea(try #require(FirstRunIdeas.customIdea(typed)), shape, now: now, system: .metric, cal: cal)
    }

    func seeded(_ idea: FirstRunIdea) throws -> SeedItem {
        try #require(FirstRun.seedItems([idea], now: now, system: .metric, cal: cal).first)
    }

    @Test(arguments: [
        (IdeaShape.Kind.yesNo, "yes or no"), (.count, "a count"), (.amount, "an amount"), (.rating, "a rating"), (.timer, "time spent"),
        (.notes, "notes"), (.pickOne, "notes"), (.form, "a form"), (.project, "a project"),
    ])
    func aTypedIdeaTakesTheShape(_ kind: IdeaShape.Kind, _ note: String) throws {
        let typed = try #require(FirstRunIdeas.customIdea("Language practice"))
        let shape = IdeaShape(name: "Speak Spanish", kind: kind, unit: "km", decimals: 1, options: ["One", "Two"],
                              columns: [.init(label: "Words", type: .number)], goal: .streak(times: 3, per: .week), question: "How did it go today?")
        let idea = try #require(try shaped("Language practice", shape))
        // Its place, its pick and its name are the person's.
        #expect(idea.id == typed.id && idea.label == "Language practice" && idea.slot == typed.slot && idea.isCustom)
        #expect(idea.note == note && idea.prompt == "How did it go today?" && idea.asked == (kind != .project))
        let item = try seeded(idea), form = IdeaSpec.form(kind)
        #expect(item.id == typed.id && item.substrate == form.substrate)
        #expect(item.fields["inputMethod"]?.stringValue == form.input?.rawValue && item.fields["name"] == "Language practice")
        // Nothing there shows a goal, so none is made unseen.
        #expect(item.fields["goal"] == nil)
    }

    /// The unit, the places, the categories and the columns get to the record.
    @Test func whatTheShapeHoldsIsSeeded() throws {
        func fields(_ shape: IdeaShape) throws -> JSONObject { try seeded(try #require(try shaped("Thing", shape))).fields }
        let amount = try fields(IdeaShape(name: "", kind: .amount, unit: "km", decimals: 1, question: "How far did you go today?"))
        #expect(amount["unit"] == "km" && amount["scale"] == 1 && amount["dimension"] == nil, "a unit stays as typed (I-94)")
        #expect(amount["prompt"] == "How far did you go today?")
        #expect(try fields(IdeaShape(name: "", kind: .timer, options: ["Scales", "Songs"]))["categories"] == ["Scales", "Songs"])
        #expect(try fields(IdeaShape(name: "", kind: .pickOne, options: ["Sun", "Rain"]))["vocabulary"] == ["Sun", "Rain"])
        let rating = try fields(IdeaShape(name: "", kind: .rating, rating: .init(low: 0, high: 10)))["rating"]?.objectValue
        #expect(rating?["min"] == 0 && rating?["max"] == 10)
        let columns = try fields(IdeaShape(name: "", kind: .form, columns: [.init(label: "Flour", type: .number, unit: "g")]))["fields"]?.arrayValue
        #expect(columns?.count == 1 && columns?.first?.objectValue?["label"] == "Flour" && columns?.first?.objectValue?["unit"] == "g")
    }

    /// A shape that couldn't be logged as it is leaves the yes or no.
    @Test func aHalfDoneShapeIsLeft() throws {
        #expect(try shaped("Weather", IdeaShape(name: "Weather", kind: .pickOne)) == nil)
        #expect(try shaped("Lifts", IdeaShape(name: "Lifts", kind: .form)) == nil)
        let own = try #require(FirstRunIdeas.ideas.first)
        #expect(IdeaSpec.idea(own, IdeaShape(name: "Run", kind: .count), now: now, system: .metric, cal: cal) == nil, "one of the page's own")
        let plain = try #require(try shaped("Weather", IdeaShape(name: "Weather", kind: .notes, question: "Amazing Weather Tracking Now?")))
        #expect(plain.prompt == nil, "a question a check-in couldn't ask")
    }

    /// The state takes it in place: the same chip, still picked.
    @Test func theChipStays() throws {
        var state = FirstRunState(.init(), path: nil, store: FirstRunStateTests.new)
        state.type("Language practice")
        state.add()
        let typed = try #require(state.custom.first)
        state.shape(try #require(try shaped("Language practice", IdeaShape(name: "Practice", kind: .timer, question: "How long today?"))))
        #expect(state.custom.count == 1 && state.isPicked(typed) && state.ideas.first?.note == "time spent" && state.ideas.first?.prompt == "How long today?")
        // Typed again, it presses the chip it named.
        state.pick(typed, false)
        state.type("language practice")
        state.add()
        #expect(state.custom.count == 1 && state.ideas.first?.preset.substrate == .time)
    }
}
