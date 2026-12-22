// What the two catalogues and every picture answer in a preview
// (docs/ios/README.md A4.3; `scripts/preview/shoot.mjs` FAKE_BOOKS, FAKE_FILMS
// and stubExternal's image): `fixture-catalogues.json`.

#if DEBUG
import Foundation

struct PreviewCatalogues: Sendable {
    private struct Book: Sendable {
        var n: Int
        var title: String
        var authors: String
        var year: Int
        var pages: Int
    }

    private struct Film: Sendable {
        var title: String
        var tmdb: String
        var imdb: String
        var released: String
        var directors: String
    }

    private let shelf: [Book]
    private let reels: [Film]
    private let pictures: [String: PreviewHost.Blob]
    /// The AppView's tables and views, each its columns.
    let columns: [String: Set<String>]

    init(json: JSONObject) {
        func rows(_ key: String) -> [JSONObject] { (json[key]?.arrayValue ?? []).compactMap(\.objectValue) }
        func text(_ row: JSONObject, _ key: String) -> String { row[key]?.stringValue ?? "" }
        shelf = rows("books").map {
            Book(n: $0["n"]?.intValue ?? 0, title: text($0, "title"), authors: text($0, "authors"),
                 year: $0["year"]?.intValue ?? 0, pages: $0["pages"]?.intValue ?? 0)
        }
        reels = rows("films").map {
            Film(title: text($0, "title"), tmdb: text($0, "tmdb"), imdb: text($0, "imdb"), released: text($0, "released"),
                 directors: text($0, "directors"))
        }
        pictures = (json["images"]?.objectValue ?? [:]).compactMapValues { image in
            guard let image = image.objectValue, let bytes = Data(base64Encoded: text(image, "base64")) else { return nil }
            return PreviewHost.Blob(type: text(image, "type"), data: bytes)
        }
        columns = (json["columns"]?.objectValue ?? [:]).mapValues { Set(($0.arrayValue ?? []).compactMap(\.stringValue)) }
    }

    private static func words(_ text: String) -> [Substring] {
        text.lowercased().split(whereSeparator: \.isWhitespace)
    }

    /// The books whose title or author holds every word, as
    /// `buzz.bookhive.searchBooks` answers.
    func books(_ query: String) -> JSONValue {
        let words = Self.words(query)
        let hits = shelf.filter { book in words.allSatisfy { JSText.includes("\(book.title) \(book.authors)".lowercased(), String($0)) } }
        func digits(_ n: Int, _ width: Int) -> String {
            let text = String(n)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return ["offset": .int(hits.count), "books": .array(hits.map { book in
            let id = "bk_preview\(digits(book.n, 4))"
            return ["id": .string(id), "title": .string(book.title), "authors": .string(book.authors),
                    "publicationYear": .int(book.year), "numPages": .int(book.pages),
                    "thumbnail": .string("https://covers.example/\(id).jpg"), "cover": .string("https://covers.example/\(id)-large.jpg"),
                    "identifiers": ["hiveId": .string(id), "isbn13": .string("97800000\(digits(book.n, 5))")]]
        })]
    }

    /// The films whose title holds every word of a SPARQL query's search.
    func films(_ sparql: String) -> JSONValue {
        let words = Self.words(Self.searched(sparql))
        func literal(_ value: String, _ type: String = "literal") -> JSONValue { ["type": .string(type), "value": .string(value)] }
        let hits = reels.filter { film in words.allSatisfy { JSText.includes(film.title.lowercased(), String($0)) } }
        return ["head": ["vars": ["item", "title", "tmdb", "imdb", "released", "directors", "rank"]],
                "results": ["bindings": .array(hits.enumerated().map { i, film in
                    ["item": literal("http://www.wikidata.org/entity/Q\(1000 + i)", "uri"), "title": literal(film.title),
                     "tmdb": literal(film.tmdb), "imdb": literal(film.imdb), "released": literal("\(film.released)T00:00:00Z"),
                     "directors": literal(film.directors)]
                })]]
    }

    /// `/mwapi:search "((?:[^"\\]|\\.)*)"/`, the escapes as they are.
    private static func searched(_ sparql: String) -> String {
        guard let start = sparql.range(of: "mwapi:search \"") else { return "" }
        var out = "", escaped = false
        for ch in sparql[start.upperBound...] {
            if !escaped, ch == "\"" { return out }
            escaped = !escaped && ch == "\\"
            out.append(ch)
        }
        return ""
    }

    /// The picture of a name, or the one every other is.
    func picture(named name: String) -> HTTPResponse {
        guard let blob = pictures[name] ?? pictures["default"] else { return HTTPResponse(status: 404) }
        return HTTPResponse(status: 200, headers: ["Content-Type": blob.type], body: blob.data)
    }
}
#endif
