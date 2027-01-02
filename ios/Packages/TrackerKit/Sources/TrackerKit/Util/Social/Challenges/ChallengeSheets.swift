// A challenge's three sheets as state machines
// (docs/ios/port/13-screens-social-you.md §7.9 to §7.11, §20;
// `src/screens/challenge/JoinSheet.jsx`, `InviteSheet.jsx`,
// `Challenge.jsx#EditSheet`): what counts it when you join, who to invite or
// add, and the owner's edit. Each starts afresh every time it opens; the writes
// are the screen's, through the store.
//
// JOINING WITH AN APPLE HEALTH TRACKER asks one thing more, which the web never
// does (25 §3.5): its figures stay on the device until its owner copies them
// in, so its card says so and its box, off until ticked, is the consent.

import Foundation

public struct JoinChallengeState: Sendable, Hashable {
    /// A tracker's URI, or `JoinModel.copyValue`.
    public private(set) var choice: String
    /// The copy joins the check-in.
    public private(set) var ask = true
    /// The trackers whose copy-in box is ticked.
    public private(set) var consents: Set<String> = []
    public private(set) var busy = false

    /// Apple Health's part of each tracker's card, by its URI.
    public typealias Cards = [String: HealthJoinConsent.Card]

    /// Starts on the model's default, or on the next choice that can be picked
    /// when Apple Health rules that one out.
    public init(_ model: JoinModel, cards: Cards = [:]) {
        let open = model.options.first { cards[$0.value]?.disabledReason == nil }?.value
        choice = cards[model.defaultValue]?.disabledReason == nil ? model.defaultValue : open ?? JoinModel.copyValue
    }

    public mutating func choose(_ value: String, cards: Cards = [:]) {
        guard cards[value]?.disabledReason == nil else { return }
        choice = value
    }

    public mutating func ask(_ on: Bool) { ask = on }

    public mutating func consent(_ tracker: String, _ on: Bool) {
        if on { consents.insert(tracker) } else { consents.remove(tracker) }
    }

    /// The checkbox inside the copy's card shows: never in a space, whose
    /// trackers no check-in asks for.
    public func offersCheckin(_ model: JoinModel, inSpace: Bool) -> Bool {
        model.checkin != nil && !inSpace && choice == JoinModel.copyValue
    }

    /// Why Join waits; `""` when it doesn't.
    public func blocker(_ cards: Cards = [:]) -> String {
        guard let card = cards[choice], card.checkbox != nil, !consents.contains(choice) else { return "" }
        return card.blocker ?? ""
    }

    /// Join does nothing: a copy is chosen, and there is no room for one.
    public func isRefused(_ model: JoinModel) -> Bool { choice == JoinModel.copyValue && model.copyRefusal != nil }

    public enum Join: Sendable, Hashable {
        /// Count it with this tracker. `copiesHealth`: its box is ticked, so
        /// its figures are copied in first.
        case bind(tracker: String, copiesHealth: Bool)
        /// A new tracker set up for it, added to this check-in (nil: none).
        case copy(checkin: String?)
    }

    /// Join: what to do, `busy` until `done`. nil while it is blocked, already
    /// joining, or the chosen tracker is gone.
    public mutating func join(_ model: JoinModel, inSpace: Bool, cards: Cards = [:]) -> Join? {
        guard !busy, blocker(cards).isEmpty, cards[choice]?.disabledReason == nil else { return nil }
        if choice == JoinModel.copyValue {
            guard model.copyRefusal == nil else { return nil }
            busy = true
            return .copy(checkin: ask && !inSpace ? model.checkin?.id : nil)
        }
        guard model.options.contains(where: { $0.value == choice }) else { return nil }
        busy = true
        return .bind(tracker: choice, copiesHealth: cards[choice]?.checkbox != nil)
    }

    public mutating func done() { busy = false }

    // MARK: Words

    public static let legend = "Count it with"
    public static let button = "Join"
    public static let busyLabel = "Joining"
    public static let copyRefused = "This challenge can’t be joined with a copy."

    public static func title(_ v: ChallengeValue) -> String { "Join \(Analytics.truthyString(v.raw["name"]) ?? "this challenge")" }

    /// The colour a new copy takes from the challenge, so it looks the same
    /// once you're in; nil when there is none to give or it has its own.
    public static func copyColor(_ color: String, copy: TrackerRef) -> String? {
        color.isEmpty || color == TrackerLabel.grey.rawValue || jsTruthy(copy.value["color"]) ? nil : color
    }

    /// `tracker` nil: with a new one.
    public static func joinedToast(_ v: ChallengeValue, with tracker: TrackerRef?) -> String {
        let name = Analytics.truthyString(v.raw["name"]) ?? "the challenge"
        guard let tracker else { return "You joined \(name) with a new tracker." }
        return "You joined \(name). \(Analytics.truthyString(tracker.value["name"]) ?? "Your tracker") counts for it."
    }
}

// MARK: - Inviting

public struct InvitePeopleState: Sendable, Hashable {
    public private(set) var people: [PickedPerson]
    public private(set) var busy = false
    private let space: String?
    private let mine: Bool
    private let allow: [String]

    /// `mine`: you made it. `people`: anyone waiting to be added already.
    public init(_ challenge: ChallengeRef, mine: Bool, people: [PickedPerson] = []) {
        space = challenge.spaceURI
        self.mine = mine
        allow = (challenge.value["allowlist"]?.arrayValue ?? []).compactMap(\.stringValue)
        self.people = people
    }

    public var inSpace: Bool { space != nil }
    /// Invite only, and not yours to add to: a mention can't put them on the board.
    public var closed: Bool { space == nil && !mine && !allow.isEmpty }

    public mutating func pick(_ people: [PickedPerson]) { self.people = people }

    public enum Press: Sendable, Hashable {
        case ignored
        case toast(String)
        /// Nobody picked: focus goes to the search.
        case search
        /// Add them to the space, one at a time, then `added`.
        case add(space: String, [String])
        /// Write the invite. `allowlist`: whom it counts now, saved first.
        case post(allowlist: [String]?, mentions: [Mention])
    }

    public mutating func send(online: Bool) -> Press {
        guard !busy else { return .ignored }
        guard online else { return .toast(inSpace ? "Adding people needs a connection." : "Sharing to Bluesky needs a connection.") }
        guard !people.isEmpty else { return .search }
        busy = true
        if let space { return .add(space: space, people.map(\.did)) }
        var list: [String]?
        if mine, !allow.isEmpty {
            var seen = Set<String>()
            let next = (allow + people.map(\.did)).filter { seen.insert($0).inserted }
            if next.count != allow.count { list = next }
        }
        return .post(allowlist: list, mentions: people.map { Mention(did: $0.did, handle: $0.handle) })
    }

    public mutating func done() { busy = false }

    /// "Mira Okafor is in the circle now.", from the accounts that went in; `""`
    /// for none.
    public func addedToast(_ added: [String]) -> String { AddMembersState.toast(added, of: people, group: "the circle") }

    // MARK: Words

    public func title(_ v: ChallengeValue) -> String {
        inSpace ? "Add people to the circle" : "Invite people to \(Analytics.truthyString(v.raw["name"]) ?? "this challenge")"
    }

    public var line: String {
        if inSpace { return "They can see the circle’s challenges and join them." }
        let mention = "Mention them in a post on Bluesky with a link to"
        return closed ? "\(mention) it. It counts only the people its maker invites, so they can’t count unless its maker adds them."
            : "\(mention) the challenge."
    }

    public var pickerLabel: String { inSpace ? "Who to add" : "Who to invite" }
    public var button: String { inSpace ? "Add them" : "Write the post" }
    public var busyLabel: String { inSpace ? "Adding" : "Opening the post" }
    /// The button's hint while nobody is picked.
    public var pickHint: String { inSpace ? "Pick someone to add first." : "Pick someone to invite first." }
    public var privacy: String { inSpace ? NewGroupState.membersNote : "The post is public on Bluesky, like any post." }
}

// MARK: - The owner's edit

public struct EditChallengeState: Sendable, Hashable {
    /// Each field as text, never nil.
    public private(set) var draft: ChallengeEditDraft
    public private(set) var problem: EditProblem?
    public private(set) var busy = false

    public init(_ challenge: ChallengeRef, model: EditModel) {
        let v = challenge.challenge
        draft = ChallengeEditDraft(name: Analytics.truthyString(v.raw["name"]) ?? "", about: Analytics.truthyString(v.raw["description"]) ?? "",
                                   start: Groups.startDay(v), end: Groups.endDay(v), target: model.target.map { jsNumberString($0.value) } ?? "")
    }

    /// The sheet's inputs, one more than what can be wrong (`EditField`).
    public enum Input: String, Sendable, CaseIterable {
        case name, about, start, end, target
    }

    public mutating func edit(_ input: Input, _ text: String) {
        switch input {
        case .name: draft.name = text
        case .about: draft.about = text
        case .start: draft.start = text
        case .end: draft.end = text
        case .target: draft.target = text
        }
    }

    /// The problem's words under its field, until the next Save.
    public func error(_ field: EditField) -> String? { problem?.field == field ? problem?.message : nil }

    public enum Press: Sendable, Hashable {
        case ignored
        /// Marked: focus goes to this field.
        case fix(EditField)
        case save(ChallengeEditFields)
    }

    public mutating func save(_ challenge: ChallengeRef, model: EditModel, viewer: UnitsViewer, locale: Locale) -> Press {
        guard !busy else { return .ignored }
        let answer = ChallengeEdit.editFields(challenge, draft: draft, model: model, viewer: viewer, locale: locale)
        guard let fields = answer.fields else {
            problem = answer.problem
            return answer.problem.map { .fix($0.field) } ?? .ignored
        }
        busy = true
        return .save(fields)
    }

    public mutating func done() { busy = false }

    // MARK: Words

    public static func title(_ v: ChallengeValue) -> String { "Edit \(Analytics.truthyString(v.raw["name"]) ?? "the challenge")" }
    public static let line = "What it counts and how it’s won stay as they are."
    public static let busyLabel = "Saving"
    public static func savedToast(_ fields: ChallengeEditFields) -> String { "\(fields.name) is saved." }

    /// Under the target: its lock, or that your copy moves with it.
    public static func targetHint(_ target: TargetField, hasCopy: Bool) -> String {
        !target.reason.isEmpty ? target.reason : hasCopy ? "Your copy takes the new target too." : ""
    }
}
