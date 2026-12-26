// Import from a file (docs/ios/port/12-screens-trackers.md §7.13; 09 §3.8;
// `src/hooks/useWorkoutImport.js`): the sample files of `scripts/preview/
// fixtures/` picked, read, ticked and written, every record and private part
// against what the web wrote from the same files; what is asked again when the
// routes setting changes; and nothing of a file left once the sheet is gone.

import Foundation
import Testing
import TrackerKit
import UniformTypeIdentifiers

@testable import Tracker

/// The repo's sample workout files, read where they are.
nonisolated private enum Samples {
    static let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "scripts/preview/fixtures")
    static var areHere: Bool { FileManager.default.fileExists(atPath: folder.appending(path: "rides.fit").path) }
    static func url(_ name: String) -> URL { folder.appending(path: name) }
}

@MainActor @Suite(.enabled(if: Samples.areHere)) struct WorkoutImportViewModelTests {
    /// The fixture's account and the sheet over one of its trackers.
    @MainActor final class Rig {
        let container: AppContainer
        let world: PreviewWorld
        let tracker: String
        let model: WorkoutImportViewModel
        let clock: FixedStoreClock
        var closed = 0

        var store: TrackerStore { container.store }
        var now: Date { clock.now() }
        var list: ImportCandidates { model.candidates(now: now) }
        var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }

        init(_ name: String, _ variant: String = "routes", _ more: String..., zone: String = "Europe/London",
             now: String = "2026-10-18T20:20") async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", variant, "-now", now] + more))
            world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: zone)))
            container = AppContainer.preview(world)
            clock = FixedStoreClock(now: container.clock.now(), timeZone: container.clock.cal.timeZone, locale: Locale(identifier: "en_US"))
            await container.start()
            container.router.gate(.ready)
            let store = container.store
            try await Self.until { store.loadedAt != nil }
            tracker = try #require(store.trackers.first { $0.tracker.name == name }).uri
            model = WorkoutImportViewModel(trackerUri: tracker, store: store, toasts: container.toasts, clock: clock)
        }

        private static func until(_ done: () -> Bool) async throws {
            for _ in 0..<400 where !done() { try await Task.sleep(for: .milliseconds(25)) }
            try #require(done())
        }

        func choose(_ names: String...) async { await choose(names) }

        func choose(_ names: [String]) async {
            model.choose(names.map(Samples.url))
            await model.settle()
        }

        func commit() { model.commit(list) { self.closed += 1 } }

        func edit(_ change: (inout TrackerValue) -> Void) throws { store.updateTracker(try #require(store.tracker(byUri: tracker)), mutate: change) }

        /// The host's records of one kind.
        func hosted(_ collection: TrackerCollection, space: String? = nil) throws -> [RepoRecord] {
            world.services.records(did: try #require(store.did), collection: collection.nsid, space: space)
        }
    }

    // MARK: - What it writes

    /// One of `Fixtures/import-writes.json`'s: files chosen on the web's own
    /// sheet, and every record it wrote.
    nonisolated struct WebRun: Sendable, CustomTestStringConvertible {
        let zone: String
        let now: String
        let says: JSONObject

        var testDescription: String { text("name") ?? "" }
        func text(_ key: String) -> String? { says[key]?.stringValue }
        func list(_ key: String) -> [String] { (says[key]?.arrayValue ?? []).compactMap(\.stringValue) }
        var writes: [JSONObject] { (says["writes"]?.arrayValue ?? []).compactMap(\.objectValue) }

        static let all: [WebRun] = {
            guard let url = Bundle(for: BundleMark.self).url(forResource: "import-writes", withExtension: "json"),
                  let file = try? TrackerJSON.decode(Data(contentsOf: url)).objectValue else { return [] }
            return (file["runs"]?.arrayValue ?? []).compactMap(\.objectValue).map {
                WebRun(zone: file["zone"]?.stringValue ?? "", now: file["now"]?.stringValue ?? "", says: $0)
            }
        }()
        private final class BundleMark {}
    }

    @Test func theWebsRunsAreHere() { #expect(WebRun.all.count == 5) }

    /// The same files, ticks and press write the same records under the same
    /// keys, each part and nothing else: a public route trimmed and in its
    /// entry, a private one whole and only in its part, and none at all where
    /// it can't be kept.
    @Test(arguments: WebRun.all) func itWritesWhatTheWebWrites(_ web: WebRun) async throws {
        let name = try #require(web.text("tracker")), fixture = try #require(web.text("fixture"))
        let rig = switch web.text("spaces") {
        case "on": try await Rig(name, fixture, "-spaces", zone: web.zone, now: web.now)
        case "off": try await Rig(name, fixture, "-spaces", "off", zone: web.zone, now: web.now)
        default: try await Rig(name, fixture, zone: web.zone, now: web.now)
        }
        let space = web.writes.lazy.compactMap { $0["space"]?.stringValue }.first
        let entries = Set(try rig.hosted(.entry).map(\.uri))
        let parts = Set(try space.map { try rig.hosted(.entryPart, space: $0).map(\.rkey) } ?? [])

        await rig.choose(web.list("files"))
        for note in web.list("ticks") { rig.model.toggle(try #require(rig.list.found.first { $0.note == note }).id, true) }
        #expect(rig.model.canImport(rig.list))
        rig.commit()
        #expect(rig.closed == 1)
        await rig.store.flush()

        let written = try rig.hosted(.entry).filter { !entries.contains($0.uri) }.map { ("", $0) }
            + (space.map { space in try rig.hosted(.entryPart, space: space).filter { !parts.contains($0.rkey) }.map { (space, $0) } } ?? [])
        #expect(written.count == web.writes.count)
        for theirs in web.writes {
            let space = theirs["space"]?.stringValue ?? "", rkey = theirs["rkey"]?.stringValue
            let ours = try #require(written.first { $0.0 == space && $0.1.rkey == rkey }?.1, "\(rkey ?? "")")
            #expect(ours.collection == theirs["collection"]?.stringValue)
            var record = ours.value
            #expect(record["tracker"]?.stringValue == rig.tracker)
            record["tracker"] = "the tracker"
            #expect(.object(record) == theirs["record"])
        }
    }

    /// The full track, its points' times and heart rates never reach the disk,
    /// nor does the whole line of a public route.
    @Test func nothingOfATrackIsKept() async throws {
        let rig = try await Rig("Running")
        await rig.choose("run-morning.gpx")
        rig.commit()
        #expect(rig.closed == 1)
        await rig.store.flush()
        rig.model.close()
        let track = try String(contentsOf: Samples.url("run-morning.gpx"), encoding: .utf8)
        // Its first point and that point's time, the door it left from.
        let door = try #require(track.firstMatch(of: /lat="([^"]+)" lon="([^"]+)"/)), root = rig.world.files.root
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)).compactMap { $0 as? URL }
        #expect(!files.isEmpty)
        for file in files {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            #expect(!text.contains(door.1) && !text.contains(door.2) && !text.contains("trkpt"), "\(file.lastPathComponent)")
        }
        let route = try #require(rig.store.entries(for: rig.tracker).first { $0.value["startedAt"] == "2026-10-17T08:20:00.000Z" }?.value["route"]?.objectValue)
        #expect(Set(route.keys) == ["polyline", "trimmed"])
        #expect(route["trimmed"] == 500)
    }

    // MARK: - The list

    @Test func aFileThatCantBeReadIsNamedAndTheRestListed() async throws {
        let rig = try await Rig("Running")
        #expect(rig.model.status(rig.list) == "")
        #expect(!rig.model.canImport(rig.list))
        rig.model.choose(["run-morning.gpx", "rides.fit", "broken.gpx"].map(Samples.url))
        #expect(rig.model.status(rig.list) == "Reading 3 files")
        #expect(!rig.model.canImport(rig.list))
        await rig.model.settle()

        let list = rig.list
        #expect(list.found.map(\.label) == ["Yesterday, 16:00", "Yesterday, 15:00", "Yesterday, 09:20"])
        #expect(list.found.map(\.figure) == ["5.1 km · 26:00 · 5:06 /km", "24.6 km · 55:00 · 26.8 km/h", "8.4 km · 42:30 · 5:04 /km"])
        #expect(list.found.map(\.note) == [nil, "This is a ride.", nil])
        #expect(list.found.map(rig.model.isChecked) == [true, false, true])
        #expect(list.problems == ["Couldn’t read broken.gpx: it’s damaged or incomplete."])
        #expect(rig.model.status(list) == "3 workouts found. Couldn’t read broken.gpx: it’s damaged or incomplete.")
        #expect(rig.model.ticked(list) == 2)
        rig.model.toggle(list.found[0].id, false)
        rig.model.toggle(list.found[2].id, false)
        #expect(!rig.model.canImport(rig.list))
        rig.commit()
        #expect(rig.closed == 0)
    }

    /// A file that isn't there any more is one that can't be read.
    @Test func aFileGoneIsNamed() async throws {
        let rig = try await Rig("Running")
        await rig.choose("no-such-run.gpx")
        #expect(rig.list.found.isEmpty)
        #expect(rig.list.problems.count == 1)
        #expect(rig.list.problems.first?.hasPrefix("Couldn’t read no-such-run.gpx") == true)
        #expect(rig.model.status(rig.list) == rig.list.problems.first)
    }

    /// The second time round, and from another tracker's sheet.
    @Test func whatIsHereAlreadyStaysUnticked() async throws {
        let rig = try await Rig("Running")
        await rig.choose("run-morning.gpx")
        rig.commit()
        #expect(rig.toasts.map(\.message) == ["Imported 1 run"])

        let again = WorkoutImportViewModel(trackerUri: rig.tracker, store: rig.store, toasts: rig.container.toasts, clock: rig.clock)
        again.choose([Samples.url("run-morning.gpx"), Samples.url("run-archive.gpx")])
        await again.settle()
        let list = again.candidates(now: rig.now)
        #expect(list.found.map(\.note) == ["Already here.", nil, nil])
        #expect(again.ticked(list) == 2)

        let cycling = try #require(rig.store.trackers.first { $0.tracker.name == "Cycling" }).uri
        let other = WorkoutImportViewModel(trackerUri: cycling, store: rig.store, toasts: rig.container.toasts, clock: rig.clock)
        other.choose([Samples.url("run-morning.gpx")])
        await other.settle()
        let there = other.candidates(now: rig.now)
        #expect(there.found.map(\.note) == ["Already in Running."])
        #expect(there.found.map(\.disabled) == [true])
        #expect(!other.canImport(there))
    }

    /// Files are read in the order chosen, a later choice after what is there.
    @Test func moreFilesJoinTheList() async throws {
        let rig = try await Rig("Running")
        await rig.choose("run-morning.gpx")
        await rig.choose("run-archive.gpx")
        #expect(rig.list.found.count == 3)
        await rig.choose("run-morning.gpx")
        #expect(rig.list.found.count { rig.model.isChecked($0) } == 3)
        #expect(rig.model.ticked(rig.list) == 3)
    }

    /// Landed an hour away on the same day, with the sheet up: each is listed at
    /// the hour it would be written with now.
    @Test func theListIsWhereThePhoneIs() async throws {
        let rig = try await Rig("Running"), clock = Abroad(rig.clock)
        let model = WorkoutImportViewModel(trackerUri: rig.tracker, store: rig.store, toasts: rig.container.toasts, clock: clock)
        model.choose([Samples.url("run-morning.gpx")])
        await model.settle()
        func said() -> [String] { model.candidates(now: clock.now()).found.map(\.time) }
        #expect(said() == ["09:20"])
        try clock.go(to: "Europe/Berlin", locale: "de_DE")
        #expect(said() == ["10:20"])
    }

    // MARK: - The routes setting under it

    /// Turned off elsewhere while the sheet is up: the files are read again,
    /// ones still being taken in too, and no preview keeps a route.
    @Test(arguments: [true, false]) func aChangedSettingReadsAgain(afterTheyAreIn: Bool) async throws {
        let rig = try await Rig("Running")
        await rig.choose("run-morning.gpx")
        #expect(rig.list.found.compactMap(\.route).count == 1)
        rig.model.choose([Samples.url("run-archive.gpx")])
        if afterTheyAreIn { await rig.model.settle() }
        try rig.edit { $0.routes = nil }
        #expect(rig.model.readerRoutes == nil)
        rig.model.routesMayHaveChanged()
        #expect(rig.model.state.reading)
        await rig.model.settle()
        #expect(rig.list.found.count == 3)
        #expect(rig.list.found.compactMap(\.route).isEmpty)
        rig.commit()
        #expect(rig.closed == 1)
        await rig.store.flush()
        let written = try rig.hosted(.entry).filter { ["2026-09-18", "2026-09-25"].contains($0.value["date"]) && $0.value["tracker"]?.stringValue == rig.tracker }
        #expect(written.count >= 2)
        #expect(written.filter { $0.value["startedAt"]?.stringValue?.hasSuffix("T07:30:00.000Z") == true }.allSatisfy { $0.value["route"] == nil })
    }

    /// Public turned private: what is written is the whole line, in the part.
    @Test func publicTurnedPrivateGoesToThePart() async throws {
        let rig = try await Rig("Running", "routes", "-spaces")
        await rig.choose("run-morning.gpx")
        try rig.edit { $0.routes = RouteSettings(raw: ["visibility": "private"]) }
        rig.model.routesMayHaveChanged()
        await rig.model.settle()
        rig.commit()
        #expect(rig.closed == 1)
        await rig.store.flush()
        let row = try #require(rig.store.entries(for: rig.tracker).first { $0.value["startedAt"] == "2026-10-17T08:20:00.000Z" })
        #expect(try rig.hosted(.entry).first { $0.rkey == row.rkey }?.value["route"] == nil)
        let space = try #require(rig.store.privatePartSpace)
        let part = try #require(try rig.hosted(.entryPart, space: space).first { $0.rkey == row.rkey }?.value["route"]?.objectValue)
        #expect(Array(part.keys) == ["polyline"])
    }

    @Test func theSameSettingReadsNothingAgain() async throws {
        let rig = try await Rig("Running")
        await rig.choose("run-morning.gpx")
        rig.model.routesMayHaveChanged()
        #expect(!rig.model.state.reading)
    }

    // MARK: - Going away

    /// Closed while a file is being read: nothing comes of it.
    @Test func closingLetsGoOfEverything() async throws {
        let rig = try await Rig("Running")
        rig.model.choose([Samples.url("run-morning.gpx")])
        rig.model.close()
        await rig.model.settle()
        try await Task.sleep(for: .milliseconds(200))
        #expect(rig.list == ImportCandidates())
        #expect(!rig.model.state.hasFiles)
        rig.commit()
        #expect(rig.closed == 0)
        #expect(rig.toasts.isEmpty)
    }

    @Test func whatCantTakeFilesSaysWhy() async throws {
        let rig = try await Rig("Running")
        #expect(rig.model.refusal == nil)
        try rig.edit { $0.archivedAt = "2026-10-18T19:00:00.000Z" }
        #expect(rig.model.refusal == "This tracker is archived.")
        let mood = try #require(rig.store.trackers.first { $0.tracker.name == "Mood" }).uri
        #expect(WorkoutImportViewModel(trackerUri: mood, store: rig.store, toasts: rig.container.toasts, clock: rig.clock).refusal
            == "Only a workout takes files.")
        #expect(WorkoutImportViewModel(trackerUri: "at://nobody", store: rig.store, toasts: rig.container.toasts, clock: rig.clock).refusal
            == "This tracker is gone.")
    }

    // MARK: - What becomes of a route

    @Test func theOnePrivacySentence() async throws {
        let open = try await Rig("Running")
        #expect(open.model.privacy == ImportPrivacyNote(
            kind: .public, text: "Routes are public for good once saved. The first and last 500 m are cut off before saving."))
        let imperial = try await Rig("Running", "routes", "-units", "imperial")
        #expect(imperial.model.privacyLine == "Routes are public for good once saved. The first and last 0.3 mi are cut off before saving.")
        let kept = try await Rig("Cycling", "routes", "-spaces")
        #expect(kept.model.privacy?.kind == .space)
        #expect(kept.model.privacyLine.hasSuffix(SpaceCopy.notEncrypted))
        let nowhere = try await Rig("Cycling", "routes", "-spaces", "off")
        #expect(nowhere.model.readerRoutes == nil)
        #expect(nowhere.model.privacy?.kind == .note)
        let off = try await Rig("Pool swims", "workouts")
        #expect(off.model.privacy == nil)
        #expect(off.model.privacyLine == "")
    }

    // MARK: - The files the picker shows

    @Test func thePickerTakesGPXAndFIT() {
        #expect(WorkoutFileTypes.allowed.first?.identifier == "com.topografix.gpx")
        for name in ["gpx", "fit"] {
            #expect(WorkoutFileTypes.allowed.contains { $0.tags[.filenameExtension]?.contains(name) == true })
        }
    }
}
