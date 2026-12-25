// Ideas already set up, which the model is shown before a person's own
// (docs/ios/port/22-foundation-models.md §11.2). A small model follows one of
// these far more surely than a rule: without them it read 14 of the evals' 48
// sentences right, with them more than twice as many. None is one of the
// evals'.

#if canImport(FoundationModels)
import FoundationModels

struct IdeaExample: Sendable {
    var said: String
    var idea: TrackerIdea

    // Its type is written out: worked out from the ideas, it is asked for before
    // the macro has made them `Generable`, and the builder turns them away.
    static let all: [IdeaExample] = [
        make("Walk 5 km a week", "Walk", .amount, "km", .total(amount: 5, per: .week), "How far did you walk today?"),
        make("6 cups of tea a day", "Tea", .count, "cups", .total(amount: 6, per: .day), "How many cups of tea did you drink today?"),
        make("Yoga twice a week", "Yoga", .yesNo, "", .streak(times: 2, per: .week), "Did you do yoga today?"),
        make("Stretch every day", "Stretch", .yesNo, "", .streak(times: 1, per: .day), "Did you stretch today?"),
        make("At most 3 beers a week", "Beer", .count, "beers", .limit(amount: 3, per: .week), "How many beers did you have today?"),
        make("Draw 30 minutes a day", "Draw", .timer, "minutes", .total(amount: 30, per: .day), "How long did you draw today?"),
        make("Snacks", "Snacks", .count, "snacks", .none, "How many snacks did you have today?"),
        make("Sit-ups", "Sit-ups", .count, "sit-ups", .none, "How many sit-ups did you do today?"),
        make("Energy", "Energy", .rating, "", .none, "How was your energy today?", rating: .init(low: 1, high: 5)),
        make("Water temperature", "Water temperature", .amount, "degrees", .none, "What was the water temperature today?", decimals: 1),
        make("Travel diary", "Travel diary", .notes, "", .none, "Where did today take you?"),
        make("Commute: bus, bike or car", "Commute", .pickOne, "", .none, "How did you get to work today?", options: ["Bus", "Bike", "Car"]),
        make("Study 5 hours a week, maths and French", "Study", .timer, "hours", .total(amount: 5, per: .week), "How long did you study today?",
             options: ["Maths", "French"]),
        make("Fishing: catch, bait and hours", "Fishing", .form, "", .none, "What did you catch today?", columns: [
            .init(label: "Catch", type: .text, unit: ""), .init(label: "Bait", type: .text, unit: ""), .init(label: "Hours", type: .duration, unit: "hours"),
        ]),
        make("Fuel with litres, price and how it drove", "Fuel", .form, "", .none, "What did you fill up today?", columns: [
            .init(label: "Litres", type: .number, unit: "L"), .init(label: "Price", type: .number, unit: "$"),
            .init(label: "How it drove", type: .rating, unit: ""),
        ]),
        make("Paint the house", "Paint the house", .project, "", .none, "What did you get done on the house today?"),
        make("Organise a birthday party", "Birthday party", .project, "", .none, "What did you get done for the party today?"),
    ]

    private static func make(
        _ said: String, _ name: String, _ kind: TrackerIdea.Kind, _ unit: String, _ goal: TrackerIdea.GoalIdea, _ question: String,
        decimals: Int = 0, options: [String] = [], columns: [TrackerIdea.Column] = [], rating: TrackerIdea.RatingScale? = nil
    ) -> IdeaExample {
        IdeaExample(said: said, idea: TrackerIdea(
            name: name, kind: kind, unit: unit, goal: goal, decimals: decimals, options: options, columns: columns, rating: rating,
            question: question))
    }
}
#endif
