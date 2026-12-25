// A tracker out of a typed sentence, as the model answers it
// (docs/ios/port/22-foundation-models.md §11.2). The guides are what the model
// reads, so a change to one is a change to a prompt: run the evals after it
// (`TrackerTests/IntelligenceEvals`). TrackerKit's `IdeaShape` is the same
// thing without the framework, and `IdeaSpec` is what checks it.

#if canImport(FoundationModels)
import FoundationModels
import TrackerKit

// It is written out in this order, so each answer has the ones over it to go on.
// The goal is never optional: asked whether to leave one out, the model leaves
// out those the person did state.

@Generable(description: "A tracker set up from what the person wants to track")
public struct TrackerIdea: Sendable {
    @Guide(description: "A short name in sentence case, one to three words, without figures, like Run or Drink water")
    public var name: String
    @Guide(description: "How one entry is written down")
    public var kind: Kind
    @Guide(description: "The unit after a value, like km, glasses or pages. Empty when there is none.")
    public var unit: String
    @Guide(description: "The figure or the how often the person states, else none")
    public var goal: GoalIdea
    @Guide(description: "Decimal places a value needs", .range(0...2))
    public var decimals: Int
    @Guide(description: "What a timer or a pick one list chooses between. Empty otherwise.", .maximumCount(8))
    public var options: [String]
    @Guide(description: "What a form writes down each time. Empty otherwise.", .maximumCount(8))
    public var columns: [Column]
    public var rating: RatingScale?
    @Guide(description: "The question a check-in asks each day to get one entry, like How far did you run today?")
    public var question: String

    @Generable public enum Kind: Sendable { case yesNo, count, amount, rating, timer, notes, pickOne, form, project }

    @Generable public struct RatingScale: Sendable {
        @Guide(.range(0...1)) public var low: Int
        @Guide(.range(3...10)) public var high: Int
    }

    @Generable public struct Column: Sendable {
        public var label: String
        public var type: ColumnType
        public var unit: String
    }

    @Generable public enum ColumnType: Sendable { case number, text, choice, rating, duration, toggle }
    @Generable public enum Period: Sendable { case day, week, month }

    @Generable(description: "A goal, only as the person states it")
    public enum GoalIdea: Sendable {
        case none
        /// "3 times a week".
        case streak(times: Int, per: Period)
        case total(amount: Double, per: Period)
        case average(amount: Double, per: Period)
        case range(low: Double, high: Double)
        case limit(amount: Double, per: Period)
    }
}

extension TrackerIdea {
    public var shape: IdeaShape {
        IdeaShape(
            name: name, kind: kind.shape, unit: unit, decimals: decimals, options: options,
            columns: columns.map { IdeaShape.Column(label: $0.label, type: $0.type.shape, unit: $0.unit) },
            rating: rating.map { IdeaShape.Rating(low: $0.low, high: $0.high) }, goal: goal.shape, question: question)
    }
}

extension TrackerIdea.Kind {
    fileprivate var shape: IdeaShape.Kind {
        switch self {
        case .yesNo: .yesNo
        case .count: .count
        case .amount: .amount
        case .rating: .rating
        case .timer: .timer
        case .notes: .notes
        case .pickOne: .pickOne
        case .form: .form
        case .project: .project
        }
    }
}

extension TrackerIdea.ColumnType {
    fileprivate var shape: FieldType {
        switch self {
        case .number: .number
        case .text: .text
        case .choice: .choice
        case .rating: .rating
        case .duration: .duration
        case .toggle: .toggle
        }
    }
}

extension TrackerIdea.Period {
    fileprivate var shape: IdeaShape.Period {
        switch self {
        case .day: .day
        case .week: .week
        case .month: .month
        }
    }
}

extension TrackerIdea.GoalIdea {
    fileprivate var shape: IdeaShape.Goal? {
        switch self {
        case Self.none: nil
        case .streak(let times, let per): .streak(times: times, per: per.shape)
        case .total(let amount, let per): .total(amount: amount, per: per.shape)
        case .average(let amount, let per): .average(amount: amount, per: per.shape)
        case .range(let low, let high): .range(low: low, high: high)
        case .limit(let amount, let per): .limit(amount: amount, per: per.shape)
        }
    }
}
#endif
