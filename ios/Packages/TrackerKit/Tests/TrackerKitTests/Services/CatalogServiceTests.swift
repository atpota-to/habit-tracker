// The two catalogues' searches (docs/ios/port/14-books-and-films.md §5.2,
// every row; `src/services/catalogService.js`). Nothing here asks Bookhive or
// Wikidata: `MockTransport` answers. The query itself and what its answer
// holds are §5.1.5's, in `LibraryTests`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CatalogServiceTests {
    static let config = AppConfig(backendURL: nil, supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                                  oauthCallbackURL: AppConfig.defaultOAuthCallback)

    private static func service(_ net: MockTransport, config: AppConfig = config) -> CatalogService {
        CatalogService(transport: net, config: config)
    }

    private static let piranesi: JSONValue = ["id": "bk_1", "title": "Piranesi", "authors": "Susanna Clarke"]
    private static let shelf: JSONValue = ["books": [
        piranesi, piranesi, ["id": "bk_2", "title": "No author"],
        ["id": "bk_3", "title": "Jonathan Strange", "authors": "Susanna Clarke"],
    ]]

    @Test func books() async throws {                                                                           // 1
        let net = MockTransport(.json(Self.shelf))
        let found = try await Self.service(net).searchBooks("  Piranesi  ")
        #expect(found.map(\.hiveId) == ["bk_1", "bk_3"])
        #expect(net.urls == ["https://bookhive.buzz/xrpc/buzz.bookhive.searchBooks?q=Piranesi&limit=12"])
        #expect(net.requests.map(\.method) == [.GET] && net.requests[0].headers.isEmpty && net.requests[0].body == nil)
    }

    /// Two UTF-16 units: an emoji alone is long enough, as on the web.
    @Test func tooShortToSend() async throws {                                                                  // 2, 7
        let net = MockTransport()
        #expect(try await Self.service(net).searchBooks(" a ").isEmpty)
        #expect(try await Self.service(net).searchBooks("").isEmpty)
        #expect(try await Self.service(net).searchFilms("x").isEmpty)
        #expect(net.requests.isEmpty)
        net.enqueue(.json(["books": []]))
        #expect(try await Self.service(net).searchBooks("📚").isEmpty)
        #expect(net.urls == ["https://bookhive.buzz/xrpc/buzz.bookhive.searchBooks?q=%F0%9F%93%9A&limit=12"])
        #expect(CatalogService.minQuery == 2 && CatalogService.defaultLimit == 12)
    }

    @Test func theWordsAsAnAddress() async throws {                                                             // 3
        let net = MockTransport(.json(["books": []]), .json(["books": []]))
        _ = try await Self.service(net).searchBooks("978-1 526&x")
        var config = Self.config
        config.bookhiveURL = try #require(URL(string: "http://127.0.0.1:9/books"))
        _ = try await Self.service(net, config: config).searchBooks("Piranesi", limit: 3)
        #expect(net.urls == ["https://bookhive.buzz/xrpc/buzz.bookhive.searchBooks?q=978-1+526%26x&limit=12",
                             "http://127.0.0.1:9/books/xrpc/buzz.bookhive.searchBooks?q=Piranesi&limit=3"])
    }

    @Test func answersThatArentBooks() async throws {                                                           // 4, 5
        for answer: JSONValue in [["books": "nope"], [:], [], .null] {
            #expect(try await Self.service(MockTransport(.json(answer))).searchBooks("Piranesi").isEmpty)
        }
        await #expect(throws: HTTPStatusError(status: 503, message: "Search failed (503)")) {
            try await Self.service(MockTransport(.status(503))).searchBooks("Piranesi")
        }
        await #expect(throws: HTTPStatusError(status: 429, message: "Search failed (429)")) {
            try await Self.service(MockTransport(.status(429))).searchFilms("Arrival")
        }
        // A page that isn't JSON is a search that failed, not one that found nothing.
        await #expect(throws: DecodingError.self) {
            try await Self.service(MockTransport(.text("<html>"))).searchBooks("Piranesi")
        }
        await #expect(throws: URLError.self) { try await Self.service(MockTransport(.offline)).searchFilms("Arrival") }
    }

    @Test func films() async throws {                                                                           // 6
        let net = MockTransport(.json(["results": ["bindings": []]]))
        #expect(try await Self.service(net).searchFilms(" Arrival 2016 ").isEmpty)
        let url = try #require(net.urls.first)
        #expect(net.urls.count == 1 && net.requests[0].method == .GET)
        #expect(url.hasPrefix("https://query.wikidata.org/sparql?query=SELECT+%3Fitem+%3Ftitle+%3Ftmdb+%28SAMPL"))
        #expect(url.hasSuffix("ORDER+BY+%3Frank%0ALIMIT+12&format=json"))
        let items = FormURLEncoding.decodeForm(String(url.split(separator: "?", maxSplits: 1)[1]))
        #expect(items.map(\.0) == ["query", "format"])
        #expect(items.first?.1 == CatalogService.filmQuery("Arrival 2016", limit: 12))
        #expect(net.requests[0].headers == ["Accept": "application/sparql-results+json"])
    }

    @Test func aFilmFound() async throws {
        func text(_ s: String) -> JSONValue { ["type": "literal", "value": .string(s)] }
        let row: JSONValue = ["title": text("Arrival"), "tmdb": text("329865"), "imdb": text("tt2543164"),
                              "released": text("2016-09-01T00:00:00Z"), "directors": text("Denis Villeneuve")]
        let net = MockTransport(.json(["results": ["bindings": [row, row]]]))
        #expect(try await Self.service(net).searchFilms("Arrival", limit: 50) == [LibraryTests.arrival])
        #expect(net.urls[0].contains("LIMIT+30&"))
    }

    /// Bookhive's catalogue is its readers', and anyone edits Wikidata.
    @Test func whatACatalogueSaysIsHeld() async throws {
        let long = String(repeating: "W", count: 100_000)
        let book: JSONValue = ["id": "bk_1", "title": .string("Emma\n\n\u{202E}" + long), "authors": .string("A\u{301}da\tBo\n B\t" + long)]
        let many = (0..<4000).map { JSONValue.object(["id": .string("x\($0)"), "title": "T", "authors": "A"]) }
        let books = try await Self.service(MockTransport(.json(["books": .array([book] + many)]))).searchBooks("Emma")
        #expect(books.count == CatalogService.defaultLimit)
        #expect(books[0].title.count <= 201 && books[0].title.unicodeScalars.starts(with: "Emma \u{202E}W".unicodeScalars))
        #expect(books[0].title.unicodeScalars.last == "\u{202C}")
        #expect(Library.authorsList(.string(books[0].authors)) == ["A\u{301}da", "Bo B", String(repeating: "W", count: 200)])

        func text(_ s: String) -> JSONValue { ["value": .string(s)] }
        let names = (1...30).map { "Director Number \($0)" }
        let rows = (1...40).map { JSONValue.object(["title": text("\(long)"), "tmdb": text("\($0)"), "directors": text(names.joined(separator: "|"))]) }
        let films = try await Self.service(MockTransport(.json(["results": ["bindings": .array(rows)]]))).searchFilms("Paris")
        #expect(films.count == CatalogService.defaultLimit && films[0].title.count == 200 && films[0].directors == names)
    }

    @Test func aSearchGivenUpOn() async throws {                                                                // 8
        let (begun, signal) = AsyncStream.makeStream(of: Void.self)
        let net = MockTransport { _ in
            signal.yield()
            try await Task.sleep(for: .seconds(60))
            return HTTPResponse(status: 200, body: Data(#"{"books":[]}"#.utf8))
        }
        let search = Task { try await Self.service(net).searchBooks("Piranesi") }
        for await _ in begun { break }
        search.cancel()
        await #expect(throws: CancellationError.self) { try await search.value }
        // One answered all the same, once nobody waits for it.
        let late = MockTransport { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            return HTTPResponse(status: 200, body: Data(#"{"books":[]}"#.utf8))
        }
        await #expect(throws: CancellationError.self) {
            try await Task { try await Self.service(late).searchBooks("Piranesi") }.value
        }
    }
}
