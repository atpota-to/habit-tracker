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

        /// Through the explainer and Apple's sheet, to what came of it: as far
        /// back as it says by itself.
        func allow(_ sheet: HealthLinkModel) async throws {
            #expect(sheet.flow.step == .explain)
            sheet.send(.continueToSystem)
            try await wait { sheet.flow.step == .outcome || sheet.flow.step == .history }
            if sheet.flow.step == .history { sheet.choosePast() }
            #expect(sheet.flow.step == .outcome)
        }

        /// A first link of `name`, as far as How far back.
        func askHowFar(_ name: String, copies: Bool = false) async throws -> HealthLinkModel {
            let sheet = try open(.use, name)
            if copies { sheet.send(.setDestination(.tracker)) }
            await sheet.askFirst()
            if copies { sheet.send(.confirmCopy) }
            #expect(sheet.flow.step == .explain)
            sheet.send(.continueToSystem)
            try await wait { sheet.flow.step != .waiting }
            #expect(sheet.page == .history && sheet.history != nil)
            return sheet
        }

        func change(_ name: String) async throws -> HealthLinkModel {
            try #require(await HealthLinkModel.history(of: try tracker(name), tools: tools))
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
        // The step said so already.
        #expect(try rig.standing("Weight").entry?.limitedFrom == from && sheet.outcome.notes.isEmpty)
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

    // MARK: How far back (26 §6.3)

    private static let years = "-fixture default -health history", runs = "-fixture workouts -health history"

    @Test func howFarBack() async throws {
        let rig = try await Rig(Self.years), sheet = try await rig.askHowFar("Weight"), at = try #require(sheet.history)
        #expect(at.cards.map(\.range) == [.start, .year, .all, .day] && at.cards.map(\.firstDay).prefix(3) == ["2026-12-17", "2025-12-18", "2019-02-03"])
        #expect(at.step.range == .year && !at.hasList && at.box == nil && sheet.title == HealthWords.pastTitle)
        // Nothing is written before it is answered.
        #expect(try rig.standing("Weight").link == nil)
        sheet.send(.setRange(.all))
        sheet.choosePast()
        #expect(try sheet.page == .outcome && rig.standing("Weight").entry?.history == .all)
        try await rig.wait { rig.store.readEntries(for: (try? rig.tracker("Weight").uri) ?? "").compactMap(\.entry.date).min() == "2019-02-03" }
        #expect(sheet.outcome.notes.isEmpty)
        sheet.send(.done)

        // The section says it, and has the way to change it.
        let now = try rig.standing("Weight"), facts = await rig.store.healthDeviceFacts(for: now.tracker)
        let section = try #require(HealthWords.section(now.state(facts), tracker: now.facts, rig.tools.words))
        #expect(section.rows.contains { $0.value == "Everything it shares" } && section.actions.contains(.history) && !section.actions.contains(.stopPast))

        // Later, from its button.
        let later = try await rig.change("Weight")
        #expect(later.page == .history && later.history?.step.range == .all && later.history?.step.leaving(today: "2026-12-17", cal: rig.app.clock.cal) == 0)
        later.choosePast()
        #expect(later.flow.blocker == HealthWords.unchangedBlocker && later.stopped == 1 && !later.isClosed)
        later.send(.setRange(.start))
        #expect(later.flow.blocker == nil)
        later.choosePast()
        #expect(try later.isClosed && rig.toasts.last?.message == HealthWords.savedToast && rig.standing("Weight").entry?.history == .from("2026-12-17"))
        // Drawn as it was, while the sheet goes.
        #expect(later.page == .history && later.history?.step.range == .start)
        try await rig.wait { rig.store.readEntries(for: (try? rig.tracker("Weight").uri) ?? "").allSatisfy { !jsTruthy($0.value["auto"]) || $0.entry.date == "2026-12-17" } }
    }

    @Test func puttingHowFarBackAwayWritesNothing() async throws {
        let rig = try await Rig(Self.years), before = try rig.tracker("Weight").value, sheet = try await rig.askHowFar("Weight", copies: true)
        sheet.send(.setRange(.all))
        sheet.send(.setCopyPast(true))
        sheet.send(.cancel)
        #expect(try sheet.isClosed && rig.tracker("Weight").value == before && rig.standing("Weight").entry == nil)
    }

    /// Nothing earlier, and nothing said: the link goes on as it did.
    @Test func noStepWithoutAnEarlierDay() async throws {
        let rig = try await Rig("-fixture default -health empty"), sheet = try rig.open(.use, "Weight")
        await sheet.askFirst()
        sheet.send(.continueToSystem)
        try await rig.wait { sheet.flow.step != .waiting }
        #expect(sheet.page == .outcome && sheet.history == nil)
        sheet.send(.done)
        // Asked for later, it says so in one line.
        let later = try await rig.change("Weight")
        #expect(later.page == .history && later.history?.step.first == nil)
        later.send(.cancel)
        #expect(later.isClosed)
    }

    @Test func noStepWithoutAnAnswer() async throws {
        let rig = try await Rig(Self.years), kit = try #require(rig.app.health?.kit as? PreviewHealthKit), sheet = try rig.open(.use, "Weight")
        await sheet.askFirst()
        kit.isLocked = true
        sheet.send(.continueToSystem)
        try await rig.wait { sheet.flow.step != .waiting }
        #expect(try sheet.page == .outcome && rig.standing("Weight").isUsedHere)
        sheet.send(.done)
        #expect(try await HealthLinkModel.history(of: rig.tracker("Weight"), tools: rig.tools) == nil)
        #expect(rig.toasts.last?.message == HealthWords.pastNoAnswer && rig.toasts.last?.kind == .error)
        // One that isn't linked has nothing to change, and nothing to say.
        let said = rig.toasts.count
        #expect(try await HealthLinkModel.history(of: rig.tracker("Meditate"), tools: rig.tools) == nil && rig.toasts.count == said)
    }

    @Test func aTakeOverAsksToo() async throws {
        let rig = try await Rig(Self.years)
        rig.store.updateTracker(try rig.tracker("Weight"), ["health": .set([
            "metric": "bodyMass", "direction": "read", "publish": false, "linkedAt": "2026-12-05T09:00:00.000Z",
        ])])
        let sheet = try rig.open(.useHere, "Weight")
        await sheet.askFirst()
        sheet.send(.continueToSystem)
        try await rig.wait { sheet.flow.step != .waiting }
        #expect(sheet.page == .history && sheet.history?.step.range == .year && sheet.history?.step.was == nil)
        sheet.choosePast()
        #expect(try sheet.page == .outcome && rig.standing("Weight").entry?.history == .from("2025-12-18"))
    }

    /// What is shared from a day says so on the step, and not again after it.
    @Test func aLimitIsSaidOnce() async throws {
        let rig = try await Rig("-fixture default -health history-limited"), sheet = try await rig.askHowFar("Weight"), weight = try #require(sheet.preset)
        let at = try #require(sheet.history)
        #expect(at.step.limitedFrom == "2026-09-21" && at.cards.map(\.range) == [.start, .year, .day])
        #expect(at.cards[1].firstDay == at.step.first && at.step.first.map { $0 >= "2026-09-21" } == true)
        #expect(HealthWords.pastNotes(at.step, weight, tracker: "Weight", rig.tools.words) == [HealthWords.limited(weight, from: "2026-09-21", rig.tools.words)])
        sheet.choosePast()
        #expect(try sheet.outcome.notes.isEmpty && rig.standing("Weight").entry?.limitedFrom == "2026-09-21")
    }

    /// Copied, everything with the box: what is private to say of it, and the
    /// receipt it leaves.
    @Test func theBoxAgreesToTheEarlierDays() async throws {
        let rig = try await Rig(Self.years), sheet = try await rig.askHowFar("Weight", copies: true)
        #expect(sheet.history?.box?.from == "2025-12-18" && sheet.history?.step.copyPast == false)
        #expect(sheet.pastPrivacy.publicly == "Copied figures are public data, like an unlisted link." && sheet.pastPrivacy.inSpace == nil)
        sheet.send(.setCopyPast(true))
        // Ticked for less than this.
        sheet.send(.setRange(.all))
        #expect(sheet.history?.step.copyPast == false && sheet.history?.box?.from == "2019-02-03")
        sheet.send(.setCopyPast(true))
        sheet.choosePast()
        let consent = try #require(try rig.standing("Weight").entry?.receipt?.copy)
        #expect(consent.from == "2026-12-17" && consent.copyPast && consent.pastFrom == "2019-02-03")
        #expect(sheet.outcome.rows == [HealthWords.copyingRow(try #require(sheet.preset), past: try #require(sheet.flow.past), rig.tools.words)])
    }

    // MARK: The past workouts

    @Test func thePastRuns() async throws {
        let rig = try await Rig(Self.runs), sheet = try await rig.askHowFar("Running")
        // From today until told otherwise, so there is no list.
        #expect(sheet.history?.step.range == .start && sheet.history?.hasList == false && sheet.flow.past?.isReading == false)
        sheet.send(.setRange(.all))
        #expect(sheet.history?.waitsForList == true)
        // Not before the list is in.
        sheet.choosePast()
        #expect(sheet.page == .history)
        try await rig.wait { sheet.history?.waitsForList == false }
        let found = try #require(sheet.history)
        #expect(found.listed.count == 214 && found.canTick == found.ticked && found.canTick < 214 && found.listed.first?.date == "2026-12-14")
        sheet.send(.tickAll(false))
        #expect(sheet.history?.ticked == 0)
        let two = found.listed.filter(\.canTick).prefix(2).map(\.rkey)
        for one in two { sheet.send(.tick(one, true)) }
        #expect(sheet.history?.ticked == 2)
        sheet.choosePast()
        let uri = try rig.tracker("Running").uri
        #expect(try sheet.page == .outcome && rig.standing("Running").entry?.picked == Set(two))
        try await rig.wait { Set(rig.store.readEntries(for: uri).map(\.rkey)).isSuperset(of: two) }
        sheet.send(.done)

        // Later, it is read as it opens on a card with a list, and those two
        // are ticked, no others.
        let later = try await rig.change("Running")
        #expect(later.history?.hasList == true && later.flow.past?.isReading == true)
        try await rig.wait { later.history?.waitsForList == false }
        #expect(later.history?.ticked == 2)
        later.send(.setRange(.start))
        #expect(later.history?.step.leaving(today: "2026-12-17", cal: rig.app.clock.cal) == 2)
        later.choosePast()
        #expect(try later.isClosed && rig.standing("Running").entry?.picked == nil)
        try await rig.wait { Set(rig.store.readEntries(for: uri).map(\.rkey)).isDisjoint(with: two) }
    }

    /// Copied, some of them already: every one of them either goes or stays.
    @Test func whatALaterChangeLeaves() async throws {
        let rig = try await Rig(Self.runs), sheet = try await rig.askHowFar("Running", copies: true)
        sheet.send(.setRange(.all))
        try await rig.wait { sheet.history?.waitsForList == false }
        sheet.send(.tickAll(false))
        let five = try #require(sheet.history).listed.filter(\.canTick).prefix(5).map(\.rkey)
        for one in five { sheet.send(.tick(one, true)) }
        #expect(sheet.history?.box?.count == 5)
        sheet.send(.setCopyPast(true))
        sheet.choosePast()
        sheet.send(.done)
        let uri = try rig.tracker("Running").uri
        func stored() -> Int { Set(rig.store.entries(for: uri).map(\.rkey)).intersection(five).count }
        try await rig.wait { stored() > 0 }
        for i in 0..<14 {
            let one = try await rig.change("Running")
            one.send(.setRange(.start))
            let s = one.history!.step, t = "2026-12-17", c = rig.app.clock.cal
            print("DEBUG \(i) here \(stored()) leaving \(s.leaving(today: t, cal: c)) staying \(s.staying(today: t, cal: c)) was \(s.was!.picked.count) stored \(s.was!.stored.count) found \(s.found?.count ?? -1) notes \(HealthWords.pastNotes(s, one.preset!, tracker: "R", rig.tools.words))")
            one.send(.cancel)
            try await Task.sleep(for: .milliseconds(5))
        }

        let later = try await rig.change("Running")
        later.send(.setRange(.start))
        let step = try #require(later.history?.step), today = "2026-12-17", cal = rig.app.clock.cal
        let leaving = step.leaving(today: today, cal: cal), staying = step.staying(today: today, cal: cal)
        #expect(leaving + staying == 5, "\(leaving) leave, \(staying) stay, \(stored()) here, \(String(describing: step.was))")
    }

    @Test func aListThatCantBeRead() async throws {
        let rig = try await Rig(Self.runs), kit = try #require(rig.app.health?.kit as? PreviewHealthKit), sheet = try await rig.askHowFar("Running")
        kit.isLocked = true
        sheet.send(.setRange(.year))
        try await rig.wait { sheet.history?.step.hasFailed == true }
        sheet.choosePast()
        #expect(sheet.page == .history && sheet.history?.waitsForList == false)
        kit.isLocked = false
        sheet.send(.retry)
        #expect(sheet.history?.waitsForList == true)
        try await rig.wait { sheet.history?.step.found != nil }
        #expect(sheet.history?.listed.isEmpty == false && sheet.history?.step.hasFailed == false)
    }

    /// Closed while the list is read: what comes in after that changes nothing.
    @Test func theListEndsWithTheSheet() async throws {
        let rig = try await Rig(Self.runs), sheet = try await rig.askHowFar("Running")
        sheet.send(.setRange(.all))
        sheet.send(.cancel)
        try await Task.sleep(for: .milliseconds(400))
        #expect(try sheet.isClosed && sheet.history?.step.found == nil && rig.standing("Running").link == nil)
    }

    /// Past copies wait while a sheet about the tracker is open, and go on once
    /// it has gone: closed, or with its page.
    @Test(arguments: [true, false]) func copyingWaitsForTheSheet(isClosed: Bool) async throws {
        let rig = try await Rig(Self.years), uri = try rig.tracker("Weight").uri
        func copied() -> Int { rig.store.entries(for: uri).count { jsTruthy($0.value["auto"]) } }
        try await rig.linked()
        try await rig.wait { rig.store.readEntries(for: uri).count > 40 }
        var sheet: HealthLinkModel? = try rig.open(.change, "Weight")
        sheet?.send(.setDestination(.tracker))
        await sheet?.askFirst()
        #expect(sheet?.flow.step == .confirmCopy && sheet?.flow.firstDayHere != nil)
        sheet?.send(.setCopyPast(true))
        // Another window has one open too.
        var other: HealthLinkModel? = try rig.open(.stop, "Weight")
        sheet?.send(.confirmCopy)
        #expect(sheet?.isClosed == true)
        try await Task.sleep(for: .milliseconds(500))
        let before = copied()
        #expect(before <= 1, "today's alone")
        if isClosed { other?.send(.cancelStop) }
        other = nil
        sheet = nil
        try await rig.wait { copied() > before }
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
        try await settle(away) { away.flow.step == .history }
        #expect(heard.isEmpty)
        away.choosePast()
        #expect(away.isClosed)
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
