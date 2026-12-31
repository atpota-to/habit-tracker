// New area, in two steps: what it starts from, then its name and, from a
// template, its trackers (docs/ios/port/12-screens-trackers.md §3.2, §13;
// `src/screens/trackers/NewArea.jsx`). Make the area comes back as what to
// write; the area's page is the confirmation, so nothing is said.

import Foundation

public struct NewAreaDraft: Sendable, Hashable {
    public enum Step: Sendable, Hashable, CaseIterable { case from, area }

    public enum From: Sendable, Hashable {
        case empty
        /// An `AreaTemplate`'s id.
        case template(String)
    }

    /// Where focus goes once a step is drawn.
    public enum Focus: Sendable, Hashable {
        case name
        /// A template's name is there already, so the keyboard stays down.
        case back
        /// The card that was chosen.
        case choice
        /// Its trackers, more of them than there is room for.
        case trackers
        /// Who can see one of its trackers, still to be picked
        /// (`TemplatePick.id`).
        case pick(String)
    }

    /// A card of the first step.
    public struct Choice: Sendable, Hashable, Identifiable {
        public let id: From
        public let title: String
        public let description: String?
    }

    public static let title = AreaWords.newArea
    public static let startFrom = "Start from"
    public static let next = "Next"
    public static let make = "Make the area"
    public static let making = "Making the area"
    public static let itsTrackers = "Its trackers"
    public static let whoTitle = "Who can see it"
    public static let blankName = "Give the area a name"
    /// The name field's example, only while there is no area yet.
    public static let example = "Body"

    /// `Start empty`, then each area template with its blurb.
    public static let choices: [Choice] = [Choice(id: .empty, title: "Start empty", description: nil)]
        + AreaTemplates.all.map { Choice(id: .template($0.id), title: $0.name, description: $0.blurb) }

    public private(set) var step = Step.from
    /// Choosing only chooses; Next goes on.
    public var from = From.empty
    /// The choice the name and the checklist were made from.
    public private(set) var seeded: From?
    public var name = ""
    /// A template's trackers, every one ticked: one you have already joins.
    public private(set) var rows: [AreaTemplateRow] = []
    /// It was pressed without a name, or with a health tracker nobody has
    /// picked for (D-35): the field, or the line under the picks, says why.
    public private(set) var tried = false
    public private(set) var isMaking = false

    /// Each opening starts afresh.
    public init() {}

    public var cleanName: String { AreaEdit.cleanName(name) }
    /// `""` when nothing is wrong with the name.
    public var blocker: String { cleanName.isEmpty ? Self.blankName : "" }

    /// Who can see each of its trackers that has no default (D-35).
    public var picks: [TemplatePick] { Areas.templatePicks(rows) }
    /// "Pick who can see Sleep to go on.", once it was pressed without.
    public var pickNote: String { tried ? HealthData.pickEachWords(picks.filter { $0.value == nil }.map(\.name)) : "" }

    public mutating func pick(_ pick: TemplatePick, _ value: TrackerVisibility) {
        guard !isMaking, let i = rows.firstIndex(where: { $0.presetId == pick.presetId }) else { return }
        switch pick.key {
        case .visibility: rows[i].visibility = value
        case .heart: rows[i].heart = value
        }
    }
    public var error: String? { tried && !blocker.isEmpty ? blocker : nil }

    private var template: AreaTemplate? {
        if case .template(let id) = from { AreaTemplates.template(id) } else { nil }
    }

    public mutating func tick(_ presetId: String, _ on: Bool) {
        guard !isMaking, let i = rows.firstIndex(where: { $0.presetId == presetId }) else { return }
        rows[i].checked = on
    }

    /// The name and the ticks are kept, for the same choice going on again.
    public mutating func back() -> Focus? {
        guard !isMaking, step == .area else { return nil }
        step = .from
        return .choice
    }

    /// More of its trackers to make than the free limits leave room for, else nil
    /// (D-43).
    public func over(_ room: LimitsRoom) -> String? {
        template == nil ? nil : LimitsWords.over(rows.count { $0.checked && $0.existing == nil }, room)
    }

    public enum Plan: Sendable, Hashable {
        /// `seedArea`: the trackers it hasn't one at a time, then the area in
        /// the template's order. With nothing ticked, an empty area.
        case seed(name: String, rows: [AreaTemplateRow])
        /// `createArea`.
        case create(name: String)
    }

    public enum Press: Sendable, Hashable {
        case busy
        case moved(Focus)
        /// What is missing says so and takes focus: the name, else the first
        /// tracker still to be picked for.
        case stopped(Focus)
        case make(Plan)
    }

    /// Next, or Make the area; Return does the same. `trackers`: yours, live;
    /// `starts`: what an ordinary one starts as (`TrackerStore.defaultVisibility`);
    /// `room`: what the free limits leave (`TrackerStore.room`).
    public mutating func press(trackers: [TrackerRef], starts: TrackerVisibility = .public, room: LimitsRoom = LimitsRoom()) -> Press {
        guard !isMaking else { return .busy }
        let template = template
        if step == .from {
            from = template.map { .template($0.id) } ?? .empty
            if seeded != from {
                name = template?.name ?? ""
                rows = template.map { Areas.templateDraft($0, trackers: trackers, starts: starts) } ?? []
                seeded = from
                tried = false
            }
            step = .area
            return .moved(template == nil ? .name : .back)
        }
        guard blocker.isEmpty else {
            tried = true
            return .stopped(.name)
        }
        if let missing = picks.first(where: { $0.value == nil }) {
            tried = true
            return .stopped(.pick(missing.id))
        }
        if over(room) != nil {
            tried = true
            return .stopped(.trackers)
        }
        isMaking = true
        return .make(template == nil ? .create(name: cleanName) : .seed(name: cleanName, rows: rows))
    }

    /// It is made (its page opens), or there was no account to make it in: the
    /// sheet stays as it was.
    public mutating func finished() { isMaking = false }
}
