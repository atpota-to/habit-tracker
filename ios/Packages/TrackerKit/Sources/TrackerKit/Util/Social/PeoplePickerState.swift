// The people a challenge invites or a group adds
// (docs/ios/port/13-screens-social-you.md §6.8;
// `src/screens/groups/PeoplePicker.jsx`): who is chosen, what the search says,
// and the words an add or a remove is announced with, once.

import Foundation

/// Someone found on Bluesky and chosen: what an invite and its chip need.
public struct PickedPerson: Sendable, Hashable, Identifiable {
    public var did: String
    public var handle: String
    public var displayName: String
    public var id: String { did }

    public init(did: String, handle: String = "", displayName: String = "") {
        self.did = did
        self.handle = handle
        self.displayName = displayName
    }

    public init(_ actor: ActorSummary) {
        self.init(did: actor.did, handle: actor.handle, displayName: actor.displayName)
    }

    /// The display name, or the handle.
    public var name: String { displayName.isEmpty ? "@\(handle)" : displayName }
}

public struct PeoplePickerState: Sendable, Equatable {
    /// What choosing them does.
    public enum Verb: String, Sendable, Hashable {
        case invite = "Invite", add = "Add"
    }

    public static let most = 50

    /// A page that changes what it picks people for changes it.
    public var verb: Verb
    public let max: Int
    public var chosen: [PickedPerson]
    public private(set) var search = ActorSearch(limit: 6)
    /// What was typed.
    public private(set) var text = ""
    /// What the last add or remove did, said once: typing clears it. `n` makes
    /// the same words a new message.
    public private(set) var said = Said()

    public struct Said: Sendable, Hashable {
        public var text = ""
        public var n = 0

        public init(text: String = "", n: Int = 0) {
            self.text = text
            self.n = n
        }
    }

    public init(verb: Verb, chosen: [PickedPerson] = [], max: Int = most) {
        self.verb = verb
        self.chosen = chosen
        self.max = max
    }

    /// The field closes once the list is full.
    public var isFull: Bool { chosen.count >= max }

    // MARK: Searching

    /// The field's text. Nothing is searched offline.
    public mutating func type(_ text: String, online: Bool) -> ActorSearch.Search? {
        self.text = text
        said.text = ""
        return search.type(online ? text : "")
    }

    /// The connection came or went.
    public mutating func reached(online: Bool) -> ActorSearch.Search? { search.type(online ? text : "") }

    public mutating func retry() -> ActorSearch.Search? { search.retry() }

    public mutating func answered(_ search: ActorSearch.Search, _ people: [ActorSummary], failed: Bool = false) {
        self.search.answered(search, people, failed: failed)
    }

    /// The people to offer: none already chosen, and none of `hidden` (you,
    /// the group's members, anyone either side of a block).
    public func matches(hidden: Set<String>) -> [ActorSummary] {
        search.results(excluding: hidden.union(chosen.map(\.did)))
    }

    // MARK: Choosing

    /// A match tapped, or Return for the first: chosen, and the field cleared
    /// for the next. False when it can't be.
    public mutating func add(_ person: PickedPerson) -> Bool {
        guard !isFull, !chosen.contains(where: { $0.did == person.did }) else { return false }
        chosen.append(person)
        text = ""
        _ = search.type("")
        say("\(person.name) added, \(chosen.count) \(verb == .invite ? "invited" : "to add")")
        return true
    }

    /// A chip's Remove. Focus goes to the chip now in its place, else the one
    /// before; nil for the search field.
    public mutating func remove(at i: Int) -> Int? {
        guard chosen.indices.contains(i) else { return nil }
        say("\(chosen.remove(at: i).name) removed")
        if chosen.indices.contains(i) { return i }
        return chosen.indices.contains(i - 1) ? i - 1 : nil
    }

    private mutating func say(_ text: String) { said = Said(text: text, n: said.n + 1) }

    // MARK: Words

    public static let placeholder = "Find people by name or handle"
    /// Try again's label while it asks.
    public static let searchingAgain = "Searching again"
    /// The chips' list.
    public var chosenLabel: String { verb == .invite ? "Invited" : "To add" }

    private var asks: Bool { !JSText.trim(text).isEmpty }

    /// The search didn't answer: the alert icon and Try again.
    public func searchFailed(online: Bool) -> Bool { online && asks && search.failed }

    /// The line under the field, `""` for none.
    public func status(online: Bool, hidden: Set<String>) -> String {
        if !online { return "Finding people needs a connection." }
        guard asks else { return "" }
        if search.failed { return "Couldn’t search just now." }
        return search.settled && matches(hidden: hidden).isEmpty ? "Nobody matches that yet." : ""
    }

    /// Said aloud while the line says nothing: searching, how many it found,
    /// or what the last add or remove did.
    public func heard(online: Bool, hidden: Set<String>) -> String {
        guard status(online: online, hidden: hidden).isEmpty else { return "" }
        guard asks else { return said.text }
        if search.loading { return "Searching" }
        let n = matches(hidden: hidden).count
        return search.settled && n > 0 ? "\(n) \(n == 1 ? "person" : "people") found" : ""
    }
}
