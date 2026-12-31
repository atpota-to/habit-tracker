// What a check-in question is suggested from
// (docs/ios/port/22-foundation-models.md §11.4, 11 §7.1): the tracker's name,
// how it is logged and its unit, as its owner reads them. Nothing it holds.

import Foundation

public struct QuestionFacts: Sendable, Hashable {
    /// One line's worth: a name can hold a line break, and the lines are the
    /// prompt's own.
    public var name: String
    /// "an amount in mi", "a workout, a run".
    public var kind: String
    /// The ways it has been asked already, for another one.
    public var asked: [String]

    /// - Parameter asked: What a card asks when the tracker has no question of
    ///   its own, then what was suggested before and what is in its field.
    ///   Blanks and repeats are passed over, and the first and the last few
    ///   are kept.
    public init(_ t: TrackerRef, asked: [String], viewer: UnitsViewer) {
        name = Self.line(Analytics.truthyString(t.value["name"]) ?? "Tracker")
        kind = Self.kind(t, viewer)
        let ways = asked.map(Self.line).filter { !$0.isEmpty }.reduce(into: [String]()) { list, words in
            if !list.contains(where: { Self.same($0, words) }) { list.append(words) }
        }
        self.asked = Array(ways.prefix(1) + ways.dropFirst().suffix(Self.most - 1))
    }

    private static let most = 5
    private static func same(_ a: String, _ b: String) -> Bool { a.lowercased() == b.lowercased() }

    /// The prompt's lines.
    public var lines: String {
        (["Tracker: \(name)", "Logged as: \(kind)"] + asked.map { "Already asked as: \($0)" }).joined(separator: "\n")
    }

    /// A suggestion worth putting in the field: one a check-in may ask, and
    /// not what it asks already.
    public func accept(_ text: String) -> String? {
        guard let question = CopyStyle.question(text), !asked.contains(where: { Self.same($0, question) }) else { return nil }
        return question
    }

    private static func line(_ s: String) -> String { JSText.trim(JSText.collapseWS(s)) }

    private static func kind(_ t: TrackerRef, _ viewer: UnitsViewer) -> String {
        /// The unit its owner reads: a measured amount's is mi or km, never the
        /// base unit it is kept in.
        func unit() -> String {
            let holder = FigureHolder(t)
            return line(Figures.isMeasured(holder) ? Figures.figureUnit(holder, FigureOpts(owner: true), viewer: viewer)
                : t.value["unit"].flatMap { $0.stringValue } ?? "")
        }
        switch CheckinFlow.cardKind(t) {
        case .yesno: return "yes or no"
        case .count: return unit().isEmpty ? "a count" : "a count of \(unit())"
        case .amount: return unit().isEmpty ? "an amount" : "an amount in \(unit())"
        case .rating:
            let answers = CheckinFlow.ratingOptions(t)
            return "a rating from \(answers.first?.value ?? 1) to \(answers.last?.value ?? 5)"
        case .time: return "time spent"
        case .note: return "a written note"
        case .choice:
            // A few of a long list say what it is about.
            let answers = CheckinFlow.vocabulary(t).map(line)
            return answers.count > most ? "one of \(answers.count) answers, such as \(SettingsWords.list(Array(answers.prefix(most))))"
                : "one of \(SettingsWords.list(answers))"
        case .workout:
            guard Workout.isWorkout(t) else { return form(t) }
            let noun = Workout.sportEntry(of: t).noun
            return noun == Workout.fallback.noun ? "a \(noun)" : "a workout, a \(noun)"
        case .game: return "a game"
        case .project: return "a project with steps"
        }
    }

    /// Its columns' names, a few, say what it is about. Called a form, it is
    /// asked about as one.
    private static func form(_ t: TrackerRef) -> String {
        let fields: [JSONValue] = t.value["fields"]?.arrayValue ?? []
        let names = fields.compactMap { $0.objectValue?["label"]?.stringValue }.map { line($0).lowercased() }.filter { !$0.isEmpty }
        return names.isEmpty ? "several values at once" : "several values at once: \(SettingsWords.list(Array(names.prefix(most))))"
    }
}
