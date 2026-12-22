// Connecting a number tracker to another app, or changing how it counts, in
// its settings (docs/ios/port/12-screens-trackers.md §10.9;
// `src/hooks/useConnectionEditor.js`). Pure: a save comes back as the writes
// to make (how it is counted, then the connection, then the import) and what
// to say once they are made.

import Foundation

/// A tracker as the connection section reads it: what it counts now, and what
/// it holds.
public struct ConnectionStanding: Sendable {
    public let tracker: TrackerRef
    public let isConnected: Bool
    /// The stored config, a leftover one of a disconnected tracker included.
    public let connection: ConnectionConfig?
    /// The days it has, and those logged by hand.
    public let count: Int
    public let handCount: Int
    /// The days a save leaves as they are (`ConnectionForm.keptDays`).
    public let kept: Int
    /// Whether it can be connected, and why not. "again" when every day it has
    /// was counted from another app.
    public let offer: ConnectOffer
    /// The precision it stores at now. A measured amount stores its base
    /// unit's, which means nothing for the source's records: connecting it
    /// starts from whole numbers.
    public let storedScale: Int

    /// `entries` nil: `entryCount` days, all taken as logged by hand and kept.
    public init(_ tracker: TrackerRef, entries: [EntryRef]?, entryCount: Int = 0, now: Date, cal: JSCalendar) {
        let connected = Connections.hasConnection(tracker), connection = tracker.value["connection"]?.objectValue.map { ConnectionConfig(raw: $0) }
        self.tracker = tracker
        self.connection = connection
        isConnected = connected
        count = entries?.count ?? entryCount
        handCount = entries?.count { !jsTruthy($0.value["auto"]) } ?? entryCount
        kept = entries.map { ConnectionForm.keptDays($0, connected ? connection : nil, now: now, cal: cal) } ?? entryCount
        offer = isConnected ? ConnectOffer(can: true, why: "") : ConnectionForm.connectOffer(tracker, count, handCount: handCount)
        storedScale = Figures.isMeasured(FigureHolder(tracker)) ? 0 : Self.scale(tracker.value)
    }

    /// Connecting it again.
    public var isAgain: Bool { !isConnected && offer.why == "again" }
    /// It has counted days, so where it counts from is fixed.
    public var isLocked: Bool { isConnected && ConnectionForm.sourceLocked(count) }
    /// There are days it won't count again, so the precision stays.
    public var scaleFixed: Bool { kept > 0 }

    /// `Number(value.scale) || 0`.
    static func scale(_ value: JSONObject) -> Int { Int(exactly: jsNumber(value["scale"])) ?? 0 }
}

/// How a tracker is counted from a save on: a number of records in their own
/// words. A goal and metrics only when the save re-wrote them (a measured
/// amount's leave its base unit, D-24; another precision, D-30).
public struct ConnectionShape: Sendable, Hashable {
    public var unit: String
    public var scale: Int
    public var goal: Goal?
    public var metrics: [MetricDef]?

    public init(unit: String, scale: Int, goal: Goal? = nil, metrics: [MetricDef]? = nil) {
        self.unit = unit
        self.scale = scale
        self.goal = goal
        self.metrics = metrics
    }
}

public struct ConnectionEditorState: Sendable, Hashable {
    /// The tracker it is open on; another one starts afresh.
    public private(set) var uri: String?
    public private(set) var isEditing = false
    public private(set) var draft: ConnectionDraft?
    public private(set) var unit = ""
    /// Once typed, the unit no longer follows the source and the metric.
    public private(set) var unitTyped = false
    /// The precision chosen for a total; `saveScale` is what is written.
    public var scale = 0
    /// Also bring in past history on save.
    public var importsPast = false
    public private(set) var isSaving = false

    public init(uri: String? = nil) { self.uri = uri }

    /// The page shows `uri` now.
    public mutating func show(_ uri: String?) {
        guard uri != self.uri else { return }
        self = ConnectionEditorState(uri: uri)
    }

    // MARK: - The form

    /// Opens on a copy of the stored config, or a fresh count.
    public mutating func begin(_ at: ConnectionStanding) {
        uri = at.tracker.uri
        draft = ConnectionForm.editableConnection(at.connection)
        // Counting records starts in the source's words, not the old unit's.
        unit = at.isConnected ? Analytics.truthyString(at.tracker.value["unit"]) ?? "" : ""
        unitTyped = false
        scale = at.storedScale
        importsPast = false
        isEditing = true
    }

    public mutating func cancel() {
        isEditing = false
        importsPast = false
    }

    /// The form's other fields: what it reads, its date, its conditions.
    public mutating func edit(_ draft: ConnectionDraft) { self.draft = draft }

    public mutating func setUnit(_ unit: String) {
        self.unit = unit
        unitTyped = true
    }

    public mutating func pickSource(_ collection: String?) { follow(ConnectionForm.chooseSource(draft, collection)) }
    public mutating func pickMetric(_ metric: ConnectionMetric) { follow(ConnectionForm.chooseMetric(draft, metric)) }

    /// The unit follows a source or a metric until one is typed.
    private mutating func follow(_ after: ConnectionDraft) {
        if !unitTyped { unit = ConnectionForm.followUnit(unit, before: draft, after: after) }
        draft = after
    }

    // MARK: - What a save would do

    /// The save also sets how it is counted: a first connection, a new source
    /// with nothing counted, or another way of counting (the days since it was
    /// connected are counted again).
    public func shapes(_ at: ConnectionStanding) -> Bool {
        !at.isConnected || (draft != nil && ConnectionForm.changesSource(at.connection, draft)) || ConnectionForm.metricChanged(at.connection, draft)
    }

    /// The precision the save writes.
    public func saveScale(_ at: ConnectionStanding) -> Int {
        let metric = draft.map { ConnectionMetric(rawValue: $0.metricRaw) } ?? .count
        return ConnectionForm.shapeScale(metric, scale, storedScale: at.storedScale, kept: at.kept)
    }

    /// It counts differently from the stored one.
    public func isChanged(_ at: ConnectionStanding) -> Bool { draft != nil && ConnectionForm.definitionChanged(at.connection, draft) }

    /// Something here would be lost by leaving.
    public func isDirty(_ at: ConnectionStanding) -> Bool {
        isEditing && (isChanged(at) || importsPast || (shapes(at) && unitTyped))
    }

    /// What stops Save; `""` when nothing.
    public var blocker: String { draft.map { ConnectionForm.connectionBlocker($0) } ?? "" }

    // MARK: - Saving

    public enum Save: Sendable, Hashable {
        /// One is being written already.
        case busy
        /// The toast.
        case blocked(String)
        case write(Write)
    }

    /// In this order: `patch` (nil when nothing changes), `connection`, then
    /// `backfillWithFeedback` when `importsPast` (it reads the config just
    /// written). The settings draft takes `connection` and `shape`.
    public struct Write: Sendable, Hashable {
        public let patch: RecordPatch?
        public let connection: ConnectionConfig
        public let shape: ConnectionShape?
        public let importsPast: Bool
        private let toast: Toast

        fileprivate enum Toast: Sendable, Hashable { case first, same, changed(since: String) }

        fileprivate init(patch: RecordPatch?, connection: ConnectionConfig, shape: ConnectionShape?, importsPast: Bool, toast: Toast) {
            self.patch = patch
            self.connection = connection
            self.shape = shape
            self.importsPast = importsPast
            self.toast = toast
        }

        /// Said once it is written; `online` as the device is then.
        public func words(online: Bool) -> String {
            switch toast {
            case .first where importsPast: "Connected. Bringing in past history…"
            case .first: online ? "Connected. It logs itself from now on." : "Connected. It starts counting once you're back online."
            case .same: importsPast ? "Saved. Bringing in past history…" : "Saved."
            case .changed where importsPast: "Saved. Counting the past again…"
            case .changed(let since): since.isEmpty ? "Saved. It counts the new way from now on." : "Saved. It counts the new way from \(since)."
            }
        }
    }

    public static let disconnected = "Disconnected. What it counted stays."

    public mutating func save(_ at: ConnectionStanding, online: Bool, viewer: UnitsViewer, dates: Dates) -> Save {
        guard !isSaving else { return .busy }
        let why = ConnectionForm.connectionBlocker(draft)
        guard why.isEmpty, let connection = Connections.cleanConnection(draft) else {
            return .blocked("\(why.isEmpty ? "Pick where it counts from" : why).")
        }
        var shape = shapes(at) ? ConnectionShape(unit: JSText.trim(unit), scale: saveScale(at)) : nil
        let patch = shape.map { Self.patch(at.tracker, $0, viewer: viewer) }
        shape = patch?.shape
        isSaving = true
        let toast: Write.Toast = !at.isConnected ? .first
            : ConnectionForm.definitionChanged(at.connection, connection) ? .changed(since: dates.shortDate(at.connection?.connectedAt)) : .same
        return .write(Write(patch: patch.flatMap { $0.patch.isEmpty ? nil : $0.patch }, connection: connection, shape: shape,
                            importsPast: importsPast && online, toast: toast))
    }

    /// The writes are made (or one failed, and the form stays as it was).
    public mutating func saved(_ ok: Bool) {
        isSaving = false
        if ok { cancel() }
    }

    /// Only what changes, with the figures that move, and the shape with them.
    private static func patch(_ t: TrackerRef, _ shape: ConnectionShape, viewer: UnitsViewer) -> (patch: RecordPatch, shape: ConnectionShape) {
        let v = t.value
        var patch = RecordPatch(), shape = shape
        if (Analytics.truthyString(v["inputMethod"]) ?? "value") != "value" { patch.setJSON("inputMethod", "value") }
        if !JSText.utf8Equal(Analytics.truthyString(v["unit"]) ?? "", shape.unit) { patch.setJSON("unit", shape.unit.isEmpty ? nil : .string(shape.unit)) }
        let from = ConnectionStanding.scale(v), to = shape.scale
        if from != to { patch.setJSON("scale", .int(to)) }

        let holder = FigureHolder(t), measured = Figures.isMeasured(holder)
        // A measured amount stops measuring (D-24): its figures will be the
        // source's, so what it stored in the base unit keeps the figure its
        // owner read ("20 km" a week becomes 20 a week) at the new precision.
        // A free amount kept at another one keeps its figures too (D-30).
        guard measured || patch.touches("scale") else { return (patch, shape) }
        let read: (Double) -> Double? = measured
            ? { toStored(Figures.storedToDisplayNumber(holder, $0, FigureOpts(owner: true), viewer: viewer) ?? 0, scale: to).map(Double.init) }
            : { toStored(fromStored($0, scale: from), scale: to).map(Double.init) }

        if let goal = v["goal"]?.objectValue, jsTruthy(goal["type"]), !Units.isString(goal["basis"], "count") {
            shape.goal = GoalPace.mapGoalFigures(Goal(raw: goal), read)
            patch.set("goal", shape.goal)
        }
        // A target on the amount moves with it; a count's is a whole number of
        // days and stays.
        if let metrics = v["metrics"]?.arrayValue {
            var moved = false
            let next = metrics.map { m -> JSONValue in
                guard var o = m.objectValue, Units.isString(o["basis"], "value"), !Units.isString(o["aggregation"], "count"),
                      var goal = o["goal"]?.objectValue, !Units.isNullish(goal["targetValue"]) else { return m }
                let target = jsNumber(goal["targetValue"])
                guard target.isFinite || !measured else { return m }
                moved = true
                goal["targetValue"] = number(read(target.isFinite ? target : 0))
                o["goal"] = .object(goal)
                return .object(o)
            }
            if moved {
                shape.metrics = next.compactMap { $0.objectValue.map { MetricDef(raw: $0) } }
                patch.setJSON("metrics", .array(next))
            }
        }
        guard measured else { return (patch, shape) }
        patch.remove("dimension")
        patch.remove("unitOverride")
        // An add pick is a step: it moves as a difference (a °F step is right).
        if let presets = v["presets"]?.arrayValue, !presets.isEmpty {
            patch.setJSON("presets", .array(presets.map { p in
                guard var o = p.objectValue, !Units.isNullish(o["value"]) else { return p }
                let value = read(jsNumber(o["value"])) ?? 0
                o["value"] = number(Units.isString(o["op"], "add") ? value - (read(0) ?? 0) : value)
                return .object(o)
            }))
        }
        if var entry = v["entry"]?.objectValue, !Units.isNullish(entry["min"]) || !Units.isNullish(entry["max"]) {
            for k in ["min", "max"] where !Units.isNullish(entry[k]) && jsNumber(entry[k]).isFinite { entry[k] = number(read(jsNumber(entry[k]))) }
            patch.setJSON("entry", .object(entry))
        }
        return (patch, shape)
    }

    private static func number(_ v: Double?) -> JSONValue { v.map { n in Int(exactly: n).map(JSONValue.int) ?? .double(n) } ?? .null }
}
