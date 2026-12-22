// Finding a book or a film to keep (docs/ios/port/14-books-and-films.md §2.8,
// §3.7; vectors §5.1.5; `src/services/catalogService.js`): Bookhive's own
// catalogue for books, Wikidata for films. Both are public and need no
// account and no key.
//
// Here so far is the half with no network, which `LibraryTests` reads the
// catalogue through: the SPARQL query a film search sends, and its answer's
// rows as films. The searches themselves (§3.7's `init`, `searchBooks` and
// `searchFilms`) join with 14 §4's L5.
//
// Wikidata is the keyless stand-in for TMDB (spec §10.34): it gives the ids
// Popfeed matches a film by, but no posters.

import Foundation

public struct CatalogService: Sendable {
    /// The query a film search sends: films with a TMDB id (P4947), their
    /// IMDb id (P345), first release (P577) and directors (P57), in
    /// Wikidata's own search order. A limit is held to 1…30; 0 is 12, as the
    /// JS `Number(limit) || 12` reads it.
    public static func filmQuery(_ q: String, limit: Int = 12) -> String {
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
        LIMIT \(limit == 0 ? 12 : min(30, max(1, limit)))
        """
    }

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
                "title": .string(value("title")),
                "year": year.utf8.count == 4 && Library.isDigits(year) ? .string(year) : .null,
                "releaseDate": .string(released),
                "directors": .array(value("directors").unicodeScalars.split(separator: "|").map { .string(String($0)) }),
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
