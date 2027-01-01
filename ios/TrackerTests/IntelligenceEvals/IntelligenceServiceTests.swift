// docs/ios/port/22-foundation-models.md §8.2, §10.2, §11.0, §12: what the
// system says of its model, what its errors mean, and the one service screens
// ask.

import Foundation
import FoundationModels
import Testing
import TrackerKit

@testable import Tracker
@testable import TrackerIntelligence

@MainActor struct IntelligenceServiceTests {
    @Test func theGate() {
        #expect(ModelGate.state(.available, supportsLocale: true) == .ready)
        #expect(ModelGate.state(.available, supportsLocale: false) == .languageUnsupported)
        for supports in [true, false] {
            #expect(ModelGate.state(.unavailable(.appleIntelligenceNotEnabled), supportsLocale: supports) == .turnedOff)
            #expect(ModelGate.state(.unavailable(.deviceNotEligible), supportsLocale: supports) == .notThisDevice)
            #expect(ModelGate.state(.unavailable(.modelNotReady), supportsLocale: supports) == .preparing)
        }
    }

    // MARK: Errors

    private struct Odd: Error {}

    @Test func whatAnErrorMeans() {
        func means(_ error: any Error) -> IntelligenceFailure { IntelligenceFailure.classify(error) }
        #expect(means(CancellationError()) == .cancelled)
        #expect(means(LanguageModelError.contextSizeExceeded(.init(contextSize: 4096, tokenCount: 5000, debugDescription: ""))) == .tooLong)
        #expect(means(LanguageModelError.guardrailViolation(.init(debugDescription: ""))) == .cantRead)
        #expect(means(LanguageModelError.rateLimited(.init(resetDate: nil, debugDescription: ""))) == .busy)
        #expect(means(LanguageModelError.timeout(.init(debugDescription: ""))) == .busy)
        #expect(means(IntelligenceFailure.tooLong) == .tooLong)
        #expect(means(Odd()) == .other)
    }

    @Test func whatIsSaidOfOne() {
        #expect(IntelligenceFailure.busy.words == "Try again in a moment.")
        #expect(IntelligenceFailure.tooLong.words == "That’s a lot at once. Try a shorter note.")
        for quiet: IntelligenceFailure in [.cancelled, .other, .cantRead, .language("Welsh"), .unavailable(.preparing)] {
            #expect(quiet.words == nil)
        }
    }

    // MARK: Whether it can be asked

    @Test(arguments: IntelligenceState.allCases)
    func onlyAReadyOneIsAsked(_ state: IntelligenceState) async throws {
        let model = StandInModel()
        model.reads = state
        let service = IntelligenceService(model: model)
        #expect(service.state == state && service.isReady == (state == .ready))
        service.prepare(for: .idea)
        #expect(model.prepared == (state == .ready ? [.idea] : []))
        do throws(IntelligenceFailure) {
            _ = try await service.idea(for: "language practice")
            #expect(state == .ready)
        } catch {
            #expect(state != .ready && error == .unavailable(state))
        }
        #expect(model.typed.isEmpty == (state != .ready))
    }

    /// One still on its way is looked for again by itself, and only while it is.
    @Test func itWaitsForTheModel() async throws {
        let model = StandInModel()
        model.reads = .preparing
        let service = IntelligenceService(model: model, again: .milliseconds(5))
        #expect(try await StandInModel.wait { model.looks > 3 })
        model.reads = .ready
        #expect(try await StandInModel.wait { service.isReady })
        let looks = model.looks
        try await Task.sleep(for: .milliseconds(60))
        #expect(model.looks == looks)
        // Turned off in Settings, then the app is in front again.
        model.reads = .turnedOff
        service.refresh()
        #expect(service.state == .turnedOff)
    }

    /// Its files can be cleared while the app is open.
    @Test func aModelThatWentIsNoticed() async {
        let model = StandInModel(), service = IntelligenceService(model: model, again: .seconds(60))
        model.reads = .preparing
        model.failure = IntelligenceFailure.unavailable(.preparing)
        await #expect(throws: IntelligenceFailure.unavailable(.preparing)) { try await service.idea(for: "run") }
        #expect(service.state == .preparing)
    }

    // MARK: Asking

    @Test func whatWasTypedIsTidiedAndNotTooLong() async throws {
        let model = StandInModel(), service = IntelligenceService(model: model)
        _ = try await service.idea(for: "  language \n practice ")
        #expect(model.typed == ["language practice"])
        await #expect(throws: IntelligenceFailure.tooLong) {
            try await service.idea(for: String(repeating: "run and ", count: IntelligenceService.longest / 8 + 1))
        }
        #expect(model.typed.count == 1, "the model isn't asked")
    }

    @Test func aQuestionIsOneACheckinMayAsk() async throws {
        let model = StandInModel(), service = IntelligenceService(model: model)
        let run = TrackerRef(uri: "at://did:plc:a/app.ethogram.number/run", rkey: "run", collection: "app.ethogram.number",
                             value: ["name": "Run", "inputMethod": "value", "unit": "km"])
        let facts = QuestionFacts(run, asked: ["How many km today?"], viewer: UnitsViewer(system: .metric, did: nil))
        model.questions = ["how far did you run today!?"]
        #expect(try await service.question(about: facts) == "How far did you run today?" && model.again == [false])
        // One it asks already, then one that isn't a question: a third is asked for.
        model.start(["how many km today", "Tell me about it.", "Did you get out for a run today?"])
        #expect(try await service.question(about: facts) == "Did you get out for a run today?" && model.again == [false, true, true])
        // And no more than that.
        model.start(["Tell me about it."])
        #expect(try await service.question(about: facts) == nil && model.again.count == 3)
    }

    private static let viewer = UnitsViewer(system: .metric, did: "did:plc:a", locale: Locale(identifier: "en_GB"))

    private static func tracker(_ kind: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:a/app.ethogram.\(kind)/\(rkey)", rkey: rkey, collection: "app.ethogram.\(kind)", value: value)
    }

    private static let notes = tracker("list", "notes", ["name": "Journal", "inputMethod": "composer"])

    /// The journal, then as many counters as make `count`.
    private func catalog(_ count: Int = 1) -> LogCatalog {
        let counters = (1...count).dropFirst().map { Self.tracker("number", "\($0)", ["name": .string("Count \($0)"), "inputMethod": "counter"]) }
        return LogCatalog([Self.notes] + counters, viewer: Self.viewer)
    }

    /// Only what the note says comes back, whatever the model made of it.
    @Test func aNoteLogsWhatItSays() async throws {
        let model = StandInModel(), service = IntelligenceService(model: model)
        model.plan = LogPlan(logs: [ProposedLog(uri: Self.notes.uri, "slept badly"), ProposedLog(uri: Self.notes.uri, "slept like a log")])
        let plan = try await service.logs(for: " Slept badly ", in: catalog())
        #expect(plan.logs.map(\.answers.first?.text) == ["slept badly"] && model.typed == ["Slept badly"])
        // With nothing to log to, or too much said, it isn't asked.
        #expect(try await service.logs(for: "ran", in: LogCatalog([], viewer: Self.viewer)) == LogPlan(left: [.init("ran")]))
        await #expect(throws: IntelligenceFailure.tooLong) {
            try await service.logs(for: String(repeating: "ran and ", count: IntelligenceService.longest / 8 + 1), in: catalog())
        }
        #expect(model.typed.count == 1)
        // The ones the rules found are always among those it is told of.
        _ = try await service.logs(for: "ran", in: catalog(40), first: ["at://did:plc:a/app.ethogram.number/40"])
        #expect(model.catalogs.last?.items.count == 30 && model.catalogs.last?.items.contains { $0.alias == "t40" } == true)
    }

    @Test func aWeekHasOnlyItsOwnFigures() async throws {
        let model = StandInModel(), service = IntelligenceService(model: model)
        let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
        let entry = RepoRecord(uri: "at://did:plc:a/app.ethogram.entry/one", rkey: "one", collection: "app.ethogram.entry",
                               value: ["date": "2026-10-06", "value": 1, "note": "Slept in"])
        let facts = WeekFacts(ProjectContext(trackers: [Self.notes], entriesByTracker: [Self.notes.uri: [entry]]), now: Date(timeIntervalSince1970: 1_791_882_000),
                              cal: london, locale: Self.viewer.locale, viewer: Self.viewer)
        #expect(facts.facts.count == 1)
        model.weeks = [WeekDraft(notes: ["You wrote 12 notes."], question: ""), WeekDraft(notes: ["You wrote about your sleep."], question: "What helps?")]
        #expect(try await service.week(facts) == WeekReflection(notes: ["You wrote about your sleep."], question: "What helps?"))
        #expect(model.again == [false, true])
        model.weeks = [WeekDraft(notes: ["You wrote 12 notes."], question: "")]
        #expect(try await service.week(facts) == nil && model.weeksAsked == 4)
    }

    /// An account change ends what is under way, even when the model goes on to
    /// answer it.
    @Test func anAccountChangeCancels() async throws {
        let model = StandInModel(), service = IntelligenceService(model: model)
        model.holds = true
        let asking = Task { () -> IntelligenceFailure? in
            do throws(IntelligenceFailure) {
                _ = try await service.idea(for: "run")
                return nil
            } catch {
                return error
            }
        }
        #expect(try await StandInModel.wait { model.isHolding })
        await IntelligenceAccountHandler(service).leaving("did:plc:a", .switched)
        model.answer()
        #expect(await asking.value == .cancelled)
        // The next account asks as usual.
        model.holds = false
        #expect(try await service.idea(for: "run") == model.shape)
    }

    // MARK: What the model answers

    private func idea(_ json: String) throws -> TrackerIdea { try TrackerIdea(GeneratedContent(json: json)) }

    @Test func anAnswerIsAShape() throws {
        let run = try idea(#"{"name":"Run","kind":"amount","unit":"km","goal":{"type":"total","amount":20,"per":"week"},"decimals":1,"options":[],"columns":[],"question":"How far did you run today?"}"#)
        #expect(run.shape == IdeaShape(name: "Run", kind: .amount, unit: "km", decimals: 1, goal: .total(amount: 20, per: .week),
                                       question: "How far did you run today?"))
    }

    /// One of everything a note can be logged to.
    private static let every = LogCatalog([
        tracker("number", "stretch", ["name": "Stretch", "inputMethod": "toggle"]),
        tracker("number", "water", ["name": "Water", "inputMethod": "counter", "unit": "glasses"]),
        tracker("number", "run", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]),
        tracker("number", "sleep", ["name": "Sleep", "inputMethod": "rating", "rating": ["min": 1, "max": 5]]),
        tracker("time", "reading", ["name": "Reading", "categories": ["Book", "Book", "Paper"]]),
        tracker("time", "nap", ["name": "Nap"]),
        notes,
        tracker("list", "tea", ["name": "Tea", "inputMethod": "choice", "vocabulary": ["Green", "Black"]]),
        tracker("dataset", "ride", ["name": "Ride", "fields": [
            ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
            ["key": "reps", "label": "Reps", "type": "number"],
            ["key": "rest", "label": "Rest", "type": "duration", "unit": "min"],
            ["key": "feel", "label": "Feel", "type": "rating"],
            ["key": "where", "label": "Where", "type": "choice", "vocabulary": ["In", "Out"]],
            ["key": "day", "label": "Day", "type": "text"],
            ["key": "hard", "label": "Hard", "type": "toggle"],
        ]]),
    ], viewer: viewer)

    /// A tracker of each kind is a schema the system takes, and each answer is
    /// read back as the field it goes into would be typed.
    @Test func whatANoteIsReadInto() throws {
        #expect(Self.every.items.count == 9)
        _ = try LogSchema(catalog: Self.every).make()
        let plan = try LogDecoder(catalog: Self.every).plan(GeneratedContent(json: #"""
        {"logs": [
          {"tracker": "t1", "day": "today", "done": true},
          {"tracker": "t2", "day": "yesterday", "count": 3, "mode": "add"},
          {"tracker": "t3", "day": "today", "amount": 3.1, "unit": "miles"},
          {"tracker": "t3", "day": "today", "amount": 5},
          {"tracker": "t4", "day": "today", "rating": 2},
          {"tracker": "t5", "day": "today", "minutes": 45, "category": "Book"},
          {"tracker": "t6", "day": "today", "minutes": 20},
          {"tracker": "t7", "day": "today", "note": "slept badly"},
          {"tracker": "t8", "day": "today", "choice": "Green"},
          {"tracker": "t9", "day": "today", "f_distance": 20, "f_distance_unit": "km", "f_rest": 5, "f_feel": 7, "f_day": "Easy", "f_hard": false},
          {"tracker": "t9", "day": "today"},
          {"tracker": "t99", "day": "today", "done": true}
        ], "unmatched": ["called mum"]}
        """#))
        #expect(plan.logs.map(\.uri) == [0, 1, 2, 2, 3, 4, 5, 6, 7, 8].map { Self.every.items[$0].uri })
        #expect(plan.logs.prefix(9).map { $0.answers[0].text } == ["yes", "3", "3.1 miles", "5", "2", "45 min", "20 min", "slept badly", "Green"])
        #expect(plan.logs[1].day == .yesterday && plan.logs[1].adds == true && plan.logs[5].category == "Book" && plan.logs[6].category == nil)
        #expect(plan.logs[9].answers.map { "\($0.column) \($0.text)" }
            == ["distance 20 km", "rest 5 min", "feel 7", "day Easy", "hard no"])
        #expect(plan.left == [.init("called mum")])
    }

    /// Every kind, column and goal of the model's has its own in TrackerKit.
    @Test func everyKindHasItsOwn() {
        func shape(_ kind: TrackerIdea.Kind, _ goal: TrackerIdea.GoalIdea = .none, _ type: TrackerIdea.ColumnType = .number) -> IdeaShape {
            TrackerIdea(name: "Thing", kind: kind, unit: "", goal: goal, decimals: 0, options: ["One"],
                        columns: [.init(label: "A", type: type, unit: "kg")], rating: .init(low: 0, high: 10), question: "").shape
        }
        let kinds: [(TrackerIdea.Kind, IdeaShape.Kind)] = [
            (.yesNo, .yesNo), (.count, .count), (.amount, .amount), (.rating, .rating), (.timer, .timer), (.notes, .notes), (.pickOne, .pickOne),
            (.form, .form), (.project, .project),
        ]
        #expect(Set(kinds.map(\.1)) == Set(IdeaShape.Kind.allCases))
        for (theirs, ours) in kinds { #expect(shape(theirs).kind == ours) }
        let types: [(TrackerIdea.ColumnType, FieldType)] = [
            (.number, .number), (.text, .text), (.choice, .choice), (.rating, .rating), (.duration, .duration), (.toggle, .toggle),
        ]
        for (theirs, ours) in types { #expect(shape(.form, .none, theirs).columns == [.init(label: "A", type: ours, unit: "kg")]) }
        let goals: [(TrackerIdea.GoalIdea, IdeaShape.Goal)] = [
            (.streak(times: 3, per: .week), .streak(times: 3, per: .week)), (.total(amount: 8, per: .day), .total(amount: 8, per: .day)),
            (.average(amount: 4, per: .month), .average(amount: 4, per: .month)), (.range(low: 7, high: 9), .range(low: 7, high: 9)),
            (.limit(amount: 2, per: .day), .limit(amount: 2, per: .day)),
        ]
        for (theirs, ours) in goals { #expect(shape(.count, theirs).goal == ours) }
        #expect(shape(.rating).rating == .init(low: 0, high: 10) && shape(.count).options == ["One"])
    }
}
