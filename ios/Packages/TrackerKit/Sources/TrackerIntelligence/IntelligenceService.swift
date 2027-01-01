// The one way a screen asks the on-device model anything
// (docs/ios/port/22-foundation-models.md §10.2, §11.0, §12): whether it can be
// asked, a tracker's shape out of a sentence, a check-in's question, what a
// note about the day would log, and a look back at a week. A screen imports no
// FoundationModels, shows nothing of this unless `isReady`, and goes on without
// the answer until it comes.
//
// Every answer is a suggestion: it fills a field or a draft its person goes
// over, and nothing here writes or keeps anything. An account change cancels
// what is under way (`cancelAll`), so nothing asked for one account is put to
// the next.

#if canImport(FoundationModels)
import Foundation
import FoundationModels
import Observation
import TrackerKit

/// What answers: the system's model, or a stand-in for a preview or a test.
@MainActor public protocol IntelligenceModel {
    func state() -> IntelligenceState
    func idea(for text: String) async throws -> IdeaShape
    /// - Parameter again: The last answer wasn't one to offer: another, not
    ///   the likeliest.
    func question(about facts: QuestionFacts, again: Bool) async throws -> String
    /// - Parameter catalog: The trackers the note may be logged to, never none.
    func logs(for note: String, in catalog: LogCatalog) async throws -> LogPlan
    func week(_ facts: WeekFacts, again: Bool) async throws -> WeekDraft
    /// A question is likely in a second or more: the model can load by then.
    func prepare(for request: IntelligenceRequest)
    /// The last answer and what was asked, as Feedback Assistant takes them.
    /// Only a debug build ever asks (`reportsSuggestion`).
    func feedback() -> Data?
}

public enum IntelligenceRequest: Sendable, CaseIterable {
    case idea, question, log, week
}

/// A week looked back on, as the model wrote it: none of it checked.
public struct WeekDraft: Sendable, Hashable {
    public var notes: [String]
    public var question: String

    public init(notes: [String], question: String) {
        self.notes = notes
        self.question = question
    }
}

@MainActor @Observable public final class IntelligenceService {
    public private(set) var state: IntelligenceState = .unknown
    public var isReady: Bool { state == .ready }

    /// The most a person can type and have shaped, in characters: past a
    /// paragraph it isn't one tracker.
    public nonisolated static let longest = 500

    @ObservationIgnored private let model: any IntelligenceModel
    @ObservationIgnored private let again: Duration
    @ObservationIgnored private var asking: [UUID: () -> Void] = [:]
    @ObservationIgnored private var waiting: Task<Void, Never>?

    /// - Parameter again: How long until a model still on its way is looked
    ///   for again.
    public init(model: any IntelligenceModel = SystemIntelligence(), again: Duration = .seconds(30)) {
        self.model = model
        self.again = again
        refresh()
    }

    isolated deinit {
        waiting?.cancel()
        cancelAll()
    }

    /// Looks again: at launch, each time the app comes to the front, and by
    /// itself while the model is still on its way.
    public func refresh() {
        let now = model.state()
        if now != state { state = now }
        guard now == .preparing else {
            waiting?.cancel()
            waiting = nil
            return
        }
        guard waiting == nil else { return }
        waiting = Task { [weak self, again] in
            guard (try? await Task.sleep(for: again)) != nil, let self else { return }
            waiting = nil
            refresh()
        }
    }

    public func prepare(for request: IntelligenceRequest) {
        if isReady { model.prepare(for: request) }
    }

    /// The last answer, for a report to Apple about it.
    public func feedback() -> Data? { model.feedback() }

    // MARK: Asking

    /// The tracker a sentence describes. `IdeaSpec` is what makes a draft of it.
    public func idea(for text: String) async throws(IntelligenceFailure) -> IdeaShape {
        let text = JSText.trim(JSText.collapseWS(text))
        guard text.count <= Self.longest else { throw .tooLong }
        return try await ask { [model] in try await model.idea(for: text) }
    }

    /// Another way to ask about a tracker: one a check-in may ask, and not one
    /// it asks already. nil when none of a few is.
    public func question(about facts: QuestionFacts) async throws(IntelligenceFailure) -> String? {
        for attempt in 0 ..< Self.attempts {
            let words = try await ask { [model] in try await model.question(about: facts, again: attempt > 0) }
            if let question = facts.accept(words) { return question }
        }
        return nil
    }

    /// A second each, for the one press.
    private static let attempts = 3

    /// What a note about the day would log: nothing the note doesn't say, and
    /// nothing checked yet (`LogWordsState`).
    /// - Parameter first: The trackers the rules found in it, which are told of
    ///   before the rest where there are more than it can be told of.
    public func logs(for note: String, in catalog: LogCatalog, first: [String] = []) async throws(IntelligenceFailure) -> LogPlan {
        let note = JSText.trim(note), told = catalog.cut(to: Self.mostTrackers, first: first)
        guard note.count <= Self.longest else { throw .tooLong }
        guard !note.isEmpty, !told.items.isEmpty else { return LogPlan(left: note.isEmpty ? [] : [.init(note)]) }
        return try await ask { [model] in try await model.logs(for: note, in: told) }.said(in: note, catalog: told)
    }

    private static let mostTrackers = 30

    /// A week looked back on in a few sentences, each with only the week's own
    /// figures. nil when none of a few is, and the week's lines stand.
    public func week(_ facts: WeekFacts) async throws(IntelligenceFailure) -> WeekReflection? {
        for attempt in 0 ..< Self.weekAttempts {
            let draft = try await ask { [model] in try await model.week(facts, again: attempt > 0) }
            if let kept = WeekReflection.accept(notes: draft.notes, question: draft.question, facts: facts) { return kept }
        }
        return nil
    }

    private static let weekAttempts = 2

    /// The account changed: what is under way ends, and its answer goes
    /// nowhere.
    public func cancelAll() {
        for cancel in asking.values { cancel() }
        asking = [:]
    }

    private func ask<Answer: Sendable>(_ work: @escaping @MainActor () async throws -> Answer) async throws(IntelligenceFailure) -> Answer {
        guard isReady else { throw .unavailable(state) }
        let id = UUID(), task = Task { try await work() }
        asking[id] = { task.cancel() }
        defer { asking[id] = nil }
        do {
            let answer = try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            // A model may finish what it was told to stop.
            guard !task.isCancelled else { throw CancellationError() }
            return answer
        } catch {
            let failure = task.isCancelled ? .cancelled : IntelligenceFailure.classify(error)
            // Its files can be cleared to make room, long after it was ready.
            if case .unavailable = failure { refresh() }
            throw failure
        }
    }
}

// MARK: - The system's model

/// Apple's on-device model. Each request has a session of its own, so nothing
/// said for one tracker is read for the next.
@MainActor public final class SystemIntelligence: IntelligenceModel {
    private let locale: Locale
    private let log: LogSink
    /// The sessions `prepare` has loaded, each for the one request after it.
    private var warm: [IntelligenceRequest: LanguageModelSession] = [:]
#if DEBUG
    /// The last one answered, kept for `feedback`.
    private var last: LanguageModelSession?
#endif

    /// - Parameter log: Told what each answer came to in tokens, and never a
    ///   word of it.
    public nonisolated init(locale: Locale = .current, log: LogSink = .silent) {
        self.locale = locale
        self.log = log
    }

    public func feedback() -> Data? {
#if DEBUG
        last?.logFeedbackAttachment(sentiment: .negative)
#else
        nil
#endif
    }

    public func state() -> IntelligenceState { ModelGate.state(locale: locale) }

    public func prepare(for request: IntelligenceRequest) {
        guard warm[request] == nil else { return }
        let session = session(for: request)
        let prefix: String? = switch request {
        case .idea: Prompts.ideaPrefix
        case .log: Prompts.logPrefix
        case .week: Prompts.weekPrefix
        case .question: nil
        }
        session.prewarm(promptPrefix: prefix.map { Prompt($0) })
        warm[request] = session
    }

    public func idea(for text: String) async throws -> IdeaShape {
        for varied in [false, true] {
            let idea = try await answer(.idea, Prompts.idea(text), as: TrackerIdea.self, varied: varied)
            if let own = idea.shape.settled.own(among: IdeaExample.shapes, for: text) { return own }
        }
        throw IntelligenceFailure.other
    }

    public func question(about facts: QuestionFacts, again: Bool) async throws -> String {
        try await answer(.question, Prompts.question(facts), as: CheckinQuestion.self, varied: again).text
    }

    public func logs(for note: String, in catalog: LogCatalog) async throws -> LogPlan {
        var told = catalog, schema = try LogSchema(catalog: told).make()
        // Each tracker is a shape of its own in the schema. Where they take
        // more than their part of what it reads at once, the last go.
        let model = SystemLanguageModel.default, room = Int(Double(model.contextSize) * Self.schemaPart)
        while told.items.count > 4, try await model.tokenCount(for: schema) > room {
            told = told.cut(to: told.items.count * 2 / 3, first: [])
            schema = try LogSchema(catalog: told).make()
        }
        let prompt = Prompts.log(note, told), schemaNow = schema
        let content = try await answer(.log, longest: Self.longestLogs) { session, options in
            try await session.respond(to: prompt, schema: schemaNow, options: options)
        }
        return try LogDecoder(catalog: told).plan(content)
    }

    public func week(_ facts: WeekFacts, again: Bool) async throws -> WeekDraft {
        // The lines always go; what was written goes as far as it fits.
        let model = SystemLanguageModel.default, room = Int(Double(model.contextSize) * Self.weekPart)
        var notes = facts.notes.count
        while notes > 0, try await model.tokenCount(for: Prompt(Prompts.week(facts, notes: notes))) > room { notes /= 2 }
        let written = try await answer(.week, Prompts.week(facts, notes: notes), as: WeeklyReflection.self, varied: again)
        return WeekDraft(notes: written.notes, question: written.question)
    }

    /// What a schema, and a week, may take of what the model reads at once.
    private static let schemaPart = 0.5, weekPart = 0.6
    /// Eight logs, a form or two among them.
    private static let longestLogs = 800

    /// Several times what an answer comes to. Now and then the model goes round
    /// in circles, and would until its whole context was full.
    private static let longestAnswer = 400

    /// - Parameter varied: Not the likeliest words each time, which are the
    ///   same for the same request.
    private func answer<Content: Generable & Sendable>(
        _ request: IntelligenceRequest, _ prompt: String, as _: Content.Type, varied: Bool = false
    ) async throws -> Content {
        try await answer(request, longest: Self.longestAnswer, varied: varied) { session, options in
            try await session.respond(to: prompt, generating: Content.self, options: options)
        }
    }

    private func answer<Content: Generable & Sendable>(
        _ request: IntelligenceRequest, longest: Int, varied: Bool = false,
        _ respond: (LanguageModelSession, GenerationOptions) async throws -> LanguageModelSession.Response<Content>
    ) async throws -> Content {
        let options = GenerationOptions(samplingMode: varied ? .random(probabilityThreshold: 0.9) : .greedy, maximumResponseTokens: longest)
        func ask() async throws -> Content {
            let session = warm.removeValue(forKey: request) ?? session(for: request)
            let response = try await respond(session, options)
            let usage = response.usage
            log(.debug, "\(request): \(usage.input.totalTokenCount) tokens in, \(usage.input.cachedTokenCount) of them cached, \(usage.output.totalTokenCount) out")
#if DEBUG
            last = session
#endif
            return response.content
        }
        do {
            return try await ask()
        } catch LanguageModelError.timeout {
            // Once more, and then it is said.
            return try await ask()
        }
    }

    private func session(for request: IntelligenceRequest) -> LanguageModelSession {
        switch request {
        case .idea: LanguageModelSession(instructions: Prompts.ideaInstructions(locale))
        case .question: LanguageModelSession(instructions: Prompts.questionInstructions(locale))
        case .log: LanguageModelSession(instructions: Prompts.logInstructions(locale))
        case .week: LanguageModelSession(instructions: Prompts.weekInstructions(locale))
        }
    }
}
#endif
