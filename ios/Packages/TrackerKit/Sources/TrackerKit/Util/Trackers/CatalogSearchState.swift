// A catalogue search as you type (docs/ios/port/14-books-and-films.md §2.8,
// §3.7; vectors §5.5; `src/hooks/useCatalogSearch.js`): Bookhive's books or
// Wikidata's films, sent after a pause in typing, the last one only. Network
// only: offline it says so rather than finding nothing.
//
// The state and its rules; whoever holds it runs the task. On `.start` it
// cancels the last task and starts one that waits `pause`, searches, and
// hands back `answer` or `failed` with the ticket it was given (a search given
// up on hands back neither). On `.none` with a new ticket the last task is
// cancelled too. An answer with an old ticket changes nothing.

import Foundation

public enum CatalogSearchStatus: String, Sendable, Hashable {
    /// Too short to send.
    case idle
    /// Waiting for a pause in typing, or for the answer.
    case searching
    case done, error, offline
}

public struct CatalogSearchState<Hit: Sendable & Hashable>: Sendable, Hashable {
    /// How long typing rests before a search is sent.
    public static var pause: Duration { .milliseconds(350) }

    public enum Step: Sendable, Hashable {
        /// Nothing to send.
        case none
        /// Search for `query` once `pause` has gone by.
        case start(ticket: Int, query: String)
    }

    public private(set) var status: CatalogSearchStatus = .idle
    /// The last answer's, kept while the next is looked for.
    public private(set) var results: [Hit] = []
    /// The words searched for, trimmed.
    public private(set) var query = ""
    /// The search under way: every change to the words or the connection ends
    /// the last one, and takes a new number.
    public private(set) var ticket = 0

    /// What was last asked for: the words, trimmed, and the connection.
    private struct Asked: Sendable, Hashable {
        var words: String
        var online: Bool
    }

    private var asked: Asked?

    public init() {}

    /// The words typed or the connection, as they are now. The same again
    /// changes nothing; the first call is always a change.
    public mutating func update(query raw: String, online: Bool) -> Step {
        let words = JSText.trim(raw)
        if let asked, asked.online == online, JSText.utf8Equal(asked.words, words) { return .none }
        asked = Asked(words: words, online: online)
        ticket += 1
        guard words.utf16.count >= CatalogService.minQuery else {
            (status, results, query) = (.idle, [], "")
            return .none
        }
        query = words
        guard online else {
            (status, results) = (.offline, [])
            return .none
        }
        status = .searching
        return .start(ticket: ticket, query: words)
    }

    /// The search `ticket` was given for found these.
    public mutating func answer(_ hits: [Hit], ticket: Int) {
        guard ticket == self.ticket else { return }
        (status, results) = (.done, hits)
    }

    /// It got no answer.
    public mutating func failed(ticket: Int) {
        guard ticket == self.ticket else { return }
        (status, results) = (.error, [])
    }

    /// The live line under the field; "" when there is nothing to say. `none`
    /// is the library's words for finding nothing ("No books match.").
    public func statusWords(none: String) -> String {
        switch status {
        case .offline: "You’re offline. Finding one needs a connection."
        case .error: "The search didn’t answer. Try again in a moment."
        case .done: results.isEmpty ? none : "\(results.count) found."
        case .idle, .searching: ""
        }
    }
}
