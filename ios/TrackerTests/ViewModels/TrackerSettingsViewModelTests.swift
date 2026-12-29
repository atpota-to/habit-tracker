// A tracker's settings over the sample account (docs/ios/port/
// 12-screens-trackers.md §10.9 to §10.11; `useTrackerSettings.js`,
// `useConnectionEditor.js`, `MoreSection.jsx`): what Save writes, what leaving
// asks, a connection's own Save, and the ways the page ends. What each question
// and note says is TrackerKit's, tested there.

import Foundation
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct TrackerSettingsViewModelTests {
    private let container: AppContainer
    private var store: TrackerStore { container.store }
    private var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }

    init() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-now", "2026-12-17T12:00"]))
        container = .preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
        await container.start()
        for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        container.sync.set(online: true)
        container.router.gate(.ready)
    }

    private var tools: TrackerSettingsTools {
        TrackerSettingsTools(
            store: store, spaces: container.spaces, groups: container.groups, sync: container.sync, toasts: container.toasts,
            router: container.router, clock: container.clock)
    }

    private func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
    private func settings(_ name: String) throws -> TrackerSettingsViewModel {
        container.router.settingsDrafts.model(for: try tracker(name), tools: tools)
    }

    // MARK: Saving

    @Test func nothingIsUnsavedUntilSomethingChanges() async throws {
        for name in store.trackers.map(\.tracker.name) {
            let model = try settings(name)
            #expect(!model.isDirty && !model.hasUnsaved && model.leaving == nil, "\(name)")
            #expect(model.blocker(model.standing) == nil, "\(name)")
        }
    }

    @Test func saveWritesWhatChangedAndSaysSo() async throws {
        let model = try settings("Run")
        let before = try tracker("Run").value
        model.draft.description = "Road only."
        #expect(model.isDirty && model.leaving == .page)
        guard case .done = await model.save(confirmed: false) else {
            Issue.record("It was not saved")
            return
        }
        let after = try tracker("Run").value
        #expect(after["description"] == .string("Road only."))
        // Nothing else of the record moved.
        for key in before.keys where !["description", "updatedAt"].contains(key) { #expect(after[key] == before[key], "\(key)") }
        #expect(!model.isDirty && toasts.last?.message == "Saved")
    }

    @Test func aNamelessOneCantBeSaved() async throws {
        let model = try settings("Run")
        // A name left blank is no edit of its own: the tracker keeps its name.
        model.draft.name = " "
        #expect(!model.isDirty)
        model.draft.description = "Road only."
        #expect(model.blocker(model.standing) == "Name it to save")
        guard case .stopped = await model.save(confirmed: false) else {
            Issue.record("It was saved")
            return
        }
        #expect(try tracker("Run").tracker.name == "Run" && toasts.last?.message == "Name it to save.")
    }

    @Test func checkinsAndAreasChangeWithTheSameSave() async throws {
        let model = try settings("Run"), uri = model.uri
        let asked = store.checkinList.filter { $0.trackers?.contains(uri) == true }.compactMap(\.id)
        let other = try #require(store.checkinList.compactMap(\.id).first { !asked.contains($0) })
        model.checkins(model.standing).wrappedValue.set(other, true)
        model.newArea = "Marathon"
        guard case .done = await model.save(confirmed: false) else {
            Issue.record("It was not saved")
            return
        }
        #expect(store.checkinList.first { $0.id == other }?.trackers?.contains(uri) == true)
        let area = try #require(store.folders.first { $0.tracker.name == "Marathon" || $0.value["name"] == .string("Marathon") })
        #expect(area.value["members"] == .array([.string(uri)]))
        #expect(!model.isDirty && model.newArea.isEmpty)
        #expect(model.standing.inAreas.contains(area.uri))
    }

    @Test func aColumnThatHoldsDataAsksBeforeItGoes() async throws {
        let model = try settings("Strength")
        // The first is in no total: one a total reads would stop the Save.
        let rows = try #require(model.draft.config.fields), first = try #require(rows.first)
        model.draft.config.fields = Array(rows.dropFirst())
        guard case .asks(let removed) = await model.save(confirmed: false) else {
            Issue.record("It didn't ask")
            return
        }
        #expect(removed.columns == [first.label])
        #expect(!model.state.isSaving && model.isDirty)
        guard case .done = await model.save(confirmed: true) else {
            Issue.record("It was not saved")
            return
        }
        #expect(try tracker("Strength").value["fields"]?.arrayValue?.count == rows.count - 1)
    }

    // MARK: One draft

    /// `…/edit` and `…/edit/goal` of one tracker are one page.
    @Test func itsSectionsShareADraft() throws {
        let page = try settings("Run")
        page.draft.name = "Runs"
        #expect(try settings("Run") === page)
        #expect(try settings("Water") !== page)
        page.discard()
        #expect(page.draft.name == "Run" && !page.isDirty)
        container.router.settingsDrafts.clear()
        #expect(try settings("Run") !== page)
    }

    /// Nothing but the stack holds it while a window made narrow draws the page
    /// again; off the stack, it goes.
    @Test func aDraftStaysWhileItsPageIsOnAStack() throws {
        let uri = try tracker("Run").uri, router = container.router
        router.openTrackerSettings(uri)
        weak let draft = try settings("Run")
        #expect(draft != nil)
        draft?.draft.name = "Runs"
        router.select(.home)
        #expect(try settings("Run").draft.name == "Runs")
        router.select(.trackers)
        router.openTrackers()
        #expect(draft == nil)
        #expect(try settings("Run").draft.name == "Run")
    }

    /// Another device's edit is followed while nothing here is unsaved, and
    /// never written over an edit.
    @Test func theDraftFollowsTheStoreUntilItIsEdited() throws {
        let model = try settings("Run")
        store.updateTracker(try tracker("Run"), ["description": .set(.string("From the laptop"))])
        model.follow()
        #expect(model.draft.description == "From the laptop" && !model.isDirty)
        model.draft.name = "Runs"
        store.updateTracker(try tracker("Run"), ["description": .set(.string("And again"))])
        model.follow()
        #expect(model.draft.name == "Runs" && model.draft.description == "From the laptop")
    }

    // MARK: From another app

    @Test func aConnectionIsWrittenByItsOwnSave() async throws {
        let blank = try #require(store.createTracker(.number, fields: ["name": .string("Posts"), "inputMethod": .string("counter")]))
        let model = try settings("Posts"), editor = model.connection
        let at = editor.standing(blank, entries: [], now: container.clock.now())
        #expect(at.offer.can && !at.isConnected)
        editor.begin(at)
        #expect(!model.hasUnsaved)
        // Nothing chosen: it says what is missing, and keeps the form.
        #expect(await editor.save(at) == false)
        #expect(editor.tries == 1 && editor.state.isEditing)
        editor.pickSource("app.bsky.feed.post")
        #expect(model.leaving == .connection && !model.isDirty)
        #expect(await editor.save(at))
        #expect(Connections.hasConnection(try tracker("Posts")))
        #expect(!editor.state.isEditing && !model.hasUnsaved)
        // The page's own draft took it: there is nothing left to save.
        #expect(model.leaving == nil)

        editor.disconnect()
        #expect(!Connections.hasConnection(try tracker("Posts")) && !model.isDirty)
        #expect(toasts.last?.message == ConnectionEditorState.disconnected)
    }

    /// Another tab was opened while the preview was read: it is read when this
    /// one is back.
    @Test func aPreviewLeftHalfReadIsReadAgain() async throws {
        let form = ConnectionFormViewModel(store: store, clock: container.clock)
        let draft = ConnectionForm.chooseSource(ConnectionForm.editableConnection(nil), "app.bsky.feed.post")
        form.show(draft, scale: 0, connectedAt: nil, online: true)
        #expect(form.state.preview.status == .loading)
        form.stop()
        try await Task.sleep(for: ConnectionFormState.previewDelay * 2)
        #expect(form.state.preview.status == .loading)
        form.resume()
        for _ in 0..<500 where form.state.preview.status == .loading { try await Task.sleep(for: .milliseconds(10)) }
        #expect(form.state.preview.status != .loading)
    }

    // MARK: More

    @Test func aCopyTakesThePagesPlace() async throws {
        container.router.openTrackers()
        container.router.openTracker(try tracker("Run").uri)
        container.router.openTrackerSettings(try tracker("Run").uri)
        let model = try settings("Run")
        model.duplicate()
        let copy = try tracker("Run copy")
        #expect(container.router.trackersPath.last == .tracker(uri: copy.uri, suffix: nil))
        #expect(toasts.last?.message == "Made Run copy.")
        // Never more visible than its original, nor than new ones start.
        #expect(copy.tracker.visibility == .unlisted)
    }

    /// Weight has no default: who can see the copy is asked first (D-35).
    @Test func duplicatingAHealthOneAsks() async throws {
        let model = try settings("Weight"), before = store.trackers.count, overlays = container.router.overlays
        model.duplicate()
        #expect(store.trackers.count == before)
        let asked = try #require(overlays.open.last)
        guard case .who(var ask, let answer) = asked.payload else {
            Issue.record("It didn’t ask")
            return
        }
        #expect(ask.title == "Who can see Weight copy?" && ask.action == "Duplicate" && ask.answer == nil)
        ask.visibility = .unlisted
        overlays.close(asked.id)
        answer(try #require(ask.answer))
        #expect(try tracker("Weight copy").tracker.visibility == .unlisted && store.trackers.count == before + 1)
    }

    @Test func archivingIsWrittenAtOnce() async throws {
        let model = try settings("Run")
        model.toggleArchive()
        #expect(try tracker("Run").value["archivedAt"] != nil && toasts.last?.message == "Run is archived. Its history stays.")
        model.follow()
        #expect(!model.isDirty)
        model.toggleArchive()
        #expect(try tracker("Run").value["archivedAt"] == nil && toasts.last?.message == "Run is back in your trackers.")
    }

    /// It leaves first, with nothing asked, and is still drawn as it goes.
    @Test func deletingLeavesForTrackers() async throws {
        let uri = try tracker("Run").uri
        container.router.openTrackers()
        container.router.openTracker(uri)
        container.router.openTrackerSettings(uri)
        #expect(container.router.trackersPath.count == 2)
        let model = try settings("Run")
        model.draft.name = "Runs"
        model.delete()
        #expect(model.leaving == nil && !model.hasUnsaved)
        #expect(container.router.trackersPath.isEmpty)
        for _ in 0..<500 where store.tracker(byUri: uri) != nil || toasts.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(store.tracker(byUri: uri) == nil && toasts.last?.message == "Deleted Run.")
        #expect(model.tracker.uri == uri)
    }

    // MARK: How it will look

    @Test func thePreviewIsTheTrackerAsSaveWouldLeaveIt() throws {
        let model = try settings("Run")
        model.draft.name = "Long runs"
        let at = model.standing, live = model.live(at, model.changes(at), now: container.clock.now())
        #expect(live.tracker.tracker.name == "Long runs" && live.tracker.uri == model.uri)
        #expect(try tracker("Run").tracker.name == "Run")
    }
}
