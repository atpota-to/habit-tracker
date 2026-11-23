// The pure halves of services/trackerService.js (01 §3.7 to §3.11, §4.15):
// the records its writers build, and what it does to a project's steps.
// The halves that talk to the PDS are `Services/TrackerService.swift`
// (00 C-29).
//
// Every builder takes `now`, an ISO timestamp (`ISOTime.string`), where the
// JS reads the clock, so a test names the moment.
//
// Each is checked against the JS function itself, run with an agent that
// keeps what it is handed (`js-model-builders.json`).

/// trackerService.js's record shapes and milestone rules.
public enum RecordBuilders {
    // MARK: Trackers

    /// trackerService.js#createTracker's record:
    /// `{ $type, visibility: 'unlisted', ...fields, createdAt: now, updatedAt: now }`.
    ///
    /// `visibility` is the one default a writer of this layer adds (01 §0
    /// fact 8), and `fields` may set another, or remove it. `createdAt` and
    /// `updatedAt` are always `now`, whatever `fields` holds.
    ///
    /// `$type` is the substrate's collection, set last. The JS sets it
    /// first, so a `$type` among its `fields` would be written over the
    /// real one; no caller passes one, and here none can (01 §3.8).
    public static func serviceTracker(_ substrate: Substrate, fields: RecordPatch, now: String) -> TrackerValue {
        var raw = fields.applied(to: ["visibility": .string(TrackerVisibility.unlisted.rawValue)])
        raw["createdAt"] = .string(now)
        raw["updatedAt"] = .string(now)
        var tracker = TrackerValue(raw: raw)
        tracker.stampType(substrate)
        return tracker
    }

    /// trackerService.js#updateTracker's record:
    /// `{ ...existing, ...fields, $type, updatedAt: now }`.
    ///
    /// Shallow: a value of `fields` replaces the old one whole, a nested
    /// object (`goal`, `share`) included, and a removal takes the key out.
    /// Every key of `existing` that `fields` does not name stays, the ones
    /// this app does not know among them. `createdAt` is not touched.
    public static func updatedTracker(_ existing: TrackerValue, _ substrate: Substrate, fields: RecordPatch, now: String) -> TrackerValue {
        var tracker = existing.merged(with: fields)
        tracker.updatedAt = now
        tracker.stampType(substrate)
        return tracker
    }

    // MARK: Entries

    /// trackerService.js#logNumber's record: a number tracker's day, which
    /// is written at `deterministicEntryRkey(trackerUri:date:)`.
    ///
    /// `value` is already scaled (a toggle is 1 or 0). `visibility` is the
    /// tracker's own at the time of writing. `note` is written when it is
    /// not empty, as it is: a note of spaces is kept (JS `if (note)`).
    ///
    /// The record is built whole, so logging a day again drops anything
    /// else the old entry held (01 §3.9), and it has no `updatedAt`: the
    /// entry lexicon declares none.
    public static func numberEntry(
        trackerUri: String, date: String, value: Int, note: String?, visibility: TrackerVisibility = .unlisted, now: String
    ) -> EntryValue {
        var entry = EntryValue()
        entry.tracker = trackerUri
        entry.trackerKind = .number
        entry.date = date
        entry.value = value
        entry.visibility = visibility
        entry.createdAt = now
        if let note, !note.isEmpty { entry.note = note }
        entry.stampType()
        return entry
    }

    /// What trackerService.js#appendEntry is handed: an entry of a list or
    /// a dataset, written at a fresh TID.
    public struct AppendEntryInput: Sendable {
        public var trackerUri: String
        public var substrate: Substrate
        public var date: String
        public var note: String?
        public var title: String?
        public var choice: String?
        /// A dataset row's cells.
        public var fields: [FieldValue]?
        public var images: [EntryImage]?
        public var visibility: TrackerVisibility

        public init(
            trackerUri: String, substrate: Substrate, date: String, note: String? = nil, title: String? = nil, choice: String? = nil,
            fields: [FieldValue]? = nil, images: [EntryImage]? = nil, visibility: TrackerVisibility = .unlisted
        ) {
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

    /// trackerService.js#appendEntry's record.
    ///
    /// `value` goes by the substrate (R15): 1 for a list, and **no key**
    /// for a dataset, whose row is in `fields`. `title`, `note` and
    /// `choice` are written when not empty, `fields` and `images` when they
    /// have an item.
    ///
    /// The JS has no branch for the other substrates, and neither has
    /// this: a time session or a game's match built here would have no
    /// `value`. The store writes those itself (01 §3.7).
    public static func appendedEntry(_ input: AppendEntryInput, now: String) -> EntryValue {
        var entry = EntryValue()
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
        entry.stampType()
        return entry
    }

    // MARK: A project's steps

    /// trackerService.js#stripLinkedDone: `done` and `doneAt` taken off
    /// every linked step, the ones with a truthy `trackerUri`. A linked
    /// step is done when its tracker's goal is met, worked out at each
    /// reading and never stored (01 §0 fact 9). Every other item passes
    /// through as it is, the ones that are not objects included.
    ///
    /// Every write of a project's steps goes through this. The store's
    /// function of the same name is the same mapper.
    public static func stripLinkedDone(_ milestones: [JSONValue]) -> [JSONValue] {
        milestones.map { item in
            guard case .object(var step) = item, jsTruthy(step["trackerUri"]) else { return item }
            step.removeValue(forKey: "done")
            step.removeValue(forKey: "doneAt")
            return .object(step)
        }
    }

    /// trackerService.js#toggleMilestone's mapper: the steps with the step
    /// of this `id` ticked or un-ticked.
    ///
    /// A manual step with the id gets `done` turned over (by JS truthiness)
    /// and `doneAt` set to `now`, or removed when it is no longer done.
    /// A linked step is left as it is: its completion is derived. So is
    /// every step with another id, and every item that is no object.
    ///
    /// The JS throws on a `null` in the list. Here it passes through.
    public static func toggledMilestones(_ milestones: [JSONValue], id: String, now: String) -> [JSONValue] {
        milestones.map { item in
            guard case .object(var step) = item,
                  let stepID = step["id"]?.stringValue, JSText.utf8Equal(stepID, id),
                  !jsTruthy(step["trackerUri"])
            else { return item }
            let done = !jsTruthy(step["done"])
            step["done"] = .bool(done)
            step["doneAt"] = done ? .string(now) : nil
            return .object(step)
        }
    }

    /// trackerService.js#projectPercent: how much of a project is done, 0
    /// to 1, by weight.
    ///
    /// A step weighs `weight || 1`: 1 when it has none, or a weight of 0. A
    /// manual step is done by its `done` (truthiness). A linked step is
    /// done when `resolveDone` says true: nil from it is "not known", which
    /// counts toward the whole and never toward the done part, and so does
    /// a linked step when there is no `resolveDone`. No steps is 0.
    ///
    /// The store has a `projectPercent` of its own, which also says how
    /// many steps are not known (02 §2.14). This is the service's.
    ///
    /// For a record that is not well formed this answers as the JS does.
    /// A negative weight is subtracted. A weight that is not a number is
    /// joined on as text, as JS `+` joins one (`0 + "2" + 1` is `"021"`),
    /// so the answer can be any number, or NaN. Where the JS throws (a
    /// `null` among the steps), the item weighs 1 and is not done.
    public static func projectPercent(_ project: TrackerValue?, resolveDone: ((Milestone) -> Bool?)? = nil) -> Double {
        guard let steps = project?.milestonesRaw, !steps.isEmpty else { return 0 }
        var total = JSSum()
        var done = JSSum()
        for item in steps {
            let step = item.objectValue ?? [:]
            // JS `m.weight || 1`.
            let counted: JSONValue = if let weight = step["weight"], jsTruthy(weight) { weight } else { 1 }
            total.add(counted)
            let isDone = jsTruthy(step["trackerUri"])
                ? resolveDone?(Milestone(raw: step)) == true
                : jsTruthy(step["done"])
            if isDone { done.add(counted) }
        }
        return total.isTruthy ? done.number / total.number : 0
    }

    /// JS `sum + x`, begun at 0: a number for as long as only numbers are
    /// added, and text from the first thing that is not one.
    private enum JSSum {
        case number(Double)
        case text(String)

        init() {
            self = .number(0)
        }

        mutating func add(_ value: JSONValue) {
            switch (self, value) {
            case (.number(let sum), .int), (.number(let sum), .double), (.number(let sum), .bool), (.number(let sum), .null):
                self = .number(sum + jsNumber(value))
            case (.number(let sum), _):
                self = .text(jsNumberString(sum) + jsString(value))
            case (.text(let sum), _):
                self = .text(sum + jsString(value))
            }
        }

        /// JS truthiness: any text here has a character in it.
        var isTruthy: Bool {
            switch self {
            case .number(let sum): sum != 0 && !sum.isNaN
            case .text: true
            }
        }

        /// JS `Number(sum)`, which a division makes of each side.
        var number: Double {
            switch self {
            case .number(let sum): sum
            case .text(let sum): jsNumber(.string(sum))
            }
        }
    }
}
