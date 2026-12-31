// A tracker's settings as one form with one Save
// (docs/ios/port/12-screens-trackers.md §10.11, §13;
// `src/hooks/useTrackerSettings.js`). The page edits a draft with the editors
// New tracker uses, plus the check-ins that ask for it, its areas and what it
// posts. Nothing is written until Save, which comes back as the writes to
// make, in order, and holds only what changed.

import Foundation

/// The tracker as it is stored now, and what its settings read beside it.
public struct TrackerSettingsStanding: Sendable {
    public let tracker: TrackerRef
    /// What is fixed once it is logged.
    public let locks: Locks
    /// The check-ins that ask for it.
    public let checkins: [String]
    /// The areas it can be in (`TrackerForm.folderChoices`), and those of them
    /// that hold it, read with their private parts.
    public let areas: [FolderRef]
    public let inAreas: [String]
    /// How many of its rows hold a route, so Routes can say where they stay.
    public let routedCount: Int
    /// Spaces work here.
    public let privateOffered: Bool

    /// `holding`: the areas it is in (`Areas.areasWith`), parts joined.
    public init(_ tracker: TrackerRef, entries: [EntryRef], checkins: [CheckinDef], areas: [FolderRef], holding: [FolderRef], privateOffered: Bool) {
        self.tracker = tracker
        self.privateOffered = privateOffered
        self.areas = areas
        locks = TrackerForm.locks(for: tracker, count: entries.count)
        self.checkins = TrackerForm.checkinsWith(checkins, tracker.uri)
        let held = Set(holding.map(\.uri))
        inAreas = areas.map(\.uri).filter(held.contains)
        routedCount = Workout.routesOf(tracker) == nil ? 0 : entries.count { FieldPrivacy.routeOf($0) != nil }
    }

    public var isInSpace: Bool { Drafts.nonBlank(tracker.space) != nil }

    /// A form's or a scorecard's stored columns' keys, and a form's totals'.
    public var storedKeys: Set<String> {
        keys("fields", or: "roundFields")
    }

    public var storedTotals: Set<String> { keys("rollups") }

    /// A form's stored columns: one a workout turns off and on again is its
    /// stored self.
    public var storedFields: [FieldDef] { tracker.substrate == .dataset ? columns : [] }
    /// Their own visibility, by key.
    public var storedVisibility: [String: FieldVisibility] {
        storedFields.reduce(into: [:]) { out, f in
            if let key = Analytics.truthyString(f.raw["key"]) { out[key] = FieldPrivacy.ownFieldVisibility(f) }
        }
    }

    /// Its routes as stored; nil for off.
    public var storedRoutes: RouteVisibility? { Workout.routesOf(tracker) }

    private var columns: [FieldDef] { (tracker.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue.map { FieldDef(raw: $0) } } }

    private func keys(_ list: String, or other: String? = nil) -> Set<String> {
        let rows = jsTruthy(tracker.value[list]) ? tracker.value[list] : other.flatMap { tracker.value[$0] }
        return Set((rows?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue })
    }
}

public struct TrackerSettingsDraft: Sendable, Hashable {
    /// The stored tracker the form was last loaded from.
    public private(set) var stored: TrackerRef
    /// The draft it was opened as, and as it is edited.
    public private(set) var initial: TrackerDraft
    public var draft: TrackerDraft { didSet { if draft.goal != oldValue.goal { goalUntouched = false } } }
    public private(set) var goalBase: Goal?
    /// Another one starts the goal form over: it keeps its own figures.
    public private(set) var goalKey = 0
    /// The draft still holds the stored goal, so the goal form's first read of
    /// it is the baseline (`normalizeGoal`).
    private var goalUntouched = true
    public private(set) var shareBase: ShareConfig
    public var share: ShareConfig
    /// The check-ins and areas chosen; nil as stored.
    public var checkinPick: PickedIDs?
    public var areaPick: PickedIDs?
    /// An area made on Save, with it inside.
    public var newArea = ""
    public private(set) var isSaving = false

    public init(_ t: TrackerRef, viewer: UnitsViewer, cal: JSCalendar) {
        stored = t
        initial = TrackerForm.draftFromTracker(t, viewer: viewer, cal: cal)
        draft = initial
        goalBase = initial.goal
        shareBase = Self.share(of: t)
        share = shareBase
    }

    // MARK: - Following the store

    /// The page's tracker, each time the store hands one over. Another tracker
    /// opens on its own; the same one is read again only while nothing is
    /// unsaved, its column rows keeping their ids. A resync's copy with the
    /// same content only moves the baseline. What an entry that arrived while
    /// the form is open fixes goes back to the record's own first
    /// (`TrackerForm.lockedDraft`).
    public mutating func follow(_ at: TrackerSettingsStanding, viewer: UnitsViewer, cal: JSCalendar) {
        guard at.tracker.uri == stored.uri else { return load(at.tracker, viewer: viewer, cal: cal) }
        if !isSaving, let held = TrackerForm.lockedDraft(initial, draft, at.tracker, at.locks, goalBase: goalBase, system: viewer.system, cal: cal) {
            draft = held
        }
        guard at.tracker != stored, !isSaving, !changes(at, system: viewer.system, cal: cal).any else { return }
        if TrackerForm.sameValue(.object(stored.value), .object(at.tracker.value)), Drafts.nonBlank(stored.space) == Drafts.nonBlank(at.tracker.space) {
            stored = at.tracker
        } else {
            load(at.tracker, viewer: viewer, cal: cal)
        }
    }

    /// Reads the form again from `t`: Discard, and after a Save.
    public mutating func load(_ t: TrackerRef, viewer: UnitsViewer, cal: JSCalendar) {
        let fresh = TrackerForm.draftFromTracker(t, viewer: viewer, cal: cal)
        let next = t.uri == stored.uri ? TrackerForm.keepRowIds(draft, fresh) : fresh
        if !TrackerSettings.goalEquals(draft.goal, next.goal) { goalKey += 1 }
        stored = t
        initial = next
        draft = next
        goalBase = next.goal
        goalUntouched = true
        shareBase = Self.share(of: t)
        share = shareBase
        checkinPick = nil
        areaPick = nil
        newArea = ""
    }

    /// `shareOf(t)`: every part of it named.
    private static func share(of t: TrackerRef) -> ShareConfig {
        let sh = t.value["share"]?.objectValue ?? [:]
        let every = jsNumber(sh["every"])
        func or(_ v: JSONValue?, _ fallback: JSONValue) -> JSONValue { v.flatMap { jsTruthy($0) ? $0 : nil } ?? fallback }
        return ShareConfig(raw: [
            "enabled": .bool(jsTruthy(sh["enabled"])),
            "every": every.isNaN || every == 0 ? 1 : Int(exactly: every).map(JSONValue.int) ?? .double(every),
            "includeStreak": .bool(sh["includeStreak"] != .bool(false)),
            "message": or(sh["message"], ""),
            "trigger": or(sh["trigger"], "cadence"),
        ])
    }

    // MARK: - The goal and the connection

    /// The goal form reads a goal back in its own words as it opens (a default
    /// scope, an explicit direction). For the stored goal, untouched, that read
    /// is the baseline, not an edit; after a change of kind it is an edit.
    public mutating func normalizeGoal(_ goal: Goal?) {
        let untouched = goalUntouched && draft.goal != nil
        draft.goal = goal
        guard untouched else { return }
        goalBase = goal
        goalUntouched = true
    }

    /// Connecting and disconnecting write at once: the draft and its baseline
    /// follow both, without dropping anything else being edited. One that logs
    /// itself measures nothing (its figures are in the source's own units,
    /// D-24); a goal re-written with it starts the goal form over.
    public mutating func adoptConnection(_ connection: ConnectionConfig?, shape: ConnectionShape? = nil) {
        let connection = connection.flatMap { jsTruthy($0.raw["collection"]) ? $0 : nil }
        func follow(_ d: TrackerDraft) -> TrackerDraft {
            var next = d
            next.connection = connection
            if connection != nil {
                next.config.dimension = nil
                next.config.unitPick = nil
            }
            guard let shape else { return next }
            next.inputMethod = .value
            next.config.unit = shape.unit.isEmpty ? nil : shape.unit
            next.config.scale = shape.scale
            if let goal = shape.goal { next.goal = goal }
            if let metrics = shape.metrics { next.metrics = metrics }
            return next
        }
        initial = follow(initial)
        draft = follow(draft)
        if let goal = shape?.goal {
            goalBase = goal
            goalUntouched = true
            goalKey += 1
        }
    }

    public mutating func clearConnection() { adoptConnection(nil) }

    // MARK: - What changed

    public struct Changes: Sendable, Hashable {
        /// `TrackerForm.settingsPatch`: only what differs, what is locked held.
        public var fields: RecordPatch
        public var goal: Bool
        /// The goal the Save writes, at the precision the record is left with
        /// (`TrackerForm.settingsGoal`); nil for none.
        public var goalTo: Goal?
        public var visibility: Bool
        public var engagement: Bool
        public var share: Bool
        public var steps: Bool
        /// The check-ins and areas to flip.
        public var checkins: [String]
        public var areas: [String]
        /// The new area's name; `""` for none.
        public var newArea: String

        public var any: Bool {
            !fields.isEmpty || goal || visibility || engagement || share || steps || !checkins.isEmpty || !areas.isEmpty || !newArea.isEmpty
        }
    }

    public func changes(_ at: TrackerSettingsStanding, system: UnitSystem, cal: JSCalendar) -> Changes {
        let goal = TrackerForm.settingsGoal(initial, draft, at.tracker, at.locks, goalBase: goalBase, system: system, cal: cal)
        return Changes(
            fields: TrackerForm.settingsPatch(initial, draft, at.tracker, at.locks, system: system, cal: cal),
            goal: goal.changed,
            goalTo: goal.goal,
            visibility: !at.isInSpace && (draft.visibility ?? .unlisted) != (initial.visibility ?? .unlisted),
            // As its viewers read it: no mode of its own is Everyone.
            engagement: Engagement.effective(raw: draft.engagement) != Engagement.effective(raw: initial.engagement),
            share: !TrackerForm.sameValue(share.json, shareBase.json),
            steps: at.tracker.substrate == .project && initial.config.milestones != draft.config.milestones,
            checkins: TrackerForm.membershipToggles(before: at.checkins, after: checkins(at)),
            areas: TrackerForm.membershipToggles(before: at.inAreas, after: areas(at)),
            newArea: Self.areaName(newArea))
    }

    public func checkins(_ at: TrackerSettingsStanding) -> [String] { checkinPick?.ids ?? at.checkins }
    public func areas(_ at: TrackerSettingsStanding) -> [String] { areaPick?.ids ?? at.inAreas }

    static func areaName(_ name: String) -> String { JSText.trim(JSText.clampText(JSText.trim(name), graphemes: 100, bytes: 200)) }

    /// What stops Save; `""` when nothing.
    public func blocker(_ at: TrackerSettingsStanding, cal: JSCalendar) -> String {
        TrackerForm.settingsBlocker(
            draft, storedKeys: at.storedKeys,
            privacy: ColumnPrivacy(visibility: draft.visibility ?? .unlisted, inSpace: at.isInSpace, privateOffered: at.privateOffered), cal: cal)
    }

    /// The stored parts a Save would remove, and the metrics it would break.
    public func removed(_ at: TrackerSettingsStanding, viewer: UnitsViewer) -> RemovedParts {
        TrackerForm.removedParts(at.tracker, draft, viewer: viewer)
    }

    // MARK: - Saving

    /// One write of a Save, in the order given. A failed `readyPrivateSpace`
    /// writes nothing after it.
    public enum Write: Sendable, Hashable {
        case readyPrivateSpace
        case update(RecordPatch)
        case toggleCheckin(String)
        case toggleArea(String)
        case createArea(String)
    }

    public enum Save: Sendable, Hashable {
        /// Nothing changed, or one is being written.
        case nothing
        /// The toast.
        case blocked(String)
        /// Stored columns or totals would go: ask first, then `confirmed`.
        case ask(RemovedParts)
        case write([Write])
    }

    public static let savedWords = "Saved"

    public mutating func save(_ at: TrackerSettingsStanding, confirmed: Bool, viewer: UnitsViewer, cal: JSCalendar) -> Save {
        let changes = changes(at, system: viewer.system, cal: cal), blocker = blocker(at, cal: cal)
        guard !isSaving, changes.any else { return .nothing }
        guard blocker.isEmpty else { return .blocked("\(blocker).") }
        let removed = removed(at, viewer: viewer)
        if !confirmed, !(removed.columns.isEmpty && removed.totals.isEmpty) { return .ask(removed) }

        let v = at.tracker.value
        var patch = changes.fields
        if changes.goal { patch.set("goal", changes.goalTo) }
        if changes.visibility { patch.set("visibility", draft.visibility == .public ? TrackerVisibility.public : .unlisted) }
        // Always a real mode: viewers can't read your account's default, so
        // "inherit" would leave the tracker open to everyone.
        if changes.engagement { patch.set("engagement", Engagement.toSave(draft.engagement)) }
        if changes.share { patch.set("share", share) }
        if changes.steps {
            let steps = (v["milestones"]?.arrayValue ?? []).compactMap { $0.objectValue.map { Milestone(raw: $0) } }
            patch.setJSON("milestones", .array(TrackerForm.mergeMilestones(stored: steps, rows: draft.config.milestones ?? [], opened: initial.config.milestones ?? []).map(\.json)))
        }

        var writes: [Write] = needsPrivateSpace(at, patch) ? [.readyPrivateSpace] : []
        if !patch.isEmpty { writes.append(.update(patch)) }
        writes += changes.checkins.map(Write.toggleCheckin)
        let offered = Set(at.areas.map(\.uri))
        writes += changes.areas.filter(offered.contains).map(Write.toggleArea)
        if !changes.newArea.isEmpty { writes.append(.createArea(changes.newArea)) }
        isSaving = true
        return .write(writes)
    }

    /// The writes are made: the form reads the tracker as it is now.
    public mutating func saved(_ fresh: TrackerRef?, viewer: UnitsViewer, cal: JSCalendar) {
        isSaving = false
        if let fresh { load(fresh, viewer: viewer, cal: cal) }
    }

    /// One failed, or your private space couldn't be made: the edits stay.
    public mutating func saveStopped() { isSaving = false }

    /// A column made private, or a workout's routes moved there, needs your
    /// private space before anything is written.
    private func needsPrivateSpace(_ at: TrackerSettingsStanding, _ patch: RecordPatch) -> Bool {
        guard !at.isInSpace else { return false }
        let was = Set(at.storedPrivateKeys)
        let column = (patch.values["fields"]?.arrayValue ?? []).contains { f in
            Units.isString(f.objectValue?["visibility"], "private") && !was.contains(f.objectValue?["key"]?.stringValue ?? "")
        }
        let routes = Units.isString(patch.values["routes"]?.objectValue?["visibility"], "private") && at.storedRoutes != .private
        return column || routes
    }

    /// The tracker as Save would leave it.
    public func preview(_ at: TrackerSettingsStanding, _ changes: Changes) -> TrackerRef {
        TrackerForm.previewTracker(at.tracker, draft, fields: changes.fields, goal: changes.goalTo, opened: initial.config.milestones ?? [])
    }

    // MARK: - Leaving

    public enum Leaving: Sendable, Hashable {
        /// The page's edits: one draft across its sections.
        case page
        /// A connection being edited, which only its own section keeps.
        case connection
    }

    /// What a move away asks; nil to go. `within`: to another section of the
    /// same tracker's settings.
    public static func leaving(dirty: Bool, connectionDirty: Bool, within: Bool) -> Leaving? {
        if connectionDirty && (within || !dirty) { return .connection }
        return connectionDirty || (dirty && !within) ? .page : nil
    }
}

extension TrackerSettingsStanding {
    var storedPrivateKeys: [String] {
        (tracker.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
            .filter { FieldPrivacy.ownFieldVisibility(FieldDef(raw: $0)) == .private }.compactMap { $0["key"]?.stringValue }
    }
}

/// Before a write that keeps values in your private space for the first time
/// (D-26): it is made on demand, over the network, never by the store
/// (`readyPrivateSpace`).
public enum PrivateSpaceReady: Sendable, Hashable {
    case ready
    /// The error toast; nothing is written.
    case refused(String)
    /// `SpaceStore.ensurePersonalSpace()`, which says why when it fails.
    case make

    /// `PRIVATE_SPACE_OFFLINE`.
    public static let offline = "You're offline. A private space is made the first time you use one, so try again when you're back."
    /// `PRIVATE_SPACE_UNAVAILABLE`.
    public static let unavailable = "Private spaces aren’t available here, so no column can be made private."

    public init(hasPersonal: Bool, online: Bool, supported: Bool) {
        self = hasPersonal ? .ready : !online ? .refused(Self.offline) : !supported ? .refused(Self.unavailable) : .make
    }
}
