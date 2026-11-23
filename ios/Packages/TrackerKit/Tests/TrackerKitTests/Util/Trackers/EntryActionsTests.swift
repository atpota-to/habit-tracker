import Foundation
import Testing
import TrackerKit

/// `EntryActions` against utils/entryActions.js: 05 §5.17's vectors, which
/// are check-tracker-models' "entry actions" over F-models and
/// check-journalboard's "deleting: photos have no Undo", then every row of
/// `js-leaves-entries.json`.
@MainActor
@Suite struct EntryActionsTests {
    static let enUS = JSCoreFixture.enUS

    /// The store calls, recorded: each `[name, what it was handed after the
    /// tracker]`, the way the fixture writes a call.
    @MainActor final class Recorder: EntryDeleteActions {
        var calls: [[String?]] = []
        var trackers: [TrackerRef] = []
        var entries: [EntryRef] = []
        private var waiting: [CheckedContinuation<Void, Never>] = []

        private func note(_ name: String, _ tracker: TrackerRef, _ told: String?, entry: EntryRef? = nil) {
            calls.append([name, told])
            trackers.append(tracker)
            if let entry { entries.append(entry) }
        }

        func clearDay(_ t: TrackerRef, date: String?) async { note("clearDay", t, date) }
        func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) async { note("deleteTimeEntry", t, "entry \(e.rkey)", entry: e) }
        func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) async { note("deleteListEntry", t, "entry \(e.rkey)", entry: e) }
        func deleteRow(_ t: TrackerRef, _ e: EntryRef) async { note("deleteRow", t, "entry \(e.rkey)", entry: e) }
        func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) async { note("deleteGameSession", t, "entry \(e.rkey)", entry: e) }
        func toggleMilestone(_ t: TrackerRef, _ id: String) async { note("toggleMilestone", t, id) }

        func restoreEntry(_ t: TrackerRef, _ e: EntryRef) async {
            note("restoreEntry", t, "entry \(e.rkey)", entry: e)
            for continuation in waiting { continuation.resume() }
            waiting = []
        }

        /// Presses an Undo and waits for the store call it starts.
        func press(_ action: ToastAction) async {
            let before = calls.count
            action.perform()
            if calls.count == before {
                await withCheckedContinuation { waiting.append($0) }
            }
        }
    }

    /// The toasts `deleteEntry` asked for.
    @MainActor final class Toasts {
        var said: [(text: String, kind: ToastKind, ttl: Duration?, action: ToastAction?)] = []
        func push(_ text: String, _ kind: ToastKind, _ ttl: Duration?, _ action: ToastAction?) {
            said.append((text, kind, ttl, action))
        }
    }

    /// What a confirm was told, and how often it was asked.
    @MainActor final class Asked {
        var photos: Int?
        var times = 0
        func answer(_ yes: Bool) -> @MainActor (Int) async -> Bool {
            { photos in
                self.photos = photos
                self.times += 1
                return yes
            }
        }
    }

    static func item(date: String?) -> HistoryItem {
        HistoryItem(id: "", entry: EntryRef(uri: "", rkey: "", collection: TrackerCollection.entry.nsid, value: [:]), date: date ?? "", day: "")
    }

    // MARK: 05 §5.17 (check-tracker-models, F-models)

    @Test func whereAnEntryIsEdited() throws {
        let m = try JSLeavesFixture.Models.load()
        let (run, reading, darts, garden) = (try m.tracker("run"), try m.tracker("reading"), try m.tracker("darts"), try m.tracker("garden"))
        let (strength, kitchen) = (try m.tracker("strength"), try m.tracker("kitchen"))

        // A number entry edits its day, or the day of its line.
        #expect(EntryActions.editTarget(for: run, entry: try m.entry(run, 2)) == EditTarget(kind: .history, uri: run.uri, date: m.day(-4)))
        #expect(EntryActions.editTarget(for: run, item: Self.item(date: m.day(-1))) == EditTarget(kind: .history, uri: run.uri, date: m.day(-1)))
        #expect(EntryActions.editTarget(for: reading, entry: try m.entry(reading))
            == EditTarget(kind: .timeEntry, uri: reading.uri, rkey: try m.entry(reading).rkey))
        #expect(EntryActions.editTarget(for: darts, entry: try m.entry(darts)) == EditTarget(kind: .scorecard, uri: darts.uri, rkey: try m.entry(darts).rkey))
        #expect(EntryActions.editTarget(for: garden, entry: try m.entry(garden))
            == EditTarget(kind: .logComposer, uri: garden.uri, rkey: try m.entry(garden).rkey))
        #expect(EntryActions.editTarget(for: strength, entry: try m.entry(strength))
            == EditTarget(kind: .formComposer, uri: strength.uri, rkey: try m.entry(strength).rkey))
        // No rkey: read it up close.
        let bare = try #require(JSLeavesFixture.entry(["value": [:]]))
        #expect(EntryActions.editTarget(for: garden, entry: bare) == EditTarget(kind: .entry, uri: garden.uri, entry: bare))
        // A step opens its project; nothing to edit opens the tracker.
        #expect(EntryActions.editTarget(for: kitchen, milestoneId: "m1") == EditTarget(kind: .tracker, uri: kitchen.uri))
        #expect(EntryActions.editTarget(for: garden) == EditTarget(kind: .tracker, uri: garden.uri))
    }

    @Test func theStoreActionThatDeletes() throws {
        let m = try JSLeavesFixture.Models.load()
        let wanted: [(String, DeleteAction?)] = [
            ("run", .clearDay), ("reading", .deleteTimeEntry), ("garden", .deleteListEntry), ("strength", .deleteRow), ("darts", .deleteGameSession), ("kitchen", nil),
        ]
        for (rkey, action) in wanted {
            #expect(EntryActions.deleteAction(for: try m.tracker(rkey)) == action, "deleteActionFor(\(rkey))")
        }
        #expect(DeleteAction.allCases.map(\.rawValue) == ["clearDay", "deleteTimeEntry", "deleteListEntry", "deleteRow", "deleteGameSession"])
        #expect(EditTargetKind.allCases.map(\.rawValue) == ["history", "timeEntry", "scorecard", "logComposer", "formComposer", "entry", "tracker"])
    }

    @Test func deletingWithUndo() async throws {
        let m = try JSLeavesFixture.Models.load()
        let (run, reading, garden, kitchen) = (try m.tracker("run"), try m.tracker("reading"), try m.tracker("garden"), try m.tracker("kitchen"))
        let store = Recorder()
        let toasts = Toasts()

        // A number day is deleted by date, with Undo.
        let day = try m.entry(run, 2)
        #expect(await EntryActions.deleteEntry(run, day, actions: store, toast: toasts.push))
        #expect(store.calls == [["clearDay", m.day(-4)]])
        #expect(store.trackers == [run])
        #expect(toasts.said.count == 1)
        #expect(toasts.said[0].text == "Entry deleted")
        #expect(toasts.said[0].kind == .info)
        #expect(toasts.said[0].ttl == .milliseconds(6000))
        #expect(toasts.said[0].action?.label == "Undo")
        // Undo puts the exact record back.
        await store.press(try #require(toasts.said[0].action))
        #expect(store.calls.last == ["restoreEntry", "entry \(day.rkey)"])
        #expect(store.entries.last == day)
        #expect(store.trackers.last == run)

        // A session is deleted by record.
        let session = try m.entry(reading)
        #expect(await EntryActions.deleteEntry(reading, session, actions: store, toast: toasts.push))
        #expect(store.calls.last == ["deleteTimeEntry", "entry \(session.rkey)"])
        #expect(store.entries.last == session)

        // A step is un-ticked, without an Undo toast.
        #expect(await EntryActions.deleteEntry(kitchen, nil, actions: store, toast: toasts.push, milestoneId: "m2"))
        #expect(store.calls.last == ["toggleMilestone", "m2"])
        #expect(toasts.said.count == 2)

        // Nothing to delete.
        let calls = store.calls.count
        #expect(await EntryActions.deleteEntry(garden, nil, actions: store, toast: toasts.push) == false)
        #expect(await EntryActions.deleteEntry(kitchen, try m.entry(garden), actions: store, toast: toasts.push) == false)
        #expect(await EntryActions.deleteEntry(nil, day, actions: store, toast: toasts.push) == false)
        #expect(store.calls.count == calls)
        #expect(toasts.said.count == 2)
    }

    @Test func theLiveRecordBehindALine() throws {
        let m = try JSLeavesFixture.Models.load()
        let (run, garden) = (try m.tracker("run"), try m.tracker("garden"))
        #expect(EntryActions.liveEntry(for: run, m.entries(run), date: m.day(-2)) == (try m.entry(run, 3)))
        #expect(EntryActions.liveEntry(for: garden, m.entries(garden), rkey: try m.entry(garden, 1).rkey) == (try m.entry(garden, 1)))
        #expect(EntryActions.liveEntry(for: garden, m.entries(garden), rkey: "gone") == nil)
    }

    @Test func aFigureReadUpClose() throws {
        let m = try JSLeavesFixture.Models.load()
        let (run, reading, garden, kitchen, floss) = (try m.tracker("run"), try m.tracker("reading"), try m.tracker("garden"), try m.tracker("kitchen"), try m.tracker("floss"))
        #expect(EntryActions.reading(of: reading, try m.entry(reading), locale: Self.enUS) == "35m")
        #expect(EntryActions.reading(of: garden, try m.entry(garden), locale: Self.enUS) == "")
        #expect(EntryActions.reading(of: kitchen, nil, milestone: true, locale: Self.enUS) == "Done")
        #expect(EntryActions.reading(of: floss, try m.entry(floss), locale: Self.enUS) == "Done")
        #expect(EntryActions.reading(of: floss, try m.entry(floss, 1), locale: Self.enUS) == "Not done")
        #expect(EntryActions.reading(of: run, try m.entry(run, 2), locale: Self.enUS) == "8 km")
    }

    // MARK: 05 §5.17 (check-journalboard: photos have no Undo)

    @Test func photosHaveNoUndoAndACallerMustAskFirst() async throws {
        let blob = { (cid: String) -> JSONValue in ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": "image/jpeg", "size": 1234] }
        let garden = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.list/g", rkey: "g", collection: TrackerCollection.list.nsid,
                                value: ["name": "Garden log", "inputMethod": "composer"])
        let rows = TrackerRef(uri: "at://did:plc:test/to.atpota.tracker.dataset/r", rkey: "r", collection: TrackerCollection.dataset.nsid,
                              value: ["name": "Strength", "fields": []])
        let withPhotos = try #require(JSLeavesFixture.entry(["rkey": "p", "value": ["note": "Bean rows", "images": [["image": blob("c1"), "alt": "Rows"], ["image": blob("c2")]]]]))
        let plainNote = try #require(JSLeavesFixture.entry(["rkey": "q", "value": ["note": "Watered"]]))

        #expect(EntryActions.photoCount(withPhotos) == 2)
        #expect(EntryActions.photoCount(plainNote) == 0)
        #expect(EntryActions.photoCount(JSLeavesFixture.entry(["value": ["images": [["alt": "no blob"]]]])) == 0)
        #expect(EntryActions.photoCount(nil) == 0)
        #expect(EntryActions.deletedWords(photos: 0) == "Entry deleted")
        #expect(EntryActions.deletedWords(photos: 1) == "Entry and its photo deleted")
        #expect(EntryActions.deletedWords(photos: 2) == "Entry and its 2 photos deleted")
        #expect(EntryActions.deletedWords() == "Entry deleted")

        let store = Recorder()
        let toasts = Toasts()
        // Photos cannot come back: with no confirm to ask, the delete is refused and nothing is said.
        #expect(await EntryActions.deleteEntry(garden, withPhotos, actions: store, toast: toasts.push) == false)
        #expect(store.calls.isEmpty)
        #expect(toasts.said.isEmpty)

        // A caller that asks: declined deletes nothing, and the confirm is told how many photos.
        let declined = Asked()
        #expect(await EntryActions.deleteEntry(garden, withPhotos, actions: store, toast: toasts.push, confirm: declined.answer(false)) == false)
        #expect(declined.photos == 2)
        #expect(store.calls.isEmpty)

        // Accepted: deleted, the words alone, still no Undo. A dataset row too.
        let row = EntryRef(uri: withPhotos.uri, rkey: "r1", collection: withPhotos.collection, value: withPhotos.value)
        #expect(await EntryActions.deleteEntry(rows, row, actions: store, toast: toasts.push, confirm: { _ in true }))
        #expect(store.calls.last == ["deleteRow", "entry r1"])
        #expect(toasts.said.last?.text == "Entry and its 2 photos deleted")
        #expect(toasts.said.last?.kind == .info)
        // The JS hands this toast no time and `pushToast` gives it its own 3500 ms. The port hands that time
        // on: to `ToastCenter.push` (00 §3.12) a nil time is a toast that stays, and this one goes.
        #expect(toasts.said.last?.ttl == .milliseconds(3500))
        #expect(toasts.said.last?.ttl == EntryActions.plainTTL)
        #expect(toasts.said.last?.action == nil)

        // No photos: no question, and Undo as before.
        let bothered = Asked()
        let before = toasts.said.count
        #expect(await EntryActions.deleteEntry(garden, plainNote, actions: store, toast: toasts.push, confirm: bothered.answer(true)))
        #expect(bothered.times == 0)
        #expect(toasts.said.count == before + 1)
        #expect(toasts.said.last?.action?.label == "Undo")
        await store.press(try #require(toasts.said.last?.action))
        #expect(store.calls.last == ["restoreEntry", "entry q"])
        #expect(EntryActions.undoTTL == .milliseconds(6000))
    }

    // MARK: The fixture, row by row

    @Test func everyEditTarget() throws {
        let fixture: JSEntriesFixture = try JSLeavesFixture.load("js-leaves-entries")
        var mismatches = Mismatches()
        for (index, row) in fixture.edits.enumerated() {
            let tracker = try fixture.tracker(row.t)
            let entry = JSLeavesFixture.entry(row.entry)
            let item = row.item.map { Self.item(date: $0.date) }
            let got = EntryActions.editTarget(for: tracker, entry: entry, milestoneId: row.milestoneId, item: item)
            let what = "editTargetFor row \(index) (\(row.t), \(row.entry.map { "\($0)" } ?? "nil"), milestone \(row.milestoneId ?? "nil"), item \(row.item.map { $0.date ?? "{}" } ?? "nil"))"
            mismatches.check(got.kind.rawValue, row.kind, "\(what): kind")
            mismatches.check(got.uri, tracker.uri, "\(what): uri")
            mismatches.checkText(got.date, row.date, "\(what): date")
            mismatches.checkText(got.rkey, row.rkey, "\(what): rkey")
            // Only "read it up close" carries the entry and the line.
            mismatches.check(got.entry, got.kind == .entry ? entry : nil, "\(what): entry")
            mismatches.check(got.item, got.kind == .entry ? item : nil, "\(what): item")
        }
        for row in fixture.actions {
            mismatches.check(EntryActions.deleteAction(for: try fixture.tracker(row.t))?.rawValue, row.r, "deleteActionFor(\(row.t))")
        }
        for row in fixture.photos {
            mismatches.check(EntryActions.photoCount(JSLeavesFixture.entry(row.entry)), row.r, "photoCount(\(row.entry.map { "\($0)" } ?? "nil"))")
        }
        for row in fixture.words {
            mismatches.checkText(EntryActions.deletedWords(photos: row.n), row.r, "deletedWords(\(row.n))")
        }
        mismatches.report("editTargetFor, deleteActionFor, photoCount, deletedWords")
    }

    @Test func everyLiveEntryAndReading() throws {
        let fixture: JSEntriesFixture = try JSLeavesFixture.load("js-leaves-entries")
        let entries = fixture.liveEntries.compactMap { JSLeavesFixture.entry($0) }
        try #require(entries.count == fixture.liveEntries.count)
        var mismatches = Mismatches()
        for (index, row) in fixture.live.enumerated() {
            let found = EntryActions.liveEntry(for: try fixture.tracker(row.t), entries, rkey: row.rkey, date: row.date)
            mismatches.check(found.flatMap { entries.firstIndex(of: $0) } ?? -1, row.r, "liveEntryFor row \(index) (\(row.t), rkey \(row.rkey ?? "nil"), date \(row.date ?? "nil"))")
        }
        for (index, row) in fixture.readings.enumerated() {
            let got = EntryActions.reading(of: try fixture.tracker(row.t), JSLeavesFixture.entry(row.entry), milestone: row.milestone ?? false, locale: Self.enUS)
            mismatches.checkText(got, row.r, "readingOf row \(index) (\(row.t), \(row.entry.map { "\($0)" } ?? "nil"))")
        }
        mismatches.report("liveEntryFor, readingOf")
    }

    @Test func everyDelete() async throws {
        let fixture: JSEntriesFixture = try JSLeavesFixture.load("js-leaves-entries")
        var mismatches = Mismatches()
        for (index, row) in fixture.deletes.enumerated() {
            let tracker = try row.t.map { try fixture.tracker($0) }
            let entry = JSLeavesFixture.entry(row.entry)
            let store = Recorder()
            let toasts = Toasts()
            let asked = Asked()
            let confirm = row.confirm.map { asked.answer($0 == "yes") }
            let got = await EntryActions.deleteEntry(tracker, entry, actions: store, toast: row.toast == true ? toasts.push : nil,
                                                     milestoneId: row.milestoneId, confirm: confirm)
            // Press each Undo, as the fixture did.
            for toast in toasts.said { if let action = toast.action { await store.press(action) } }

            let what = "deleteEntry row \(index) (\(row.t ?? "no tracker"), \(row.entry.map { "\($0)" } ?? "nil"), confirm \(row.confirm ?? "none"))"
            mismatches.check(got, row.r, "\(what): result")
            mismatches.check(store.calls, row.calls, "\(what): calls")
            mismatches.check(asked.photos, row.asked, "\(what): asked")
            // The time handed on is the JS's `ttl`, and where the JS handed none, the time the web's toast store
            // then keeps the toast up (`stays`). No toast is handed nil, which would be one that stays.
            let said = toasts.said.map { toast in
                JSEntriesFixture.Delete.Said(text: toast.text, kind: toast.kind.rawValue, ttl: toast.ttl.map { Int($0 / .milliseconds(1)) },
                                             undo: toast.action?.label)
            }
            let wanted = row.toasts.map { JSEntriesFixture.Delete.Said(text: $0.text, kind: $0.kind, ttl: $0.ttl ?? $0.stays, undo: $0.undo) }
            mismatches.check(said, wanted, "\(what): toasts")
            // The web's own life for the toast: its default with no `ttl`, and no less than an action needs.
            for toast in row.toasts {
                mismatches.check(toast.stays >= (toast.ttl ?? toast.stays), true, "\(what): the web keeps the toast up at least as long as it was asked to")
                if toast.ttl == nil { mismatches.check(toast.stays, Int(EntryActions.plainTTL / .milliseconds(1)), "\(what): plainTTL is pushToast's default") }
                if toast.undo != nil { mismatches.check(toast.ttl, Int(EntryActions.undoTTL / .milliseconds(1)), "\(what): undoTTL") }
            }
            // Every call is about the tracker and the entry it was handed.
            mismatches.check(store.trackers.allSatisfy { $0 == tracker }, true, "\(what): the tracker")
            mismatches.check(store.entries.allSatisfy { $0 == entry }, true, "\(what): the entry")
        }
        mismatches.report("deleteEntry")
        // Both kinds of toast are among the rows: one with Undo, one with the words alone.
        let all = fixture.deletes.flatMap(\.toasts)
        #expect(all.contains { $0.undo != nil && $0.ttl != nil })
        #expect(all.contains { $0.undo == nil && $0.ttl == nil })
    }
}
