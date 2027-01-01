// What the app answers Siri and Shortcuts with (docs/ios/port/
// 21-appintents-siri.md §3.5, §7, §15; C-103, C-222, C-224), over the sample
// account: the same writes a tap makes, and the same refusals, said aloud.

import AppIntents
import Foundation
import Testing
@testable import TrackerIntents
import TrackerKit

@testable import Tracker

@MainActor struct IntentServiceTests {
    private struct App {
        let container: AppContainer
        var store: TrackerStore { container.store }
        var service: any TrackerIntentService { container.intentService }
        var now: Date { container.clock.now() }
        var today: String { container.clock.cal.dayKey(now) }

        func tracker(_ name: String) throws -> RepoRecord { try #require(store.trackers.first { $0.tracker.name == name }, "No \(name)") }
        func day(of tracker: RepoRecord) -> RepoRecord? { store.readEntries(for: tracker.uri).last { $0.value["date"]?.stringValue == today } }
    }

    /// - Parameter change: what the last launch saved, made to differ.
    private func app(_ words: String = "-fixture default", saved change: ((inout [String: JSONValue]) throws -> Void)? = nil) throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London")))
        if let change {
            let file = world.files.snapshot(did: try #require(world.did))
            var saved = try #require(try TrackerJSON.decode(Data(contentsOf: file)).objectValue)
            try change(&saved)
            try JSONEncoder().encode(JSONValue.object(saved)).write(to: file)
        }
        return App(container: .preview(world))
    }

    /// What is said when it is refused.
    private func said(_ work: () async throws -> Void) async -> String? {
        do {
            try await work()
            return nil
        } catch let error as AppIntentError {
            return String(localized: error.localizedStringResource)
        } catch {
            return "\(error)"
        }
    }

    // MARK: Whose

    /// Nothing has started the app but the intent.
    @Test func itStartsTheAppItself() async throws {
        let app = try app()
        #expect(app.store.did == nil)
        let trackers = try await app.service.trackers()
        #expect(app.store.did != nil && trackers.contains { $0.name == "Water" })
        #expect(trackers.count == app.store.trackers.count { !$0.tracker.isArchived })
        #expect(await app.service.accountDID() == app.store.did)
    }

    @Test func signedOut() async throws {
        let app = try app("-fixture signed-out"), service = app.service
        #expect(try await service.trackers().isEmpty)
        #expect(try await service.checkins().isEmpty)
        #expect(try await service.folders().isEmpty)
        #expect(try await service.challenges().isEmpty)
        let words = "Open the app and sign in first."
        #expect(await said { _ = try await service.logNumber(trackerID: "at://did:plc:me/x/y", value: 1, unit: nil, day: app.now) } == words)
        #expect(await said { _ = try await service.stopClock() } == words)
        #expect(await said { _ = try await service.todayProgress(now: app.now) } == words)
        #expect(await said { _ = try await service.inviteLink(challengeID: nil) } == words)
        #expect(await said { _ = try await service.exportAll(now: app.now) } == words)
    }

    @Test func anotherAccountsAndOneThatIsGone() async throws {
        let app = try app(), service = app.service
        let mine = try #require(try await service.trackers().first).id, did = try #require(app.store.did)
        let theirs = mine.replacing(did, with: "did:plc:someoneelse")
        #expect(await said { try await service.setDone(trackerID: theirs, done: true, day: app.now) }
            == "That’s in another account on this device. Switch to it in the app first.")
        #expect(await said { try await service.setDone(trackerID: mine + "x", done: true, day: app.now) }
            == "That isn’t in your account any more.")
        #expect(try await service.trackers(ids: [theirs, mine]).map(\.id) == [mine])
    }

    /// Made on another device since the last launch: what was saved here then
    /// doesn't have it, which isn't to say it is gone.
    @Test func oneMadeSinceTheLastLaunch() async throws {
        var stretch = ""
        let app = try app { saved in
            let held = try #require(saved["trackers"]?.arrayValue)
            let isStretch: (JSONValue) -> Bool = { $0.objectValue?["value"]?.objectValue?["name"] == "Stretch" }
            stretch = try #require(held.first(where: isStretch)?.objectValue?["uri"]?.stringValue)
            saved["trackers"] = .array(held.filter { !isStretch($0) })
        }
        #expect(await said { try await app.service.setDone(trackerID: stretch, done: true, day: app.now) } == nil)
        #expect(app.day(of: try app.tracker("Stretch"))?.dayValue.value == 1)
    }

    // MARK: Logging

    @Test func aNumberIsTheDays() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        let weight = try app.tracker("Weight")
        let logged = try await service.logNumber(trackerID: weight.uri, value: 71.5, unit: nil, day: app.now)
        #expect(logged.text == "71.5 kg" && logged.value == 71.5)
        #expect(app.day(of: weight)?.dayValue.value == 715)
        _ = try await service.logNumber(trackerID: weight.uri, value: 71, unit: nil, day: app.now)
        #expect(app.day(of: weight)?.dayValue.value == 710)
        try await service.clearDay(trackerID: weight.uri, day: app.now)
        #expect(app.day(of: weight) == nil)
        let later = await said { _ = try await service.logNumber(trackerID: weight.uri, value: 1, unit: nil, day: app.now.addingTimeInterval(3 * 86400)) }
        #expect(later == IntentLogRefusal.laterDay.message)
    }

    /// 21 §15's by-hand table: an imperial account, and three ways to say 5.
    @Test func aUnitSaid() async throws {
        let app = try app("-fixture measured -units imperial"), service = app.service
        _ = try await service.trackers()
        let run = try app.tracker("Run")
        #expect(try await service.logNumber(trackerID: run.uri, value: 5, unit: nil, day: app.now).text == "5 mi")
        #expect(app.day(of: run)?.dayValue.value == 8_046_720)
        #expect(try await service.logNumber(trackerID: run.uri, value: 5, unit: "km", day: app.now).text == "5 km")
        #expect(app.day(of: run)?.dayValue.value == 5_000_000)
        #expect(await said { _ = try await service.logNumber(trackerID: run.uri, value: 5, unit: "ft", day: app.now) }
            == "Run takes kilometres, miles, metres or yards.")
        #expect(app.day(of: run)?.dayValue.value == 5_000_000)
    }

    @Test func doneAndNotDone() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        let stretch = try app.tracker("Stretch"), water = try app.tracker("Water")
        try await service.setDone(trackerID: stretch.uri, done: false, day: app.now)
        #expect(app.day(of: stretch) == nil)
        try await service.setDone(trackerID: stretch.uri, done: true, day: app.now)
        let made = try #require(app.day(of: stretch))
        try await service.setDone(trackerID: stretch.uri, done: true, day: app.now)
        #expect(app.day(of: stretch) == made)
        #expect(await said { try await service.setDone(trackerID: water.uri, done: true, day: app.now) }
            == IntentLogRefusal.wrongKind(name: "Water", expected: "yes or no").message)
    }

    /// What marking it changed is what can be undone. One answered "No" has
    /// something logged and isn't done.
    @Test func whatMarkingItChanged() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        let stretch = try app.tracker("Stretch")
        func mark(_ done: Bool) async throws -> Bool { try await service.setDone(trackerID: stretch.uri, done: done, day: app.now) != nil }
        app.store.logNumber(stretch, value: 0, date: app.today)
        #expect(try await !mark(false) && app.day(of: stretch)?.dayValue.value == 0)
        #expect(try await mark(true) && app.day(of: stretch)?.dayValue.value == 1)
        #expect(try await !mark(true))
        #expect(try await mark(false) && app.day(of: stretch) == nil)
        #expect(try await !mark(false))
    }

    /// Undone, a day is as it was, a "No" and a note with it.
    @Test func undoingIt() async throws {
        let app = try app(), service = app.service, backend = TrackerBackend(service: service), undo = UndoManager()
        _ = try await service.trackers()
        let stretch = try app.tracker("Stretch")
        func mark(_ done: Bool) async throws {
            let before = try #require(try await service.setDone(trackerID: stretch.uri, done: done, day: app.now))
            MarkHabitDoneIntent.offerUndo(of: before, backend, to: undo)
        }
        func undone(_ isTrue: () -> Bool) async throws {
            undo.undo()
            for _ in 0..<1000 where !isTrue() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isTrue())
        }
        app.store.clearDay(stretch, date: app.today)
        try await mark(true)
        try await undone { app.day(of: stretch) == nil }

        for value in [0, 1] {
            app.store.logNumber(stretch, value: value, date: app.today, note: "A sore knee")
            let held = try #require(app.day(of: stretch))
            try await mark(value == 0)
            #expect(app.day(of: stretch) != held)
            try await undone { app.day(of: stretch)?.value == held.value }
        }

        // Answered again since, it keeps that answer.
        app.store.logNumber(stretch, value: 0, date: app.today)
        let before = try #require(try await service.setDone(trackerID: stretch.uri, done: true, day: app.now))
        app.store.clearDay(stretch, date: app.today)
        try await service.putBack(before)
        #expect(app.day(of: stretch) == nil)
    }

    /// One that counts another app's records is never logged by hand.
    @Test func oneThatFillsItself() async throws {
        let app = try app("-fixture connected"), service = app.service
        _ = try await service.trackers()
        let posts = try app.tracker("Posts"), before = app.store.readEntries(for: posts.uri)
        #expect(await said { _ = try await service.logNumber(trackerID: posts.uri, value: 3, unit: nil, day: app.now) }
            == "Posts fills itself from another app, so it can’t be logged by hand.")
        #expect(await said { try await service.clearDay(trackerID: posts.uri, day: app.now) } != nil)
        #expect(app.store.readEntries(for: posts.uri) == before)
    }

    @Test func aNote() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        let garden = try app.tracker("Garden log"), before = app.store.readEntries(for: garden.uri).count
        try await service.addListEntry(trackerID: garden.uri, text: "Planted tomatoes", title: nil, choice: nil)
        let rows = app.store.readEntries(for: garden.uri)
        #expect(rows.count == before + 1 && rows.contains { $0.value["note"]?.stringValue == "Planted tomatoes" })
        #expect(await said { try await service.addListEntry(trackerID: garden.uri, text: "  ", title: nil, choice: nil) }
            == IntentLogRefusal.blankNote.message)
        // A shortcut can hand it more than the app's own field takes.
        let long = String(repeating: "é", count: 3001)
        #expect(await said { try await service.addListEntry(trackerID: garden.uri, text: long, title: nil, choice: nil) }
            == "A note takes up to 3,000 characters.")
        #expect(app.store.readEntries(for: garden.uri).count == before + 1)
    }

    /// A shortcut can say any words for a category, or a choice; only the
    /// tracker's own are written.
    @Test func aCategorySaid() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        app.store.cancelClock()
        let reading = try app.tracker("Reading"), words = "Reading takes Fiction or Non-fiction."
        #expect(await said { _ = try await service.startClock(trackerID: reading.uri, category: "Poetry") } == words)
        #expect(app.store.runningTimer == nil)
        #expect(try await service.startClock(trackerID: reading.uri, category: " Fiction ").started.category == "Fiction")
        #expect(try await service.startClock(trackerID: reading.uri, category: "Fiction").stoppedPrevious == nil)
        // However it was said, it is the one that runs.
        #expect(try await service.startClock(trackerID: reading.uri, category: "fiction").started.startedAt == app.store.clockSnapshot?.startedAt)
        #expect(app.store.runningTimer?.category == "Fiction")
        #expect(await said { _ = try await service.startClock(trackerID: reading.uri, category: "Poetry") } == words)
        #expect(app.store.runningTimer?.category == "Fiction")
    }

    /// 21 §15's: a run is one row, and one whose distance is private is never
    /// written where spaces don't work.
    @Test func aWorkout() async throws {
        let app = try app("-fixture workouts"), service = app.service
        _ = try await service.trackers()
        let running = try app.tracker("Running"), swims = try app.tracker("Pool swims")
        let before = app.store.readEntries(for: running.uri).count
        let row = try await service.logWorkout(trackerID: running.uri, distance: 10.2, distanceUnit: nil, moving: "52:10", elevation: nil,
                                               elevationUnit: nil, day: app.now)
        #expect(row.line == "10.2 km · 52:10 · 5:07 /km" && app.store.readEntries(for: running.uri).count == before + 1)
        #expect(await said {
            _ = try await service.logWorkout(trackerID: swims.uri, distance: 1, distanceUnit: "km", moving: nil, elevation: 12, elevationUnit: nil,
                                             day: app.now)
        } == "Pool swims doesn’t keep elevation gain.")

        let fields = running.value["fields"]?.arrayValue ?? []
        let hidden = fields.map { field -> JSONValue in
            guard var column = field.objectValue, column["key"]?.stringValue == "distance" else { return field }
            column["visibility"] = "private"
            return .object(column)
        }
        app.store.updateTracker(running, RecordPatch(["fields": .array(hidden)]))
        #expect(await said {
            _ = try await service.logWorkout(trackerID: running.uri, distance: 5, distanceUnit: nil, moving: nil, elevation: nil, elevationUnit: nil,
                                             day: app.now)
        } == "Distance is kept in your private space, which isn’t available here.")
        #expect(app.store.readEntries(for: running.uri).count == before + 1)
    }

    /// A form's row from one line, its private columns as a tap writes them:
    /// refused whole where they can't be.
    @Test func aRow() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        let strength = try app.tracker("Strength"), before = app.store.readEntries(for: strength.uri).count
        let columns = IntentLogging.rowColumns(of: strength), number = try #require(columns.first { $0.type == .number })
        let row = try await service.logRow(trackerID: strength.uri, values: columns.map { column in
            let value = switch column.type {
            case .choice?: column.vocabulary?.first ?? "Squat"
            case .text?: "Squat"
            case .toggle?: "yes"
            default: "5"
            }
            return "\(DatasetSchema.nameText(column))=\(value)"
        }.joined(separator: ", "), note: " Felt strong ", day: app.now)
        #expect(row.trackerName == "Strength" && row.noun == "row" && !row.line.isEmpty)
        let rows = app.store.readEntries(for: strength.uri)
        #expect(rows.count == before + 1 && rows.contains { $0.value["note"]?.stringValue == "Felt strong" })
        #expect(await said { _ = try await service.logRow(trackerID: strength.uri, values: "Mood=5", note: nil, day: app.now) }?
            .hasPrefix("Strength has no column called Mood.") == true)
        #expect(await said {
            _ = try await service.logRow(trackerID: strength.uri, values: "\(DatasetSchema.nameText(number))=lots", note: nil, day: app.now)
        } == IntentLogRefusal.needsNumber(name: DatasetSchema.nameText(number)).message)
        let water = try app.tracker("Water")
        #expect(await said { _ = try await service.logRow(trackerID: water.uri, values: "a=1", note: nil, day: app.now) }
            == "Water isn’t a form tracker.")
        #expect(app.store.readEntries(for: strength.uri).count == before + 1)
    }

    // MARK: The clock

    @Test func theOneClock() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        app.store.cancelClock()
        let reading = try app.tracker("Reading"), before = app.store.readEntries(for: reading.uri).count
        #expect(try await service.stopClock() == nil)
        let change = try await service.startClock(trackerID: reading.uri, category: nil)
        #expect(change.started.trackerName == "Reading" && change.stoppedPrevious == nil && change.accountDID == app.store.did)
        // Said again, the one that runs goes on.
        #expect(try await service.startClock(trackerID: reading.uri, category: nil).started == change.started)
        #expect(app.store.readEntries(for: reading.uri).count == before)
        #expect(try await service.runningClock() == change.started)
        _ = try await service.stopClock()
        #expect(try await service.runningClock() == nil)
    }

    /// One that runs on a tracker this device hasn't read yet goes on, and what
    /// is said is about that, not about the archive.
    @Test func aStartOverAClockThatHasntLoaded() async throws {
        let app = try app("-fixture default -offline -now 2026-10-18T14:00") { saved in
            let did = try #require(saved["trackers"]?.arrayValue?.first?.objectValue?["uri"]?.stringValue).split(separator: "/")[1]
            saved["runningTimer"] = ["trackerUri": .string("at://\(did)/app.ethogram.time/elsewhere"), "startedAt": "2026-10-18T12:50:00.000Z"]
        }
        let service = app.service
        _ = try await service.trackers()
        let reading = try app.tracker("Reading"), words = "This clock’s tracker hasn’t loaded yet. Try again in a moment."
        let away = try #require(app.store.runningTimer)
        #expect(await said { _ = try await service.startClock(trackerID: reading.uri, category: nil) } == words)
        #expect(await said { _ = try await service.stopClock() } == words)
        #expect(app.store.runningTimer == away)
    }

    /// A Live Activity can be drawn from a clock that was stopped since, with
    /// another running: its Stop leaves that one alone.
    @Test func theStopOfAClockThatIsGone() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        app.store.cancelClock()
        let reading = try app.tracker("Reading"), before = app.store.readEntries(for: reading.uri).count
        app.store.startClock(reading, at: app.now.addingTimeInterval(-600))
        let running = try #require(try await service.runningClock())
        #expect(try await service.stopClock(begunAt: running.startedAt.addingTimeInterval(-3600)) == nil)
        #expect(try await service.runningClock() == running && app.store.readEntries(for: reading.uri).count == before)
        #expect(try await service.stopClock(begunAt: running.startedAt.addingTimeInterval(-0.4))?.seconds == 600)
        #expect(try await service.runningClock() == nil && app.store.readEntries(for: reading.uri).count == before + 1)
    }

    /// "Start a timer", with none named: the one that runs, else the one this
    /// device started last, by Siri or on its page, else the only one there is
    /// (C-27). With none of those Siri asks.
    @Test func theUsualTimer() async throws {
        let app = try app(), service = app.service
        _ = try await service.trackers()
        app.store.cancelClock()
        let reading = try app.tracker("Reading")
        #expect(Clocks.timeTrackers(app.store.trackers).map(\.uri) == [reading.uri])
        #expect(try await service.usualTimer()?.name == "Reading")

        let piano = try #require(app.store.createTracker(.time, fields: ["name": "Piano", "inputMethod": "clock"]))
        #expect(try await service.usualTimer() == nil)
        _ = try await service.startClock(trackerID: piano.uri, category: nil)
        #expect(try await service.usualTimer()?.name == "Piano", "it runs")
        _ = try await service.stopClock()
        #expect(try await service.usualTimer()?.name == "Piano", "Siri started it last")
        app.container.clocks.remember(reading)
        #expect(try await service.usualTimer()?.name == "Reading", "its page started it last")
        // One put away since is no longer the usual one, and leaves one.
        app.store.updateTracker(reading, RecordPatch(["archivedAt": .string(ISOTime.string(app.now))]))
        #expect(try await service.usualTimer()?.name == "Piano")
    }

    // MARK: Reading

    @Test func readings() async throws {
        let app = try app(), service = app.service
        let next = try await service.nextCheckin(now: app.now), all = try await service.checkins()
        #expect(next.map(all.contains) ?? true && !all.isEmpty)
        #expect(try await Set(service.folders().map(\.name)) == ["Body", "Home"])
        let today = try await service.todayProgress(now: app.now)
        #expect(today == app.store.widgetSnapshot(now: app.now).today)
        let meditate = try app.tracker("Meditate"), water = try app.tracker("Water")
        #expect(try await service.streak(trackerID: meditate.uri, now: app.now) == app.store.streakReading(of: meditate, now: app.now))
        #expect(try await service.streak(trackerID: water.uri, now: app.now).words == nil)
    }

    @Test func challenges() async throws {
        let app = try app("-fixture default -social"), service = app.service
        let challenges = try await service.challenges()
        #expect(Set(challenges.map(\.name)) == ["Autumn kilometres", "Read every day"])
        let one = try #require(challenges.first { $0.name == "Autumn kilometres" })
        let standing = try #require(try await service.challengeStanding(id: one.id, now: app.now))
        #expect(standing.challenge == one && !standing.figure.isEmpty)
        #expect(try await service.challengeStanding(id: one.id + "x", now: app.now) == nil)
        let link = try #require(try await service.inviteLink(challengeID: one.id))
        #expect(link.absoluteString.contains("challenge"))
        #expect(await said { _ = try await service.inviteLink(challengeID: one.id + "x") } == "That isn’t in your account any more.")
    }

    @Test func theWholeAccountAsAFile() async throws {
        let app = try app(), export = try await app.service.exportAll(now: app.now)
        #expect(export.file == ExportData.exportAllFile(app.store.snapshot, now: app.now))
    }

    /// An intent that opens the app moves it as a link does; one that launches
    /// it waits for the gate.
    @Test func openingAPage() throws {
        let run = "at://did:plc:me/app.ethogram.number/3krun", router = AppRouter(overlays: OverlayCenter())
        router.me = { RouteParser.Me(did: "did:plc:me", handle: "alex.test") }
        let navigator = TrackerNavigator(router)
        navigator.open(Paths.trackerPath(run))
        #expect(router.currentPath == "/")
        router.gate(.ready)
        #expect(router.currentPath == Paths.trackerPath(run))
        navigator.open(Paths.checkinPath("evening"))
        #expect(router.currentPath == "/check-in/evening")
        navigator.search("water")
        #expect(router.currentPath == Paths.listPath && router.trackersView.query == "water")
    }

    /// The search too.
    @Test func searchingAsItLaunches() {
        let router = AppRouter(overlays: OverlayCenter())
        router.me = { RouteParser.Me(did: "did:plc:me", handle: "alex.test") }
        TrackerNavigator(router).search("water")
        router.gate(.ready)
        #expect(router.currentPath == Paths.listPath && router.trackersView.query == "water")
    }

    // MARK: What is on screen (§9)

    /// Said to Siri by its entity, and opened by its address on another device.
    @Test func onscreen() {
        let activity = NSUserActivity(activityType: OnscreenActivity.tracker.rawValue), uri = "at://did:plc:me/app.ethogram.number/3krun"
        #expect(OnscreenActivity.tracker.address(activity) == nil)
        OnscreenActivity.tracker.describe(activity, uri, called: "Run")
        #expect(activity.title == "Run" && activity.appEntityIdentifier == EntityIdentifier(for: TrackerEntity.self, identifier: uri))
        #expect(OnscreenActivity.tracker.address(activity) == Paths.trackerPath(uri))
        OnscreenActivity.checkin.describe(activity, "evening", called: "Evening")
        #expect(OnscreenActivity.checkin.address(activity) == "/check-in/evening" && activity.requiredUserInfoKeys == ["id"])
    }

    // MARK: What is told of your own logging (§9)

    /// Your own log is, and what Siri just did isn't.
    @Test func donations() async throws {
        var donated: [any AppIntent] = []
        var glance = GlanceSystem()
        glance.donate = { donated.append($0) }
        glance.offersTips = true
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let app = App(container: .preview(try PreviewFixture.world(arguments), glance: glance)), service = app.service
        _ = try await service.trackers()
        app.store.cancelClock()
        let weight = try app.tracker("Weight"), stretch = try app.tracker("Stretch"), garden = try app.tracker("Garden log")
        let reading = try app.tracker("Reading"), strength = try app.tracker("Strength")

        _ = try await service.logNumber(trackerID: weight.uri, value: 70, unit: nil, day: app.now)
        try await service.setDone(trackerID: stretch.uri, done: true, day: app.now)
        #expect(donated.isEmpty && !app.container.siriTip.isShown)

        app.store.logNumber(weight, value: 712, date: app.today)
        let amount = try #require(donated.popLast() as? LogValueIntent)
        #expect(amount.value == 71.2 && amount.unit == nil && amount.tracker.id == weight.uri)
        app.store.logNumber(stretch, value: 1, date: app.today)
        #expect((donated.popLast() as? MarkHabitDoneIntent)?.habit.id == stretch.uri)
        #expect(app.container.siriTip.isShown)
        app.store.addListEntry(garden, text: "A private thought")
        #expect((donated.popLast() as? AddNoteIntent)?.tracker.id == garden.uri)
        // A form's figures may be private ones, and no intent logs one.
        app.store.addRow(strength, fields: [FieldValue(raw: ["key": "exercise", "text": "Squat"])], date: app.today)
        app.container.clocks.start(reading)
        #expect((donated.popLast() as? StartTimerIntent)?.tracker?.id == reading.uri)
        app.container.clocks.stop()
        #expect(donated.popLast() is StopTimerIntent && donated.isEmpty)

        // The tip was offered, and isn't again.
        app.container.siriTip.isShown = false
        app.store.logNumber(stretch, value: 1, date: app.today)
        #expect(!app.container.siriTip.isShown)
    }
}
