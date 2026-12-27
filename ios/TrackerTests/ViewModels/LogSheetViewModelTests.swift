// The log sheet (docs/ios/port/11-screens-home-checkin.md §8;
// `src/screens/log/LogSheet.jsx`): what each way to log writes to the store,
// says and leaves up. What may be logged and in which words is TrackerKit's,
// tested there.

import Foundation
import Synchronization
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct LogSheetViewModelTests {
    /// The fixture's account and clock, and what the sheet did outside them.
    @MainActor final class Desk {
        let container: AppContainer
        var uploads: [[EntryImageDraft]] = []
        /// What each upload throws, in turn; past the last they go.
        var failures: [any Error] = []
        /// Runs while the photos are on their way.
        var meanwhile: () async -> Void = {}
        var closed = 0

        var store: TrackerStore { container.store }
        var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }

        init(_ variant: String = "default", _ more: String..., now: String = "2026-12-17T12:00") async throws {
            let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", variant, "-now", now] + more))
            container = .preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            await container.start()
            for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            container.sync.set(online: true)
        }

        func sheet(_ opening: LogSheetState.Opening = .init(), clock: (any StoreClock)? = nil) -> LogSheetViewModel {
            LogSheetViewModel(
                opening, store: store, sync: container.sync, toasts: container.toasts, clock: clock ?? container.clock,
                work: .init { drafts, did in
                    #expect(did == self.store.did)
                    self.uploads.append(drafts)
                    await self.meanwhile()
                    if !self.failures.isEmpty { throw self.failures.removeFirst() }
                    return drafts.indices.map { Self.photo("bafy\($0)", alt: drafts[$0].alt) }
                }) { self.closed += 1 }
        }

        func sheet(on name: String, date: String? = nil, rkey: String? = nil, edit: Bool = false) throws -> LogSheetViewModel {
            sheet(.init(tracker: try tracker(name).uri, date: date, rkey: rkey, edit: edit))
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
        func entries(_ name: String) throws -> [EntryRef] { store.entriesByTracker[try tracker(name).uri] ?? [] }

        static func photo(_ cid: String, alt: String?) -> EntryImage {
            var image = EntryImage(raw: ["image": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": "image/jpeg", "size": 3]])
            if let alt, !alt.isEmpty { image.alt = alt }
            return image
        }
    }

    /// A clock whose minute the test moves.
    private final class Hand: StoreClock {
        private let date: Mutex<Date>
        let cal: JSCalendar, locale: Locale

        init(_ clock: any StoreClock) {
            date = Mutex(clock.now())
            (cal, locale) = (clock.cal, clock.locale)
        }

        func now() -> Date { date.withLock { $0 } }
        func pass(minutes: Double) { date.withLock { $0 += minutes * 60 } }
    }

    private static let today = "2026-12-17"
    private func jpeg() -> () async throws -> PreparedJPEG {
        let data = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).jpegData(withCompressionQuality: 0.5) { context in
            UIColor.gray.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
        }
        return { PreparedJPEG(data: data) }
    }

    private func until(_ done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(done())
    }

    // MARK: - A number

    @Test func anAmountIsAddedToTheDay() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Run")
        #expect(sheet.state.plan?.mode == .add && sheet.color == .brick)
        let before = try desk.entries("Run").first { $0.value["date"] == .string(Self.today) }?.value["value"]?.intValue ?? 0
        sheet.state.amount = 3.2
        sheet.state.note = "Along the canal"
        #expect(sheet.save() == nil)
        let entry = try #require(try desk.entries("Run").first { $0.value["date"] == .string(Self.today) })
        #expect(entry.value["value"]?.intValue == before + 32 && entry.value["note"] == "Along the canal")
        #expect(desk.closed == 1)
        #expect(desk.toasts.map(\.message) == ["Logged 3.2 km of Run"] && desk.toasts.last?.kind == .success)
    }

    @Test func aCountSetsTheDayAndAnotherDayIsSaid() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Water", date: "2026-12-15")
        #expect(sheet.state.day == .pick && sheet.state.plan?.mode == .set)
        sheet.state.amount = 7
        #expect(sheet.save() == nil)
        let entry = try #require(try desk.entries("Water").first { $0.value["date"] == "2026-12-15" })
        #expect(entry.value["value"]?.intValue == 7)
        #expect(desk.toasts.last?.message == "Logged 7 glasses of Water, Tuesday 15 December")
    }

    /// Log says and saves the figure being typed: a press on it doesn't take
    /// the focus from the field first. Let go of, the number's own is back.
    @Test func aFigureBeingTypedIsTheOneLogged() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Run")
        let offered = sheet.state.amount, label = sheet.label
        #expect(label == sheet.state.label)
        sheet.typed = 7.4
        #expect(sheet.label == "Log 7.4 km" && sheet.state.amount == offered)
        sheet.typed = nil
        #expect(sheet.label == label)
        sheet.typed = 8.1
        #expect(sheet.canSave && sheet.save() == nil)
        #expect(desk.toasts.last?.message == "Logged 8.1 km of Run")
    }

    /// Log pressed as the day turns, before the sheet's own minute: what was
    /// typed is logged, on the day it was typed for.
    @Test func whatWasTypedAtMidnightIsLogged() async throws {
        let desk = try await Desk(now: "2026-12-17T23:59"), clock = Hand(desk.container.clock)
        let run = try desk.tracker("Run").uri, had = try desk.entries("Run").first { $0.value["date"] == .string(Self.today) }
        let before = had?.value["value"]?.intValue ?? 0
        var sheet = desk.sheet(.init(tracker: run), clock: clock)
        sheet.typed = 3.2
        clock.pass(minutes: 2)
        #expect(sheet.save() == nil && desk.closed == 1)
        #expect(try desk.entries("Run").first { $0.value["date"] == .string(Self.today) }?.value["value"]?.intValue == before + 32)
        #expect(desk.toasts.last?.message == "Logged 3.2 km of Run, Thursday 17 December")

        // The minute, and the app coming back, move a sheet on; not one being
        // typed in.
        sheet = desk.sheet(.init(tracker: run), clock: clock)
        #expect(sheet.state.date == "2026-12-18")
        sheet.typed = 4
        clock.pass(minutes: 24 * 60)
        sheet.refresh()
        #expect(sheet.state.date == "2026-12-18" && sheet.day == .yesterday && sheet.typed == 4)
        sheet.typed = nil
        sheet.day = .today
        clock.pass(minutes: 24 * 60)
        sheet.refresh()
        #expect(sheet.state.date == "2026-12-20" && sheet.day == .today)
    }

    /// The same with nothing typed: Log named the last day's figure, so it
    /// shows the new day's and waits to be pressed again.
    @Test func aPressAtMidnightWithNothingTyped() async throws {
        let desk = try await Desk(now: "2026-12-17T23:59"), clock = Hand(desk.container.clock)
        let sheet = desk.sheet(.init(tracker: try desk.tracker("Water").uri), clock: clock)
        let queued = desk.store.snapshot
        clock.pass(minutes: 2)
        #expect(sheet.save() == nil)
        #expect(desk.store.snapshot == queued && desk.closed == 0 && sheet.state.date == "2026-12-18" && sheet.state.day == .today)
    }

    /// History's Edit: the day's note is in the field, so an emptied one goes.
    @Test func editingADaySavesOverIt() async throws {
        let desk = try await Desk()
        let day = try #require(try desk.entries("Run").first { $0.value["date"] != .string(Self.today) }?.value["date"]?.stringValue)
        #expect(desk.store.logNumber(try desk.tracker("Run"), value: 51, op: .set, date: day, note: "Windy").ok)
        let sheet = try desk.sheet(on: "Run", date: day, edit: true)
        #expect(sheet.state.note == "Windy" && sheet.state.amount == 5.1 && sheet.state.fixedDay != nil)
        sheet.state.amount = 6
        sheet.state.note = ""
        #expect(sheet.save() == nil)
        let entry = try #require(try desk.entries("Run").first { $0.value["date"] == .string(day) })
        #expect(entry.value["value"]?.intValue == 60 && entry.value["note"] == nil)
        #expect(desk.toasts.last?.message.hasPrefix("Saved 6.0 km of Run, ") == true)
    }

    @Test func aRatingAndAYesOrNo() async throws {
        let desk = try await Desk()
        let mood = try desk.sheet(on: "Mood", date: "2026-12-10")
        mood.state.rating = nil
        #expect(!mood.state.canSave && mood.save() == nil && desk.closed == 0)
        mood.state.rating = 4
        #expect(mood.save() == nil)
        #expect(try desk.entries("Mood").first { $0.value["date"] == "2026-12-10" }?.value["value"]?.intValue == 4)
        let meditate = try desk.sheet(on: "Meditate", date: "2026-12-10")
        meditate.state.yes = false
        #expect(meditate.save() == nil)
        #expect(try desk.entries("Meditate").first { $0.value["date"] == "2026-12-10" }?.value["value"]?.intValue == 0)
        #expect(desk.closed == 2 && desk.toasts.last?.message == "Meditate logged as not done, Thursday 10 December")
    }

    // MARK: - A session, a match

    @Test func aSessionIsWrittenAndEdited() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Reading")
        sheet.state.setStart(9 * 60)
        sheet.state.setEnd(9 * 60 + 45)
        sheet.state.tapCategory(sheet.state.session.category)
        sheet.state.note = "Two chapters"
        let known = Set(try desk.entries("Reading").map(\.rkey))
        #expect(sheet.save() == nil)
        #expect(desk.toasts.last?.message == "Logged 45m of Reading")
        let entry = try #require(try desk.entries("Reading").first { !known.contains($0.rkey) })
        #expect(entry.value["value"]?.intValue == 2700 && entry.value["choice"] == nil && entry.value["note"] == "Two chapters")
        #expect(entry.value["startedAt"] == "2026-12-17T09:00:00.000Z")

        // The times it has stay as they are until one is changed.
        let edit = try desk.sheet(on: "Reading", rkey: entry.rkey, edit: true)
        #expect(edit.state.label == "Save 45m")
        edit.state.tapCategory(try #require(edit.state.categories.first))
        edit.state.note = ""
        #expect(edit.save() == nil)
        let saved = try #require(try desk.entries("Reading").first { $0.rkey == entry.rkey })
        #expect(saved.value["startedAt"] == entry.value["startedAt"] && saved.value["value"] == entry.value["value"])
        #expect(saved.value["choice"] == .string(edit.state.categories[0]) && saved.value["note"] == nil)
        #expect(desk.closed == 2 && desk.toasts.last?.message == "Saved the session")
    }

    @Test func aPastMatchIsLogged() async throws {
        let desk = try await Desk("depth")
        let sheet = try desk.sheet(on: "Game night")
        let asks = sheet.state.matchAsks
        #expect(asks.opponent && asks.scores)
        sheet.state.match.opponent = "Sam"
        sheet.state.match.mine = "31"
        sheet.state.match.theirs = "28"
        let known = Set(try desk.entries("Game night").map(\.rkey))
        #expect(sheet.save() == nil)
        let entry = try #require(try desk.entries("Game night").first { !known.contains($0.rkey) })
        #expect(entry.value["rounds"]?.arrayValue?.count == 1 && entry.value["endedAt"] != nil)
        #expect(desk.closed == 1 && desk.toasts.last?.message == "Logged a match of Game night")
    }

    // MARK: - A form

    @Test func aRowNeedsWhatItsColumnsRequire() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Strength")
        #expect(!sheet.state.canSave)
        let known = Set(try desk.entries("Strength").map(\.rkey))
        let required = try #require(sheet.state.columns.first { $0.raw["required"] == true }).raw["key"]?.stringValue ?? ""
        let other = try #require(sheet.state.columns.last).raw["key"]?.stringValue ?? ""
        sheet.state.draft[other] = .text("80")
        #expect(sheet.save() == nil)
        #expect(sheet.state.missingWords.hasPrefix("Fill in ") && desk.closed == 0)
        sheet.state.draft[required] = .text("Squat")
        #expect(sheet.save() == nil)
        let row = try #require(try desk.entries("Strength").first { !known.contains($0.rkey) })
        #expect(row.value["fields"]?.arrayValue?.count == 2 && row.value["value"] == nil)
        #expect(desk.closed == 1 && desk.toasts.last?.message == "Logged Strength")
    }

    /// A moving time that doesn't read keeps Log live, and pressing it goes to
    /// the field that says why.
    @Test func aRunsMovingTimeIsReadFirst() async throws {
        let desk = try await Desk("workouts")
        let sheet = try desk.sheet(on: "Running")
        sheet.state.draft["distance"] = .text("10.2")
        sheet.state.draft["moving"] = .text("fifty")
        #expect(sheet.state.canSave && sheet.state.movingError.isEmpty)
        #expect(sheet.save() == .movingTime)
        #expect(sheet.state.movingError == "Moving time needs h:mm:ss, mm:ss or minutes." && desk.closed == 0)
        sheet.state.draft["moving"] = .text("52:10")
        let known = Set(try desk.entries("Running").map(\.rkey))
        #expect(sheet.save() == nil)
        let row = try #require(try desk.entries("Running").first { !known.contains($0.rkey) })
        let cells = (row.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(cells.first { $0["key"] == "distance" }?["value"]?.intValue == 10_200_000)
        #expect(cells.first { $0["key"] == "moving" }?["value"]?.intValue == 3130)
        #expect(desk.toasts.last?.message == "Logged a run")
    }

    /// Where private spaces don't work a private column can't be typed, and a
    /// row logs nothing of it.
    @Test func aPrivateColumnIsLockedWhereItCantBeKept() async throws {
        let desk = try await Desk("private-fields", "-spaces", "off")
        let sheet = try desk.sheet(on: "Ride")
        let locked = try #require(sheet.state.columns.first { sheet.state.locks[$0.raw["key"]?.stringValue ?? ""] != nil })
        #expect(locked.raw["label"] == "Heart rate")
        sheet.state.draft["distance"] = .text("20")
        #expect(sheet.save() == nil)
        #expect(desk.closed == 1 && desk.toasts.last?.message == "Logged Ride")
    }

    // MARK: - A journal and its photos

    @Test func aJournalNeedsWords() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Garden log")
        #expect(sheet.state.canSave && sheet.save() == .words)
        #expect(sheet.state.wordsError == "Write something to save." && desk.closed == 0)
        sheet.state.text = "First frost."
        #expect(sheet.save() == nil)
        #expect(sheet.saving == nil && desk.uploads.isEmpty)
        #expect(desk.closed == 1 && desk.toasts.last?.message == "Added to Garden log")
    }

    @Test func photosGoUpBeforeTheEntry() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Garden log")
        sheet.state.text = "First frost."
        sheet.add([jpeg(), jpeg()])
        let drafts = sheet.state.photos.drafts
        #expect(drafts.count == 2)
        try await until { drafts.allSatisfy { sheet.thumbnail($0.id) != nil } }
        // Small enough to hold: 192 on its short side.
        let small = try #require(sheet.thumbnail(drafts[0].id))
        #expect(small.size.height * small.scale == 192 && small.size.width * small.scale == 288)
        sheet.state.photos.describe(drafts[1].id, "Frost on the beans")
        let known = Set(try desk.entries("Garden log").map(\.rkey))
        desk.meanwhile = {
            #expect(sheet.state.busy && !sheet.state.canSave)
            #expect(sheet.save() == nil)
        }
        #expect(sheet.save() == nil)
        await sheet.saving?.value
        #expect(desk.uploads.count == 1 && desk.uploads.first?.map(\.alt) == ["", "Frost on the beans"])
        let entry = try #require(try desk.entries("Garden log").first { !known.contains($0.rkey) })
        #expect(entry.value["images"]?.arrayValue?.count == 2)
        #expect(desk.closed == 1 && desk.toasts.map(\.message) == ["Added to Garden log"])
    }

    /// The words and the photos stay when the photos don't go, and can be sent
    /// again.
    @Test func photosThatDontGoKeepTheSheet() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Garden log")
        sheet.state.text = "First frost."
        sheet.add([jpeg()])
        desk.container.sync.set(online: false)
        #expect(sheet.save() == nil)
        await sheet.saving?.value
        #expect(sheet.state.error == "Images need a connection. Remove them or reconnect." && !sheet.state.busy)
        desk.container.sync.set(online: true)
        // One the host won't take comes with no words of its own.
        desk.failures = [
            XRPCError(status: nil, code: nil, message: "Upload failed."), URLError(.networkConnectionLost),
            XRPCError(status: 401, code: "SESSION_EXPIRED", message: ""),
        ]
        for words in ["Upload failed.", "That did not save. Try again.", "That did not save. Try again."] {
            #expect(sheet.save() == nil)
            await sheet.saving?.value
            #expect(sheet.state.error == words && sheet.state.photos.drafts.count == 1)
        }
        #expect(desk.closed == 0 && desk.toasts.isEmpty)
        #expect(sheet.save() == nil)
        await sheet.saving?.value
        #expect(desk.closed == 1 && desk.uploads.count == 4)
    }

    /// Closed while its photos are on their way, it goes on and says how it went.
    @Test func aSheetClosedMidwayStillSaves() async throws {
        let desk = try await Desk()
        for fails in [false, true] {
            let sheet = try desk.sheet(on: "Garden log")
            sheet.state.text = "First frost."
            sheet.add([jpeg()])
            desk.meanwhile = { sheet.gone() }
            desk.failures = fails ? [URLError(.networkConnectionLost)] : []
            let count = try desk.entries("Garden log").count
            #expect(sheet.save() == nil)
            await sheet.saving?.value
            #expect(try desk.entries("Garden log").count == count + (fails ? 0 : 1))
            #expect(desk.toasts.last?.message == (fails ? "That did not save. Try again." : "Added to Garden log"))
            #expect(desk.toasts.last?.kind == (fails ? .error : .success) && desk.closed == 0)
        }
    }

    @Test func fourPhotosAreTheMost() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Garden log")
        #expect(sheet.photoRoom == 4 && sheet.canAddPhotos)
        sheet.add((0..<5).map { _ in jpeg() })
        #expect(sheet.state.photos.drafts.count == 4 && !sheet.canAddPhotos && sheet.photoRoom == 0)
        #expect(desk.toasts.map(\.message) == ["Up to 4 images an entry."])
        let ids = sheet.state.photos.drafts.map(\.id)
        // The one now in its place, then the one before, then Add photos.
        #expect(sheet.removePhoto(ids[1]) == .remove(ids[2]))
        #expect(sheet.removePhoto(ids[3]) == .remove(ids[2]))
        #expect(sheet.removePhoto(ids[2]) == .remove(ids[0]))
        #expect(sheet.removePhoto(ids[0]) == .add)
        #expect(sheet.state.photos.drafts.isEmpty)
        sheet.add([jpeg()])
        desk.container.sync.set(online: false)
        #expect(sheet.removePhoto(sheet.state.photos.drafts[0].id) == nil)
    }

    @Test func aPictureThatCantBeReadIsTakenOff() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Strength")
        sheet.add([{ throw ImagePrep.Failure.tooLarge }, jpeg()])
        try await until { sheet.state.photos.drafts.count == 1 }
        #expect(desk.toasts.map(\.message) == ["That image is too large even after resizing."])
        #expect(desk.toasts.last?.kind == .error)
    }

    /// An entry's own photos are kept or taken off without a connection.
    @Test func anEntrysPhotosAreKeptOrGo() async throws {
        let desk = try await Desk("journal")
        let entry = try #require(try desk.entries("Garden log").first { ($0.value["images"]?.arrayValue?.count ?? 0) > 1 })
        let had = entry.value["images"]?.arrayValue ?? []
        let sheet = try desk.sheet(on: "Garden log", rkey: entry.rkey, edit: true)
        desk.container.sync.set(online: false)
        sheet.state.photos.removeKept(0)
        #expect(sheet.save() == nil)
        #expect(sheet.saving == nil && desk.uploads.isEmpty)
        let saved = try #require(try desk.entries("Garden log").first { $0.rkey == entry.rkey })
        #expect(saved.value["images"]?.arrayValue == Array(had.dropFirst()))
        #expect(desk.toasts.last?.message == "Saved the entry")
    }

    // MARK: - What it can't log

    @Test func aTrackerPickedIsTheOneLogged() async throws {
        let desk = try await Desk()
        let sheet = desk.sheet()
        #expect(sheet.state.face == .picker)
        #expect(!sheet.state.picker.trackers.contains { $0.substrate == .project })
        sheet.state.pick(try desk.tracker("Meditate").uri)
        #expect(sheet.state.face == .input && sheet.state.title == "Log Meditate" && sheet.color == .moss)
    }

    @Test func anArchivedOneIsUnarchivedFirst() async throws {
        let desk = try await Desk()
        desk.store.toggleArchive(try desk.tracker("Run"))
        let sheet = try desk.sheet(on: "Run")
        #expect(sheet.state.face == .refused && sheet.state.refusal == "Run is archived. Unarchive it to log again.")
        sheet.unarchive()
        #expect(sheet.state.face == .input && sheet.state.canSave && desk.closed == 0)
    }

    /// Archived on another device while the sheet is up: nothing is written.
    @Test func whatTheStoreSaysNowDecides() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Run")
        desk.store.toggleArchive(try desk.tracker("Run"))
        let count = try desk.entries("Run").count
        #expect(sheet.save() == nil)
        #expect(try desk.entries("Run").count == count && desk.closed == 0 && sheet.state.face == .refused)
    }

    /// It follows the store while it is up.
    @Test func itKeepsUp() async throws {
        let desk = try await Desk()
        let sheet = try desk.sheet(on: "Run")
        let watching = Task { await sheet.keepUp() }
        defer { watching.cancel() }
        try await until { sheet.state.face == .input }
        desk.store.toggleArchive(try desk.tracker("Run"))
        try await until { sheet.state.face == .refused }
    }
}
