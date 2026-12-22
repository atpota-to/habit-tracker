// Finding people from Friends (docs/ios/port/13-screens-social-you.md §2.9;
// `src/screens/friends/PeopleSearch.jsx`, `FindPeople.jsx`): the list under the
// header's field and its keys, and the rows under "You don't follow anyone
// yet". `ActorSearch` does the searching and words how it went.

import Foundation

public enum PeopleSearch {
    public static let label = "Find people"
    public static let prompt = "Find people by name or handle"
    public static let list = "People on Bluesky"
    /// The one in the page, over people to follow.
    public static let finder = "Find people to follow"
    /// The fewest characters it searches for.
    public static let minLength = 2

    /// The down and up keys' row: the first or the last from none, and round
    /// the ends.
    public static func moved(_ active: Int?, by step: Int, count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let active, active < count else { return step > 0 ? 0 : count - 1 }
        return (active + step + count) % count
    }

    /// What Esc does: closes the list, then clears the field, then leaves it.
    public enum Escape: Sendable, Hashable { case closesList, clears, leaves }

    public static func escape(isListOpen: Bool, text: String) -> Escape { isListOpen ? .closesList : text.isEmpty ? .leaves : .clears }

    /// What a list shows: its rows, and the line in their place.
    public struct Rows: Sendable, Equatable {
        public var people: [ActorSummary]
        /// Drawn: how it went, while there are no rows to say it. The rows of
        /// an answer in are not talked over.
        public var note: String?
        /// Said aloud, the count too; nil while there is nothing to say.
        public var spoken: String?
        /// The search didn't answer: Try again, in the note's place.
        public var failed: Bool

        public var isEmpty: Bool { people.isEmpty && note == nil }
    }

    public static func rows(_ search: ActorSearch, online: Bool) -> Rows {
        let people = search.query.utf16.count >= minLength ? search.results() : [], status = search.status(online: online)
        let words = status.map(ActorSearch.words)
        return Rows(people: people, note: search.settled && !people.isEmpty ? nil : words, spoken: words, failed: status == .failed)
    }

    public struct Named: Sendable, Hashable {
        public var title: String
        /// Under a name, their handle.
        public var handle: String?
    }

    public static func named(_ person: ActorSummary) -> Named {
        let handle = person.handle.isEmpty ? nil : "@\(person.handle)"
        return person.displayName.isEmpty ? Named(title: handle ?? "An account") : Named(title: person.displayName, handle: handle)
    }

    public static func hint(_ person: ActorSummary) -> PersonRef {
        PersonRef(did: person.did, handle: person.handle, name: person.displayName, avatar: person.avatar)
    }
}
