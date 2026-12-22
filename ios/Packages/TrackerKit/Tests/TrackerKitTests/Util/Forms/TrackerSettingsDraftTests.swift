// TrackerSettingsDraft against `src/hooks/useTrackerSettings.js`
// (docs/ios/port/12-screens-trackers.md §10.9, §10.11).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerSettingsDraftTests {
    typealias F = FormsFixture

    static let morning = CheckinDef(raw: ["id": "morning", "name": "Morning", "trackers": [.string(F.measuredRun.uri)]])
    static let evening = CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": []])
    static let area = FolderRef(uri: "at://did:plc:me/to.atpota.tracker.folder/body", rkey: "body", collection: "to.atpota.tracker.folder",
                                value: ["name": "Body", "members": [.string(F.measuredRun.uri)]])
    static let home = FolderRef(uri: "at://did:plc:me/to.atpota.tracker.folder/home", rkey: "home", collection: "to.atpota.tracker.folder",
                                value: ["name": "Home", "members": []])

    static func at(_ t: TrackerRef, entries: [EntryRef] = [], privateOffered: Bool = true) -> TrackerSettingsStanding {
        TrackerSettingsStanding(t, entries: entries, checkins: [morning, evening], areas: [area, home],
                                holding: t.uri == F.measuredRun.uri ? [area] : [], privateOffered: privateOffered)
    }

    static func opened(_ t: TrackerRef) -> TrackerSettingsDraft { TrackerSettingsDraft(t, viewer: F.metric, cal: F.cal) }
    static func changes(_ s: TrackerSettingsDraft, _ at: TrackerSettingsStanding) -> TrackerSettingsDraft.Changes {
        s.changes(at, system: .metric, cal: F.cal)
    }
    static func save(_ s: inout TrackerSettingsDraft, _ at: TrackerSettingsStanding, confirmed: Bool = false) -> TrackerSettingsDraft.Save {
        s.save(at, confirmed: confirmed, viewer: F.metric, cal: F.cal)
    }
    static func patch(_ save: TrackerSettingsDraft.Save) -> RecordPatch? {
        guard case .write(let writes) = save else { return nil }
        return writes.lazy.compactMap { if case .update(let p) = $0 { p } else { nil } }.first
    }

    // MARK: - An untouched form

    /// Every tracker the harness and the bench have opens with nothing to
    /// save, whichever units its owner reads in.
    @Test func anUntouchedFormWritesNothing() throws {
        var trackers = ModelsFixture.shared.trackers + [F.measuredRun, F.metricRun, F.metricStrength(), F.metricReading, F.metricRide, F.rideOf()]
        for variant in ["artboard", "metrics,private-fields", "workouts", "areas"] { trackers += try PreviewAccount(variant).trackers }
        #expect(trackers.count > 60)
        for t in trackers {
            for viewer in [F.metric, F.imperial] {
                let at = Self.at(t)
                var s = TrackerSettingsDraft(t, viewer: viewer, cal: F.cal)
                #expect(!s.changes(at, system: viewer.system, cal: F.cal).any, "\(t.value["name"]?.stringValue ?? "") \(viewer.system)")
                #expect(s.save(at, confirmed: false, viewer: viewer, cal: F.cal) == .nothing)
                #expect(!s.isSaving)
            }
        }
    }

    // MARK: - What a Save writes

    @Test func aNameAndAGoal() {
        let at = Self.at(F.measuredRun)
        var s = Self.opened(F.measuredRun)
        s.draft.name = "Morning run"
        #expect(Self.save(&s, at) == .write([.update(RecordPatch(["name": "Morning run"]))]))
        #expect(s.isSaving && Self.save(&s, at) == .nothing)
        s.saveStopped()
        // No goal takes it off the record.
        s.draft.goal = nil
        let gone = Self.patch(Self.save(&s, at))
        #expect(gone?.removed == ["goal"] && gone?.values["name"] == "Morning run")
    }

    @Test func whoSeesIt() {
        let at = Self.at(F.measuredRun)
        var s = Self.opened(F.measuredRun)
        s.draft.visibility = .public
        s.draft.engagement = "mutuals"
        let p = Self.patch(Self.save(&s, at))
        #expect(p?.values["visibility"] == "public" && p?.values["engagement"] == "mutuals")
        // Everyone, chosen, is no change from none of its own.
        var same = Self.opened(F.measuredRun)
        same.draft.engagement = "everyone"
        #expect(!Self.changes(same, at).engagement)
        // One in a space keeps where it was made.
        let kept = F.tracker(.number, "pulse", #"{"name":"Resting pulse","inputMethod":"value","visibility":"unlisted"}"#, space: StoreVectors.personal)
        var inside = Self.opened(kept)
        inside.draft.visibility = .public
        #expect(!Self.changes(inside, Self.at(kept)).visibility)
    }

    @Test func whatItPosts() {
        let at = Self.at(F.measuredRun)
        var s = Self.opened(F.measuredRun)
        #expect(s.share.raw == ["enabled": false, "every": 1, "includeStreak": true, "message": "", "trigger": "cadence"])
        s.share.raw["enabled"] = true
        #expect(Self.changes(s, at).share)
        #expect(Self.patch(Self.save(&s, at))?.values["share"]?.objectValue?["enabled"] == true)
    }

    /// Its check-ins and areas flip one by one, after the record; a new area
    /// last.
    @Test func checkinsAndAreas() {
        let at = Self.at(F.measuredRun)
        #expect(at.checkins == ["morning"] && at.inAreas == [Self.area.uri])
        var s = Self.opened(F.measuredRun)
        var checkins = PickedIDs(at.checkins)
        checkins.set("evening", true)
        checkins.set("morning", false)
        s.checkinPick = checkins
        var areas = PickedIDs(at.inAreas)
        areas.set(Self.home.uri, true)
        s.areaPick = areas
        s.newArea = "  Races "
        s.draft.name = "Runs"
        guard case .write(let writes) = Self.save(&s, at) else { return #expect(Bool(false)) }
        #expect(writes.first == .update(RecordPatch(["name": "Runs"])))
        #expect(Set(writes.dropFirst()) == [.toggleCheckin("morning"), .toggleCheckin("evening"), .toggleArea(Self.home.uri), .createArea("Races")])
        #expect(writes.last == .createArea("Races"))
        // Ticked and unticked again is no change.
        var back = Self.opened(F.measuredRun)
        var pick = PickedIDs(at.checkins)
        pick.set("evening", true)
        pick.set("evening", false)
        back.checkinPick = pick
        back.newArea = "  "
        #expect(!Self.changes(back, at).any)
    }

    @Test func aProjectsSteps() throws {
        let shed = F.tracker(.project, "shed", #"{"name":"Shed","milestones":[{"id":"a","title":"Plan"},{"id":"b","title":"Build","done":true,"doneAt":"2026-10-01T09:00:00.000Z"}]}"#)
        var s = Self.opened(shed)
        s.draft.config.milestones?[0].title = "Plan it"
        s.draft.config.milestones?.reverse()
        let steps = try #require(Self.patch(Self.save(&s, Self.at(shed)))?.values["milestones"]?.arrayValue)
        #expect(steps.compactMap { $0.objectValue?["title"]?.stringValue } == ["Build", "Plan it"])
        // A done step stays done.
        #expect(steps.first?.objectValue?["done"] == true && steps.first?.objectValue?["doneAt"] == "2026-10-01T09:00:00.000Z")
    }

    // MARK: - What stops it, and what it asks

    /// Name first, then the marked checkpoints.
    @Test func whatStopsSave() {
        let books = F.tracker(.number, "books", #"{"name":"Books","inputMethod":"value","unit":"books","scale":0}"#)
        let at = Self.at(books)
        var s = Self.opened(books)
        s.draft.name = "  "
        // A blank name is never written, so on its own it is no change.
        #expect(Self.save(&s, at) == .nothing)
        s.draft.description = "What I read"
        #expect(Self.save(&s, at) == .blocked("Name it to save.") && !s.isSaving)
        s.draft.goal = Goal(raw: StoreVectors.object(#"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":24,"checkpoints":[{"value":30},{"value":40}]}"#))
        #expect(s.blocker(at, cal: F.cal) == "Name it to save")
        s.draft.name = "Books"
        #expect(Self.save(&s, at) == .blocked("Fix the 2 marked checkpoints to save."))
        s.draft.goal?.raw["checkpoints"] = [["value": 30]]
        #expect(Self.save(&s, at) == .blocked("Fix the marked checkpoint to save."))
    }

    /// §10.11's vectors: what goes, and what stops counting.
    @Test func whatARemovalAsks() {
        let strength = F.metricStrength(), at = Self.at(strength)
        var s = Self.opened(strength)
        s.draft = TrackerForm.setColumns(s.draft, (s.draft.config.fields ?? []).filter { $0.key != "weight" }, system: .metric)
        // Its total can't be worked out any more.
        guard case .blocked = Self.save(&s, at) else { return #expect(Bool(false)) }
        s.draft = TrackerForm.setTotals(s.draft, [], system: .metric)
        guard case .ask(let parts) = Self.save(&s, at) else { return #expect(Bool(false)) }
        #expect(parts.columns == ["Weight"] && parts.totals == ["Volume"] && parts.metrics == ["This week’s volume", "Heaviest"])
        #expect(!s.isSaving)
        #expect(Self.patch(Self.save(&s, at, confirmed: true))?.touches("fields") == true)
        // Only a total.
        var total = Self.opened(strength)
        total.draft = TrackerForm.setTotals(total.draft, [], system: .metric)
        guard case .ask(let one) = Self.save(&total, at) else { return #expect(Bool(false)) }
        #expect(one.columns.isEmpty && one.totals == ["Volume"] && one.metrics == ["This week’s volume"])
        // A category taken off asks nothing: its row alone says it.
        var reading = Self.opened(F.metricReading)
        reading.draft.config.categories = ["Non-fiction"]
        #expect(reading.removed(Self.at(F.metricReading), viewer: F.metric) == RemovedParts(metrics: ["Fiction this week"]))
        #expect(Self.patch(Self.save(&reading, Self.at(F.metricReading)))?.values["categories"] == ["Non-fiction"])
    }

    /// Values kept in your private space for the first time need it made first.
    @Test func thePrivateSpace() {
        let ride = F.rideOf(["kcal": "unlisted"]), at = Self.at(ride)
        var s = Self.opened(ride)
        s.draft.config.fields?[2].visibility = "private"
        guard case .write(let writes) = Self.save(&s, at) else { return #expect(Bool(false)) }
        #expect(writes.first == .readyPrivateSpace && writes.count == 2)
        // One that was private already does not.
        let held = F.rideOf()
        var kept = Self.opened(held)
        kept.draft.config.fields?[0].label = "Far"
        guard case .write(let only) = Self.save(&kept, Self.at(held)) else { return #expect(Bool(false)) }
        #expect(only.count == 1)
        #expect(Self.at(held).storedVisibility["hr"] == .private)
        // A workout's routes moved there do too.
        let run = F.tracker(.dataset, "run", #"{"name":"Running","inputMethod":"form","entryMode":"workout","sport":"run","visibility":"public","routes":{"visibility":"public"},"fields":[{"key":"distance","label":"Distance","type":"number","dimension":"distance","unit":"m","scale":3},{"key":"moving","label":"Moving time","type":"duration","unit":"s","scale":0}]}"#)
        var routes = Self.opened(run)
        #expect(Self.at(run).storedRoutes == .public)
        routes.draft.config.routes = .private
        guard case .write(let moved) = Self.save(&routes, Self.at(run)) else { return #expect(Bool(false)) }
        #expect(moved.first == .readyPrivateSpace)
        #expect(Self.patch(.write(moved))?.values["routes"] == ["visibility": "private"])
    }

    @Test func whetherItIsReady() {
        #expect(PrivateSpaceReady(hasPersonal: true, online: false, supported: false) == .ready)
        #expect(PrivateSpaceReady(hasPersonal: false, online: false, supported: true)
            == .refused("You're offline. A private space is made the first time you use one, so try again when you're back."))
        #expect(PrivateSpaceReady(hasPersonal: false, online: true, supported: false)
            == .refused("Private spaces aren’t available here, so no column can be made private."))
        #expect(PrivateSpaceReady(hasPersonal: false, online: true, supported: true) == .make)
    }

    // MARK: - Following the store

    @Test func theStoreMovesOn() {
        var s = Self.opened(F.measuredRun)
        let renamed = F.changed(F.measuredRun, #"{"name":"Runs"}"#)
        // Nothing unsaved: the form reads it again.
        s.follow(Self.at(renamed), viewer: F.metric, cal: F.cal)
        #expect(s.draft.name == "Runs" && s.stored == renamed)
        // An edit being made is kept, whatever arrives.
        s.draft.description = "Easy ones"
        s.follow(Self.at(F.measuredRun), viewer: F.metric, cal: F.cal)
        #expect(s.draft.name == "Runs" && s.draft.description == "Easy ones")
        // So is one being saved.
        _ = Self.save(&s, Self.at(renamed))
        s.saved(F.changed(renamed, #"{"description":"Easy ones"}"#), viewer: F.metric, cal: F.cal)
        #expect(!s.isSaving && s.draft.description == "Easy ones")
        #expect(!Self.changes(s, Self.at(F.changed(renamed, #"{"description":"Easy ones"}"#))).any)
        // Another tracker opens on its own.
        s.draft.name = "Mine"
        s.follow(Self.at(F.metricReading), viewer: F.metric, cal: F.cal)
        #expect(s.draft.name == "Reading")
    }

    /// Discard: everything as stored, a form's rows keeping their ids.
    @Test func discard() {
        let strength = F.metricStrength()
        var s = Self.opened(strength)
        let ids = s.draft.config.fields?.map(\.id)
        s.draft.config.fields?[0].label = "Lift"
        s.newArea = "Gym"
        s.checkinPick = PickedIDs(["evening"])
        s.load(strength, viewer: F.metric, cal: F.cal)
        #expect(s.draft.config.fields?.map(\.id) == ids && s.draft == s.initial)
        #expect(s.newArea.isEmpty && s.checkinPick == nil && !Self.changes(s, Self.at(strength)).any)
    }

    // MARK: - The goal

    /// The goal form reads the stored goal back in its own words: that is no
    /// edit. After a change of kind it is.
    @Test func theGoalFormsOwnWords() {
        let at = Self.at(F.measuredRun)
        var s = Self.opened(F.measuredRun)
        var spelt = s.draft.goal
        spelt?.raw["direction"] = "increase"
        spelt?.raw["scope"] = nil
        s.normalizeGoal(spelt)
        #expect(s.draft.goal == spelt && !Self.changes(s, at).goal)
        s.normalizeGoal(spelt)
        #expect(!Self.changes(s, at).goal)
        s.draft.goal = Goal(raw: ["type": "streak", "cadence": ["frequency": "daily"]])
        #expect(Self.changes(s, at).goal)
        s.normalizeGoal(Goal(raw: ["type": "streak", "cadence": ["frequency": "daily"]]))
        #expect(Self.changes(s, at).goal)
        #expect(s.goalKey == 0)
        // Discard puts another goal under the form, which starts over.
        s.load(F.measuredRun, viewer: F.metric, cal: F.cal)
        #expect(s.goalKey == 1)
    }

    // MARK: - The connection

    /// Connecting writes at once: the draft and its baseline follow, nothing
    /// else being edited is dropped.
    @Test func connectingFromSettings() {
        var s = Self.opened(F.measuredRun)
        s.draft.name = "Posts"
        let connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])
        let goal = Goal(raw: ["type": "reach", "aggregation": "sum", "targetValue": 20])
        s.adoptConnection(connection, shape: ConnectionShape(unit: "posts", scale: 0, goal: goal, metrics: []))
        #expect(s.draft.name == "Posts" && s.initial.name == "Run")
        #expect(s.draft.connection == connection && s.draft.config.dimension == nil && s.draft.config.unit == "posts" && s.draft.config.scale == 0)
        #expect(s.goalBase == goal && s.draft.goal == goal && s.goalKey == 1 && s.initial.metrics == [])
        s.clearConnection()
        #expect(s.draft.connection == nil && s.initial.connection == nil && s.draft.config.unit == "posts")
    }

    // MARK: - Leaving

    @Test func whatLeavingAsks() {
        func ask(_ dirty: Bool, _ connection: Bool, _ within: Bool) -> TrackerSettingsDraft.Leaving? {
            TrackerSettingsDraft.leaving(dirty: dirty, connectionDirty: connection, within: within)
        }
        #expect(ask(false, false, false) == nil && ask(false, false, true) == nil)
        // One draft goes across the sections; a connection being edited stays
        // in its own.
        #expect(ask(true, false, true) == nil && ask(true, false, false) == .page)
        #expect(ask(false, true, true) == .connection && ask(false, true, false) == .connection)
        #expect(ask(true, true, true) == .connection && ask(true, true, false) == .page)
    }
}
