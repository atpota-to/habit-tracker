// New tracker's From Apple Health over the sample account and four weeks of
// samples in memory (docs/ios/port/25-health-opt-in.md §3.2): what Create asks
// first, what it writes once it is answered, and that putting the question
// away makes nothing. What each step holds is TrackerKit's `TrackerForm`, and
// the words are its `HealthWords`, both tested there.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct HealthNewTrackerTests {
    /// What the words call the simulator the tests run on.
    private let device = DeviceTraits.isPhone ? "iPhone" : "iPad"

    /// The app past its gate, New tracker open, with Apple Health in memory.
    @MainActor private final class Rig {
        let app: AppContainer
        var store: TrackerStore { app.store }
        var toast: String? { app.toasts.toasts.last { !$0.leaving }?.message }
        private let before: Set<String>

        init(_ health: String = "samples", fixture: String = "default") async throws {
            let words = "-fixture \(fixture)\(health.isEmpty ? "" : " -health \(health)") -now 2026-12-17T20:00"
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
            let app = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            self.app = app
            await app.start()
            app.sync.set(online: true)
            app.router.gate(.ready)
            for _ in 0..<1000 where app.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            before = Set(app.store.trackers.map(\.uri))
        }

        func wait(_ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone())
        }

        /// What Create has made.
        var made: [TrackerRef] { store.trackers.filter { !before.contains($0.uri) } }

        func model(kind: KindID? = nil) -> NewTrackerViewModel {
            app.router.openCreate(step: .kind, kind: kind)
            return NewTrackerViewModel(
                kind: kind,
                tools: TrackerSettingsTools(
                    store: store, spaces: app.spaces, groups: app.groups, sync: app.sync, toasts: app.toasts, router: app.router, clock: app.clock),
                engine: app.health)
        }

        /// One that reads `preset`, at its last step.
        func ready(_ preset: String, name: String? = nil) -> NewTrackerViewModel {
            let model = model()
            model.pickKind(.health)
            model.make(.next)
            model.draft = TrackerForm.pickHealth(model.draft, preset, viewer: store.unitsViewer)
            if let name { model.draft.name = name }
            // A workout's type brings its sport's emoji; every other type
            // asks for one, as any new tracker does (D-37, 00 C-286).
            if TrackerGlyph.emoji(of: model.draft.icon).isEmpty { model.draft.icon = "📏" }
            // Nothing from Apple Health has a default for who can see it, nor
            // has a workout's heart rate (D-35).
            model.draft.config.fields = model.draft.config.fields?.map {
                $0.undecided ? TrackerForm.withColumnVisibility($0, .unlisted) : $0
            }
            model.make(.open(.who))
            #expect(model.state.audience(model.standing) == nil)
            model.choose(.unlisted)
            return model
        }

        /// Create, and Apple's sheet answered.
        func create(_ model: NewTrackerViewModel) async throws {
            await model.create()
            let sheet = try #require(model.linking)
            #expect(sheet.flow.step == .explain && made.isEmpty)
            sheet.send(.continueToSystem)
            try await answer(sheet)
        }

        /// How far back, as it says by itself.
        func answer(_ sheet: HealthLinkModel, after others: Int = 0) async throws {
            try await wait { sheet.isClosed || sheet.flow.step == .outcome || sheet.flow.step == .history }
            if sheet.flow.step == .history {
                #expect(made.count == others)
                sheet.choosePast()
            }
        }
    }

    @Test func itIsMadeOnceAppleHealthIsAsked() async throws {
        let rig = try await Rig(), model = rig.ready("steps")
        #expect(model.state.isLast && model.draft.name == "Steps" && model.autoTile != nil)
        try await rig.create(model)
        try await rig.wait { rig.made.count == 1 }
        let steps = try #require(rig.made.first), link = try #require(steps.value["health"]?.objectValue)
        #expect(link["metric"] == "steps" && link["direction"] == "read" && link["publish"] != true)
        #expect(rig.store.healthStanding(steps).isUsedHere)
        // No outcome is drawn while the sheet goes: the toast says it.
        #expect(model.linking?.isClosed == true && model.linking?.page == .history)
        #expect(rig.toast == "Steps is ready. It fills in from Apple Health on this \(device).")
        #expect(rig.app.router.flow == nil && rig.app.router.path(of: .trackers) == [.tracker(uri: steps.uri, suffix: nil)])
        // Read into this device's file, and not into the account.
        try await rig.wait { rig.store.readEntries(for: steps.uri).count > 7 }
        #expect(rig.store.entries(for: steps.uri).isEmpty)
        // Pressed again, there is only the one.
        await model.create()
        #expect(rig.made.count == 1)
    }

    /// What was asked before isn't asked again: only how far back is.
    @Test func nothingLeftToAsk() async throws {
        let rig = try await Rig(), first = rig.ready("steps")
        try await rig.create(first)
        try await rig.wait { rig.made.count == 1 }
        rig.store.applyHealth(HealthApply(choice: nil, linkIn: .record), to: rig.made[0].uri)
        let again = rig.ready("steps", name: "Steps again")
        await again.create()
        let sheet = try #require(again.linking)
        #expect(sheet.flow.step == .history && rig.made.count == 1)
        try await rig.answer(sheet, after: 1)
        try await rig.wait { rig.made.count == 2 }
    }

    @Test func copyingIsAgreedToFirst() async throws {
        let rig = try await Rig(), model = rig.ready("steps")
        model.draft.health?.destination = .tracker
        await model.create()
        let put = try #require(model.linking)
        #expect(put.flow.step == .confirmCopy)
        // Put away: nothing is made, and it can be pressed again.
        put.send(.cancel)
        #expect(put.isClosed && rig.made.isEmpty && !model.state.isCreating)

        await model.create()
        let sheet = try #require(model.linking)
        #expect(sheet !== put && sheet.flow.step == .confirmCopy)
        sheet.send(.confirmCopy)
        #expect(sheet.flow.step == .explain && rig.made.isEmpty)
        sheet.send(.continueToSystem)
        try await rig.answer(sheet)
        try await rig.wait { rig.made.count == 1 }
        let steps = try #require(rig.made.first)
        #expect(steps.value["health"]?.objectValue?["publish"] == true)
        #expect(rig.toast == "Steps is ready. Its figures from Apple Health are copied in each day.")
        // From today on, as was agreed.
        try await rig.wait { !rig.store.entries(for: steps.uri).isEmpty }
        #expect(rig.store.entries(for: steps.uri).compactMap(\.entry.date) == ["2026-12-17"])
        #expect(rig.store.entries(for: steps.uri).allSatisfy { jsTruthy($0.value["auto"]) })
    }

    @Test func keptOnThisDeviceInstead() async throws {
        let rig = try await Rig(), model = rig.ready("steps")
        model.draft.health?.destination = .tracker
        await model.create()
        let sheet = try #require(model.linking)
        sheet.send(.keepOnDevice)
        sheet.send(.continueToSystem)
        try await rig.answer(sheet)
        try await rig.wait { rig.made.count == 1 }
        #expect(rig.made[0].value["health"]?.objectValue?["publish"] != true)
        #expect(rig.toast == "Steps is ready. It fills in from Apple Health on this \(device).")
    }

    /// A sensitive one is named by hand, and its public record says nothing of
    /// what it reads.
    @Test func aSensitiveOneSaysNothingInTheAccount() async throws {
        let rig = try await Rig(), model = rig.model()
        model.pickKind(.health)
        model.make(.next)
        model.press()
        #expect(model.stop.missing == .preset && model.askedForPreset == 1 && model.reason == HealthWords.presetBlocker)
        model.draft = TrackerForm.pickHealth(model.draft, "stateOfMind", viewer: rig.store.unitsViewer)
        #expect(model.draft.name.isEmpty)
        model.press()
        #expect(model.stop.missing == .name && model.state.step == .details && model.askedForPreset == 0)
        model.draft.name = "How I feel"
        // Named, it asks for its emoji: a Health type brings none (D-37, 00 C-286).
        model.press()
        #expect(model.stop.missing == .emoji && model.primaryWords == "Pick an emoji")
        model.draft.icon = "🙂"
        model.make(.open(.who))
        // Nothing is chosen for it, and Create waits (D-35).
        #expect(model.state.audience(model.standing) == nil)
        model.press()
        #expect(model.stop.missing == .audience && model.reason == HealthData.pickWho && rig.made.isEmpty && model.linking == nil)
        model.choose(.unlisted)
        #expect(model.reason.isEmpty)
        try await rig.create(model)
        try await rig.wait { rig.made.count == 1 }
        let made = try #require(rig.made.first), at = rig.store.healthStanding(made)
        #expect(made.value["health"] == nil && at.source == .device && at.isUsedHere)
        #expect(made.value["visibility"] == "unlisted")
    }

    /// A workout's sport, columns and metrics are its template's, and a
    /// check-in may still ask for it.
    @Test func aWorkout() async throws {
        let rig = try await Rig(), model = rig.ready("workout-run")
        #expect(TrackerForm.pickedKind(model.draft) == .health && model.draft.config.sport == "run")
        #expect(model.draft.icon == "🏃")
        model.checkins.set("evening", true)
        try await rig.create(model)
        try await rig.wait { rig.made.count == 1 }
        let running = try #require(rig.made.first)
        #expect(running.value["entryMode"] == "workout" && running.value["sport"] == "run" && running.value["health"] != nil)
        let metrics = running.value["metrics"]?.arrayValue ?? []
        #expect(metrics.count == 4)
        try await rig.wait {
            let checkins = (rig.store.checkins?.value["checkins"]?.arrayValue ?? []).compactMap(\.objectValue)
            return checkins.contains { $0["trackers"]?.arrayValue?.contains(.string(running.uri)) == true }
        }
    }

    /// How far back comes before there is a tracker, which is made with what
    /// was ticked, and not at all when it is put away.
    @Test func earlierRunsComeWithIt() async throws {
        let rig = try await Rig("history"), model = rig.ready("workout-run")
        func ask() async throws -> HealthLinkModel {
            await model.create()
            let sheet = try #require(model.linking)
            if sheet.flow.step == .explain { sheet.send(.continueToSystem) }
            try await rig.wait { sheet.flow.step == .history }
            return sheet
        }
        let put = try await ask()
        put.send(.cancel)
        #expect(put.isClosed && rig.made.isEmpty && !model.state.isCreating)

        let sheet = try await ask()
        sheet.send(.setRange(.all))
        try await rig.wait { sheet.history?.waitsForList == false }
        let found = try #require(sheet.history)
        #expect(found.listed.count > 200)
        sheet.send(.tickAll(false))
        let one = try #require(found.listed.last { $0.canTick })
        sheet.send(.tick(one.rkey, true))
        sheet.choosePast()
        try await rig.wait { rig.made.count == 1 }
        let running = try #require(rig.made.first)
        #expect(rig.store.healthStanding(running).entry?.picked == [one.rkey])
        try await rig.wait { rig.store.readEntries(for: running.uri).contains { $0.rkey == one.rkey } }
        #expect(rig.store.readEntries(for: running.uri).allSatisfy { $0.rkey == one.rkey || $0.entry.date == "2026-12-17" })
    }

    /// Where Apple Health is restricted it is made to log by hand, and says so.
    @Test func restricted() async throws {
        let rig = try await Rig("restricted"), model = rig.ready("steps")
        await model.create()
        if let sheet = model.linking, !sheet.isClosed {
            sheet.send(.continueToSystem)
            try await rig.wait { sheet.isClosed || sheet.flow.step == .outcome }
            if !sheet.isClosed { sheet.send(.done) }
        }
        try await rig.wait { rig.made.count == 1 }
        #expect(rig.made[0].value["health"] == nil)
        #expect(rig.toast == "Steps is ready to log by hand. Apple Health is restricted on this \(device).")
    }

    /// Left while Apple Health is asked: nothing is made after that.
    @Test func leftBeforeItIsAnswered() async throws {
        let rig = try await Rig(), model = rig.ready("steps")
        await model.create()
        let sheet = try #require(model.linking)
        model.leave()
        sheet.send(.continueToSystem)
        try await rig.answer(sheet)
        try await Task.sleep(for: .milliseconds(200))
        #expect(rig.made.isEmpty)
    }

    /// A link here where there is no Apple Health starts any other tracker.
    @Test func whereThereIsNone() async throws {
        let rig = try await Rig("")
        #expect(!rig.store.healthIsAvailable)
        #expect(!rig.model(kind: .health).state.hasDraft)
        #expect(try await Rig().model(kind: .health).draft.health != nil)
    }
}
