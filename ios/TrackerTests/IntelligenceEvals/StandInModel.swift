// The on-device model as a test has it: it answers what it is given, when it
// is told to.

import Foundation
import TrackerIntelligence
import TrackerKit

@MainActor final class StandInModel: IntelligenceModel {
    var reads = IntelligenceState.ready
    var shape = IdeaShape(name: "Practice", kind: .timer, unit: "min", question: "How long did you practise today?")
    /// One for each time it is asked, the last again after that.
    var questions = ["How far did you run today?"]
    var plan = LogPlan()
    /// One for each time it is asked, the last again after that.
    var weeks = [WeekDraft(notes: [], question: "")]
    var failure: (any Error)?
    /// Keeps every answer back until `answer()`.
    var holds = false
    private(set) var typed: [String] = []
    private(set) var facts: [QuestionFacts] = []
    /// Whether each question was asked for as another one.
    private(set) var again: [Bool] = []
    /// The trackers each note could have been of.
    private(set) var catalogs: [LogCatalog] = []
    private(set) var weeksAsked = 0
    private(set) var prepared: [IntelligenceRequest] = []
    private(set) var looks = 0
    private var held: [CheckedContinuation<Void, Never>] = []

    var isHolding: Bool { !held.isEmpty }

    func start(_ questions: [String]) {
        (self.questions, facts, again) = (questions, [], [])
    }

    func answer() {
        for one in held { one.resume() }
        held = []
    }

    func state() -> IntelligenceState {
        looks += 1
        return reads
    }

    func prepare(for request: IntelligenceRequest) { prepared.append(request) }
    func feedback() -> Data? { nil }

    func idea(for text: String) async throws -> IdeaShape {
        typed.append(text)
        try await reply()
        return shape
    }

    func question(about facts: QuestionFacts, again: Bool) async throws -> String {
        self.facts.append(facts)
        self.again.append(again)
        let words = questions[min(self.facts.count, questions.count) - 1]
        try await reply()
        return words
    }

    func logs(for note: String, in catalog: LogCatalog) async throws -> LogPlan {
        typed.append(note)
        catalogs.append(catalog)
        try await reply()
        return plan
    }

    func week(_ facts: WeekFacts, again: Bool) async throws -> WeekDraft {
        weeksAsked += 1
        self.again.append(again)
        try await reply()
        return weeks[min(weeksAsked, weeks.count) - 1]
    }

    private func reply() async throws {
        if holds { await withCheckedContinuation { held.append($0) } }
        if let failure { throw failure }
    }

    /// Waits for something to come true, for a while.
    static func wait(_ isDone: () -> Bool) async throws -> Bool {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(5)) }
        return isDone()
    }
}
