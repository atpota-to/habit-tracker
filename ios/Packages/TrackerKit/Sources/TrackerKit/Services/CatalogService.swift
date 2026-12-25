// Finding a book or a film to keep (docs/ios/port/14-books-and-films.md §2.8,
// §3.7; vectors §5.1.5, §5.2; `src/services/catalogService.js`): Bookhive's
// own catalogue for books, Wikidata for films. Both are public, need no
// account and no key, and are asked directly, never through the backend.
// Network only: the sheets say so offline.
//
// Wikidata is the keyless stand-in for TMDB (spec §10.34): it gives the ids
// Popfeed matches a film by, but no posters. Its query service asks callers
// to stay light: one query a search, after a pause in typing
// (`CatalogSearchState`).

import Foundation

public struct CatalogService: Sendable {
    /// The shortest search worth sending, in UTF-16 units.
    public static let minQuery = 2
    /// How many a search asks for.
    public static let defaultLimit = 12
    /// The most authors or directors one of them has.
    private static let mostNames = 50

    private let transport: any HTTPTransport
    private let config: AppConfig

    public init(transport: any HTTPTransport, config: AppConfig) {
        self.transport = transport
        self.config = config
    }

    /// Books in Bookhive's catalogue matching a title, an author or an ISBN,
    /// one per hiveId, in its order, at most as many as asked for. Throws
    /// `HTTPStatusError` for an answer of no, a `DecodingError` for one that
    /// isn't JSON, and `CancellationError` once the caller has given up.
    @concurrent public func searchBooks(_ query: String, limit: Int = defaultLimit) async throws -> [CatalogBook] {
        guard let q = Self.words(query) else { return [] }
        let data = try await answer("\(config.bookhiveURL)/xrpc/buzz.bookhive.searchBooks",
                                    [("q", .string(q)), ("limit", .int(limit))])
        var seen: Set<String> = []
        var found: [CatalogBook] = []
        for hit in data.objectValue?["books"]?.arrayValue ?? [] where found.count < limit {
            guard let book = Library.catalogBook(Self.held(hit)), seen.insert(book.hiveId).inserted else { continue }
            found.append(book)
        }
        return found
    }

    /// A book as its readers wrote it, no longer than a record's words. The
    /// tabs between its authors are the catalogue's own.
    private static func held(_ book: JSONValue) -> JSONValue {
        var held = book.foreign.objectValue ?? [:]
        if let authors = book.objectValue?["authors"]?.stringValue {
            held["authors"] = .string(authors.unicodeScalars.split(separator: "\t").prefix(mostNames)
                .map { JSONValue.foreignLine(String($0)) }.joined(separator: "\t"))
        }
        return .object(held)
    }

    /// Films matching a title, with the ids Popfeed keeps a diary by. Throws
    /// as `searchBooks` does.
    @concurrent public func searchFilms(_ query: String, limit: Int = defaultLimit) async throws -> [FilmWork] {
        guard let q = Self.words(query) else { return [] }
        let films = Self.filmsFromSparql(try await answer(
            "\(config.wikidataSparqlURL)", [("query", .string(Self.filmQuery(q, limit: limit))), ("format", .string("json"))],
            headers: ["Accept": "application/sparql-results+json"]))
        return Array(films.prefix(Self.asked(limit)))
    }

    /// What was typed, trimmed; nil when it is too short to send.
    private static func words(_ query: String) -> String? {
        let q = JSText.trim(query)
        return q.utf16.count < minQuery ? nil : q
    }

    private func answer(_ address: String, _ params: QueryItems, headers: [String: String] = [:]) async throws -> JSONValue {
        guard let url = URL(string: "\(address)?\(FormURLEncoding.query(items: params))") else { throw URLError(.badURL) }
        let response = try await transport.send(HTTPRequest(method: .GET, url: url, headers: headers))
        try Task.checkCancellation()
        guard response.ok else {
            throw HTTPStatusError(status: response.status, message: "Search failed (\(response.status))")
        }
        return try response.json()
    }

    /// The query a film search sends: films with a TMDB id (P4947), their
    /// IMDb id (P345), first release (P577) and directors (P57), in
    /// Wikidata's own search order. A limit is held to 1…30; 0 is 12, as the
    /// JS `Number(limit) || 12` reads it.
    public static func filmQuery(_ q: String, limit: Int = defaultLimit) -> String {
        """
        SELECT ?item ?title ?tmdb (SAMPLE(?imdb0) AS ?imdb) (MIN(?date) AS ?released) (GROUP_CONCAT(DISTINCT ?dirName; separator="|") AS ?directors) (MIN(?ord) AS ?rank) WHERE {
          SERVICE wikibase:mwapi {
            bd:serviceParam wikibase:endpoint "www.wikidata.org"; wikibase:api "EntitySearch"; mwapi:search \(literal(q)); mwapi:language "en"; mwapi:limit "30".
            ?item wikibase:apiOutputItem mwapi:item.
            ?ord wikibase:apiOrdinal true.
          }
          ?item wdt:P4947 ?tmdb.
          OPTIONAL { ?item rdfs:label ?title. FILTER(LANG(?title) = "en") }
          OPTIONAL { ?item wdt:P345 ?imdb0 }
          OPTIONAL { ?item wdt:P577 ?date }
          OPTIONAL { ?item wdt:P57 ?dir. ?dir rdfs:label ?dirName. FILTER(LANG(?dirName) = "en") }
        }
        GROUP BY ?item ?title ?tmdb
        ORDER BY ?rank
        LIMIT \(asked(limit))
        """
    }

    private static func asked(_ limit: Int) -> Int { limit == 0 ? defaultLimit : min(30, max(1, limit)) }

    /// A SPARQL answer's rows as the film model reads them: one per TMDB id,
    /// a row without a good one dropped.
    public static func filmsFromSparql(_ data: JSONValue?) -> [FilmWork] {
        var out: [FilmWork] = []
        var seen: Set<String> = []
        for row in data?.objectValue?["results"]?.objectValue?["bindings"]?.arrayValue ?? [] {
            func value(_ key: String) -> String {
                Library.present(row.objectValue?[key]?.objectValue?["value"]).map(jsString) ?? ""
            }
            let released = value("released")
            let year = String(released.unicodeScalars.prefix(4))
            let film = Library.catalogFilm([
                "tmdbId": .string(value("tmdb")),
                "imdbId": .string(value("imdb")),
                "title": .string(JSONValue.foreignLine(value("title"))),
                "year": year.utf8.count == 4 && Library.isDigits(year) ? .string(year) : .null,
                "releaseDate": .string(released),
                "directors": .array(value("directors").unicodeScalars.split(separator: "|").prefix(mostNames)
                    .map { .string(JSONValue.foreignLine(String($0))) }),
            ])
            guard let film, seen.insert(film.tmdbId).inserted else { continue }
            out.append(film)
        }
        return out
    }

    /// A SPARQL string literal: line breaks and tabs made spaces, backslashes
    /// and quotes escaped.
    static func literal(_ s: String) -> String {
        var out = String.UnicodeScalarView("\"".unicodeScalars)
        var inBreak = false
        for scalar in s.unicodeScalars {
            let isBreak = scalar == "\r" || scalar == "\n" || scalar == "\t"
            if isBreak {
                if !inBreak { out.append(" ") }
            } else {
                if scalar == "\\" || scalar == "\"" { out.append("\\") }
                out.append(scalar)
            }
            inBreak = isBreak
        }
        out.append("\"")
        return String(out)
    }
}
