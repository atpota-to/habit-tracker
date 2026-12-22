// The import end to end (D-28; docs/ios/port/09-utils-workouts-routes.md
// §2.7, §3.8 and 02-store.md §2.29): the files read, the list, the picks and
// the store's write, then the same files again after an edit, a delete, and
// from another tracker's page. Each part alone is in its own suite.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ImportFromFilesTests {
    typealias World = ImportWorld
    typealias J = WorkoutFileJSON

    static let cal = StoreVectors.london
    static let dates = Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_GB"), cal: cal))
    static let viewer = UnitsViewer(system: .metric, did: StoreVectors.me)
    static let now = "2026-10-18T19:20:00Z"

    /// The sheet over one tracker, as its view model drives it.
    @MainActor struct Sheet {
        let world: World, uri: String
        var state: WorkoutImportState

        init(_ world: World, _ uri: String) {
            self.world = world
            self.uri = uri
            state = WorkoutImportState(routes: WorkoutImport.readerRoutes(world.tracker(uri), writeState: world.store.routeWriteState(uri: uri)))
        }

        var listed: [ImportCandidate] {
            let store = world.store
            let names = Dictionary(store.trackers.map { ($0.uri, $0.tracker.name) }) { first, _ in first }
            return WorkoutImport.importCandidates(world.tracker(uri), state.reads, held: store.heldEntryRkeys, rows: store.entries(for: uri),
                                                  trackerNames: names, now: World.date(now), dates: dates, viewer: viewer).found
        }

        var words: [String] { listed.map { "\($0.fileName) \($0.day): \($0.note ?? "")\(state.isChecked($0) ? " +" : "")" } }

        mutating func choose(_ names: [String]) async throws {
            try await read(names.map { WorkoutFileBytes(name: String($0.split(separator: "/").last ?? ""), bytes: try J.bytes($0)) })
        }

        mutating func read(_ files: [WorkoutFileBytes]) async throws {
            let begun = state.beginRead(count: files.count, replace: false)
            let ticket = try #require(begun)
            let sport = world.tracker(uri).value["sport"]?.stringValue.flatMap(SportID.init)
            let results = await WorkoutFileReader.read(files, sport: sport, routes: state.readFor, cal: cal)
            let taken = state.finishRead(ticket, results)
            #expect(taken)
        }

        mutating func commit() async -> (outcome: WorkoutImportState.CommitOutcome, got: ImportResult, ops: [String]) {
            let picked = listed.filter(state.isChecked)
            state.beginCommit()
            let (got, step) = await world.imports(WorkoutImport.importRows(world.tracker(uri), picked, cal: cal), to: uri, at: now)
            return (state.finishCommit(got), got, step.ops)
        }
    }

    private func words(_ row: RepoRecord?) -> [String]? { PartsWorld.words(row?.value["fields"]) }

    static let run = "3my2je6ub22oy", early = "3mxvgqpd4k2pe", ride = "3mxvipbzzs2pe"
    static let files = ["import/run.gpx", "import/rides.fit"]

    /// Imported, edited by hand, and imported again: one row, the file's
    /// figures and the note.
    @Test func aRunEditedThenReadAgain() async throws {
        let world = await World.signedIn(), store = world.store
        var sheet = Sheet(world, World.running)
        try await sheet.choose(Self.files)
        #expect(sheet.words == ["run.gpx Yesterday:  +", "rides.fit Thu 15: This is a ride.", "rides.fit Thu 15:  +"])
        let first = await sheet.commit()
        #expect(first.outcome == .imported(2) && first.got == ImportResult(ok: true, written: [Self.run, Self.early], routes: .kept))
        #expect(first.ops == ["put entry/\(Self.early)", "put entry/\(Self.run)"])
        let figures = ["distance 10199957", "moving 3130", "elevation 28600", "hr 149"]
        let imported = try #require(world.row(World.running, Self.run))
        #expect(words(imported) == figures && imported.value["route"] != nil && imported.value["auto"] == true)
        // The sheet that wrote them lists them as here, with nothing ticked.
        #expect(sheet.words == ["run.gpx Yesterday: Already here.", "rides.fit Thu 15: This is a ride.", "rides.fit Thu 15: Already here."])

        let cells = PartsWorld.cells([("distance", 12_000_000), ("moving", 3130)])
        store.editRow(world.tracker(World.running), entry: imported, fields: cells, note: "New shoes")
        let edited = try #require(world.row(World.running, Self.run))
        #expect(words(edited) == ["distance 12000000", "moving 3130"] && edited.value["route"] == imported.value["route"])
        await world.parts.drain()

        var again = Sheet(world, World.running)
        try await again.choose(["import/run.gpx"])
        #expect(again.words == ["run.gpx Yesterday: Already here."])
        #expect(await again.commit().outcome == .nothing, "nothing is ticked")
        again.state.toggle(Self.run, true)
        let second = await again.commit()
        #expect(second.outcome == .imported(1) && second.ops == ["put entry/\(Self.run)"])
        let rows = store.entries(for: World.running).filter { $0.rkey == Self.run }
        #expect(rows.count == 1 && words(rows.first) == figures && rows.first?.value["note"] == "New shoes")
        #expect(rows.first?.value["route"] == imported.value["route"] && rows.first?.value["createdAt"] == imported.value["createdAt"])
    }

    /// Entry rkeys are the whole repo's: a run Running holds is never written
    /// to Cycling, ticked or not, until Running lets go of it.
    @Test func aRunAnotherTrackerHolds() async throws {
        let world = await World.signedIn(), store = world.store
        await world.imports([World.read(Self.run, "2026-10-17", [("distance", 10_200_000)])], to: World.running, at: Self.now)
        var sheet = Sheet(world, World.cycling)
        try await sheet.choose(Self.files)
        #expect(sheet.words == ["run.gpx Yesterday: Already in Running.", "rides.fit Thu 15:  +", "rides.fit Thu 15: This is a run."])
        sheet.state.toggle(Self.run, true)
        #expect(sheet.words.first == "run.gpx Yesterday: Already in Running.", "a tick changes nothing")
        // Even when it was asked for before Running held it.
        var stale = try #require(sheet.listed.first)
        stale.disabled = false
        let asked = WorkoutImport.importRows(world.tracker(World.cycling), [stale], cal: Self.cal)
        let (refused, step) = await world.imports(asked, to: World.cycling, at: Self.now)
        #expect(refused == ImportResult(ok: false, skipped: [ImportSkip(rkey: Self.run, reason: .elsewhere, trackerUri: World.running)]))
        #expect(step.ops.isEmpty && world.row(World.cycling, Self.run) == nil)

        store.deleteRow(world.tracker(World.running), entry: try #require(world.row(World.running, Self.run)))
        await world.parts.drain()
        #expect(sheet.words.first == "run.gpx Yesterday: This is a run. +", "the tick it was given")
        sheet.state.toggle(Self.run, false)
        let got = await sheet.commit()
        #expect(got.outcome == .imported(1) && got.got.written == [Self.ride])
        // Its heart rate and its route are only in the part.
        let ride = try #require(world.row(World.cycling, Self.ride))
        #expect(FieldPrivacy.publicValue(of: ride)?["route"] == nil && ride.part != nil && FieldPrivacy.routeOf(ride) != nil)
        #expect(got.ops == ["put entry/\(Self.ride)", "put entryPart/\(Self.ride) personal"])
    }

    /// The same run from a watch and a phone: one is ticked, the other says
    /// where it is, and a file chosen twice is listed once.
    @Test func oneWorkoutInTwoFiles() async throws {
        let world = await World.signedIn()
        let watch = try J.bytes("import/run.gpx"), text = String(decoding: watch, as: UTF8.self)
        // The phone began a second later: another file, another rkey.
        let phone = Data(text.replacingOccurrences(of: "2026-10-17T07:00:00", with: "2026-10-17T07:00:01").utf8)
        #expect(phone != watch)
        var sheet = Sheet(world, World.running)
        try await sheet.read([WorkoutFileBytes(name: "watch.gpx", bytes: watch), WorkoutFileBytes(name: "phone.gpx", bytes: phone),
                              WorkoutFileBytes(name: "copy.gpx", bytes: watch)])
        #expect(sheet.words == ["phone.gpx Yesterday:  +", "watch.gpx Yesterday: Also in phone.gpx."])
        #expect(Set(sheet.listed.map(\.id)).count == 2)
        let got = await sheet.commit()
        #expect(got.outcome == .imported(1) && world.row(World.running, Self.run) == nil)
        // The watch's own file is that run now, under another rkey.
        #expect(sheet.words == ["phone.gpx Yesterday: Already here.", "watch.gpx Yesterday: Already here."])
    }
}
