// docs/ios/port/22-foundation-models.md §11.2: a goal is the person's own, or
// it is left out.

import Testing
@testable import TrackerKit

@Suite struct StatedGoalTests {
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

    @Test func itIsLeftOutOfTheDraft() {
        let guitar = IdeaShape(name: "Guitar", kind: .timer, unit: "minutes", goal: .total(amount: 30, per: .day))
        #expect(!IdeaSpec.text(guitar, typed: "Practise guitar").contains("goal"))
        #expect(IdeaSpec.text(guitar, typed: "Practise guitar 30 minutes a day").contains("goal: reach 1800 sum per day current"))
    }

    @Test(arguments: [("", [Double]()), ("3 to 5", [3, 5]), ("ninety nine", [90, 99]), ("1,250.5", [1250.5, 1.2505]), ("5 k", [5, 5000]), ("a5b", [5])])
    func whatIsRead(_ text: String, _ figures: [Double]) { #expect(StatedGoal.figures(in: text) == Set(figures)) }
}
