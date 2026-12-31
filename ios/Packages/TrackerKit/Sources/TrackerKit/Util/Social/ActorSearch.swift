// Finding people as you type a handle or a name (docs/ios/port/
// 13-screens-social-you.md §2.9; `src/hooks/useActorSearch.js`): the header's
// search, Find people, the invite picker and the sign-in field. Each change
// waits, an answer to a query that has since changed never lands, and "matched
// nobody" is told from "still looking" and from "didn't answer". It reads
// nothing itself: a change returns the search to make.

import Foundation

public struct ActorSearch: Sendable, Equatable {
    /// How long each change waits.
    public static let delay: Duration = .milliseconds(220)

    /// A search to make `delay` from now, if it is still wanted by then.
    public struct Search: Sendable, Hashable {
        public let id: Int
        public let query: String
        public let limit: Int

        public init(id: Int, query: String, limit: Int) {
            self.id = id
            self.query = query
            self.limit = limit
        }
    }

    private struct Answer: Equatable, Sendable {
        var query = ""
        var people: [ActorSummary] = []
        var failed = false
    }

    public let limit: Int
    private let minLength: Int
    /// What was typed, trimmed, without a leading "@".
    public private(set) var query = ""
    /// From the keystroke until the answer lands.
    public private(set) var loading = false
    private var answer = Answer()
    private var wanted: Int?
    private var last = 0

    /// `minLength`: 2 for the header's search and the sign-in field, 1 for a
    /// picker.
    public init(limit: Int = 8, minLength: Int = 1) {
        self.limit = limit
        self.minLength = max(1, minLength)
    }

    /// The field's text; nil when there is nothing new to search.
    public mutating func type(_ text: String) -> Search? {
        var q = JSText.trim(text)
        if q.unicodeScalars.first == "@" { q = String(q.unicodeScalars.dropFirst()) }
        guard !JSText.utf8Equal(q, query) else { return nil }
        query = q
        return search()
    }

    /// Asks again: a failure holds, `loading`, until the new answer lands.
    public mutating func retry() -> Search? { search() }

    private mutating func search() -> Search? {
        guard isLongEnough else {
            wanted = nil
            answer = Answer(query: query)
            loading = false
            return nil
        }
        last += 1
        wanted = last
        loading = true
        return Search(id: last, query: query, limit: limit)
    }

    public func isWanted(_ search: Search) -> Bool { wanted == search.id }

    /// `failed`: the search didn't answer, which isn't that nobody matches.
    public mutating func answered(_ search: Search, _ people: [ActorSummary], failed: Bool = false) {
        guard wanted == search.id else { return }
        wanted = nil
        answer = Answer(query: search.query, people: people, failed: failed)
        loading = false
    }

    // MARK: What the list shows

    private var isLongEnough: Bool { query.utf16.count >= minLength }
    private var answersThis: Bool { isLongEnough && JSText.utf8Equal(answer.query, query) }

    /// The last answer, which stays while the next is pending, without the
    /// people `excluding` names (those already chosen, a blocked account).
    public func results(excluding: Set<String> = []) -> [ActorSummary] {
        excluding.isEmpty ? answer.people : answer.people.filter { !excluding.contains($0.did) }
    }

    /// The answer to what is typed is in.
    public var settled: Bool { !loading && answersThis }
    /// That answer was the search not answering.
    public var failed: Bool { answersThis && answer.failed }

    // MARK: The status line

    public enum Status: Sendable, Hashable {
        case offline, loading, failed
        case nobody(String)
        /// Said aloud, never drawn: the rows show it.
        case found(Int)
    }

    /// What a search says beside its rows; nil while there is nothing to say.
    /// `.failed` is the card with Try again, which stays while it asks again.
    public func status(online: Bool, excluding: Set<String> = []) -> Status? {
        guard isLongEnough else { return nil }
        if !online { return .offline }
        let count = results(excluding: excluding).count
        if loading, count == 0, !failed { return .loading }
        if failed { return .failed }
        guard settled else { return nil }
        return count == 0 ? .nobody(query) : .found(count)
    }

    public static func words(_ status: Status) -> String {
        switch status {
        case .offline: "Searching needs a connection."
        case .loading: "Searching…"
        case .failed: "Couldn’t search just now."
        case .nobody(let typed): "No one on Bluesky matches “\(typed)”."
        case .found(let n): "\(n) \(n == 1 ? "person" : "people") found"
        }
    }
}
