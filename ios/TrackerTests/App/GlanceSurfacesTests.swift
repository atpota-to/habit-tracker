// What shows of the account outside the app, and when it goes
// (docs/ios/port/21-appintents-siri.md §3.5, §6.4, §10.1, §11.2; C-73, C-222):
// the widgets' file, Spotlight, the clock's mirror and Live Activity, and what
// an intent outside the app left to be done.

import Foundation
import Observation
import Testing
import TrackerIntents
import TrackerKit

@testable import Tracker

@MainActor struct GlanceSurfacesTests {
    /// Everything the system was asked, in words.
    private final class Asked {
        var log: [String] = []
        var clock: RunningClockSnapshot?
        var indexed: Set<String> = []
        var showsChallenge = false

        var system: GlanceSystem {
            var system = GlanceSystem()
            system.reload = { [self] in log.append("reload \($0?.map { $0.split(separator: ".").last.map(String.init) ?? "" }.joined(separator: " ") ?? "all")") }
            system.index = { [self] in indexed.formUnion($0.map(\.id)) }
            system.unindex = { [self] in indexed.subtract($0) }
            system.updateShortcuts = { [self] in log.append("shortcuts") }
            system.updateFocus = { [self] in log.append("focus") }
            system.deleteDonations = { [self] in log.append("forget") }
            system.mirrorClock = { [self] in clock = $0 }
            system.showClock = { [self] clock, _ in log.append("show \(clock?.trackerName ?? "none")") }
            system.endClock = { [self] in log.append("end \($0)") }
            system.showsChallenge = { [self] in showsChallenge }
            return system
        }
    }

    /// The file and whether the store says the same, each worked out again only
    /// once what it was read from has changed: a wait asks a hundred times a
    /// second, on the actor the app it waits for needs.
    private final class Reading {
        private var data: Data?
        private var held: WidgetSnapshot?
        private var isWritten = false
        /// The file or the store is another since `isWritten`.
        private var isStale = true

        func held(in file: URL) -> WidgetSnapshot? {
            let now = try? Data(contentsOf: file)
            guard now != data else { return held }
            data = now
            held = WidgetSnapshotReader(url: file).read()
            isStale = true
            return held
        }

        func isWritten(_ held: WidgetSnapshot?, by store: TrackerStore, now: Date) -> Bool {
            guard let held else { return false }
            guard isStale else { return isWritten }
            isStale = false
            isWritten = withObservationTracking { held.says(whatIsIn: store.widgetSnapshot(now: now, challenge: held.challenge)) } onChange: { [self] in
                MainActor.assumeIsolated { isStale = true }
            }
            return isWritten
        }
    }

    private struct App {
        let container: AppContainer
        let asked: Asked
        let files: StoreFiles
        let reading = Reading()
        var store: TrackerStore { container.store }
        var now: Date { container.clock.now() }
        var today: String { container.clock.cal.dayKey(now) }

        func tracker(_ name: String) throws -> RepoRecord { try #require(store.trackers.first { $0.tracker.name == name }, "No \(name)") }
        var held: WidgetSnapshot? { reading.held(in: files.widgetSnapshot) }
        /// The file says what the store does, whatever challenge it names.
        var isWritten: Bool { reading.isWritten(held, by: store, now: now) }
    }

    private func wait(_ isDone: () -> Bool, at place: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(), sourceLocation: place)
    }

    /// - Parameter last: what the file had from before.
    private func launch(_ words: String = "-fixture default", last: WidgetSnapshot? = nil, showsChallenge: Bool = false) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))), asked = Asked()
        asked.showsChallenge = showsChallenge
        try last?.write(to: world.files.widgetSnapshot)
        let app = App(container: .preview(world, glance: asked.system), asked: asked, files: world.files)
        await app.container.start()
        return app
    }

    @Test func theFileFollowsTheStore() async throws {
        let app = try await launch()
        try await wait { app.held?.did == app.store.did && app.store.did != nil && app.store.loadedAt != nil }
        let water = try app.tracker("Water")
        try await wait { app.held?.trackers.contains { $0.id == water.uri } == true && app.asked.indexed.contains(water.uri) }
        #expect(app.asked.log.contains("reload all") && app.asked.log.contains("shortcuts") && app.asked.log.contains("focus"))
        try await wait { app.isWritten }

        app.asked.log = []
        app.store.logNumber(try app.tracker("Stretch"), value: 1, date: app.today)
        try await wait { app.isWritten }
        // Its figures changed, and nothing that anything is called by.
        #expect(app.asked.log.contains { $0.hasPrefix("reload today") } && !app.asked.log.contains("shortcuts"))

        app.asked.log = []
        app.store.updateTracker(water, RecordPatch(["name": "Glasses of water"]))
        try await wait { app.held?.trackers.contains { $0.name == "Glasses of water" } == true }
        #expect(app.asked.log.contains("shortcuts"))
        await app.store.deleteTracker(water)
        try await wait { !app.asked.indexed.contains(water.uri) }
    }

    /// A widget's button is drawn again as its intent returns, so what it did
    /// is in the file by then, with no pause to wait out.
    @Test func anIntentIsInTheFileAsItReturns() async throws {
        let app = try await launch(), service = app.container.intentService
        try await wait { app.store.loadedAt != nil && app.isWritten }
        let habit = try #require(app.held?.trackers.first { $0.isHabit && app.held?.isDone($0.id, now: app.now, cal: app.container.clock.cal) == false })
        func isDone() -> Bool? { app.held?.isDone(habit.id, now: app.now, cal: app.container.clock.cal) }
        try await service.setDone(trackerID: habit.id, done: true, day: app.now)
        #expect(isDone() == true)
        try await service.setDone(trackerID: habit.id, done: false, day: app.now)
        #expect(isDone() == false)
        app.store.cancelClock()
        let reading = try app.tracker("Reading")
        _ = try await service.startClock(trackerID: reading.uri, category: nil)
        _ = try await service.stopClock()
        #expect(app.isWritten)
    }

    /// The standings are read as soon as the app knows whose it is, for a
    /// widget that shows them, and an app that has yet to hear from them, or
    /// was only opened by a widget's button, leaves your place as it was.
    @Test func yourPlaceInAChallenge() async throws {
        let first = try await launch("-fixture default -social", showsChallenge: true)
        try await wait { first.held?.challenge?.rank != nil }
        let known = try #require(first.held), place = try #require(known.challenge)
        #expect(place.gapLine != nil)

        for (words, showsChallenge) in [("-social error", true), ("-social hold", true), ("-social", false)] {
            let next = try await launch("-fixture default \(words)", last: known, showsChallenge: showsChallenge)
            try await wait { next.store.loadedAt != nil && next.isWritten }
            next.store.logNumber(try next.tracker("Stretch"), value: 1, date: next.today)
            try await wait { next.isWritten && next.held != known }
            #expect(next.held?.challenge == place, "\(words)")
        }

        // Left, there is no place to keep.
        let left = try await launch("-fixture default -social error", last: known, showsChallenge: true)
        try await wait { left.store.loadedAt != nil }
        left.store.leaveChallenge(place.challenge.id)
        try await wait { left.held?.challenge?.challenge.id != place.challenge.id }
    }

    /// Signing out leaves nothing of the account behind it.
    @Test(arguments: [false, true]) func leaving(isSwitch: Bool) async throws {
        let app = try await launch()
        let did = try #require(app.store.did)
        try await wait { app.held?.did == did && !app.asked.indexed.isEmpty }
        app.asked.log = []
        if isSwitch { await app.container.signOut.switchStores(to: "did:plc:next") } else { await app.container.signOut.resetAfterSignOut(carryOn: false) }
        #expect(app.asked.log.contains("forget") && app.asked.log.contains("end \(did)") && app.asked.log.contains("reload all"))
        try await wait { app.asked.indexed.isEmpty }
        #expect(app.asked.clock == nil && app.held?.did != did && app.held?.trackers.isEmpty != false)
    }

    @Test func signedOut() async throws {
        let app = try await launch("-fixture signed-out")
        try await wait { app.held != nil }
        #expect(app.held?.did == nil && app.held?.trackers == [] && app.asked.indexed.isEmpty)
    }

    /// Started and stopped by hand, the clock is mirrored each time.
    @Test func theClock() async throws {
        let app = try await launch()
        try await wait { app.store.loadedAt != nil }
        app.store.cancelClock()
        app.container.clocks.start(try app.tracker("Reading"))
        try await wait { app.asked.clock?.trackerName == "Reading" && app.asked.log.last == "show Reading" }
        #expect(app.asked.clock == app.store.clockSnapshot)
        app.container.clocks.stop()
        try await wait { app.asked.clock == nil && app.asked.log.last == "show none" }
    }

    /// A control is drawn again as its intent returns, so the clock it reads is
    /// the store's by then.
    @Test func anIntentsClockIsMirroredAsItReturns() async throws {
        let app = try await launch(), service = app.container.intentService
        try await wait { app.store.loadedAt != nil }
        app.store.cancelClock()
        let started = try await service.startClock(trackerID: try app.tracker("Reading").uri, category: nil).started
        #expect(app.asked.clock == started)
        _ = try await service.stopClock()
        #expect(app.asked.clock == nil)
    }

    /// Where a widget's own process started a clock it is mirrored at once. The
    /// tracker has been archived since: no clock runs, and none is left showing.
    @Test func aStartThatCantBeDone() async throws {
        let app = try await launch(), did = try #require(app.store.did)
        try await wait { app.store.loadedAt != nil }
        app.store.cancelClock()
        let reading = try app.tracker("Reading"), name = reading.tracker.name
        app.store.toggleArchive(reading)
        app.asked.clock = RunningClockSnapshot(trackerID: reading.uri, trackerName: name, category: nil, startedAt: app.now, labelID: .moss)
        try CoordinatedInboxFile(url: app.files.intentInbox).append(
            InboxRequest(id: "one", at: ISOTime.string(app.now), day: app.today, kind: .startClock(trackerID: reading.uri, category: nil), did: did).encoded())
        app.container.becameActive()
        try await wait { app.asked.clock == nil }
        #expect(app.store.runningTimer == nil)
    }

    /// No scene is there to watch the store in a turn in the background, and the
    /// clock may have been stopped on another device since.
    @Test func aTurnInTheBackground() async throws {
        let app = try await launch()
        try await wait { app.store.loadedAt != nil }
        app.store.cancelClock()
        app.asked.clock = RunningClockSnapshot(trackerID: try app.tracker("Reading").uri, trackerName: "Reading", category: nil, startedAt: app.now,
                                               labelID: .moss)
        await BackgroundTasks.refresh(app.container)
        #expect(app.asked.clock == nil && app.asked.log.last == "show none")
    }

    /// What an intent asked for outside the app is done once whose app it is
    /// is known, once, and only for the account that asked. Another's waits
    /// for it.
    @Test func theInbox() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London")))
        var donated = 0
        var glance = GlanceSystem()
        glance.donate = { _ in donated += 1 }
        let container = AppContainer.preview(world, glance: glance), file = CoordinatedInboxFile(url: world.files.intentInbox)
        let now = container.clock.now(), today = container.clock.cal.dayKey(now)
        func ask(_ id: String, _ kind: InboxRequest.Kind, as did: String) throws {
            try file.append(try InboxRequest(id: id, at: ISOTime.string(now), day: today, kind: kind, did: did).encoded())
        }
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let store = container.store, did = try #require(store.did)
        let weight = try #require(store.trackers.first { $0.tracker.name == "Weight" })
        func value() -> Int? {
            let entries: [EntryRef] = store.readEntries(for: weight.uri)
            return entries.last { $0.value["date"]?.stringValue == today }?.value["value"]?.intValue
        }

        try ask("one", .logNumber(trackerID: weight.uri, stored: 733), as: did)
        try ask("two", .logNumber(trackerID: weight.uri, stored: 1), as: "did:plc:next")
        container.becameActive()
        #expect(value() == 733 && donated == 0)
        #expect(try file.take { _ in true }.map { try JSONDecoder().decode(InboxRequest.self, from: $0).id } == ["two"])

        // One left waiting goes in before the account does.
        try ask("three", .logNumber(trackerID: weight.uri, stored: 744), as: did)
        InboxSignal.post()
        try await wait { value() == 744 }
    }

    /// A Focus shows one area's trackers, and one this account hasn't shows
    /// every one.
    @Test func aFocus() async throws {
        let app = try await launch("-fixture no-checkins")
        try await wait { app.store.loadedAt != nil }
        let body = try #require(app.store.folders.first { $0.value["name"]?.stringValue == "Body" }), run = try app.tracker("Run")
        let shown = try #require(app.store.trackers(inFocusArea: body.uri))
        #expect(shown == Set(app.store.areaMembers(of: body).order).intersection(app.store.trackers.map(\.uri)) && shown.contains(run.uri))
        #expect(app.store.trackers(inFocusArea: nil) == nil && app.store.trackers(inFocusArea: body.uri + "x") == nil)

        let clock = app.container.clock
        func names(_ shown: Set<String>?) -> Set<String> {
            var facts = HomeFacts(store: app.store, device: app.container.device, now: app.now, clock: clock)
            facts.shown = shown
            return Set(HomeDay(facts, layout: .phone).today.all.map(\.uri))
        }
        #expect(names(shown).isSubset(of: shown) && !names(shown).isEmpty && names(nil).count > names(shown).count)

        // One with nothing in it to log, a project or what another app fills in, shows every one too.
        let house = try #require(app.store.createTracker(.project, fields: ["name": "Paint the shed"]))
        let posts = try #require(app.store.createTracker(.number, fields: [
            "name": "Posts", "inputMethod": "value", "connection": ["collection": "app.bsky.feed.post", "metric": "count"],
        ]))
        let area = try #require(app.store.createFolder(["name": "Plans", "members": .array([house, posts].map { .string($0.uri) })]))
        #expect(app.store.areaMembers(of: area).order == [house.uri, posts.uri] && app.store.trackers(inFocusArea: area.uri) == nil)
        app.store.setAreaMembers(area, [house.uri, run.uri])
        #expect(app.store.trackers(inFocusArea: area.uri) == [house.uri, run.uri])
    }
}
