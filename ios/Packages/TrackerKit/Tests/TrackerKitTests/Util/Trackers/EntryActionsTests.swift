// docs/ios/port/05-utils-trackers.md §5.17 and §2.19 (`utils/entryActions.js`):
// where an entry is edited, which store call deletes it, a delete's words and
// Undo, and an entry's figure read up close.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct EntryActionsTests {
    let fx = ModelsFixture.shared

    func t(_ rkey: String) -> TrackerRef { fx.tracker(rkey) }
    func e(_ rkey: String, _ i: Int = 0) -> EntryRef { fx.entries(rkey)[i] }

    /// The store's calls, written down.
    final class Actions: EntryDeleteActions {
        var calls: [String] = []
        var given: [EntryRef] = []
        private func note(_ name: String, _ t: TrackerRef, _ e: EntryRef) {
            calls.append("\(name) \(t.rkey) \(e.rkey)")
            given.append(e)
        }
        /// What a cleared day says it took besides the entry asked about.
        var alsoCleared: [EntryRef] = []
        func clearDay(_ t: TrackerRef, date: String?) async -> [EntryRef] {
            calls.append("clearDay \(t.rkey) \(date ?? "nil")")
            return alsoCleared
        }
        func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) async { note("deleteTimeEntry", t, e) }
        func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) async { note("deleteListEntry", t, e) }
        func deleteRow(_ t: TrackerRef, _ e: EntryRef) async { note("deleteRow", t, e) }
        func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) async { note("deleteGameSession", t, e) }
        func toggleMilestone(_ t: TrackerRef, _ id: String) async { calls.append("toggleMilestone \(t.rkey) \(id)") }
        func restoreEntry(_ t: TrackerRef, _ e: EntryRef) async { note("restoreEntry", t, e) }
    }

    /// The toasts shown.
    @MainActor final class Toasts {
        var shown: [(message: String, kind: ToastKind, duration: Duration?, action: ToastAction?)] = []
        var show: DeleteToast { { self.shown.append(($0, $1, $2, $3)) } }
    }

    // MARK: Where an edit happens

    @Test func eachSubstrateEditsInItsOwnPlace() {
        #expect(EntryActions.editTarget(for: t("run"), entry: e("run", 2))
            == EditTarget(kind: .history, uri: t("run").uri, date: fx.day(4)))
        let item = HistoryItem(id: "x", entry: e("run"), date: fx.day(1), day: "", time: "", at: "", reading: "", title: "",
                               text: "", flag: .none, images: [])
        #expect(EntryActions.editTarget(for: t("run"), item: item)
            == EditTarget(kind: .history, uri: t("run").uri, date: fx.day(1)))
        #expect(EntryActions.editTarget(for: t("reading"), entry: e("reading"))
            == EditTarget(kind: .timeEntry, uri: t("reading").uri, rkey: e("reading").rkey))
        for (rkey, kind) in [("darts", EditTargetKind.scorecard), ("garden", .logComposer), ("strength", .formComposer)] {
            #expect(EntryActions.editTarget(for: t(rkey), entry: e(rkey))
                == EditTarget(kind: kind, uri: t(rkey).uri, rkey: e(rkey).rkey))
        }
    }

    @Test func nothingToEditOpensTheTracker() {
        // An entry with no rkey is read, not edited.
        var bare = e("garden")
        bare.rkey = ""
        #expect(EntryActions.editTarget(for: t("garden"), entry: bare).kind == .entry)
        #expect(EntryActions.editTarget(for: t("kitchen"), milestoneId: "m1") == EditTarget(kind: .tracker, uri: t("kitchen").uri))
        #expect(EntryActions.editTarget(for: t("garden")) == EditTarget(kind: .tracker, uri: t("garden").uri))
    }

    // MARK: Deleting

    @Test func whichCallDeletesIt() {
        let calls = ["run": DeleteAction.clearDay, "reading": .deleteTimeEntry, "garden": .deleteListEntry,
                     "strength": .deleteRow, "darts": .deleteGameSession]
        for (rkey, call) in calls { #expect(EntryActions.deleteAction(for: t(rkey)) == call) }
        #expect(EntryActions.deleteAction(for: t("kitchen")) == nil)
    }

    @Test func aDeleteOffersUndo() async throws {
        let actions = Actions(), toasts = Toasts()
        let run = t("run"), entry = e("run", 2)
        #expect(await EntryActions.deleteEntry(run, entry, actions: actions, toast: toasts.show))
        #expect(actions.calls == ["clearDay run \(fx.day(4))"])
        let toast = try #require(toasts.shown.first)
        #expect(toast.message == "Entry deleted")
        #expect(toast.kind == .info)
        #expect(toast.duration == .milliseconds(6000))
        #expect(toast.action?.label == "Undo")
        // Undo puts the very same record back.
        toast.action?.perform()
        for _ in 0..<200 where actions.calls.count < 2 { await Task.yield() }
        #expect(actions.calls.last == "restoreEntry run \(entry.rkey)")
        #expect(actions.given == [entry])

        #expect(await EntryActions.deleteEntry(t("reading"), e("reading"), actions: actions, toast: toasts.show))
        #expect(actions.calls.last == "deleteTimeEntry reading \(e("reading").rkey)")
    }

    /// A number's day another app had written too: all of it goes, and Undo
    /// puts all of it back (D-59).
    @Test func aDayTwoAppsWrote() async throws {
        let actions = Actions(), toasts = Toasts()
        let run = t("run"), entry = e("run", 2)
        var theirs = entry
        theirs.rkey = "3kother"
        actions.alsoCleared = [theirs, entry]
        #expect(await EntryActions.deleteEntry(run, entry, actions: actions, toast: toasts.show))
        let toast = try #require(toasts.shown.first)
        #expect(toast.message == "2 entries deleted")
        toast.action?.perform()
        for _ in 0..<200 where actions.given.count < 2 { await Task.yield() }
        #expect(actions.given == [entry, theirs])
    }

    @Test func aStepIsUnticked() async {
        let actions = Actions(), toasts = Toasts()
        #expect(await EntryActions.deleteEntry(t("kitchen"), nil, actions: actions, toast: toasts.show, milestoneId: "m2"))
        #expect(actions.calls == ["toggleMilestone kitchen m2"])
        #expect(await !EntryActions.deleteEntry(t("garden"), nil, actions: actions, toast: toasts.show))
        #expect(await !EntryActions.deleteEntry(t("kitchen"), e("garden"), actions: actions, toast: toasts.show))
        #expect(await !EntryActions.deleteEntry(nil, e("garden"), actions: actions, toast: toasts.show))
        #expect(actions.calls.count == 1)
        #expect(toasts.shown.isEmpty)
    }

    // MARK: Photos

    func withPhotos(_ rkey: String, _ images: JSONValue) -> EntryRef {
        var entry = e(rkey)
        entry.value["images"] = images
        return entry
    }
    static let photo: JSONValue = ["alt": "", "image": ["$type": "blob", "ref": ["$link": "bafy"], "mimeType": "image/jpeg", "size": 1]]

    @Test func photosAreCountedByTheirBlobs() {
        #expect(EntryActions.photoCount(withPhotos("garden", [Self.photo, Self.photo])) == 2)
        #expect(EntryActions.photoCount(e("garden")) == 0)
        #expect(EntryActions.photoCount(withPhotos("garden", [["alt": "no blob"]])) == 0)
        #expect(EntryActions.photoCount(nil) == 0)
        #expect(EntryActions.deletedWords(photos: 0) == "Entry deleted")
        #expect(EntryActions.deletedWords(photos: 1) == "Entry and its photo deleted")
        #expect(EntryActions.deletedWords(photos: 2) == "Entry and its 2 photos deleted")
    }

    /// The host lets go of a deleted entry's photos, so there is no Undo to
    /// offer: it is asked about first, and refused where nothing can ask.
    @Test func anEntryWithPhotosIsAskedAbout() async {
        let actions = Actions(), toasts = Toasts()
        let garden = t("garden"), entry = withPhotos("garden", [Self.photo, Self.photo])
        #expect(await !EntryActions.deleteEntry(garden, entry, actions: actions, toast: toasts.show))
        var asked: Int?
        #expect(await !EntryActions.deleteEntry(garden, entry, actions: actions, toast: toasts.show) { asked = $0; return false })
        #expect(asked == 2)
        #expect(actions.calls.isEmpty)
        #expect(toasts.shown.isEmpty)

        #expect(await EntryActions.deleteEntry(garden, entry, actions: actions, toast: toasts.show) { _ in
            await Task.yield()
            return true
        })
        #expect(actions.calls == ["deleteListEntry garden \(entry.rkey)"])
        #expect(toasts.shown.count == 1)
        #expect(toasts.shown[0].message == "Entry and its 2 photos deleted")
        #expect(toasts.shown[0].duration == nil)
        #expect(toasts.shown[0].action == nil)

        #expect(await EntryActions.deleteEntry(t("strength"), withPhotos("strength", [Self.photo]), actions: actions,
                                               toast: toasts.show) { _ in true })
        #expect(actions.calls.last?.hasPrefix("deleteRow strength") == true)
        #expect(toasts.shown.last?.message == "Entry and its photo deleted")

        var bothered = false
        #expect(await EntryActions.deleteEntry(garden, e("garden"), actions: actions, toast: toasts.show) { _ in
            bothered = true
            return false
        })
        #expect(!bothered)
        #expect(toasts.shown.last?.action?.label == "Undo")
    }

    // MARK: Reading

    @Test func theRecordBehindALine() {
        #expect(EntryActions.liveEntry(for: t("run"), fx.entries("run"), date: fx.day(2)) == e("run", 3))
        #expect(EntryActions.liveEntry(for: t("garden"), fx.entries("garden"), rkey: e("garden").rkey) == e("garden"))
        #expect(EntryActions.liveEntry(for: t("garden"), fx.entries("garden"), rkey: "gone") == nil)
        #expect(EntryActions.liveEntry(for: nil, fx.entries("garden"), rkey: e("garden").rkey) == nil)
    }

    @Test func aFigureUpClose() {
        func reading(_ rkey: String, _ entry: EntryRef?, milestone: Bool = false) -> String {
            EntryActions.reading(of: t(rkey), entry, milestone: milestone, viewer: fx.viewer, locale: fx.locale)
        }
        #expect(reading("reading", e("reading")) == "35m")
        #expect(reading("garden", e("garden")) == "")
        #expect(reading("kitchen", nil, milestone: true) == "Done")
        var floss = e("floss")
        floss.value["value"] = 1
        #expect(reading("floss", floss) == "Done")
        floss.value["value"] = 0
        #expect(reading("floss", floss) == "Not done")
        #expect(reading("run", e("run", 2)) == "8 km")
    }

    @Test func aMeasuredFigureReadsInItsReadersUnit() {
        func reading(_ stored: Int, pin: String? = nil, _ system: UnitSystem, viewer did: String = ModelsFixture.did) -> String {
            var run = RepoRecord(uri: "at://\(ModelsFixture.did)/app.ethogram.number/m", rkey: "m",
                                 collection: TrackerCollection.number.nsid,
                                 value: ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3])
            if let pin { run.value["unitOverride"] = .string(pin) }
            var entry = e("run")
            entry.value["value"] = .int(stored)
            return EntryActions.reading(of: run, entry, viewer: UnitsViewer(system: system, did: did), locale: fx.locale)
        }
        #expect(reading(5_230_000, .metric) == "5.23 km")
        #expect(reading(5_230_000, .imperial) == "3.25 mi")
        #expect(reading(5_230_000, pin: "mi", .metric) == "3.25 mi")
        #expect(reading(5_230_000, pin: "yd", .imperial) == "5,720 yd")
        // Someone else's pin is theirs.
        #expect(reading(6_100_000, pin: "mi", .metric, viewer: "did:plc:other") == "6.10 km")
    }
}
