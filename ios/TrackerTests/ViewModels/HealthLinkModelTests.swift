// The link sheet over the sample account and four weeks of samples in memory
// (docs/ios/port/25-health-opt-in.md §3.3, §4, §6): what each way through it
// writes and shows, that putting it away writes nothing, and what a refusal
// comes to. Which step follows which is TrackerKit's `HealthLinkFlow`, and the
// words are its `HealthWords`, both tested there.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct HealthLinkModelTests {
    /// The app past its gate, with Apple Health in memory.
    @MainActor private final class Rig {
        let app: AppContainer
        var store: TrackerStore { app.store }
        var toasts: [ToastCenter.Toast] { app.toasts.toasts.filter { !$0.leaving } }

        init(_ words: String = "-fixture default -health samples") async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + "\(words) -now 2026-12-17T20:00".split(separator: " ").map(String.init)))
            let app = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            self.app = app
            await app.start()
            app.sync.set(online: true)
            app.router.gate(.ready)
            try await wait { app.store.loadedAt != nil }
        }

        func wait(_ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone())
        }

        var tools: HealthTools {
            HealthTools(store: store, spaces: app.spaces, toasts: app.toasts, clock: app.clock, engine: app.health)
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
        func open(_ action: HealthSectionAction, _ name: String) throws -> HealthLinkModel {
            try #require(HealthLinkModel(action, for: try tracker(name), tools: tools))
        }
        func standing(_ name: String) throws -> HealthStanding { store.healthStanding(try tracker(name)) }

        /// Through the explainer and Apple's sheet, to what came of it.
        func allow(_ sheet: HealthLinkModel) async throws {
            #expect(sheet.flow.step == .explain)
            sheet.send(.continueToSystem)
            try await wait { sheet.flow.step == .outcome }
        }

        /// Weight, filled in from Apple Health.
        func linked(_ name: String = "Weight") async throws {
            let sheet = try open(.use, name)
            await sheet.askFirst()
            try await allow(sheet)
            sheet.send(.done)
        }
    }

    // MARK: Linking one there is

    @Test func fillsInATrackerThereIs() async throws {
        let rig = try await Rig(), sheet = try rig.open(.use, "Weight")
        #expect(sheet.flow.step == .choose && sheet.flow.choice.read && sheet.flow.choice.destination == .device && sheet.title.contains("Weight"))
        await sheet.askFirst()
        #expect(sheet.explainer.map(\.text).joined(separator: " ").contains("weight"))
        // Nothing is written before Apple Health has answered.
        #expect(try rig.standing("Weight").link == nil)
        try await rig.allow(sheet)
        #expect(sheet.flow.outcome == .linked(save: .notApplicable, limitedFrom: nil) && sheet.successes == 1)
        let at = try rig.standing("Weight")
        #expect(at.isUsedHere && at.source == .record && at.link?.metric == "bodyMass" && at.link?.publish != true)
        try await rig.wait { !sheet.outcome.isReading && sheet.outcome.figures != nil }
        #expect(sheet.outcome.notes.isEmpty)
        // It is read into this device's file, never into the account.
        #expect(rig.store.entries(for: at.tracker.uri).allSatisfy { !jsTruthy($0.value["auto"]) })
        #expect(rig.store.readEntries(for: at.tracker.uri).count > rig.store.entries(for: at.tracker.uri).count)
        sheet.send(.done)
        #expect(sheet.isClosed)
    }

    @Test func puttingItAwayWritesNothing() async throws {
        let rig = try await Rig(), sheet = try rig.open(.use, "Weight"), before = try rig.tracker("Weight").value
        sheet.send(.setSave(true))
        sheet.send(.cancel)
        #expect(try sheet.isClosed && rig.tracker("Weight").value == before && rig.standing("Weight").entry == nil)
    }

    @Test func nothingChosenStaysAndSaysWhy() async throws {
        let rig = try await Rig(), sheet = try rig.open(.use, "Weight")
        sheet.send(.setRead(false))
        await sheet.askFirst()
        #expect(sheet.flow.step == .choose && sheet.flow.blocker != nil && sheet.stopped == 1)
        // Pressed again, it is said again.
        await sheet.askFirst()
        #expect(sheet.stopped == 2)
        sheet.send(.setSave(true))
        #expect(sheet.flow.blocker == nil)
    }

    /// Reading is never known to be refused; saving is.
    @Test func whatARefusalComesTo() async throws {
        let rig = try await Rig("-fixture default -health refused"), sheet = try rig.open(.use, "Weight")
        sheet.send(.setSave(true))
        await sheet.askFirst()
        try await rig.allow(sheet)
        #expect(sheet.flow.outcome == .linked(save: .denied, limitedFrom: nil))
        #expect(sheet.outcome.rows.first?.value == HealthWords.savingValue(.notAllowed) && !sheet.outcome.notes.isEmpty)
        #expect(try rig.standing("Weight").choice?.save == true)

        let kept = try await Rig("-fixture default -health restricted"), other = try kept.open(.use, "Weight")
        await other.askFirst()
        try await kept.allow(other)
        #expect(try other.flow.outcome == .restricted && other.outcome.message != nil && kept.standing("Weight").link == nil)
        other.send(.done)
        #expect(other.isClosed)
    }

    @Test func nothingSharedSaysSoOnceItHasLooked() async throws {
        let rig = try await Rig("-fixture default -health empty"), sheet = try rig.open(.use, "Weight")
        await sheet.askFirst()
        try await rig.allow(sheet)
        try await rig.wait { !sheet.outcome.isReading }
        let weight = try #require(sheet.preset)
        #expect(sheet.outcome.notes == [HealthWords.nothingYet(weight)])
        // Its own days, logged by hand, aren't drawn as if they were.
        let own = try rig.tracker("Weight").uri
        #expect(sheet.outcome.figures == nil && !rig.store.readEntries(for: own).isEmpty)
        #expect(try rig.standing("Weight").nothingYet != nil)
    }

    // MARK: Its page

    /// What History offers of a day follows whose it is: the owner's own can go,
    /// what Apple Health filled in is changed there, and one that saves there
    /// too is typed over from here.
    @Test func whatADayOnItsPageOffers() async throws {
        let rig = try await Rig()
        let page = TrackerPageViewModel(store: rig.store, sync: rig.app.sync, toasts: rig.app.toasts, clocks: rig.app.clocks,
                                        router: rig.app.router, clock: rig.app.clock, health: rig.store.healthDevice)
        let uri = try rig.tracker("Weight").uri
        rig.store.logNumber(try rig.tracker("Weight"), value: 702)
        try await rig.linked()
        try await rig.wait { rig.store.healthOverlay.entriesByTracker[uri]?.isEmpty == false }
        func days() throws -> (own: EntryRef, filled: EntryRef) {
            let rows = rig.store.readEntries(for: uri)
            return (try #require(rows.last { !jsTruthy($0.value["auto"]) }), try #require(rows.last { jsTruthy($0.value["auto"]) }))
        }
        var t = try rig.tracker("Weight"), day = try days()
        #expect(page.canDelete(day.own, of: t) && !page.canEdit(day.own, of: t))
        #expect(!page.canDelete(day.filled, of: t) && !page.canEdit(day.filled, of: t))
        #expect(page.foot(t, now: rig.app.clock.now()).main == nil)
        #expect(await page.delete(day.own, of: t, confirm: { _ in true }))
        #expect(rig.store.entries(for: uri).allSatisfy { $0.rkey != day.own.rkey } && rig.toasts.last?.action?.label == "Undo")

        // Saving too: typed over and cleared, whether or not it is stored.
        rig.toasts.last?.action?.perform()
        let sheet = try rig.open(.change, "Weight")
        sheet.send(.setSave(true))
        await sheet.askFirst()
        try await rig.allow(sheet)
        t = try rig.tracker("Weight")
        day = try days()
        #expect(page.foot(t, now: rig.app.clock.now()).main?.label == "Log Weight")
        #expect(page.canDelete(day.own, of: t) && page.canEdit(day.own, of: t))
        #expect(page.canDelete(day.filled, of: t) && page.canEdit(day.filled, of: t))
        let date = try #require(day.filled.entry.date), was = day.filled.entry.value, stored = rig.store.entries(for: uri).count
        #expect(rig.store.editDay(t, date: date, value: 650).ok)
        try await rig.wait { rig.store.readEntries(for: uri).first { $0.entry.date == date }?.entry.value == 650 }
        try await Task.sleep(for: .milliseconds(200))
        #expect(rig.store.readEntries(for: uri).first { $0.entry.date == date }?.entry.value == 650)
        #expect(await page.delete(day.filled, of: t, confirm: { _ in true }))
        try await rig.wait { rig.store.readEntries(for: uri).first { $0.entry.date == date }?.entry.value == was }
        #expect(rig.store.entries(for: uri).count == stored, "none of it an entry")
    }

    @Test func onlyTheLastDaysShared() async throws {
        let rig = try await Rig("-fixture default -health limited"), sheet = try rig.open(.use, "Weight")
        await sheet.askFirst()
        try await rig.allow(sheet)
        guard case .linked(_, let from?) = sheet.flow.outcome else {
            Issue.record("Nothing says what is shared")
            return
        }
        #expect(try rig.standing("Weight").entry?.limitedFrom == from && sheet.outcome.notes.count == 1)
    }

    // MARK: Copying

    @Test func copyingIsAgreedToFirst() async throws {
        let rig = try await Rig()
        try await rig.linked()
        let uri = try rig.tracker("Weight").uri
        func logged(_ isAuto: Bool) -> [String] { rig.store.entries(for: uri).filter { jsTruthy($0.value["auto"]) == isAuto }.compactMap(\.entry.date).sorted() }
        let byHand = logged(false)
        try await rig.wait { rig.store.readEntries(for: uri).count > byHand.count }
        let sheet = try rig.open(.change, "Weight")
        sheet.send(.setDestination(.tracker))
        await sheet.askFirst()
        #expect(sheet.flow.step == .confirmCopy && !sheet.copy.lines.isEmpty && sheet.copy.past != nil)
        sheet.send(.setCopyPast(true))
        sheet.send(.confirmCopy)
        // Apple Health was asked already.
        #expect(sheet.isClosed && rig.toasts.last?.message == HealthWords.savedToast)
        let at = try rig.standing("Weight")
        #expect(at.link?.publish == true && at.entry?.receipt?.copy?.copyPast == true)
        // The sample account weighed in by hand on each of the last 24 days,
        // and Apple Health holds 28.
        try await rig.wait { logged(true).count == 4 }
        // What was logged by hand stays, and nothing is written over it.
        #expect(logged(false) == byHand && Set(logged(true)).isDisjoint(with: byHand))

        // Stopping, with what was copied taken out.
        let stop = try rig.open(.stop, "Weight")
        #expect(stop.flow.step == .confirmStop && stop.stopsCopied != nil)
        stop.keepsCopied = false
        stop.send(.confirmStop(keepCopied: stop.keepsCopied, removeSaved: stop.removesSaved))
        #expect(try stop.isClosed && rig.standing("Weight").link == nil)
        try await rig.wait { logged(true).isEmpty }
        #expect(logged(false) == byHand)
    }

    @Test func keptOnThisDeviceInstead() async throws {
        let rig = try await Rig(), sheet = try rig.open(.use, "Weight")
        sheet.send(.setDestination(.tracker))
        await sheet.askFirst()
        #expect(sheet.flow.step == .confirmCopy)
        sheet.send(.keepOnDevice)
        try await rig.allow(sheet)
        #expect(try rig.standing("Weight").link?.publish != true)
    }

    // MARK: Stopping and asking again

    @Test func keepingIt() async throws {
        let rig = try await Rig()
        try await rig.linked()
        let stop = try rig.open(.stop, "Weight")
        #expect(stop.flow.losesFigures)
        stop.send(.cancelStop)
        #expect(try stop.isClosed && rig.standing("Weight").isUsedHere)
    }

    @Test func changingItToSaveToo() async throws {
        let rig = try await Rig()
        try await rig.linked()
        let change = try rig.open(.change, "Weight")
        #expect(change.flow.step == .choose && change.flow.original != nil && !change.isPresetFixed)
        change.send(.setSave(true))
        await change.askFirst()
        try await rig.allow(change)
        #expect(try rig.standing("Weight").choice?.direction == .both)
        // It is asked for nothing it was asked before.
        change.send(.done)
        let same = try rig.open(.change, "Weight")
        await same.askFirst()
        #expect(same.flow.step == .choose && same.flow.blocker == HealthWords.unchangedBlocker)
    }

    // MARK: One New tracker is making

    @Test func oneNotMadeYetHearsOnce() async throws {
        let rig = try await Rig()
        let choice = HealthChoice(preset: "steps", read: true, save: false, destination: .device, copyPast: false)
        let draft = rig.store.healthDraft(.number, fields: ["name": "Steps", "inputMethod": "value", "unit": "steps"], in: .repo)
        var heard: [(HealthApply?, HealthOutcome?)] = []
        func sheet(_ rig: Rig) -> HealthLinkModel {
            HealthLinkModel(HealthLinkFlow(origin: .newTracker, original: nil, choice: choice, device: .iPhone),
                            .draft(draft, finish: { heard.append(($0, $1)) }), tools: rig.tools)
        }
        // Put away: nothing to make.
        let away = sheet(rig)
        await away.askFirst()
        #expect(away.flow.step == .explain)
        // The explainer's only way out is Apple's sheet.
        away.send(.cancel)
        #expect(!away.isClosed && heard.isEmpty)
        try await settle(away) { away.isClosed || away.flow.step == .outcome }
        away.send(.done)
        #expect(heard.count == 1 && heard[0].0?.choice == choice && heard[0].0?.receiptRequest != nil)
        #expect(rig.store.trackers.allSatisfy { $0.tracker.name != "Steps" })

        heard = []
        let kept = try await Rig("-fixture default -health restricted"), refused = sheet(kept)
        await refused.askFirst()
        try await settle(refused) { refused.isClosed || refused.flow.step == .outcome }
        refused.send(.done)
        #expect(heard.count == 1 && heard[0].0 == nil && heard[0].1 == .restricted)

        heard = []
        let copies = HealthLinkModel(
            HealthLinkFlow(origin: .newTracker, original: nil,
                           choice: HealthChoice(preset: "steps", read: true, save: false, destination: .tracker, copyPast: false), device: .iPhone),
            .draft(draft, finish: { heard.append(($0, $1)) }), tools: rig.tools)
        await copies.askFirst()
        #expect(copies.flow.step == .confirmCopy)
        copies.send(.cancel)
        #expect(copies.isClosed && heard.count == 1 && heard[0].0 == nil && heard[0].1 == nil)
    }

    /// Apple's sheet, answered.
    private func settle(_ sheet: HealthLinkModel, _ isDone: () -> Bool) async throws {
        sheet.send(.continueToSystem)
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    // MARK: The Apple Health screen

    @Test func everythingItUses() async throws {
        let rig = try await Rig(), model = AppleHealthModel(rig.tools)
        #expect(model.rows.here.isEmpty && model.rows.elsewhere.isEmpty)
        try await rig.linked()
        try await rig.linked("Run")
        await model.ask()
        #expect(model.rows.here.map(\.name).sorted() == ["Run", "Weight"] && model.rows.elsewhere.isEmpty)
        #expect(model.facts.count == 2)
        model.askToStopAll()
        try await rig.wait { model.stopAll != nil }
        #expect(model.stopAll?.trackers == 2 && model.stopAll?.copied == 0 && model.stopAll?.saved == 0)
        model.stopEverything()
        #expect(try model.stopAll == nil && model.rows.here.isEmpty && rig.standing("Run").link == nil)
        #expect(rig.toasts.last?.message == HealthWords.stoppedEverything)
    }

    /// With no Apple Health at all, as on most sample accounts.
    @Test func withoutAppleHealth() async throws {
        let rig = try await Rig("-fixture default")
        #expect(try !rig.store.healthIsAvailable && !rig.standing("Weight").hasSection)
    }
}
