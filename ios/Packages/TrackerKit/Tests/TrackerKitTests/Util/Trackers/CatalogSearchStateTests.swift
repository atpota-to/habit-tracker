// A catalogue search as you type (docs/ios/port/14-books-and-films.md §5.5,
// every row; `src/hooks/useCatalogSearch.js`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CatalogSearchStateTests {
    typealias State = CatalogSearchState<CatalogBook>

    static func book(_ id: String) -> CatalogBook { CatalogBook(hiveId: id, title: id, authors: "A", identifiers: ["hiveId": id]) }
    static let b1 = book("bk_1"), b3 = book("bk_3"), x = book("bk_x")

    /// Rows 1 to 10, one after another.
    @Test func aSearch() {
        var s = State()                                                                                         // 1
        #expect(s.status == .idle && s.results.isEmpty && s.query == "" && s.ticket == 0)
        #expect(State.pause == .milliseconds(350))
        #expect(s.update(query: " a ", online: true) == .none)                                                  // 2
        #expect(s.status == .idle && s.query == "" && s.ticket == 1)
        #expect(s.update(query: "Piranesi", online: false) == .none)                                            // 3
        #expect(s.status == .offline && s.query == "Piranesi" && s.results.isEmpty)
        #expect(s.update(query: " Piranesi ", online: true) == .start(ticket: 3, query: "Piranesi"))            // 4
        #expect(s.status == .searching)
        let searching = s
        #expect(s.update(query: "Piranesi ", online: true) == .none && s == searching)                          // 5
        s.answer([Self.b1, Self.b3], ticket: 3)                                                                 // 6
        #expect(s.status == .done && s.results == [Self.b1, Self.b3] && s.query == "Piranesi")
        #expect(s.statusWords(none: "No books match.") == "2 found.")
        #expect(s.update(query: "Piranesi Clarke", online: true) == .start(ticket: 4, query: "Piranesi Clarke")) // 7
        #expect(s.status == .searching && s.results == [Self.b1, Self.b3])
        let next = s
        s.answer([Self.x], ticket: 3)                                                                           // 8
        s.failed(ticket: 3)
        #expect(s == next)
        s.failed(ticket: 4)                                                                                     // 9
        #expect(s.status == .error && s.results.isEmpty)
        #expect(s.update(query: "", online: true) == .none && s.status == .idle)                                // 10
        s.answer([Self.x], ticket: 4)
        #expect(s.status == .idle && s.results.isEmpty && s.query == "")
    }

    @Test func whatItSays() {                                                                                   // 11
        func words(_ s: State) -> String { s.statusWords(none: "No books match.") }
        var s = State()
        #expect(words(s) == "")
        _ = s.update(query: "Piranesi", online: false)
        #expect(words(s) == "You’re offline. Finding one needs a connection.")
        _ = s.update(query: "Piranesi", online: true)
        #expect(words(s) == "")
        s.answer([], ticket: s.ticket)
        #expect(words(s) == "No books match.")
        s.failed(ticket: s.ticket)
        #expect(words(s) == "The search didn’t answer. Try again in a moment.")
    }

    /// Words that only look the same are other words, and two UTF-16 units are
    /// enough to send.
    @Test func whatCountsAsAChange() {
        var s = State()
        #expect(s.update(query: "", online: true) == .none && s.ticket == 1)
        #expect(s.update(query: "caf\u{E9}", online: true) == .start(ticket: 2, query: "caf\u{E9}"))
        #expect(s.update(query: "cafe\u{301}", online: true) == .start(ticket: 3, query: "cafe\u{301}"))
        #expect(s.update(query: "📚", online: true) == .start(ticket: 4, query: "📚"))
        #expect(s.update(query: "é", online: true) == .none && s.status == .idle)
    }
}
