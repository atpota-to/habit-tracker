// The handles offered under the field as one is typed
// (docs/ios/port/11-screens-home-checkin.md §11.1; `src/screens/auth/
// HandleField.jsx`): when the list is up, which row the arrow keys are on, and
// what is said of it. `ActorSearch` decides what to search and when an answer
// still counts.

import Foundation

public struct HandleSuggestions: Sendable, Equatable {
    /// The keys the list answers to while the field is typed in.
    public enum Key: Sendable, Hashable {
        case down, up, enter, escape, tab
    }

    /// What a key did.
    public enum Answer: Sendable, Equatable {
        /// Nothing here: it is the field's own.
        case ignored
        case handled
        /// Take this handle into the field.
        case pick(ActorSummary)
    }

    /// How long after the answer lands it is said, so that typing on isn't
    /// talked over.
    public static let announceDelay: Duration = .milliseconds(400)

    public private(set) var search = ActorSearch(limit: 6, minLength: 2)
    private var isOpen = false
    /// The row the arrows are on.
    public private(set) var active: Int?
    /// The words just picked: nothing is offered for them until the next
    /// keystroke.
    private var picked: String?

    public init() {}

    public var results: [ActorSummary] { search.results() }
    /// Whether the list is up.
    public var isShown: Bool { isOpen && !results.isEmpty }

    /// What to say of the list: `""` once it is empty, nil while there is
    /// nothing to say yet.
    public var announcement: String? {
        guard isOpen, search.settled else { return nil }
        let n = results.count
        return n == 0 ? "" : "\(n) \(n == 1 ? "suggestion" : "suggestions"). Use the arrow keys to pick one."
    }

    /// The field's text, typed or set. It answers with the search to make.
    public mutating func type(_ text: String) -> ActorSearch.Search? {
        if let picked, picked == text { return nil }
        picked = nil
        isOpen = true
        let before = results
        let next = search.type(text)
        if results != before { active = nil }
        return next
    }

    public mutating func answered(_ search: ActorSearch.Search, _ people: [ActorSummary]) {
        guard self.search.isWanted(search) else { return }
        self.search.answered(search, people)
        active = nil
    }

    public mutating func focus(_ isFocused: Bool) { isOpen = isFocused }

    /// Takes a suggestion: its handle, which goes in the field.
    public mutating func pick(_ actor: ActorSummary) -> String? {
        guard !actor.handle.isEmpty else { return nil }
        picked = actor.handle
        isOpen = false
        active = nil
        _ = search.type("")
        return actor.handle
    }

    public static func pickedWords(_ handle: String) -> String { "\(handle) picked" }

    public mutating func press(_ key: Key) -> Answer {
        let count = results.count
        switch key {
        case .down:
            guard count > 0 else { return .ignored }
            isOpen = true
            active = active.map { ($0 + 1) % count } ?? 0
            return .handled
        case .up:
            guard count > 0 else { return .ignored }
            isOpen = true
            active = active.map { $0 == 0 ? count - 1 : $0 - 1 } ?? count - 1
            return .handled
        case .enter:
            guard isShown, let active, results.indices.contains(active) else { return .ignored }
            return .pick(results[active])
        case .escape:
            guard isShown else { return .ignored }
            isOpen = false
            active = nil
            return .handled
        case .tab:
            isOpen = false
            return .ignored
        }
    }
}
