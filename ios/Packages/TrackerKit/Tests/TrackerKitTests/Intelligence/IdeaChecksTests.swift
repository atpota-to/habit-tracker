// docs/ios/port/22-foundation-models.md §11.2: what the model answers, held to
// what the person typed. A goal is their own or is left out, an example's words
// aren't theirs, and a kind fits its own answers.

import Testing
@testable import TrackerKit

@Suite struct IdeaChecksTests {
    @Test(arguments: [
        ("Drink 8 glasses of water a day", IdeaShape.Goal.total(amount: 8, per: .day)),
        ("Read for an hour each night", .total(amount: 60, per: .day)),
        ("Read for an hour each night", .total(amount: 1, per: .day)),
        ("Read for half an hour", .total(amount: 30, per: .day)),
        ("Study 90 minutes a day", .total(amount: 1.5, per: .day)),
        ("1 hour 30 minutes of piano", .total(amount: 90, per: .day)),
        ("2h30 of sleep before midnight", .average(amount: 150, per: .day)),
        ("10,000 steps", .total(amount: 10_000, per: .day)),
        ("10.000 pasos", .total(amount: 10_000, per: .day)),
        ("10k steps", .total(amount: 10_000, per: .day)),
        ("Run a 10k", .total(amount: 10, per: .week)),
        ("Swim 2,5 km", .total(amount: 2.5, per: .week)),
        ("Swim 2.5 km", .total(amount: 2.5, per: .week)),
        ("a hundred push-ups", .total(amount: 100, per: .day)),
        ("two hundred push-ups", .total(amount: 200, per: .day)),
        ("twenty-five squats", .total(amount: 25, per: .day)),
        ("a dozen eggs a week", .limit(amount: 12, per: .week)),
        ("Run a mile a day", .total(amount: 1, per: .day)),
        ("no alcohol", .limit(amount: 0, per: .day)),
        ("Quit smoking", .limit(amount: 0, per: .day)),
        ("Heart rate between 60 and 80", .range(low: 60, high: 80)),
        ("Heart rate 60-80", .range(low: 60, high: 80)),
        ("Meditate every day", .streak(times: 1, per: .day)),
        ("Swim twice a week", .streak(times: 2, per: .week)),
        ("Gym three times a week", .streak(times: 3, per: .week)),
        ("Gym on Monday, Wednesday and Friday", .streak(times: 3, per: .week)),
        ("Journal at night, on weekdays", .streak(times: 5, per: .week)),
        ("DAILY WALK", .streak(times: 1, per: .day)),
    ])
    func stated(_ typed: String, _ goal: IdeaShape.Goal) { #expect(StatedGoal.holds(goal, in: typed)) }

    /// The first four are the model's own, asked on 24 December 2026.
    @Test(arguments: [
        ("Running", IdeaShape.Goal.total(amount: 30, per: .day)),
        ("Practise guitar", .total(amount: 30, per: .day)),
        ("How many books I finish", .total(amount: 1, per: .week)),
        ("Garden journal", .streak(times: 1, per: .day)),
        ("Sleep quality", .average(amount: 7, per: .day)),
        ("Run 20 km a week", .total(amount: 5, per: .day)),
        ("Heart rate over 60", .range(low: 60, high: 100)),
        ("Swim twice a week", .streak(times: 3, per: .week)),
        ("20 push-ups", .streak(times: 1, per: .day)),
        ("", .streak(times: 1, per: .day)),
    ])
    func madeUp(_ typed: String, _ goal: IdeaShape.Goal) { #expect(!StatedGoal.holds(goal, in: typed)) }

    /// The time it is over is the words' too.
    @Test(arguments: [
        ("Screen time under 2 hours", IdeaShape.Goal.limit(amount: 2, per: .week), Optional(IdeaShape.Goal.limit(amount: 2, per: .day))),
        ("Read for an hour each night", .total(amount: 1, per: .week), .total(amount: 1, per: .day)),
        ("Run 20 km a week", .total(amount: 20, per: .day), .total(amount: 20, per: .week)),
        ("Spend 200 monthly", .limit(amount: 200, per: .week), .limit(amount: 200, per: .month)),
        ("Average 8 hours on weekdays", .average(amount: 8, per: .day), .average(amount: 8, per: .week)),
        ("Gym 3 times a week in the morning", .streak(times: 3, per: .week), .streak(times: 3, per: .week)),
        ("Heart rate 60-80", .range(low: 60, high: 80), .range(low: 60, high: 80)),
        ("Read 50 books a year", .total(amount: 50, per: .month), nil),
        ("Practise guitar", .total(amount: 30, per: .day), nil),
    ])
    func overTheTimeTheyName(_ typed: String, _ goal: IdeaShape.Goal, _ stated: IdeaShape.Goal?) {
        #expect(StatedGoal.asStated(goal, in: typed) == stated)
    }

    @Test func aTimersUnitCanBeInTheWords() {
        let sleep = IdeaShape(name: "Sleep", kind: .timer, goal: .average(amount: 8, per: .week))
        #expect(IdeaSpec.text(sleep, typed: "Average 8 hours of sleep a night").contains("goal: reach 28800 mean per day"))
        #expect(!IdeaSpec.text(sleep, typed: "Average 8 of sleep a night").contains("goal"))
    }

    private static func shape(_ kind: IdeaShape.Kind, unit: String = "", columns: [String] = [], goal: IdeaShape.Goal? = nil) -> IdeaShape {
        IdeaShape(name: "Log", kind: kind, unit: unit, columns: columns.map { .init(label: $0, type: .text) }, goal: goal)
    }

    /// Each was the model's: headaches, body temperature, a heart rate.
    @Test(arguments: [
        (shape(.notes, columns: ["When", "How bad"]), IdeaShape.Kind.form),
        (shape(.notes, columns: ["When"]), .notes),
        (shape(.notes), .notes),
        (shape(.count, columns: ["When", "How bad"]), .count),
        (shape(.rating, unit: "celsius"), .amount),
        (shape(.rating, unit: "stars"), .rating),
        (shape(.rating, goal: .range(low: 60, high: 80)), .amount),
        (shape(.rating, goal: .range(low: 6, high: 10)), .rating),
        (shape(.rating, goal: .average(amount: 7, per: .week)), .rating),
        (shape(.rating, goal: .streak(times: 28, per: .month)), .rating),
        (shape(.timer, unit: "km"), .timer),
    ])
    func theKindItsAnswersComeTo(_ shape: IdeaShape, _ kind: IdeaShape.Kind) { #expect(shape.settled.kind == kind) }

    @Test func anExamplesWordsArentTheirs() {
        func form(_ labels: String...) -> IdeaShape { Self.shape(.form, columns: labels) }
        func pick(_ kind: IdeaShape.Kind, _ options: String...) -> IdeaShape { IdeaShape(name: "Pick", kind: kind, options: options) }
        let examples = [form("Catch", "Bait", "Hours"), pick(.pickOne, "Bus", "Bike", "Car"), pick(.timer, "Maths", "French")]
        func own(_ shape: IdeaShape, _ typed: String) -> IdeaShape? { shape.own(among: examples, for: typed) }

        #expect(own(form("catch", "Bait", "Time"), "Bread: flour, water and rise time") == nil)
        let angling = form("Catch", "Bait", "Hours"), lesson = form("Subject", "Hours")
        #expect(own(angling, "Angling: catch, bait, weather") == angling)
        #expect(own(lesson, "Lessons") == lesson, "one word can be a coincidence")
        #expect(own(pick(.pickOne, "Bus", "Car"), "What I had for lunch") == nil)
        #expect(own(pick(.pickOne, "Bus", "Car"), "Travel by bus or car") == pick(.pickOne, "Bus", "Car"))
        #expect(own(pick(.count, "Bus", "Car"), "Coffee") == pick(.count, "Bus", "Car"), "a count has no choices")
        #expect(own(pick(.timer, "French", "Maths"), "Study 2h a day") == pick(.timer), "a timer does without")
    }

    @Test func norIsAnExamplesQuestion() {
        let walk = IdeaShape(name: "Walk", kind: .amount, question: "How far did you walk today?")
        var cycle = walk
        cycle.name = "Cycle"
        #expect(cycle.own(among: [walk], for: "Cycle")?.question == "")
        #expect(walk.own(among: [walk], for: "Walk") == walk)
        cycle.question = "How far did you cycle today?"
        #expect(cycle.own(among: [walk], for: "Cycle") == cycle)
    }

    @Test func itIsLeftOutOfTheDraft() {
        let guitar = IdeaShape(name: "Guitar", kind: .timer, unit: "minutes", goal: .total(amount: 30, per: .day))
        #expect(!IdeaSpec.text(guitar, typed: "Practise guitar").contains("goal"))
        #expect(IdeaSpec.text(guitar, typed: "Practise guitar 30 minutes a day").contains("goal: reach 1800 sum per day current"))
    }

    @Test(arguments: [("", [Double]()), ("3 to 5", [3, 5]), ("ninety nine", [90, 99]), ("1,250.5", [1250.5, 1.2505]), ("5 k", [5, 5000]), ("a5b", [5])])
    func whatIsRead(_ text: String, _ figures: [Double]) { #expect(StatedGoal.figures(in: text) == Set(figures)) }
}
