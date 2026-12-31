// A tracker's settings as one form with one Save
// (docs/ios/port/12-screens-trackers.md §10.2, §10.11; the web's
// `useTrackerSettings`, `useTrackerSettingsPreview` and `MoreSection.jsx`):
// `TrackerSettingsDraft` over the store. The page and each section's own page
// of one tracker share one, so moving between them keeps the draft.

import Observation
import SwiftUI
import TrackerKit

/// What a tracker's settings read and write through.
@MainActor struct TrackerSettingsTools {
    let store: TrackerStore
    let spaces: SpaceStore
    let groups: AtGroupStore
    let sync: SyncStatus
    let toasts: ToastCenter
    let router: AppRouter
    let clock: any StoreClock
    /// This device's Apple Health links; nil without them.
    var health: HealthDeviceStore?
}

/// The settings being edited, one per tracker while one of its pages is up.
@MainActor final class TrackerSettingsDrafts {
    private struct Held { weak var model: TrackerSettingsViewModel? }
    private var held: [String: Held] = [:]
    /// Those with a page on a stack: a shell swapped for the other draws the
    /// page again, over the same draft.
    private var open: [String: TrackerSettingsViewModel] = [:]
    /// Whether a tracker's settings are on one, the router's to say.
    var isOpen: (_ uri: String) -> Bool = { _ in false }

    func model(for tracker: TrackerRef, tools: TrackerSettingsTools) -> TrackerSettingsViewModel {
        let model = held[tracker.uri]?.model ?? make(tracker, tools)
        if isOpen(tracker.uri) { open[tracker.uri] = model }
        return model
    }

    private func make(_ tracker: TrackerRef, _ tools: TrackerSettingsTools) -> TrackerSettingsViewModel {
        let model = TrackerSettingsViewModel(tracker, tools: tools)
        held = held.filter { $0.value.model != nil }
        held[tracker.uri] = Held(model: model)
        return model
    }

    /// The stacks changed: a draft whose pages are gone goes with them.
    func settle() { open = open.filter { isOpen($0.key) } }

    /// Another account's from now on.
    func clear() { (held, open) = ([:], [:]) }
}

@MainActor @Observable final class TrackerSettingsViewModel {
    private(set) var state: TrackerSettingsDraft
    /// Its connection's own form, which saves by itself.
    let connection: ConnectionEditorViewModel
    /// It is being deleted: nothing is left to ask about.
    private(set) var isGoing = false
    @ObservationIgnored let tools: TrackerSettingsTools
    @ObservationIgnored let uri: String

    private var store: TrackerStore { tools.store }
    private var cal: JSCalendar { tools.clock.cal }
    private var locale: Locale { tools.clock.locale }
    private var viewer: UnitsViewer { store.unitsViewer }

    init(_ tracker: TrackerRef, tools: TrackerSettingsTools) {
        uri = tracker.uri
        self.tools = tools
        state = TrackerSettingsDraft(tracker, viewer: tools.store.unitsViewer, cal: tools.clock.cal)
        connection = ConnectionEditorViewModel(uri: tracker.uri, tools: tools)
        connection.onWritten = { [weak self] connection, shape in self?.adopt(connection, shape) }
    }

    /// The tracker as the store has it; as the form was loaded from while it is
    /// on its way out.
    var tracker: TrackerRef { store.tracker(byUri: uri) ?? state.stored }
    var entries: [EntryRef] { store.entries(for: uri) }
    var health: HealthDeviceEntry? { tools.health?.entry(uri) }

    /// The same, for what changes its Apple Health.
    func healthTools(_ engine: HealthEngine?) -> HealthTools {
        HealthTools(store: store, spaces: tools.spaces, groups: tools.groups, toasts: tools.toasts, clock: tools.clock, engine: engine)
    }

    /// What the tracker holds, which the form is measured against.
    var standing: TrackerSettingsStanding {
        let tracker = tracker
        return TrackerSettingsStanding(
            tracker, entries: entries, checkins: store.checkinList,
            areas: TrackerForm.folderChoices(store.folders, tracker: tracker, partSpace: store.privatePartSpace),
            holding: Areas.areasWith(uri, folders: store.folders, parts: store.folderParts), privateOffered: tools.spaces.supported)
    }

    // MARK: The draft

    var draft: TrackerDraft {
        get { state.draft }
        set { state.draft = newValue }
    }

    var share: ShareConfig {
        get { state.share }
        set { state.share = newValue }
    }

    var newArea: String {
        get { state.newArea }
        set { state.newArea = newValue }
    }

    func checkins(_ at: TrackerSettingsStanding) -> Binding<PickedIDs> {
        Binding { self.state.checkinPick ?? PickedIDs(at.checkins) } set: { self.state.checkinPick = $0 }
    }

    func areas(_ at: TrackerSettingsStanding) -> Binding<PickedIDs> {
        Binding { self.state.areaPick ?? PickedIDs(at.inAreas) } set: { self.state.areaPick = $0 }
    }

    func normalizeGoal(_ goal: Goal) { state.normalizeGoal(goal) }

    private func adopt(_ connection: ConnectionConfig?, _ shape: ConnectionShape?) {
        if let connection { state.adoptConnection(connection, shape: shape) } else { state.clearConnection() }
    }

    func changes(_ at: TrackerSettingsStanding) -> TrackerSettingsDraft.Changes { state.changes(at, system: viewer.system, cal: cal) }

    /// The page's own edits.
    var isDirty: Bool { !isGoing && changes(standing).any }
    /// The page's edits, or a connection's form with some of its own.
    var hasUnsaved: Bool { isDirty || (!isGoing && connection.isDirty) }

    /// What stops Save; nil when nothing.
    func blocker(_ at: TrackerSettingsStanding) -> String? {
        let why = state.blocker(at, cal: cal)
        return why.isEmpty ? nil : why
    }

    func removed(_ at: TrackerSettingsStanding) -> RemovedParts { state.removed(at, viewer: viewer) }

    /// The store handed over the tracker again: a write the server refused and
    /// the store took back, another device's edit.
    func follow() {
        guard store.tracker(byUri: uri) != nil else { return }
        state.follow(standing, viewer: viewer, cal: cal)
    }

    /// Discard: the form reads the tracker again.
    func discard() { state.load(tracker, viewer: viewer, cal: cal) }

    // MARK: Leaving

    /// What a move away asks; nil to go. Its connection's form is this
    /// tracker's too, so a move to another of its sections loses nothing.
    var leaving: TrackerSettingsDraft.Leaving? {
        guard !isGoing else { return nil }
        return TrackerSettingsDraft.leaving(dirty: isDirty, connectionDirty: connection.isDirty, within: false)
    }

    /// Left without saving.
    func dropEdits() {
        discard()
        connection.cancel()
    }

    // MARK: Saving

    enum Saved { case done, asks(RemovedParts), stopped }

    /// Writes what changed. `confirmed`: the columns and totals it removes were
    /// agreed to.
    func save(confirmed: Bool) async -> Saved {
        let at = standing, did = store.did
        switch state.save(at, confirmed: confirmed, viewer: viewer, cal: cal) {
        case .nothing: return .stopped
        case .blocked(let why):
            tools.toasts.push(why)
            return .stopped
        case .ask(let removed): return .asks(removed)
        case .write(let writes):
            for write in writes {
                guard await make(write, at) else {
                    state.saveStopped()
                    return .stopped
                }
            }
            state.saved(store.tracker(byUri: uri), viewer: viewer, cal: cal)
            // Another account's by now.
            guard store.did == did else { return .stopped }
            tools.toasts.push(TrackerSettingsDraft.savedWords)
            return .done
        }
    }

    /// One write; false stops the rest, once the tracker isn't this account's
    /// or your private space couldn't be made.
    private func make(_ write: TrackerSettingsDraft.Write, _ at: TrackerSettingsStanding) async -> Bool {
        guard let tracker = store.tracker(byUri: uri) else { return false }
        switch write {
        case .readyPrivateSpace: return await readyPrivateSpace()
        case .update(let patch): store.updateTracker(tracker, patch)
        case .toggleCheckin(let id): await store.toggleCheckinTracker(id, trackerUri: uri)
        case .toggleArea(let area):
            if let area = at.areas.first(where: { $0.uri == area }) { store.toggleFolderMember(area, memberUri: uri) }
        case .createArea(let name): store.createFolder(["name": .string(name), "members": .array([.string(uri)])])
        }
        return true
    }

    private func readyPrivateSpace() async -> Bool {
        let spaces = tools.spaces
        switch PrivateSpaceReady(hasPersonal: spaces.personal != nil, online: tools.sync.online, supported: spaces.supported) {
        case .ready: return true
        case .refused(let why):
            tools.toasts.push(why, .error)
            return false
        case .make: return await spaces.ensurePersonalSpace() != nil
        }
    }

    // MARK: More

    /// A copy, with its own page in place of this one. A health one asks who can
    /// see it first; any other is never more visible than this one (D-35).
    func duplicate() {
        let tracker = tracker
        guard store.refuseFull() == nil else { return }
        guard tracker.spaceURI == nil else { return copy(nil) }
        let starts = tracker.tracker.visibility == .public ? store.defaultVisibility : .unlisted
        guard let ask = WhoCanSeeAsk(
            tracker.value, name: TrackerForm.copyName(tracker.tracker.name), starts: starts,
            linked: store.healthStanding(tracker).link != nil, action: "Duplicate"
        ) else { return copy(.init(visibility: starts)) }
        tools.router.overlays.askWhoCanSee(ask) { [weak self] in self?.copy($0) }
    }

    private func copy(_ who: WhoCanSeeAsk.Answer?) {
        let tracker = tracker
        guard let substrate = tracker.substrate else { return }
        var record = tracker.value
        record["name"] = .string(TrackerForm.copyName(tracker.tracker.name))
        guard let copy = store.copyTracker(substrate, record: record, source: nil, visibility: who?.visibility, heart: who?.heart,
                                           space: tracker.spaceURI) else { return }
        let usesHealth = store.healthStanding(tracker).link != nil
        let toast = tools.toasts.push(usesHealth ? HealthWords.duplicated(copy.tracker.name) : SettingsWords.duplicated(copy.tracker.name))
        tools.router.openTracker(copy.uri, replace: true, madeToast: toast)
    }

    func toggleArchive() {
        let tracker = tracker, name = SettingsWords.name(tracker)
        // No room for it past the free limit (D-43), and the store said so.
        guard store.toggleArchive(tracker).ok else { return }
        tools.toasts.push(SettingsWords.archived(name, !jsTruthy(tracker.value["archivedAt"])))
    }

    /// Leaves for Trackers, then deletes it, and what it saved to Apple Health
    /// first when that goes too.
    func delete(removingSaved: Bool = false) {
        let tracker = tracker, store = store, toasts = tools.toasts, did = store.did
        if removingSaved { store.removeSavedToHealth(from: uri) }
        isGoing = true
        tools.router.openTrackers()
        Task {
            await store.deleteTracker(tracker)
            guard store.did == did else { return }
            toasts.push(SettingsWords.deleted(SettingsWords.name(tracker)))
        }
    }

    // MARK: How it will look

    /// The board tile, the list row and the card, of the tracker as Save would
    /// leave it over the entries it already holds.
    func live(_ at: TrackerSettingsStanding, _ changes: TrackerSettingsDraft.Changes, now: Date) -> LivePreview {
        let t = spec(at, changes), entries = store.readEntries(for: uri)
        let context = ProjectContext(
            trackers: store.trackers, entriesByTracker: store.effectiveEntriesByTracker, now: now, partsState: store.partsState)
        let waits = store.privatePartsHold(for: at.tracker, entries: entries) != nil
        let flow = CheckinFlow(model: CheckinModel(cal: cal), words: DateWords(locale: locale, cal: cal), locale: locale, viewer: viewer)
        return LivePreview(
            tracker: t,
            tile: BoardTiles.tileModel(t, entries, now: now, ctx: context, device: health, viewer: viewer, cal: cal, locale: locale),
            subtitle: BoardTiles.rowReading(t, entries, now: now, ctx: context, device: health, viewer: viewer, cal: cal, locale: locale),
            cardValue: SettingsWords.cardStart(TrackerForm.kindOf(state.draft), t, entries: entries, flow: flow, now: now, cal: cal, viewer: viewer),
            details: BoardTiles.metricLines(
                t, entries, now: now, cal: cal, locale: locale,
                wait: waits ? { FieldPrivacy.metricReadsPrivate(t, $0) } : nil, viewer: viewer),
            isFilledIn: !Connections.hasConnection(t) && Connections.logsItself(t, device: health))
    }

    /// The tracker as Save would leave it.
    func spec(_ at: TrackerSettingsStanding, _ changes: TrackerSettingsDraft.Changes) -> TrackerRef {
        state.preview(at, changes)
    }
}
