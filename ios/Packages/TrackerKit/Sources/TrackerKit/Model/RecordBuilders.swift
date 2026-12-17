// The pure halves of `trackerService.js` (docs/ios/port/01-model.md §3.7,
// §3.9, §4.15): the record shapes the service writes, the project
// chokepoint (`stripLinkedDone`), the milestone toggle and
// `projectPercent`. Every builder takes `now` (`ISOTime.string(clock())`),
// so tests are deterministic. The network half, `TrackerService`, is 03's
// (Services/TrackerService.swift, 00 C-29).

import Foundation

public enum RecordBuilders {
    /// svc `createTracker`: `{ $type, visibility: "unlisted", ...fields,
    /// createdAt: now, updatedAt: now }` (fields win over both defaults; a
    /// removal in `fields` drops the key, as a JS `undefined` would).
    public static func serviceTracker(_ substrate: Substrate, fields: RecordPatch, now: String) -> TrackerValue {
        var raw: JSONObject = [
            "$type": .string(substrate.collection.nsid),
            "visibility": .string(TrackerVisibility.unlisted.rawValue),
        ]
        raw = fields.applied(to: raw)
        raw["createdAt"] = .string(now)
        raw["updatedAt"] = .string(now)
        return TrackerValue(raw: raw)
    }

    /// svc `updateTracker`: `{ ...existing, ...fields, $type, updatedAt: now }`
    /// (shallow; unknown keys kept).
    public static func updatedTracker(_ existing: TrackerValue, _ substrate: Substrate, fields: RecordPatch,
                                      now: String) -> TrackerValue {
        var value = existing.merged(with: fields)
        value.stampType(substrate)
        value.updatedAt = now
        return value
    }

    /// svc `logNumber`'s record: `$type`, `tracker`, `trackerKind: "number"`,
    /// `date`, `value`, `visibility`, `createdAt`, and `note` when non-empty
    /// (JS `if (note)`; not trimmed).
    public static func numberEntry(trackerUri: String, date: String, value: Int, note: String?,
                                   visibility: TrackerVisibility = .unlisted, now: String) -> EntryValue {
        var entry = EntryValue()
        entry.stampType()
        entry.tracker = trackerUri
        entry.trackerKind = .number
        entry.date = date
        entry.value = value
        entry.visibility = visibility
        entry.createdAt = now
        if let note, !note.isEmpty { entry.note = note }
        return entry
    }

    /// svc `appendEntry`'s input (list, dataset; R15).
    public struct AppendEntryInput: Sendable, Hashable {
        public var trackerUri: String
        public var substrate: Substrate
        public var date: String
        public var note: String?
        public var title: String?
        public var choice: String?
        public var fields: [FieldValue]?
        public var images: [EntryImage]?
        public var visibility: TrackerVisibility

        /// Explicit: a public struct's memberwise init is internal.
        public init(trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil,
                    choice: String? = nil, fields: [FieldValue]? = nil, images: [EntryImage]? = nil,
                    visibility: TrackerVisibility = .unlisted) {
            self.trackerUri = trackerUri
            self.substrate = substrate
            self.date = date
            self.note = note
            self.title = title
            self.choice = choice
            self.fields = fields
            self.images = images
            self.visibility = visibility
        }
    }

    /// svc `appendEntry`'s record: `value: 1` iff list (a dataset row has NO
    /// `value` key); `title`, `note`, `choice` iff non-empty; `fields` and
    /// `images` iff non-empty.
    public static func appendedEntry(_ input: AppendEntryInput, now: String) -> EntryValue {
        var entry = EntryValue()
        entry.stampType()
        entry.tracker = input.trackerUri
        entry.trackerKind = input.substrate
        entry.date = input.date
        entry.visibility = input.visibility
        entry.createdAt = now
        if input.substrate == .list { entry.value = 1 }
        if let title = input.title, !title.isEmpty { entry.title = title }
        if let note = input.note, !note.isEmpty { entry.note = note }
        if let choice = input.choice, !choice.isEmpty { entry.choice = choice }
        if let fields = input.fields, !fields.isEmpty { entry.fields = fields }
        if let images = input.images, !images.isEmpty { entry.images = images }
        return entry
    }

    /// The project chokepoint: every OBJECT element with a truthy
    /// `trackerUri` loses `done` and `doneAt` (a linked step's completion is
    /// derived, never stored). Other elements pass through untouched.
    public static func stripLinkedDone(_ milestones: [JSONValue]) -> [JSONValue] {
        milestones.map { m in
            guard var o = m.objectValue, jsTruthy(o["trackerUri"]) else { return m }
            o.removeValue(forKey: "done")
            o.removeValue(forKey: "doneAt")
            return .object(o)
        }
    }

    /// svc `toggleMilestone`'s mapper: the manual step whose `id` is `id`
    /// flips `done` (`!m.done`) and gains `doneAt: now`, or loses `doneAt`
    /// when it becomes not done. Linked steps, other ids and non-objects are
    /// unchanged.
    public static func toggledMilestones(_ milestones: [JSONValue], id: String, now: String) -> [JSONValue] {
        milestones.map { m in
            guard var o = m.objectValue,
                  let mid = o["id"]?.stringValue, JSText.utf8Equal(mid, id),
                  !jsTruthy(o["trackerUri"])
            else { return m }
            let done = !jsTruthy(o["done"])
            o["done"] = .bool(done)
            if done { o["doneAt"] = .string(now) } else { o.removeValue(forKey: "doneAt") }
            return .object(o)
        }
    }

    /// svc `projectPercent` over the project's value: weights `m.weight || 1`
    /// (JS truthiness, so 0 weighs 1); a linked step counts as done only when
    /// `resolveDone` answers exactly `true` (nil, indeterminate, counts in the
    /// total only); a manual one by `!!m.done`. 0 for no steps or no project.
    public static func projectPercent(_ project: TrackerValue?,
                                      resolveDone: ((Milestone) -> Bool?)? = nil) -> Double {
        guard let list = project?.milestonesRaw, !list.isEmpty else { return 0 }
        func weight(_ m: JSONValue) -> Double {
            let w = m.objectValue?["weight"]
            return jsTruthy(w) ? jsNumber(w) : 1
        }
        func isDone(_ m: JSONValue) -> Bool {
            guard let o = m.objectValue else { return false }
            let step = Milestone(raw: o)
            if step.isLinked { return resolveDone?(step) == true }
            return jsTruthy(o["done"])
        }
        let total = list.reduce(0) { $0 + weight($1) }
        let done = list.filter(isDone).reduce(0) { $0 + weight($1) }
        return jsTruthy(.double(total)) ? done / total : 0
    }
}
