// The on-device model for a sample account, so that what it changes can be
// looked at on a Mac without one and reads the same each time:
//
//     -intelligence ready          answers from the table below
//     -intelligence hold           asked, and never answers
//     -intelligence busy | tooLong | cantRead | other     what goes wrong
//     -intelligence turnedOff | notThisDevice | preparing | languageUnsupported | unknown
//     -intelligence system         the one this device has
//     -intelligence "ready;suggest"       and Suggest pressed, on a check-in's setup
//
// Without it there is none, as on a device that can't have it.

#if DEBUG
import Foundation
import Observation
import TrackerIntelligence
import TrackerKit

@MainActor struct PreviewIntelligence: IntelligenceModel {
    var reads = IntelligenceState.notThisDevice
    var failure: IntelligenceFailure?
    var holds = false
    /// How long an answer takes.
    var delay = Duration.milliseconds(300)

    /// What this launch asks for: "ready", then what to press.
    static var asked: [String] {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-intelligence"), arguments.indices.contains(at + 1) else { return [] }
        return arguments[at + 1].split(separator: ";").map(String.init)
    }

    static var launch: any IntelligenceModel {
        guard let name = asked.first else { return PreviewIntelligence() }
        if name == "system" { return SystemIntelligence() }
        if name == "hold" { return PreviewIntelligence(reads: .ready, holds: true) }
        if let state = IntelligenceState(rawValue: name) { return PreviewIntelligence(reads: state) }
        let failures: [String: IntelligenceFailure] = ["busy": .busy, "tooLong": .tooLong, "cantRead": .cantRead, "other": .other]
        guard let failure = failures[name] else { PreviewFixture.refuse("-intelligence \(name): not one of its states") }
        return PreviewIntelligence(reads: .ready, failure: failure)
    }

    /// Presses Suggest on the first tracker of a check-in, for a screenshot.
    static func press(_ model: CheckinSetupViewModel) async {
        guard asked.contains("suggest") else { return }
        for await row in Observations({ model.order.first(where: \.asked) }) {
            guard let row else { continue }
            return model.suggest(row)
        }
    }

    func state() -> IntelligenceState { reads }
    func prepare(for request: IntelligenceRequest) {}
    func feedback() -> Data? { Data("{}".utf8) }

    func idea(for text: String) async throws -> IdeaShape {
        try await answer()
        let words = text.lowercased()
        return Self.ideas.first { words.contains($0.key) }?.value ?? IdeaShape(name: text, kind: .yesNo, question: "Did you do it today?")
    }

    func question(about facts: QuestionFacts, again: Bool) async throws -> String {
        try await answer()
        let all = Self.questions[facts.name] ?? ["How did \(facts.name) go today?", "What did today bring for \(facts.name)?"]
        return all.first { facts.accept($0) != nil } ?? all[0]
    }

    /// What the rules make of the note, which the sample's own trackers read.
    func logs(for note: String, in catalog: LogCatalog) async throws -> LogPlan {
        try await answer()
        return QuickParse.plan(note, catalog)
    }

    /// Two of the week's own lines as sentences, so each of them passes.
    func week(_ facts: WeekFacts, again: Bool) async throws -> WeekDraft {
        try await answer()
        return WeekDraft(notes: facts.main.prefix(2).map { "Your week of \($0.name) came to \($0.words)." }, question: "What would you like more of next week?")
    }

    private func answer() async throws {
        if holds { try await Task.sleep(for: .seconds(3600)) }
        try await Task.sleep(for: delay)
        if let failure { throw failure }
    }

    private static let ideas: KeyValuePairs<String, IdeaShape> = [
        "language": IdeaShape(name: "Language practice", kind: .timer, unit: "min", question: "How long did you practise today?"),
        "water": IdeaShape(name: "Drink water", kind: .count, unit: "glasses", goal: .total(amount: 8, per: .day),
                           question: "How many glasses did you drink today?"),
        "piano": IdeaShape(name: "Piano practice", kind: .timer, unit: "hours", options: ["Scales", "Pieces"],
                           goal: .total(amount: 3, per: .week), question: "How long did you play today?"),
        "run": IdeaShape(name: "Run", kind: .amount, unit: "km", decimals: 1, goal: .total(amount: 20, per: .week),
                         question: "How far did you run today?"),
        "bread": IdeaShape(name: "Bread", kind: .form, columns: [.init(label: "Flour", type: .number, unit: "g"), .init(label: "Crumb", type: .rating)],
                           question: "What did you bake today?"),
    ]

    private static let questions = [
        "Run": ["How far did you run today?", "Did you get out for a run today?"],
        "Water": ["How much water did you drink today?", "How is the water going today?"],
        "Mood": ["How are you feeling today?", "What was your mood like today?"],
    ]
}
#endif
