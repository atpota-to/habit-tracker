// docs/ios/port/22-foundation-models.md §11.2, §11.4 and 11 §7.1, §9.1: Shape
// it, first run's typed ideas and a check-in question's Suggest, over the
// sample account and a model of the test's own.

import Foundation
import Testing
import TrackerIntelligence
import TrackerKit

@testable import Tracker

@MainActor struct SuggestionTests {
    private struct App {
        let container: AppContainer
        let model: StandInModel

        var store: TrackerStore { container.store }
    }

    private func launch(_ words: String = "-fixture default", _ model: StandInModel = StandInModel()) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone), intelligence: model)
        await container.start()
        try await wait { container.store.loadedAt != nil }
        return App(container: container, model: model)
    }

    private func wait(_ isDone: () -> Bool) async throws { #expect(try await StandInModel.wait(isDone)) }

    // MARK: Shape it

    private func newTracker(_ app: App) -> NewTrackerViewModel {
        let c = app.container
        c.router.openCreate(step: .kind)
        return NewTrackerViewModel(
            tools: TrackerSettingsTools(
                store: c.store, spaces: c.spaces, groups: c.groups, sync: c.sync, toasts: c.toasts, router: c.router, clock: c.clock),
            intelligence: c.intelligence)
    }

    @Test func shapeItOpensTheFlowFilledIn() async throws {
        let app = try await launch(), page = newTracker(app)
        let shaper = try #require(page.shaper)
        app.model.shape = IdeaShape(name: "Drink Water", kind: .count, unit: "glasses", goal: .total(amount: 8, per: .day),
                                    question: "How many glasses did you drink today?")
        page.query = "drink 8 glasses of water a day"
        page.shape { page.make($0) }
        #expect(shaper.isShaping)
        try await wait { page.state.step == .details }
        #expect(app.model.typed == ["drink 8 glasses of water a day"])
        #expect(page.query.isEmpty && !shaper.isShaping && page.isShaped)
        let draft = page.draft
        #expect(draft.name == "Drink water" && draft.substrate == .number && draft.inputMethod == .counter && draft.config.unit == "glasses")
        #expect(draft.prompt == "How many glasses did you drink today?" && draft.goal?.raw["targetValue"] == 8 && draft.goal?.raw["scope"] == "current")
        #expect(draft.visibility == nil, "who sees it is asked, never suggested")
        // Nothing is made until Create is pressed, as with any idea.
        #expect(!app.store.trackers.contains { $0.tracker.name == "Drink water" })
        // A kind of their own choosing isn't a suggestion.
        page.make(.back)
        page.pickKind(.yesno)
        #expect(!page.isShaped)
    }

    @Test func typingOnLetsTheOldWordsGo() async throws {
        let app = try await launch(), page = newTracker(app), shaper = try #require(page.shaper)
        app.model.holds = true
        page.query = "run"
        page.shape { page.make($0) }
        try await wait { app.model.isHolding }
        page.query = "running"
        #expect(!shaper.isShaping)
        app.model.answer()
        try await Task.sleep(for: .milliseconds(50))
        #expect(page.state.step == .kind && page.query == "running" && shaper.failure == nil)
        // And leaving does.
        page.shape { page.make($0) }
        try await wait { app.model.isHolding }
        page.leave()
        app.model.answer()
        try await Task.sleep(for: .milliseconds(50))
        #expect(page.state.step == .kind && !shaper.isShaping)
    }

    /// A kind picked while it is shaped is their answer, and so is going on
    /// from one and coming back: what comes later doesn't take its place.
    @Test func aKindPickedMeanwhileStays() async throws {
        let app = try await launch(), page = newTracker(app), shaper = try #require(page.shaper)
        app.model.holds = true
        for movesOn in [false, true] {
            if movesOn { page.pickKind(.yesno) }
            page.query = "run"
            page.shape { page.make($0) }
            try await wait { app.model.isHolding }
            if movesOn {
                page.make(.next)
                #expect(page.state.step == .details)
                page.make(.back)
            } else {
                page.pickKind(.rating)
            }
            #expect(!shaper.isShaping)
            app.model.answer()
            try await Task.sleep(for: .milliseconds(50))
            #expect(page.state.step == .kind && page.draft.inputMethod == (movesOn ? .toggle : .rating) && !page.isShaped)
        }
    }

    @Test(arguments: [
        (IntelligenceFailure.busy, "Try again in a moment." as String?), (.tooLong, "That’s a lot at once. Try a shorter note."),
        (.cantRead, "Couldn’t shape that."), (.other, "Couldn’t shape that."), (.cancelled, nil),
    ])
    func whyNothingWasShaped(_ failure: IntelligenceFailure, _ words: String?) async throws {
        let app = try await launch(), page = newTracker(app), shaper = try #require(page.shaper)
        app.model.failure = failure
        page.query = "run"
        page.shape { page.make($0) }
        try await wait { !shaper.isShaping }
        #expect(shaper.failure == words && page.state.step == .kind && page.query == "run")
        page.query = "runs"
        #expect(shaper.failure == nil)
    }

    /// Without a model there is no button, and a press by any other way does
    /// nothing.
    @Test(arguments: IntelligenceState.allCases.filter { $0 != .ready })
    func withoutAModel(_ state: IntelligenceState) async throws {
        let model = StandInModel()
        model.reads = state
        let app = try await launch("-fixture default", model), page = newTracker(app), shaper = try #require(page.shaper)
        #expect(!shaper.isOffered)
        page.query = "run"
        page.shape { page.make($0) }
        let setup = checkin(app, "evening"), row = try firstAsked(setup)
        #expect(setup.suggestions?.isOffered == false)
        setup.suggest(row)
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.typed.isEmpty && model.facts.isEmpty && !shaper.isShaping && shaper.failure == nil)
        #expect(setup.suggestions?.isAsking(row.uri) == false && setup.suggestions?.note(row.uri, holding: setup.question(row)) == nil)
    }

    // MARK: Suggest

    private func checkin(_ app: App, _ id: String) -> CheckinSetupViewModel {
        let c = app.container
        let model = CheckinSetupViewModel(id: id, store: c.store, device: c.device, sync: c.sync, toasts: c.toasts, reminders: c.reminders,
                                          clock: c.clock, intelligence: c.intelligence)
        model.read()
        return model
    }

    private func firstAsked(_ setup: CheckinSetupViewModel) throws -> OrderRow {
        let row = setup.order.first { $0.asked }
        return try #require(row)
    }

    private let label = "Suggested by Apple Intelligence on this \(DeviceTraits.word.rawValue). Check it before you keep it."

    @Test func aSuggestionOnlyFillsTheField() async throws {
        let app = try await launch(), setup = checkin(app, "evening"), suggestions = try #require(setup.suggestions)
        let row = try firstAsked(setup), kept = app.store.tracker(byUri: row.uri)?.value["prompt"]
        app.model.questions = ["How far did you get today?", "Did you get out today?"]
        setup.suggest(row)
        #expect(suggestions.isAsking(row.uri))
        try await wait { !suggestions.isAsking(row.uri) }
        #expect(setup.question(row) == "How far did you get today?" && setup.state.dirty)
        #expect(suggestions.note(row.uri, holding: setup.question(row))?.hasPrefix("Suggested by Apple Intelligence on this i") == true)
        #expect(app.store.tracker(byUri: row.uri)?.value["prompt"] == kept, "nothing is saved")
        // The next one is asked for knowing the last.
        setup.suggest(row)
        try await wait { !suggestions.isAsking(row.uri) }
        #expect(setup.question(row) == "Did you get out today?")
        #expect(app.model.facts.last?.asked.contains("How far did you get today?") == true)
        #expect(app.model.facts.last?.asked.contains(setup.defaultQuestion(row)) == true)
        // Changed by hand, it is theirs.
        setup.edit { $0.prompts[row.uri] = "Did you get out at all today?" }
        #expect(suggestions.note(row.uri, holding: setup.question(row)) == nil)
        // Saved, it is the tracker's.
        #expect(await setup.save())
        #expect(app.store.tracker(byUri: row.uri)?.value["prompt"] == "Did you get out at all today?")
    }

    @Test func whatIsTypedMeanwhileStays() async throws {
        let app = try await launch(), setup = checkin(app, "evening"), suggestions = try #require(setup.suggestions)
        let rows = setup.order.filter(\.asked), row = try #require(rows.first), other = try #require(rows.last)
        app.model.holds = true
        setup.suggest(row)
        setup.suggest(other)
        setup.suggest(row)
        try await wait { app.model.facts.count == 2 }
        setup.edit { $0.prompts[row.uri] = "Mine?" }
        setup.include(other.uri, false)
        app.model.answer()
        try await wait { suggestions.asking.isEmpty }
        #expect(setup.question(row) == "Mine?" && setup.state.draft?.prompts[other.uri] == nil)
        #expect(app.model.facts.count == 2, "a second press while it is asked is no second question")
        // Discard ends one under way.
        setup.suggest(row)
        try await wait { app.model.isHolding }
        setup.discard()
        app.model.answer()
        try await Task.sleep(for: .milliseconds(50))
        #expect(!setup.state.dirty && suggestions.asking.isEmpty)
    }

    @Test func whyThereIsNoQuestion() async throws {
        let app = try await launch(), setup = checkin(app, "evening"), suggestions = try #require(setup.suggestions)
        let row = try firstAsked(setup), before = setup.question(row)
        func press() async throws -> String? {
            setup.suggest(row)
            try await wait { !suggestions.isAsking(row.uri) }
            return suggestions.note(row.uri, holding: setup.question(row))
        }
        app.model.questions = ["Tell me about it."]
        #expect(try await press() == "Couldn’t suggest a question.")
        app.model.failure = IntelligenceFailure.busy
        #expect(try await press() == "Try again in a moment.")
        // Nobody wrote a note here to make shorter.
        for failure in [IntelligenceFailure.cantRead, .tooLong] {
            app.model.failure = failure
            #expect(try await press() == "Couldn’t suggest a question.")
        }
        app.model.failure = nil
        #expect(setup.question(row) == before && !setup.state.dirty)
        #expect(IntelligenceWords.label(.iPhone).contains("on this iPhone.") && IntelligenceWords.label(.iPad).contains("on this iPad."))
    }

    // MARK: First run

    private func firstRun(_ app: App) -> FirstRunViewModel {
        let c = app.container
        return FirstRunViewModel(c.social, device: c.device, onboarding: c.onboarding, router: c.router, intelligence: c.intelligence)
    }

    private func type(_ words: String, _ page: FirstRunViewModel) {
        page.state.type(words)
        page.state.add()
        page.shapeTyped()
    }

    @Test func aTypedIdeaIsShapedInPlace() async throws {
        let app = try await launch("-fixture first-run"), page = firstRun(app), shaping = try #require(page.shaping)
        type("Language practice", page)
        // It is there at once, as a yes or no.
        #expect(page.state.ideas.map(\.label) == ["Language practice"] && page.state.ideas.first?.preset.inputMethod == .toggle)
        try await wait { shaping.hasShaped }
        let idea = try #require(page.state.ideas.first)
        #expect(idea.label == "Language practice" && idea.note == "time spent" && idea.preset.substrate == .time)
        #expect(idea.prompt == "How long did you practise today?")
        // One of the page's own is never asked about, nor a typed one twice.
        type("water", page)
        type("language practice", page)
        try await Task.sleep(for: .milliseconds(50))
        #expect(app.model.typed == ["Language practice"])
    }

    /// Next never waits, and what comes after it changes nothing.
    @Test func nextLeavesItAsItIs() async throws {
        let app = try await launch("-fixture first-run"), page = firstRun(app)
        app.model.holds = true
        type("Language practice", page)
        try await wait { app.model.isHolding }
        let moved = page.state.next()
        #expect(moved)
        page.shaping?.pause()
        app.model.answer()
        try await Task.sleep(for: .milliseconds(50))
        #expect(page.state.step != .ideas && page.state.ideas.first?.preset.inputMethod == .toggle && page.shaping?.hasShaped == false)
        // Coming back asks again.
        app.model.holds = false
        page.state.back()
        page.shapeTyped()
        try await wait { page.state.ideas.first?.preset.substrate == .time }
    }

    @Test func aFailureLeavesTheYesOrNo() async throws {
        let app = try await launch("-fixture first-run"), page = firstRun(app)
        app.model.failure = IntelligenceFailure.cantRead
        type("Language practice", page)
        try await wait { app.model.typed.count == 1 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(page.state.ideas.first?.preset.inputMethod == .toggle && page.shaping?.hasShaped == false && page.state.notice.isEmpty)
    }

    // MARK: The sample account

    /// A sample account has no model unless it is asked for, so nobody else's
    /// screenshots change.
    @Test func theSampleAccountHasNone() {
        #expect(AppContainer.preview().intelligence.state == .notThisDevice)
    }
}
