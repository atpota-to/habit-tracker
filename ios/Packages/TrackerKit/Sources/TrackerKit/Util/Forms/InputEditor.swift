// How a tracker is logged (docs/ios/port/12-screens-trackers.md §10.5;
// `src/screens/tracker/settings/InputFields.jsx`): what changing a number's
// input does to the rest of the draft, a rating's range and words, and the
// examples and notes beside the fields.

import Foundation

public enum InputEditor {
    /// The unit's example: `glasses` for a count, `km` for an amount, the
    /// source's for one that logs itself.
    public static func unitExample(_ d: TrackerDraft) -> String {
        switch TrackerForm.kindOf(d) {
        case .count?: "glasses"
        case .amount?: "km"
        default: ConnectionForm.autoUnitHint(d.connection)
        }
    }

    /// The lock line under How it's logged where the tracker logs itself.
    public static let connectedNote = "Disconnect it under From another app to log it by hand."

    /// Logged as, before a first log. A rating starts on 1 to 5; only an
    /// amount has a precision and measures; the goal goes with the old input;
    /// metrics follow it (none on a yes or no or a rating, an amount's targets
    /// gone when it becomes a count, or back).
    public static func logged(_ d: TrackerDraft, as input: InputMethod) -> TrackerDraft {
        var out = d
        out.inputMethod = input
        if input == .rating, d.config.rating == nil { out.config.rating = RatingDraft(min: 1, max: 5, labels: []) }
        if input != .value {
            out.config.scale = 0
            out.config.dimension = nil
            out.config.unitPick = nil
        }
        out.goal = nil
        out.metrics = d.metrics.map { MetricForm.metricsOnInputSwitch($0, from: d.inputMethod?.rawValue, to: input.rawValue) }
        return out
    }

    // MARK: - A rating

    /// A rating's range and a word for each answer.
    public struct Rating: Sendable, Hashable {
        public var min: Double
        public var max: Double
        private var labels: [String]

        public init(_ r: RatingDraft?) {
            // `Number.isFinite(Number(r.min)) ? … : 1`: an end another client
            // wrote as a word (NaN here) reads 1 or 5, so the steppers have ends.
            func end(_ n: Double?, _ fallback: Double) -> Double { n.flatMap { $0.isFinite ? $0 : nil } ?? fallback }
            min = end(r?.min, 1)
            max = end(r?.max, 5)
            labels = r?.labels ?? []
        }

        /// The Lowest stepper's ends, and the Highest's.
        public var lowest: ClosedRange<Double> { 0 ... 9 }
        public var highest: ClosedRange<Double> {
            let from = min + 1, to = Swift.min(min + Double(DraftLimits.maxRatingLabels) - 1, 10)
            return from ... Swift.max(from, to)
        }

        /// Raising the lowest keeps the highest above it.
        public mutating func setLowest(_ v: Double) {
            min = v
            max = Swift.max(v + 1, max)
        }

        public mutating func setHighest(_ v: Double) { max = v }

        /// The answers with a word of their own, at most 16.
        public var answers: [Double] {
            guard min <= max else { return [] }
            return (0 ..< DraftLimits.maxRatingLabels).map { min + Double($0) }.filter { $0 <= max }
        }

        public func word(_ index: Int) -> String { labels.indices.contains(index) ? labels[index] : "" }

        public mutating func setWord(_ index: Int, _ word: String) {
            while labels.count < Swift.max(answers.count, index + 1) { labels.append("") }
            labels[index] = word
        }

        public var draft: RatingDraft { RatingDraft(min: min, max: max, labels: labels) }

        /// The read row once it holds data: "From 1 to 5" · "Fixed once you log".
        public var lockedTitle: String { "From \(jsNumberString(min)) to \(jsNumberString(max))" }
        public static let lockedValue = "Fixed once you log"
        public static let wordsTitle = "A word for each answer"
        public static let wordsNote = "Left blank, an answer shows its number."
        public static func answerLabel(_ answer: Double) -> String { "Answer \(jsNumberString(answer))" }
    }

    // MARK: - The rest

    /// A yes or no's direction, asked only in New tracker.
    public static let polarityTitle = "Is it something to do, or to stop?"
    public static let polarities = [SelectOption(Polarity.good.rawValue, "To do"), SelectOption(Polarity.bad.rawValue, "To stop")]
    /// A time tracker's categories, before it has any.
    public static let categoryNote = "A session can go in one, like Fiction or Non-fiction."
}
