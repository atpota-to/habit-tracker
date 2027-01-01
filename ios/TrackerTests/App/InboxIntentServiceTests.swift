// What a widget or a control answers with while the app isn't running
// (docs/ios/port/00-conventions.md §3.17, §4.2; 21-appintents-siri.md §3.5,
// §10.3; C-16, C-219, C-223): the snapshot the app wrote, a request left in the
// inbox, and the app's own refusals.

import AppIntents
import Foundation
import os
import Testing
import TrackerKit

@testable import Tracker
@testable import TrackerIntents

@MainActor struct InboxIntentServiceTests {
    /// A widget's process, and the store its requests are for.
    private final class Widget {
        let container: AppContainer
        let service: InboxIntentService
        let file: CoordinatedInboxFile
        private let mirror: OSAllocatedUnfairLock<RunningClockSnapshot?>
        private let asked: OSAllocatedUnfairLock<Int>

        var store: TrackerStore { container.store }
        var now: Date { container.clock.now() }
        var today: String { container.clock.cal.dayKey(now) }
        var clock: RunningClockSnapshot? { mirror.withLock { $0 } }
        var requests: Int { asked.withLock { $0 } }

        init(_ container: AppContainer, _ files: StoreFiles, clock: RunningClockSnapshot?) {
            let mirror = OSAllocatedUnfairLock(initialState: clock), asked = OSAllocatedUnfairLock(initialState: 0)
            let now = container.clock.now(), cal = container.clock.cal
            self.container = container
            self.mirror = mirror
            self.asked = asked
            file = CoordinatedInboxFile(url: files.intentInbox)
            service = InboxIntentService(reader: WidgetSnapshotReader(url: files.widgetSnapshot), inbox: file,
                                         clock: .init(read: { mirror.withLock { $0 } }, write: { new in mirror.withLock { $0 = new } },
                                                      asked: { asked.withLock { $0 += 1 } }),
                                         now: { now }, cal: { cal }, locale: { Locale(identifier: "en_GB") })
        }

        func tracker(_ name: String) throws -> RepoRecord { try #require(store.trackers.first { $0.tracker.name == name }, "No \(name)") }
        func day(of tracker: RepoRecord) -> RepoRecord? { store.readEntries(for: tracker.uri).last { $0.value["date"]?.stringValue == today } }
        func left() throws -> [InboxRequest] { try file.take { _ in true }.map { try JSONDecoder().decode(InboxRequest.self, from: $0) } }
    }

    private func widget(_ words: String = "-fixture default") async throws -> Widget {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London")))
        let container = AppContainer.preview(world)
        await container.start()
        for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        container.store.cancelClock()
        try container.store.widgetSnapshot(now: container.clock.now()).write(to: world.files.widgetSnapshot)
        return Widget(container, world.files, clock: nil)
    }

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

    /// It reads what the app does.
    @Test func itReadsTheFile() async throws {
        let widget = try await widget(), service = widget.service, app = widget.container.intentService
        #expect(await service.accountDID() == widget.store.did)
        let trackers = try await app.trackers(), folders = try await app.folders(), checkins = try await app.checkins()
        let next = try await app.nextCheckin(now: widget.now), today = try await app.todayProgress(now: widget.now)
        #expect(try await service.trackers() == trackers)
        #expect(try await service.folders() == folders)
        #expect(try await service.checkins() == checkins)
        #expect(try await service.nextCheckin(now: widget.now) == next)
        #expect(try await service.todayProgress(now: widget.now) == today)
        let one = try #require(try await service.trackers().first)
        #expect(try await service.trackers(ids: [one.id + "x", one.id]) == [one])
        #expect(await said { _ = try await service.streak(trackerID: one.id, now: widget.now) } == "Open the app to see this.")
        #expect(await said { _ = try await service.exportAll(now: widget.now) } == "Open the app to see this.")
    }

    @Test func nobodyIsSignedIn() async throws {
        let empty = FileManager.default.temporaryDirectory.appending(path: "none-\(UUID().uuidString)")
        let service = InboxIntentService(reader: WidgetSnapshotReader(url: empty), inbox: CoordinatedInboxFile(url: empty),
                                         clock: .init(read: { nil }, write: { _ in }, asked: {}), now: { Date() }, cal: { .current },
                                         locale: { .current })
        #expect(await service.accountDID() == nil)
        #expect(try await service.trackers().isEmpty)
        #expect(try await service.folders().isEmpty)
        #expect(try await service.challenges().isEmpty)
        let words = "Open the app and sign in first."
        #expect(await said { try await service.setDone(trackerID: "at://did:plc:me/x/y", done: true, day: Date()) } == words)
        #expect(await said { _ = try await service.stopClock() } == words)
        #expect(await said { _ = try await service.runningClock() } == words)
        #expect(!FileManager.default.fileExists(atPath: empty.path))
    }

    /// The app takes out what is there while others go on writing: every request
    /// is taken once, and whole.
    @Test func writtenFromSeveralPlacesAtOnce() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "inbox-\(UUID().uuidString)").appending(path: "intents.jsonl")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var taken = try await withThrowingTaskGroup(of: [Data].self) { group in
            for writer in 0..<4 {
                group.addTask { @concurrent in
                    for n in 0..<40 { try CoordinatedInboxFile(url: url).append(Data("\(writer) \(n) \(String(repeating: "é", count: 200))".utf8)) }
                    return []
                }
            }
            group.addTask { @concurrent in
                var out: [Data] = []
                // Every other writer's: the rest are put back, as another account's are.
                for _ in 0..<60 { out += try CoordinatedInboxFile(url: url).take { $0.first.map { $0 % 2 == 0 } ?? true } }
                return out
            }
            var out: [Data] = []
            for try await some in group { out += some }
            return out
        }
        #expect(taken.allSatisfy { $0.first.map { $0 % 2 == 0 } ?? false })
        taken += try CoordinatedInboxFile(url: url).take { _ in true }
        let words = taken.map { String(decoding: $0, as: UTF8.self) }
        #expect(words.count == 160 && Set(words).count == 160)
        for writer in 0..<4 {
            let theirs = words.map { $0.split(separator: " ") }.filter { $0.first == "\(writer)" }
            #expect(theirs.compactMap { Int($0[1]) } == Array(0..<40))
        }
    }

    /// What the app took with some left for another account is written anew: one
    /// stopped half way leaves those lines beside the file, and the next taking
    /// clears them away with nobody else writing.
    @Test func aTakingCutShortGoes() throws {
        let folder = URL.temporaryDirectory.appending(path: "inbox-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let inbox = CoordinatedInboxFile(url: folder.appending(path: "intents.jsonl"))
        for line in ["mine", "hers"] { try inbox.append(Data(line.utf8)) }
        try Data("mine\nhers\n".utf8).write(to: folder.appending(path: "intents.jsonl.sb-a4e00fc1-WfKGEv"))
        #expect(try inbox.take { $0 == Data("mine".utf8) } == [Data("mine".utf8)])
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path()) == ["intents.jsonl"])
        #expect(try inbox.take { _ in true } == [Data("hers".utf8)])
    }

    /// Asked for here, a log is the one the app would have made.
    @Test func whatItLeavesIsDoneByTheApp() async throws {
        let widget = try await widget(), service = widget.service
        let weight = try widget.tracker("Weight"), stretch = try widget.tracker("Stretch"), garden = try widget.tracker("Garden log")
        widget.store.clearDay(stretch, date: widget.today)
        let notes = widget.store.readEntries(for: garden.uri).count
        let logged = try await service.logNumber(trackerID: weight.uri, value: 71.5, unit: nil, day: widget.now)
        #expect(logged.text == "71.5 kg" && logged.stored == 715)
        try await service.setDone(trackerID: stretch.uri, done: true, day: widget.now)
        try await service.addListEntry(trackerID: garden.uri, text: "Planted tomatoes", title: nil, choice: nil)
        #expect(widget.requests == 3 && widget.day(of: stretch) == nil)
        IntentInbox(file: widget.file, store: widget.store, log: .silent).drain()
        #expect(widget.day(of: weight)?.dayValue.value == 715 && widget.day(of: stretch)?.dayValue.value == 1)
        #expect(widget.store.readEntries(for: garden.uri).count == notes + 1)
        #expect(try widget.left().isEmpty)
    }

    /// Nothing the app refuses is left for it to do.
    @Test func whatItRefuses() async throws {
        let widget = try await widget("-fixture connected"), service = widget.service, now = widget.now
        let posts = try widget.tracker("Posts"), water = try widget.tracker("Water"), garden = try widget.tracker("Garden log")
        let did = try #require(widget.store.did)
        #expect(await said { _ = try await service.logNumber(trackerID: posts.uri, value: 3, unit: nil, day: now) }
            == "Posts fills itself from another app, so it can’t be logged by hand.")
        #expect(await said { try await service.clearDay(trackerID: posts.uri, day: now) } != nil)
        #expect(await said { try await service.setDone(trackerID: water.uri, done: true, day: now) }
            == IntentLogRefusal.wrongKind(name: "Water", expected: "yes or no").message)
        #expect(await said { _ = try await service.logNumber(trackerID: water.uri, value: -1, unit: nil, day: now) }
            == IntentLogRefusal.belowZero(name: "Water").message)
        #expect(await said { _ = try await service.logNumber(trackerID: water.uri, value: 1, unit: nil, day: now.addingTimeInterval(3 * 86400)) }
            == IntentLogRefusal.laterDay.message)
        #expect(await said { try await service.addListEntry(trackerID: garden.uri, text: " \n", title: nil, choice: nil) }
            == IntentLogRefusal.blankNote.message)
        // Nothing but what the app would trim is blank too.
        #expect(await said { try await service.addListEntry(trackerID: garden.uri, text: "\u{FEFF}", title: nil, choice: nil) }
            == IntentLogRefusal.blankNote.message)
        #expect(await said { try await service.addListEntry(trackerID: garden.uri, text: String(repeating: "a", count: 3001), title: nil, choice: nil) }
            == "A note takes up to 3,000 characters.")
        #expect(await said { _ = try await service.startClock(trackerID: water.uri, category: nil) } != nil)
        #expect(await said { _ = try await service.startClock(trackerID: try widget.tracker("Reading").uri, category: "Poetry") }
            == "Reading takes Fiction or Non-fiction.")
        #expect(await said { try await service.clearDay(trackerID: water.uri.replacing(did, with: "did:plc:someoneelse"), day: now) }
            == "That’s in another account on this device. Switch to it in the app first.")
        #expect(await said { try await service.clearDay(trackerID: water.uri + "x", day: now) } == "That isn’t in your account any more.")
        #expect(await said {
            _ = try await service.logWorkout(trackerID: water.uri, distance: 5, distanceUnit: nil, moving: nil, elevation: nil, elevationUnit: nil,
                                             day: now)
        } == "Open the app to log this.")
        #expect(await said { _ = try await service.logRow(trackerID: water.uri, values: "Reps=8", note: nil, day: now) }
            == "Open the app to log this.")
        #expect(try widget.left().isEmpty && widget.requests == 0 && widget.clock == nil)
    }

    /// The clock shows at once what the app will do.
    @Test func theOneClock() async throws {
        let widget = try await widget(), service = widget.service
        let reading = try widget.tracker("Reading")
        #expect(try await service.stopClock() == nil)
        let change = try await service.startClock(trackerID: reading.uri, category: nil)
        #expect(change.started.trackerName == "Reading" && change.stoppedPrevious == nil && change.accountDID == widget.store.did)
        #expect(widget.clock == change.started)
        // Said again, the one that runs goes on.
        #expect(try await service.startClock(trackerID: reading.uri, category: nil).started == change.started)
        #expect(try await service.runningClock() == change.started && widget.requests == 1)
        IntentInbox(file: widget.file, store: widget.store, log: .silent).drain()
        #expect(widget.store.clockSnapshot?.trackerID == reading.uri && widget.store.runningTimer?.startedAt == ISOTime.string(change.started.startedAt))
        // Under a second logs nothing, here as there.
        // The Stop of one that is gone leaves this one running.
        #expect(try await service.stopClock(begunAt: change.started.startedAt.addingTimeInterval(-3600)) == nil)
        #expect(widget.clock == change.started && widget.requests == 1)
        #expect(try await service.stopClock(begunAt: change.started.startedAt) == nil && widget.clock == nil)
        #expect(try widget.left().map(\.kind) == [.stopClock])
    }
}
