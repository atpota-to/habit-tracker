// Books and films kept in another app: `src/utils/library.js`
// (docs/ios/port/14-books-and-films.md §5.1, every row;
// scripts/check-library.mjs' groups named in the headings). America/Los_Angeles
// unless a row says London, as the bench pins its zone, and NOW is Thursday 17
// December 2026, 18:30 there. The rows marked computed were printed by Node 22
// from the web modules under the same pins. Films' `tid` counts from 1 within
// each test: the bench's running count is given as each test's start.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LibraryTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "America/Los_Angeles")!)
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let now = cal.make(2026, 11, 17, 18, 30)
    static let nowLondon = london.make(2026, 11, 17, 18, 30)
    static let nowISO = "2026-12-18T02:30:00.000Z"
    static let today = "2026-12-17"
    static let did = "did:plc:reader"
    static let shelf = "buzz.bookhive.defs"
    static let log = "social.popfeed.feed.log"
    static let review = "social.popfeed.feed.review"
    static let listItem = "social.popfeed.feed.listItem"
    static let list = "social.popfeed.feed.list"

    static func json(_ text: String) throws -> JSONValue { try TrackerJSON.decode(Data(text.utf8)) }
    static func object(_ text: String) throws -> JSONObject { try #require(json(text).objectValue) }

    /// A number tracker, connected as a library is.
    static func tracker(_ library: String, name: String? = nil, _ more: JSONObject = [:]) -> TrackerRef {
        var connection = Library.libraryConnection(library)!
        connection["connectedAt"] = "2026-12-01T10:00:00Z"
        var value: JSONObject = ["inputMethod": "value", "connection": .object(connection)]
        value["name"] = name.map(JSONValue.string)
        return number(library, value.merging(more) { _, new in new })
    }
    static func number(_ rkey: String, _ value: JSONObject) -> TrackerRef {
        TrackerRef(uri: "at://did:plc:reader/to.atpota.tracker.number/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.number", value: value)
    }
    static let books = tracker("books", name: "Books")
    static let films = tracker("films", name: "Films")
    static let plain = number("plain", [:])

    static func book(_ rkey: String, _ value: JSONObject = [:]) -> LibraryRecord {
        let base: JSONObject = ["$type": "buzz.bookhive.book", "title": .string(rkey), "authors": "A",
                                "hiveId": .string("bk_" + rkey), "createdAt": "2026-01-01T00:00:00Z"]
        return LibraryRecord(uri: "at://did:plc:reader/buzz.bookhive.book/\(rkey)", cid: "cid-\(rkey)",
                             value: base.merging(value) { _, new in new })
    }
    static func rec(_ collection: String, _ rkey: String, _ value: JSONObject) -> LibraryRecord {
        LibraryRecord(uri: "at://did:plc:reader/\(collection)/\(rkey)", cid: "cid-\(rkey)",
                      value: ["$type": .string(collection)].merging(value) { _, new in new })
    }
    static let watchlist = rec(list, "wl", ["name": "Movie Watchlist", "listType": "movie_watchlist",
                                            "createdAt": "2026-01-01T00:00:00Z"])
    static let watched = rec(list, "wd", ["name": "Watched Movies", "listType": "watched_movies",
                                          "createdAt": "2026-01-01T00:00:00Z"])
    static let arrival = FilmWork(tmdbId: "329865", imdbId: "tt2543164", title: "Arrival", year: 2016,
                                  directors: ["Denis Villeneuve"], releaseDate: "2016-09-01T00:00:00.000Z")

    /// The bench's `tid`: "3tid" and a count, nine digits.
    final class Tids {
        var count: Int
        init(after count: Int = 0) { self.count = count }
        func next() -> String {
            count += 1
            let digits = String(count)
            return "3tid" + String(repeating: "0", count: 9 - digits.count) + digits
        }
    }

    static func entry(_ date: String, _ value: JSONValue, _ more: JSONObject = [:]) -> EntryRef {
        EntryRef(uri: "at://did:plc:reader/to.atpota.tracker.entry/\(date)", rkey: date,
                 collection: "to.atpota.tracker.entry",
                 value: ["date": .string(date), "value": value].merging(more) { _, new in new })
    }

    static func config(_ library: String) -> ConnectionConfig { ConnectionConfig(raw: Library.libraryConnection(library)!) }

    @Test func thePins() {
        #expect(ISOTime.string(Self.now) == Self.nowISO)
        #expect(ISOTime.string(Self.nowLondon) == "2026-12-17T18:30:00.000Z")
    }

    // MARK: 5.1.1 Which trackers are Books or Films: by their connection

    @Test func whichTrackers() throws {
        let books = try #require(Library.libraryConnection("books")), films = try #require(Library.libraryConnection("films"))
        #expect(Library.libraryOf(Self.books) == .books && Library.libraryOf(Self.films) == .films)              // 1
        #expect(Library.libraryOf(substrate: "number", connection: .object(films)) == .films)                    // 2
        func number(_ c: JSONObject) -> LibraryID? {
            let id = Library.libraryOf(substrate: "number", connection: .object(c))
            #expect(Library.libraryOf(Self.number("x", ["connection": .object(c)])) == id)
            #expect(Library.libraryOfConnection(.object(c)) == id)
            return id
        }
        #expect(number(["collection": "buzz.bookhive.book", "metric": "count"]) == nil)                          // 3
        #expect(number(books.merging(["metric": "sum"]) { _, new in new }) == nil)                               // 4
        #expect(number(["collection": "social.popfeed.feed.log",
                        "filters": [["path": "creativeWorkType", "op": "eq", "equals": "tv_show"]]]) == nil)     // 5
        #expect(Library.libraryOf(substrate: "dataset", connection: .object(books)) == nil)                      // 6
        var owned = books
        owned["filters"] = .array(try #require(books["filters"]?.arrayValue) + [["path": "owned", "op": "eq", "equals": "true"]])
        #expect(number(owned) == .books)                                                                         // 7
        // The same tracker as a dataset record.
        #expect(Library.libraryOf(TrackerRef(uri: "at://d/to.atpota.tracker.dataset/x", rkey: "x",
                                             collection: "to.atpota.tracker.dataset",
                                             value: ["connection": .object(books)])) == nil)
    }

    @Test func theConnections() throws {
        // 8: a copy, never the original.
        var copy = try #require(Library.libraryConnection("books"))
        copy["filters"] = [["path": "status", "op": "eq", "equals": "x"]]
        #expect(Library.books.connection["filters"]
            == [["path": "status", "op": "eq", "equals": "buzz.bookhive.defs#finished"]])
        // 9, 10
        #expect(Library.libraryConnection("books") == (try Self.object(#"{"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt","filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}]}"#)))
        #expect(Library.libraryConnection("films") == (try Self.object(#"{"collection":"social.popfeed.feed.log","metric":"count","dateField":"experiencedOn","filters":[{"path":"creativeWorkType","op":"eq","equals":"movie"}]}"#)))
        // The connections 05's vectors spell out.
        #expect(Self.config("books") == ConnectionTests.books && Self.config("films") == ConnectionTests.films)
        // 11
        #expect(Library.libraryConnection("x") == nil && Library.libraryConnection(nil) == nil)
        #expect(Library.libraryById("toString") == nil && Library.libraryById("__proto__") == nil)
        #expect(Library.libraryById(nil) == nil && Library.libraryById("books")?.id == .books)
        #expect(Library.libraryById("films") == Library.films && Library.info(.books) == Library.books)
        #expect(LibraryID.allCases.map(\.rawValue) == ["books", "films"])
    }

    @Test func theConditionReadsAsTheWebReadsIt() throws {
        func of(_ text: String) throws -> LibraryID? { Library.libraryOfConnection(try Self.json(text)) }
        #expect(try of(#"{"collection":"social.popfeed.feed.log","filters":[{"path":"creativeWorkType","equals":"movie"}]}"#) == .films)       // 12
        #expect(try of(#"{"collection":"social.popfeed.feed.log","filters":[{"path":"creativeWorkType","op":"neq","equals":"movie"}]}"#) == nil) // 13
        let books = try #require(Library.libraryConnection("books"))
        func with(_ more: JSONObject) -> LibraryID? { Library.libraryOfConnection(.object(books.merging(more) { _, new in new })) }
        #expect(with(["metric": 1]) == nil && with(["metric": "count"]) == .books && with(["metric": ""]) == .books)    // 14
        #expect(with(["metric": .null]) == .books && with(["metric": 0]) == .books && with(["metric": false]) == .books)
        #expect(with(["filters": [["path": "status", "op": "", "equals": "buzz.bookhive.defs#finished"]]]) == .books)   // 15
        #expect(with(["filters": "x"]) == nil)                                                                          // 16
        #expect(with(["filters": [.null, "x", 5]]) == nil)
        #expect(try of(#"{"collection":"social.popfeed.feed.log","filters":[{"path":"creativeWorkType"}]}"#) == nil)    // 17
        #expect(try of(#"{"collection":"social.popfeed.feed.log","filters":[{"path":"creativeWorkType","equals":null}]}"#) == nil)
        #expect(try of(#"{"metric":"count"}"#) == nil && Library.libraryOfConnection(nil) == nil)                       // 18
        #expect(Library.libraryOfConnection("buzz.bookhive.book") == nil && Library.libraryOfConnection(.null) == nil)
    }

    @Test func theSubstrateAndTheApp() throws {
        let books = JSONValue.object(try #require(Library.libraryConnection("books")))
        // 19
        #expect(Library.libraryOf(nil) == nil)
        #expect(Library.libraryOf(substrate: nil, connection: books) == .books)
        #expect(Library.libraryOf(substrate: "", connection: books) == .books)
        #expect(Library.libraryOf(substrate: "time", connection: books) == nil)
        // A record whose collection names no substrate reads its value's own.
        func odd(_ value: JSONObject) -> LibraryID? {
            Library.libraryOf(RepoRecord(uri: "at://d/x.y.z/1", rkey: "1", collection: "x.y.z", value: value))
        }
        #expect(odd(["connection": books]) == .books && odd(["connection": books, "substrate": "number"]) == .books)
        #expect(odd(["connection": books, "substrate": "time"]) == nil && odd(["connection": books, "substrate": 5]) == nil)
        #expect(odd(["connection": books, "substrate": .null]) == .books)
        // 20: a record has one connection, its value's; the JS's draft-level one
        // is the overload above.
        #expect(Library.libraryOf(Self.number("b", ["connection": books])) == .books)
        // 21
        #expect(Library.libraryApp(Self.films) == "Popfeed" && Library.libraryApp(Self.books) == "Bookhive")
        #expect(Library.libraryApp(Self.plain) == "" && Library.libraryApp(nil) == "")
    }

    @Test func handBuiltConnections() throws {                                                                          // 22
        let books = try #require(Library.libraryConnection("books")), films = try #require(Library.libraryConnection("films"))
        let condition = try #require(books["filters"]?.arrayValue?.first)
        func of(_ base: JSONObject, _ more: JSONObject = [:], without key: String? = nil) -> LibraryID? {
            var c = base.merging(more) { _, new in new }
            if let key { c[key] = nil }
            let id = Library.libraryOfConnection(.object(c))
            #expect(Library.libraryOf(substrate: "number", connection: .object(c)) == id)
            return id
        }
        #expect(of(books, ["dateField": "createdAt"]) == .books && of(books, without: "dateField") == .books)
        #expect(of(films, ["dateField": "createdAt"]) == .films && of(films, without: "dateField") == .films)
        #expect(of(books, ["dateField": "startedAt", "filters": [["path": "owned", "op": "exists"], condition,
                                                                 ["path": "stars", "op": "neq", "equals": ""]]]) == .books)
        #expect(of(books, ["filters": [["path": "status", "op": "contains", "equals": "buzz.bookhive.defs#finished"]]]) == nil)
        #expect(of(films, ["metric": "distinct"]) == nil)
    }

    // MARK: 5.1.2 Bare dates are the day they name, west of Greenwich too

    @Test func bareDates() throws {
        func day(_ rec: JSONValue, _ field: String, _ cal: JSCalendar = Self.cal) -> String? {
            Connections.recordLocalDate(rec, dateField: field, cal: cal)
        }
        #expect(day(["experiencedOn": "2026-08-15"], "experiencedOn") == "2026-08-15")                   // 1
        #expect(day(["experiencedOn": "2026-02-30"], "experiencedOn") == nil)                            // 2
        #expect(day(["finishedAt": "2026-12-17T02:00:00.000Z"], "finishedAt") == "2026-12-16")           // 3
        #expect(day(["finishedAt": "2026-12-17T02:00:00.000Z"], "finishedAt", Self.london) == "2026-12-17")
        #expect(day(["d": " 2026-08-15 "], "d") == "2026-08-15")                                         // 4

        func counted(_ records: [JSONValue], _ library: String, _ cal: JSCalendar = Self.cal) -> [String: Int] {
            Dictionary(uniqueKeysWithValues: Connections.deriveEntries(records, connection: Self.config(library), scale: 0, cal: cal)
                .map { ($0.date, $0.value) })
        }
        let logs: [JSONValue] = [
            ["creativeWorkType": "movie", "experiencedOn": "2026-12-01", "createdAt": "2026-12-02T01:00:00Z"],
            ["creativeWorkType": "movie", "experiencedOn": "2026-12-01", "createdAt": "2026-12-02T01:00:00Z"],
            ["creativeWorkType": "tv_show", "experiencedOn": "2026-12-01", "createdAt": "2026-12-02T01:00:00Z"],
            ["creativeWorkType": "movie", "experiencedOn": "2026-12-03", "createdAt": "2026-12-04T01:00:00Z"],
        ]
        #expect(counted(logs, "films") == ["2026-12-01": 2, "2026-12-03": 1])                            // 5
        let shelf: [JSONValue] = [
            ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-10T20:00:00Z"],
            ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-12-10T20:00:00Z"],
            ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-11T04:00:00Z"],
        ]
        #expect(counted(shelf, "books") == ["2026-12-10": 2])                                            // 6
        #expect(counted(shelf, "books", Self.london) == ["2026-12-10": 1, "2026-12-11": 1])
    }

    // MARK: 5.1.3 Stars: 1 to 10, in halves

    @Test func stars() {
        func clean(_ v: JSONValue?) -> Int? { Library.cleanStars(v) }
        func words(_ v: JSONValue?) -> String { Library.starWords(v) }
        #expect([9, 0, 11, "7", .null].map(clean) == [9, nil, nil, 7, nil])                              // 1
        #expect([9, 2, 1, 10, .null].map(words) == ["4½ stars", "1 star", "½ star", "5 stars", ""])      // 2
        #expect([4.5, 4.4, 0.5, 10.4, "x", nil, -1].map(clean) == [5, 4, 1, 10, nil, nil, nil])          // 3
        #expect([3, 4, 0, 11].map(words) == ["1½ stars", "2 stars", "", ""])                             // 4
        #expect(["7", 6.5, true].map(words) == ["3½ stars", "3½ stars", "½ star"])                       // 5
        #expect([true, ""].map(clean) == [1, nil])
        // Infinity and NaN, and a form's own stars.
        #expect(clean(.double(.infinity)) == nil && clean(.double(.nan)) == nil && clean("Infinity") == nil)
        #expect((0 ... 11).map { Library.cleanStars(Int?.some($0)) } == [nil, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, nil])
        #expect(Library.cleanStars(Int?.none) == nil && Library.starWords(Int?.none) == "")
        #expect(Library.starWords(Int?.some(9)) == "4½ stars" && Library.starWords(Int?.some(0)) == "")
    }

    // MARK: 5.1.4 Dates and text (computed)

    @Test func days() {
        let cal = Self.cal, now = Self.now
        #expect(Library.dayOf(now, cal: cal) == Self.today)                                              // 1
        let stored: [JSONValue] = ["", .null, "2026-12-03", "2026-12-04T03:00:00Z", "nope"]              // 2
        #expect(stored.map { Library.storedDay($0, cal: cal) } == ["", "", "2026-12-03", "2026-12-03", ""])
        #expect(stored.map { Library.storedDay($0, cal: Self.london) } == ["", "", "2026-12-03", "2026-12-04", ""])
        #expect(Library.storedDay(nil, cal: cal) == "")
        #expect(["2026-12-03", "2026-02-30", "2026-2-3", "", "2026-12-03T00:00:00Z"].map(Library.isDay)  // 3
            == [true, false, false, false, false])
        #expect(["0050-01-01", "0000-01-01", "0100-01-01", "2024-02-29", "2026-02-29"].map(Library.isDay) // 4
            == [false, false, true, true, false])
        #expect(!Library.isDay(nil) && !Library.isDay("2026-13-01") && !Library.isDay("2026-00-10") && !Library.isDay("2026-01-00"))
        #expect(!Library.isDay("２０２６-12-03"))

        func instant(_ day: String, _ prev: JSONValue?, _ cal: JSCalendar = Self.cal, _ now: Date = Self.now) -> JSONValue? {
            Library.instantFor(day, prev: prev, now: now, cal: cal)
        }
        #expect(instant("2026-12-03", nil) == "2026-12-03T20:00:00.000Z")                                // 5
        #expect(instant("2026-12-03", nil, Self.london, Self.nowLondon) == "2026-12-03T12:00:00.000Z")
        #expect(instant(Self.today, nil) == "2026-12-18T02:30:00.000Z")                                  // 6
        #expect(instant("2026-12-03", "2026-12-03T20:00:00Z") == "2026-12-03T20:00:00Z")                 // 7
        #expect(instant("2026-12-03", "2026-12-04T20:00:00Z") == "2026-12-03T20:00:00.000Z")             // 8
        #expect(instant("bad", nil) == nil && instant("", "2026-12-03T20:00:00Z") == nil)                // 9
        #expect(instant("2026-12-03", "2026-12-03") == "2026-12-03")                                     // 10

        #expect(["2026-12-03", "2025-06-01", "x", "2026-01-05"].map { Library.dayWords($0, now: now, cal: cal) } // 11
            == ["3 Dec", "1 Jun 2025", "", "5 Jan"])
        #expect((1 ... 12).map { Library.dayWords("2026-\($0 < 10 ? "0" : "")\($0)-09", now: now, cal: cal) }
            == ["9 Jan", "9 Feb", "9 Mar", "9 Apr", "9 May", "9 Jun", "9 Jul", "9 Aug", "9 Sep", "9 Oct", "9 Nov", "9 Dec"])
        #expect(["2026-12", "2025-12", "", "2026", "2026-1", "x-y"].map { Library.monthWords($0, now: now, cal: cal) } // 12
            == ["December", "December 2025", "", "", "January", ""])
        // A month there isn't: the web prints "undefined".
        #expect(Library.monthWords("2026-13", now: now, cal: cal) == "" && Library.monthWords("2026-00", now: now, cal: cal) == "")
    }

    @Test func text() {
        #expect(["abc", "👍🏽", "é", "👨‍👩‍👧", nil, "🇬🇧🇫🇷", "a\u{301}", "\r\n"].map(Library.graphemeCount)   // 13
            == [3, 1, 1, 1, 0, 2, 1, 1])
        #expect(Library.authorsList("A\tB\t \tC") == ["A", "B", "C"] && Library.authorsList("") == [])   // 14
        #expect(Library.authorsList(" Susanna Clarke ") == ["Susanna Clarke"])
        #expect(Library.authorsList(nil) == [] && Library.authorsList(.null) == [] && Library.authorsList(7) == ["7"])
        #expect([[], ["A"], ["A", "B"], ["A", "B", "C"], ["A", "", "B"], ["A", "B", "C", "D"]].map(Library.namesText) // 15
            == ["", "A", "A and B", "A, B and C", "A and B", "A, B, C and D"])
        #expect(Library.bookReviewMax == 15000 && Library.filmReviewMax == 15000)
    }

    // MARK: 5.1.5 The catalogue as the sheets read it

    static let hit: JSONValue = [
        "id": "bk_1", "title": "Piranesi", "authors": "Susanna Clarke", "numPages": 245, "publicationYear": 2020,
        "cover": "https://i.example/c.jpg", "thumbnail": "http://insecure/t.jpg",
        "identifiers": ["hiveId": "bk_1", "isbn13": "9781526622426", "goodreadsId": "50202953", "junk": 1],
    ]

    @Test func catalogueBooks() throws {
        #expect(Library.catalogBook(Self.hit) == CatalogBook(                                            // 1
            hiveId: "bk_1", title: "Piranesi", authors: "Susanna Clarke", year: 2020, pages: 245,
            cover: "https://i.example/c.jpg", thumbnail: nil,
            identifiers: ["hiveId": "bk_1", "goodreadsId": "50202953", "isbn13": "9781526622426"]))
        #expect(Library.catalogBook(["title": "No id", "authors": "X"]) == nil)                          // 2
        #expect(Library.catalogBook(["id": "bk_2", "title": "No author"]) == nil)
        #expect(Library.catalogBookLine(Library.catalogBook(Self.hit)) == "Susanna Clarke · 2020 · 245 pages") // 3
        #expect(Library.namesText(Library.authorsList("A\tB\tC")) == "A, B and C")                       // 4
        #expect(Library.catalogBook(["title": "T", "authors": "A", "identifiers": ["hiveId": " bk_3 "],  // 8
                                     "numPages": "300", "publicationYear": 0])
            == CatalogBook(hiveId: "bk_3", title: "T", authors: "A", pages: 300, identifiers: ["hiveId": "bk_3"]))
        #expect(Library.catalogBook([]) == nil && Library.catalogBook(nil) == nil && Library.catalogBook("x") == nil) // 9
        #expect(Library.catalogBook(["id": "b", "title": "T", "authors": "A", "cover": "HTTPS://x", "numPages": 12.5,
                                     "publicationYear": "1999"])
            == CatalogBook(hiveId: "b", title: "T", authors: "A", year: 1999, identifiers: ["hiveId": "b"]))
        #expect(Library.catalogBookLine(CatalogBook(hiveId: "", title: "", authors: "A\tB", identifiers: [:])) == "A and B") // 10
        #expect(Library.catalogBookLine(nil) == "")
        // A page count no Int holds is none.
        #expect(Library.catalogBook(["id": "b", "title": "T", "authors": "A", "numPages": 1e30])?.pages == nil)
    }

    @Test func theFilmSearchAndItsAnswer() throws {
        let q = CatalogService.filmQuery("say \"hi\"\n\\", limit: 12)                                    // 5
        #expect(q.contains(#"mwapi:search "say \"hi\" \\""#) && q.contains("LIMIT 12") && q.contains("wdt:P4947"))
        #expect(q == #"""
            SELECT ?item ?title ?tmdb (SAMPLE(?imdb0) AS ?imdb) (MIN(?date) AS ?released) (GROUP_CONCAT(DISTINCT ?dirName; separator="|") AS ?directors) (MIN(?ord) AS ?rank) WHERE {
              SERVICE wikibase:mwapi {
                bd:serviceParam wikibase:endpoint "www.wikidata.org"; wikibase:api "EntitySearch"; mwapi:search "say \"hi\" \\"; mwapi:language "en"; mwapi:limit "30".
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
            LIMIT 12
            """#)
        #expect(CatalogService.literal("a\r\n\t\tb\nc") == "\"a b c\"")
        func limit(_ q: String) -> String { String(q.split(separator: "\n").last ?? "") }                // 11
        #expect(limit(CatalogService.filmQuery("x", limit: 0)) == "LIMIT 12")
        #expect(limit(CatalogService.filmQuery("x", limit: 50)) == "LIMIT 30")
        #expect(limit(CatalogService.filmQuery("x", limit: -3)) == "LIMIT 1")
        #expect(limit(CatalogService.filmQuery("x")) == "LIMIT 12")

        let rows = try Self.json(#"""
            {"results":{"bindings":[
              {"item":{"value":"Q1"},"title":{"value":"Arrival"},"tmdb":{"value":"329865"},"imdb":{"value":"tt2543164"},"released":{"value":"2016-09-01T00:00:00Z"},"directors":{"value":"Denis Villeneuve"}},
              {"item":{"value":"Q2"},"title":{"value":"Arrival"},"tmdb":{"value":"329865"}},
              {"item":{"value":"Q3"},"title":{"value":"Bad"},"tmdb":{"value":"abc"}},
              {"item":{"value":"Q4"},"title":{"value":"The Arrival"},"tmdb":{"value":"12"},"imdb":{"value":"nope"},"directors":{"value":"A|B"}}
            ]}}
            """#)
        let films = CatalogService.filmsFromSparql(rows)                                                 // 6
        #expect(films == [Self.arrival, FilmWork(tmdbId: "12", title: "The Arrival", directors: ["A", "B"])])
        #expect(Library.catalogFilmLine(films[0]) == "2016 · Denis Villeneuve")                          // 7
        #expect(CatalogService.filmsFromSparql(nil) == [] && CatalogService.filmsFromSparql([:]) == [])  // 12
        #expect(Library.catalogFilmLine(films[1]) == "A and B" && Library.catalogFilmLine(nil) == "")    // 13
        #expect(Library.catalogFilmLine(FilmWork(tmdbId: "1", title: "T")) == "")
    }

    @Test func catalogueFilms() {
        #expect(Library.catalogFilm(["tmdbId": "329865", "imdbId": "tt2543164", "title": "Arrival", "year": 2016,
                                     "releaseDate": "2016-09-01", "directors": ["Denis Villeneuve"]]) == Self.arrival)
        #expect(Library.catalogFilm(["tmdbId": 329865, "title": " Arrival ", "imdbId": " tt2543164 ", "year": "2016", // 14
                                     "releaseDate": "2016-09-01", "directors": [" Denis Villeneuve ", "", .null]]) == Self.arrival)
        #expect(Library.catalogFilm(["tmdbId": "12a", "title": "x"]) == nil)                             // 15
        #expect(Library.catalogFilm(["tmdbId": "1", "title": ""]) == nil && Library.catalogFilm(nil) == nil)
        #expect(Library.catalogFilm(["tmdbId": " 12 ", "title": "T", "imdbId": "TT1", "releaseDate": "2016-9-1"]) // 16
            == FilmWork(tmdbId: "12", title: "T"))
    }

    // MARK: 5.1.6 The shelf

    static let shelfRecords = [
        book("r1", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-12-01T12:00:00Z",
                    "bookProgress": ["currentPage": 120, "totalPages": 245, "updatedAt": "2026-12-16T12:00:00Z"]]),
        book("r2", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-12-10T12:00:00Z"]),
        book("w1", ["status": "buzz.bookhive.defs#wantToRead", "createdAt": "2026-11-01T00:00:00Z"]),
        book("w2", ["status": "buzz.bookhive.defs#wantToRead", "createdAt": "2026-12-01T00:00:00Z"]),
        book("f1", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-03T20:00:00Z", "stars": 9]),
        book("f2", ["status": "buzz.bookhive.defs#finished", "finishedAt": "2025-06-01T20:00:00Z"]),
        book("a1", ["status": "buzz.bookhive.defs#abandoned"]),
        book("o1", ["status": "buzz.bookhive.defs#owned"]),
        book("o2"),
    ]

    @Test func theShelf() {
        let shelf = Library.bookShelf(Self.shelfRecords, now: Self.now, cal: Self.cal)
        #expect(shelf.reading.map(\.rkey) == ["r1", "r2"])                                               // 1
        #expect(shelf.reading[0].line == "Page 120 of 245"                                               // 2
            && shelf.reading[0].progress == ReadingProgress(value: 120, max: 245))
        #expect(shelf.reading[1].line == "Started 10 Dec" && shelf.reading[1].progress == nil)           // 3
        #expect(shelf.wantToRead.map(\.rkey) == ["w2", "w1"])                                            // 4
        #expect(shelf.finished.map(\.rkey) == ["f1", "f2"] && shelf.finishedThisYear == 1)               // 5
        #expect(shelf.finished.map(\.line) == ["Finished 3 Dec · 4½ stars", "Finished 1 Jun 2025"])      // 6
        #expect(shelf.finished.map(\.finished) == ["2026-12-03", "2025-06-01"])
        #expect(shelf.abandoned[0].line == "Didn’t finish")                                              // 7
        #expect(shelf.other.map(\.rkey).sorted() == ["o1", "o2"])
        #expect(shelf.total == 9)                                                                        // 8
        #expect(shelf.reading[0] == BookRow(                                                             // 9
            uri: "at://did:plc:reader/buzz.bookhive.book/r1", rkey: "r1", title: "r1", authors: "A", status: .reading,
            line: "Page 120 of 245", progress: ReadingProgress(value: 120, max: 245), finished: "", hiveId: "bk_r1", cover: nil))
        #expect(Library.bookShelf([], now: Self.now, cal: Self.cal) == BookShelf())
    }

    @Test func aRow() {
        func line(_ rkey: String, _ value: JSONObject) -> String {
            Library.bookRow(Self.book(rkey, value), now: Self.now, cal: Self.cal).line
        }
        #expect(line("a2", ["status": "buzz.bookhive.defs#abandoned", "stars": 3]) == "Didn’t finish · 1½ stars") // 10
        #expect(line("o3", ["stars": 4]) == "2 stars")
        #expect(line("f3", ["status": "buzz.bookhive.defs#finished"]) == "Finished")
        #expect(Library.bookRow(LibraryRecord(uri: "at://x/c/zz", value: ["authors": "A\tB"]), now: Self.now, cal: Self.cal) // 11
            == BookRow(uri: "at://x/c/zz", rkey: "zz", title: "Untitled", authors: "A and B", status: nil, line: ""))
        #expect(LibraryRecord(uri: "", value: [:]).rkey == "" && LibraryRecord(uri: "zz", value: [:]).rkey == "zz")
    }

    /// Two finished the same day go by when they were added, newest first, and
    /// two alike keep the order they were read in.
    @Test func theShelfsTies() {
        func finished(_ rkey: String, _ added: String) -> LibraryRecord {
            Self.book(rkey, ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-12-03T20:00:00Z", "createdAt": .string(added)])
        }
        let shelf = Library.bookShelf([finished("a", "2026-01-01T00:00:00Z"), finished("b", "2026-02-01T00:00:00Z"),
                                       finished("c", "2026-01-01T00:00:00Z")], now: Self.now, cal: Self.cal)
        #expect(shelf.finished.map(\.rkey) == ["b", "a", "c"])
    }

    /// The first date a record has wins, even one that isn't a text: `[]` is a
    /// value to the web and prints as nothing, so its book goes last; '' is
    /// none, and the next date stands (computed).
    @Test func aDateThatIsntText() {
        func reading(_ rkey: String, _ value: JSONObject) -> LibraryRecord {
            LibraryRecord(uri: "at://d/b/\(rkey)", value: ["status": "buzz.bookhive.defs#reading"].merging(value) { _, new in new })
        }
        let shelf = Library.bookShelf([reading("a", ["bookProgress": ["updatedAt": []], "startedAt": "2026-12-10"]),
                                       reading("b", ["bookProgress": ["updatedAt": ""], "startedAt": "2026-12-01"]),
                                       reading("c", ["createdAt": "2026-12-05"])], now: Self.now, cal: Self.cal)
        #expect(shelf.reading.map(\.rkey) == ["c", "b", "a"])
    }

    // MARK: 5.1.7 Statuses and progress (computed)

    @Test func statuses() {
        let values: [JSONObject?] = [["status": "buzz.bookhive.defs#finished"], ["status": "wantToRead"],      // 1
                                     ["status": "buzz.bookhive.defs#owned"], [:], nil, ["status": "x#y#reading"], ["status": "reading"]]
        #expect(values.map(Library.bookStatusOf) == [.finished, .wantToRead, nil, nil, nil, .reading, .reading])
        #expect(["reading", "x", "finished", "abandoned", "wantToRead"].map(Library.bookStatusToken)           // 2
            == ["buzz.bookhive.defs#reading", nil, "buzz.bookhive.defs#finished", "buzz.bookhive.defs#abandoned",
                "buzz.bookhive.defs#wantToRead"])
        #expect(BookStatus.allCases.map(\.rawValue) == ["reading", "wantToRead", "finished", "abandoned"])
    }

    @Test func progress() {
        func bar(_ p: JSONValue) -> ReadingProgress? { Library.readingProgress(["bookProgress": p]) }          // 3
        #expect(bar(["currentPage": 300, "totalPages": 272]) == ReadingProgress(value: 272, max: 272))
        #expect(bar(["currentPage": 120, "totalPages": 272]) == ReadingProgress(value: 120, max: 272))
        #expect(bar(["percent": 140]) == ReadingProgress(value: 100, max: 100))
        #expect(bar(["currentPage": 120]) == nil)
        #expect(bar(["totalPages": 0, "currentPage": 3, "percent": 40]) == ReadingProgress(value: 40, max: 100))
        #expect(bar(["percent": -5]) == ReadingProgress(value: 0, max: 100))
        #expect(Library.readingProgress([:]) == nil && Library.readingProgress(nil) == nil && bar("x") == nil)

        func line(_ value: JSONObject) -> String { Library.readingLine(value, now: Self.now, cal: Self.cal) }  // 4
        #expect(line(["bookProgress": ["currentPage": 120, "totalPages": 245]]) == "Page 120 of 245")
        #expect(line(["bookProgress": ["currentPage": 120]]) == "Page 120")
        #expect(line(["bookProgress": ["percent": 40]]) == "40% read")
        #expect(line(["startedAt": "2026-12-03T20:00:00Z"]) == "Started 3 Dec")
        #expect(line(["startedAt": "2025-12-03T20:00:00Z"]) == "Started 3 Dec 2025")
        #expect(line([:]) == "" && line(["bookProgress": ["percent": -5]]) == "-5% read")
        #expect(line(["bookProgress": ["currentPage": "120"], "startedAt": "2026-12-03T20:00:00Z"]) == "Started 3 Dec")
    }

    // MARK: 5.1.8 The book sheet: its draft and what stops a save

    static let fresh = Library.bookForm(nil, pages: 245, cal: cal)
    static let reading = Library.setBookStatus(fresh, "reading", today: today)
    static let done = Library.setBookStatus(reading, "finished", today: today)

    static func with<T>(_ value: T, _ change: (inout T) -> Void) -> T {
        var copy = value
        change(&copy)
        return copy
    }

    @Test func theBookDraft() {
        #expect(Self.fresh == BookForm(status: .wantToRead, started: "", finished: "", stars: nil, review: "",  // 1
                                       owned: false, page: "", pages: "245"))
        #expect(Self.reading == Self.with(Self.fresh) { $0.status = .reading; $0.started = "2026-12-17" })     // 2
        #expect(Self.done == Self.with(Self.reading) { $0.status = .finished; $0.finished = "2026-12-17" })    // 3
        let chosen = Self.with(Self.reading) { $0.started = "2026-11-01" }
        #expect(Library.setBookStatus(chosen, "reading", today: Self.today).started == "2026-11-01")           // 4
        #expect(Library.setBookStatus(Self.fresh, "owned", today: Self.today) == Self.fresh)                   // 5
        let held = Self.book("x", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-11-02T18:00:00Z", // 19
                                   "bookProgress": ["currentPage": 50, "totalPages": 300, "currentChapter": 4,
                                                    "updatedAt": "2026-12-01T00:00:00Z"],
                                   "stars": 6, "review": "Good", "owned": true])
        #expect(Library.bookForm(held.value, cal: Self.cal)
            == BookForm(status: .reading, started: "2026-11-02", finished: "", stars: 6, review: "Good", owned: true,
                        page: "50", pages: "300"))
        #expect(Library.bookForm(Self.book("o", ["status": "buzz.bookhive.defs#owned"]).value, cal: Self.cal)  // 20
            == BookForm(status: nil))
        #expect(Library.bookForm(nil, cal: Self.cal) == BookForm(status: .wantToRead))
    }

    @Test func whatStopsABook() {
        func problem(_ form: BookForm?, today: String? = Self.today) -> String { Library.bookProblem(form, today: today, locale: Units.enUS) }
        func reading(_ change: (inout BookForm) -> Void) -> String { problem(Self.with(Self.reading, change)) }
        func done(_ change: (inout BookForm) -> Void) -> String { problem(Self.with(Self.done, change)) }
        #expect(reading { $0.page = "300"; $0.pages = "245" } == "The page is past the last one, 245.")        // 6
        #expect(reading { $0.page = "1.5" } == "The page is a whole number, 1 or more.")                       // 7
        #expect(done { $0.started = "2026-12-10"; $0.finished = "2026-12-01" } == "It finishes before it starts.") // 8
        #expect(done { $0.finished = "2026-12-20" } == "The day you finished is still to come.")               // 9
        #expect(problem(Self.with(Self.fresh) { $0.status = nil }) == "Choose a shelf for it.")                // 10
        #expect(problem(Self.done) == "")                                                                      // 11
        #expect(reading { $0.page = "0" } == "The page is a whole number, 1 or more.")                         // 12
        #expect(reading { $0.pages = "x" } == "The pages are a whole number, 1 or more.")
        #expect(reading { $0.started = "2026-13-01" } == "The day you started isn’t a date.")                  // 13
        #expect(done { $0.finished = "2026-12-1" } == "The day you finished isn’t a date.")
        #expect(reading { $0.started = "2026-12-18" } == "The day you started is still to come.")              // 14
        #expect(done { $0.review = String(repeating: "x", count: 15001) } == "A review holds 15,000 characters at most.") // 15
        #expect(done { $0.review = String(repeating: "x", count: 15000) } == "")
        #expect(reading { $0.finished = "2026-12-20" } == "")                                                  // 16
        #expect(problem(Self.with(Self.reading) { $0.started = "2026-12-18" }, today: nil) == "")              // 17
        #expect(problem(nil, today: nil) == "Choose a shelf for it.")                                          // 18
        // Spaces around the digits and a leading zero read as the number does;
        // digits past Int aren't one.
        #expect(reading { $0.page = " 12 "; $0.pages = "007" } == "The page is past the last one, 7.")
        #expect(reading { $0.page = "99999999999999999999" } == "The page is a whole number, 1 or more.")
        #expect(reading { $0.page = "٣" } == "The page is a whole number, 1 or more.")
    }

    // MARK: 5.1.8 A book's record: only what the sheet owns changes

    static let piranesi = CatalogBook(hiveId: "bk_9", title: "Piranesi", authors: "Susanna Clarke", pages: 245,
                                      identifiers: ["hiveId": "bk_9", "isbn13": "9781526622426"])
    static let prev: JSONObject = [
        "$type": "buzz.bookhive.book", "title": "T", "authors": "A", "hiveId": "bk_1", "createdAt": "2026-01-01T00:00:00Z",
        "status": "buzz.bookhive.defs#reading", "startedAt": "2026-11-02T18:00:00Z",
        "bookProgress": ["currentPage": 50, "totalPages": 300, "currentChapter": 4, "updatedAt": "2026-12-01T00:00:00Z"],
        "cover": ["ref": "keep"], "hiveBookUri": "at://x", "tags": ["mine"],
    ]
    static let form = Library.bookForm(prev, cal: cal)
    static func record(_ form: BookForm, _ prev: JSONObject? = prev, cal: JSCalendar = cal, now: Date = now) -> JSONObject {
        Library.bookRecord(prev: prev, form: form, now: now, cal: cal)
    }

    @Test func aNewBooksRecord() throws {
        #expect(Library.catalogBook(["id": "bk_9", "title": "Piranesi", "authors": "Susanna Clarke", "numPages": 245,
                                     "identifiers": ["isbn13": "9781526622426"]]) == Self.piranesi)
        let reading = Library.bookRecord(prev: nil, form: Self.reading, book: Self.piranesi,                   // 21
                                         cover: ["$type": "blob", "ref": ["$link": "bafy"]], now: Self.now, cal: Self.cal)
        #expect(reading == (try Self.object(#"{"$type":"buzz.bookhive.book","title":"Piranesi","authors":"Susanna Clarke","hiveId":"bk_9","createdAt":"2026-12-18T02:30:00.000Z","identifiers":{"hiveId":"bk_9","isbn13":"9781526622426"},"cover":{"$type":"blob","ref":{"$link":"bafy"}},"status":"buzz.bookhive.defs#reading","startedAt":"2026-12-18T02:30:00.000Z","bookProgress":{"totalPages":245,"updatedAt":"2026-12-18T02:30:00.000Z"}}"#)))
        let wanted = Library.bookRecord(prev: nil, form: Library.bookForm(nil, cal: Self.cal), book: Self.piranesi, // 29
                                        now: Self.now, cal: Self.cal)
        #expect(wanted == (try Self.object(#"{"$type":"buzz.bookhive.book","title":"Piranesi","authors":"Susanna Clarke","hiveId":"bk_9","createdAt":"2026-12-18T02:30:00.000Z","identifiers":{"hiveId":"bk_9","isbn13":"9781526622426"},"status":"buzz.bookhive.defs#wantToRead"}"#)))
        // Bookhive's limits, in UTF-16 units.
        var long = Self.piranesi
        long.title = String(repeating: "t", count: 600)
        long.authors = String(repeating: "a", count: 2100)
        let cut = Library.bookRecord(prev: nil, form: Self.fresh, book: long, now: Self.now, cal: Self.cal)
        #expect(cut["title"]?.stringValue?.count == 512 && cut["authors"]?.stringValue?.count == 2048)
    }

    @Test func anEditedBooksRecord() throws {
        func changed(_ change: (inout JSONObject) -> Void) -> JSONObject { Self.with(Self.prev, change) }
        #expect(Self.record(Self.form) == Self.prev)                                                           // 22
        #expect(Self.record(Self.with(Self.form) { $0.page = "80" }) == changed {                              // 23
            $0["bookProgress"] = ["currentPage": 80, "totalPages": 300, "currentChapter": 4,
                                  "updatedAt": "2026-12-18T02:30:00.000Z", "percent": 27]
        })
        let finished = Library.setBookStatus(Self.form, "finished", today: Self.today)
        let loved = Self.with(finished) { $0.stars = 9; $0.review = "  Loved it  "; $0.owned = true }
        #expect(Self.record(loved) == changed {                                                                // 24
            $0["status"] = "buzz.bookhive.defs#finished"
            $0["finishedAt"] = "2026-12-18T02:30:00.000Z"
            $0["stars"] = 9
            $0["review"] = "Loved it"
            $0["owned"] = true
        })
        let past = Self.with(finished) { $0.finished = "2026-12-03" }                                          // 25
        let record = Self.record(past)
        #expect(record["finishedAt"] == "2026-12-03T20:00:00.000Z")
        #expect(Library.storedDay(record["finishedAt"], cal: Self.cal) == "2026-12-03")
        #expect(Self.record(past, cal: Self.london, now: Self.nowLondon)["finishedAt"] == "2026-12-03T12:00:00.000Z")
        let rated = changed { $0["stars"] = 6; $0["review"] = "x"; $0["owned"] = true }                        // 26
        #expect(Self.record(Self.with(Self.form) { $0.stars = nil; $0.review = ""; $0.owned = false }, rated)
            == changed { $0["owned"] = false })
        let read = changed { $0["status"] = "buzz.bookhive.defs#finished"; $0["finishedAt"] = "2026-03-01T12:00:00Z" } // 27
        #expect(Self.record(Self.form, read) == changed { $0["finishedAt"] = "2026-03-01T12:00:00Z" })
        #expect(Self.record(Self.with(Self.form) { $0.started = "" }) == changed { $0["startedAt"] = nil })    // 30
        #expect(Self.record(Self.with(Self.form) { $0.page = ""; $0.pages = "" }) == changed {                 // 31
            $0["bookProgress"] = ["currentChapter": 4, "updatedAt": "2026-12-18T02:30:00.000Z"]
        })
        // A shelf this app doesn't know stays; pages typed wrong change nothing.
        let owned = changed { $0["status"] = "buzz.bookhive.defs#owned" }
        #expect(Self.record(Library.bookForm(owned, cal: Self.cal), owned) == owned)
        #expect(Self.record(Self.with(Self.form) { $0.page = "x" }) == Self.prev)
        // No pages at all, which `bookProblem` stops, is the whole of them (computed).
        #expect(Self.record(Self.with(Self.form) { $0.pages = "0" })["bookProgress"]
            == ["currentPage": 50, "totalPages": 0, "currentChapter": 4, "updatedAt": "2026-12-18T02:30:00.000Z", "percent": 100])
    }

    @Test func aBookAlreadyOnTheShelf() {                                                                       // 28
        #expect(Library.findBook([Self.book("a"), Self.book("b")], hiveId: "bk_b")?.uri.hasSuffix("/b") == true)
        #expect(Library.findBook([], hiveId: "bk_b") == nil && Library.findBook([Self.book("a")], hiveId: "") == nil)
        #expect(Library.findBook([Self.book("a")], hiveId: nil) == nil)
    }

    // MARK: 5.1.9 The diary and the watchlist

    static let logs = [
        rec(log, "l1", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "1"], "title": "One", "experiencedOn": "2026-12-15",
                        "rating": 8, "reviewUri": "at://did:plc:reader/social.popfeed.feed.review/v1",
                        "releaseDate": "2001-01-01T00:00:00.000Z", "mainCredit": "D"]),
        rec(log, "l2", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "2"], "title": "Two", "experiencedOn": "2026-11-30",
                        "isRevisit": true]),
        rec(log, "l3", ["creativeWorkType": "tv_show", "identifiers": ["tmdbId": "3"], "title": "Show", "experiencedOn": "2026-12-16"]),
        rec(log, "l4", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "4"], "title": "Old", "experiencedOn": "2025-12-31"]),
    ]
    static let reviews = [rec(review, "v1", ["rating": 8, "text": "Yes", "identifiers": ["tmdbId": "1"]])]
    static func item(_ rkey: String, _ kind: String, _ tmdbId: String, _ title: String, _ list: LibraryRecord, _ added: String) -> LibraryRecord {
        rec(listItem, rkey, ["creativeWorkType": .string(kind), "identifiers": ["tmdbId": .string(tmdbId)], "title": .string(title),
                             "listUri": .string(list.uri), "addedAt": .string(added)])
    }
    static let items = [
        item("i1", "movie", "7", "Seven", watchlist, "2026-12-01T00:00:00Z"),
        item("i2", "movie", "8", "Eight", watchlist, "2026-12-05T00:00:00Z"),
        item("i3", "movie", "9", "Nine", watched, "2026-12-05T00:00:00Z"),
        item("i4", "book", "1", "Book", watchlist, "2026-12-06T00:00:00Z"),
    ]
    static func film(_ tmdbId: String) -> FilmWork { FilmWork(tmdbId: tmdbId, title: "") }

    @Test func theDiary() {
        let diary = Library.filmDiary(logs: Self.logs, reviews: Self.reviews, now: Self.now, cal: Self.cal)
        #expect(diary.total == 3 && diary.months.map(\.label) == ["December", "November", "December 2025"])     // 1
        #expect(diary.months.map(\.month) == ["2026-12", "2026-11", "2025-12"])
        #expect(diary.months[0].rows == [FilmDiaryRow(                                                         // 2
            uri: "at://did:plc:reader/social.popfeed.feed.log/l1", rkey: "l1", title: "One", day: "2026-12-15", dayWords: "15 Dec",
            line: "2001 · D", stars: 8, revisit: false, reviewed: true, poster: nil, posterUrl: nil)])
        #expect(diary.months[1].rows == [FilmDiaryRow(                                                         // 3
            uri: "at://did:plc:reader/social.popfeed.feed.log/l2", rkey: "l2", title: "Two", day: "2026-11-30", dayWords: "30 Nov",
            line: "", stars: nil, revisit: true, reviewed: false)])
        #expect(diary.months[2].rows.map { "\($0.rkey) \($0.dayWords)" } == ["l4 31 Dec 2025"])
        #expect(Library.filmDiary(logs: [], reviews: [], now: Self.now, cal: Self.cal) == FilmDiary())
        // The review the log names, else the first that names the log.
        let log = Self.rec(Self.log, "z", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "1"], "experiencedOn": "2026-12-01",
                                           "reviewUri": "at://d/r/2"])
        let two = [LibraryRecord(uri: "at://d/r/1", value: ["logUri": .string(log.uri), "rating": 4, "text": " "]),
                   LibraryRecord(uri: "at://d/r/2", value: ["rating": 9, "text": "x"])]
        func row(_ reviews: [LibraryRecord]) -> FilmDiaryRow? {
            Library.filmDiary(logs: [log], reviews: reviews, now: Self.now, cal: Self.cal).months.first?.rows.first
        }
        #expect(row(two)?.stars == 9 && row(two)?.reviewed == true && row(two) == row(two.reversed()))
        #expect(row([two[0]])?.stars == 4 && row([two[0]])?.reviewed == false)
    }

    @Test func theWatchlist() {
        let both = [Self.watchlist, Self.watched]
        let rows = Library.filmWatchlist(items: Self.items, lists: both)                                       // 4
        #expect(rows.map(\.title) == ["Eight", "Seven"])
        #expect(rows[0].film == FilmWork(tmdbId: "8", title: "Eight") && rows[0].line == "")
        #expect(Library.watchlistItemFor(items: Self.items, lists: [Self.watchlist], film: Self.film("7"))?.uri.hasSuffix("/i1") == true) // 5
        #expect(Library.watchedItemFor(items: Self.items, lists: [Self.watched], film: Self.film("9"))?.uri.hasSuffix("/i3") == true)
        #expect(Library.watchlistItemFor(items: Self.items, lists: [Self.watchlist], film: Self.film("9")) == nil) // 6
        let loose = Self.rec(Self.listItem, "iz", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "5"], "listType": "movie_watchlist"])
        #expect(Library.watchlistItemFor(items: [loose], lists: [], film: Self.film("5"))?.uri.hasSuffix("/iz") == true) // 7
        let older = Self.rec(Self.list, "wl0", ["listType": "movie_watchlist", "createdAt": "2025-01-01T00:00:00Z"])
        #expect(Library.systemList([Self.watchlist, older], listType: "movie_watchlist") == older)             // 8
        #expect(Library.systemList([], listType: "movie_watchlist") == nil)
    }

    // MARK: 5.1.10 Films' works and reviews (computed)

    @Test func theSameWork() {
        #expect(Library.sameWork(.of(["identifiers": ["tmdbId": 1]]), .of(Self.film("1"))))                     // 1
        #expect(Library.sameWork(.of(["identifiers": ["imdbId": "tt1"]]), .of(["identifiers": ["tmdbId": "2", "imdbId": "tt1"]]))) // 2
        #expect(!Library.sameWork(.of(["identifiers": ["tmdbId": "1", "imdbId": "tt1"]]),                      // 3
                                  .of(["identifiers": ["tmdbId": "2", "imdbId": "tt1"]])))
        #expect(!Library.sameWork(.of(JSONObject()), .of(JSONObject())))                                       // 4
        #expect(!Library.sameWork(.of(JSONObject?.none), .of(["tmdbId": "1"])))
        #expect(!Library.sameWork(.of(Library.filmFromRecord(["identifiers": ["imdbId": "tt1"]])),             // 5
                                  .of(["identifiers": ["imdbId": "tt1"]])))
        #expect(Library.sameWork(.of(["tmdbId": "5"]), .of(["identifiers": ["tmdbId": 5]])))                   // 6
        // Identifiers of another shape name none, and hide a top-level id.
        #expect(WorkIDs.of(["identifiers": "x", "tmdbId": "5"]) == WorkIDs())
        #expect(WorkIDs.of(["identifiers": [:], "tmdbId": "5"]) == WorkIDs())
        #expect(WorkIDs.of(["identifiers": .null, "tmdbId": "5"]) == WorkIDs(tmdbId: "5"))
    }

    @Test func aFilmFromARecord() {
        #expect(Library.filmIdentifiers(Self.arrival) == ["tmdbId": "329865", "imdbId": "tt2543164"])          // 7
        #expect(Library.filmIdentifiers(FilmWork(tmdbId: "", title: "")) == [:])
        #expect(Library.filmFromRecord(["creativeWorkType": "movie", "identifiers": ["tmdbId": 329865], "title": "Arrival", // 8
                                        "releaseDate": "2016-11-11", "mainCredit": " Denis Villeneuve "])
            == FilmWork(tmdbId: "329865", title: "Arrival", year: 2016, directors: ["Denis Villeneuve"], releaseDate: "2016-11-11"))
        #expect(Library.filmFromRecord([:]) == FilmWork(tmdbId: "", title: "Untitled"))                        // 9
        #expect(Library.filmFromRecord(nil) == nil)
        #expect(Library.filmFromRecord(["identifiers": ["tmdbId": 7, "imdbId": "tt7"], "releaseDate": "1999-01-01T00:00:00Z", "title": ""]) // 10
            == FilmWork(tmdbId: "7", imdbId: "tt7", title: "Untitled", year: 1999, releaseDate: "1999-01-01T00:00:00Z"))
    }

    @Test func aLogsReview() {
        let rlog = LibraryRecord(uri: "at://d/social.popfeed.feed.log/lg", value: ["reviewUri": "at://d/social.popfeed.feed.review/9"])
        let r8 = LibraryRecord(uri: "at://d/social.popfeed.feed.review/8", value: ["logUri": "at://d/social.popfeed.feed.log/lg"])
        let r9 = LibraryRecord(uri: "at://d/social.popfeed.feed.review/9", value: [:])
        // The one the log names, whatever order they came in.
        #expect(Library.reviewFor(rlog, reviews: [r8, r9]) == r9)                                              // 11
        #expect(Library.reviewFor(rlog, reviews: [r8]) == r8, "that one gone")
        #expect(Library.reviewFor(LibraryRecord(uri: rlog.uri, value: [:]), reviews: [r8]) == r8)              // 12
        #expect(Library.reviewFor(rlog, reviews: [r9, r8]) == r9)
        #expect(Library.reviewFor(nil, reviews: [r8]) == nil)                                                  // 13
        #expect(Library.reviewFor(LibraryRecord(uri: "x", value: [:]), reviews: [r9]) == nil)
    }

    // MARK: 5.1.11 The film sheet: its draft and what stops a save

    static let ff = Library.filmForm(today: today)

    @Test func theFilmDraft() throws {
        #expect(Self.ff == FilmForm(status: .watched, day: "2026-12-17", stars: nil, review: "", spoilers: false,  // 1
                                    revisit: false, unwatchlist: true))
        #expect(Library.filmForm(onWatchlist: true, today: Self.today).status == .watchlist)                   // 2
        #expect(Library.filmForm(log: Self.logs[0], review: Self.reviews[0], onWatchlist: true, today: Self.today) // 11
            == FilmForm(status: .watched, day: "2026-12-15", stars: 8, review: "Yes"))
        #expect(Library.filmForm(today: nil) == FilmForm(status: .watched, day: ""))                           // 12
        #expect(Library.listRecord(.watched, now: Self.now) == (try Self.object(#"{"$type":"social.popfeed.feed.list","name":"Watched Movies","listType":"watched_movies","description":"A list of movies I have watched","ordered":false,"tags":[],"createdAt":"2026-12-18T02:30:00.000Z"}"#))) // 13
        #expect(Library.listRecord(.watchlist, now: Self.now) == (try Self.object(#"{"$type":"social.popfeed.feed.list","name":"Movie Watchlist","listType":"movie_watchlist","description":"A list of movies I want to watch","ordered":false,"tags":[],"createdAt":"2026-12-18T02:30:00.000Z"}"#)))
    }

    @Test func whatStopsAFilm() {
        func problem(_ change: (inout FilmForm) -> Void) -> String { Library.filmProblem(Self.with(Self.ff, change), today: Self.today, locale: Units.enUS) }
        #expect(problem { $0.review = "Great" } == "Give it stars to keep a review: Popfeed keeps a review with its stars.") // 3
        #expect(problem { $0.day = "2026-12-18" } == "That day is still to come.")                             // 4
        #expect(problem { $0.stars = 7; $0.review = "Great" } == "")                                           // 5
        #expect(problem { $0.status = .watchlist; $0.day = "" } == "")                                         // 6
        #expect(problem { $0.status = nil } == "Choose watched or want to watch.")                             // 7
        #expect(Library.filmProblem(nil, today: nil, locale: Units.enUS) == "Choose watched or want to watch.")
        #expect(problem { $0.day = "" } == "Choose the day you watched it.")                                   // 8
        #expect(problem { $0.stars = 7; $0.review = String(repeating: "x", count: 15001) } == "A review holds 15,000 characters at most.") // 9
        #expect(problem { $0.review = "   " } == "")                                                           // 10
        #expect(Library.filmProblem(Self.with(Self.ff) { $0.day = "2026-12-18" }, today: nil, locale: Units.enUS) == "")
    }

    // MARK: 5.1.12 A film's writes, in order

    static let queued = rec(listItem, "q1", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"], "title": "Arrival",
                                             "listUri": .string(watchlist.uri), "listType": "movie_watchlist",
                                             "addedAt": "2026-11-01T00:00:00Z", "posterUrl": "https://keep"])
    static let seen = rec(listItem, "s1", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"],
                                           "listUri": .string(watched.uri), "addedAt": "2025-01-01T00:00:00Z"])
    static let state = FilmState(did: did, items: [queued], lists: [watchlist])
    static let starred = with(ff) { $0.stars = 9; $0.review = "Big"; $0.spoilers = true }
    static let oldReview = rec(review, "rv", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"], "rating": 6, "text": "Ok",
                                              "createdAt": "2026-12-01T00:00:00Z", "facets": [], "tags": ["x"]])
    static let oldLog = rec(log, "lg", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"], "title": "Arrival",
                                        "experiencedOn": "2026-12-01", "rating": 6, "reviewUri": .string(oldReview.uri),
                                        "createdAt": "2026-12-01T00:00:00Z", "poster": ["ref": "p"], "genres": ["Sci-Fi"]])
    static let edited = FilmState(did: did, logs: [oldLog], reviews: [oldReview])

    /// Arrival's work fields and more, with NOW for `T`.
    static func work(_ more: String) throws -> JSONObject {
        try object(#"{"creativeWorkType":"movie","identifiers":{"tmdbId":"329865","imdbId":"tt2543164"},"title":"Arrival","mainCredit":"Denis Villeneuve","mainCreditRole":"director","releaseDate":"2016-09-01T00:00:00.000Z"}"#)
            .merging(object(more.replacingOccurrences(of: "\"T\"", with: "\"\(nowISO)\""))) { _, new in new }
    }
    static func plan(_ state: FilmState, _ form: FilmForm, _ film: FilmWork = arrival, log: LibraryRecord? = nil, tid: Tids) -> [LibraryOp] {
        Library.planFilmSave(state, form: form, film: film, log: log, now: now, tid: tid.next)
    }
    static func op(_ kind: LibraryOp.Kind, _ collection: String, _ rkey: String, _ record: JSONObject? = nil, swap: String? = nil) -> LibraryOp {
        LibraryOp(op: kind, collection: collection, rkey: rkey, record: record, swap: swap)
    }

    @Test func aFilmLogged() throws {
        let tid = Tids()
        #expect(Self.plan(Self.state, Self.starred, tid: tid) == [                                             // 1
            Self.op(.create, Self.review, "3tid000000002", try Self.work(#"{"$type":"social.popfeed.feed.review","rating":9,"createdAt":"T","logUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000001","isRevisit":false,"text":"Big","containsSpoilers":true}"#)),
            Self.op(.create, Self.log, "3tid000000001", try Self.work(#"{"$type":"social.popfeed.feed.log","experiencedOn":"2026-12-17","isRevisit":false,"createdAt":"T","rating":9,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/3tid000000002"}"#)),
            Self.op(.create, Self.list, "3tid000000003", Library.listRecord(.watched, now: Self.now)),
            Self.op(.put, Self.listItem, "q1", try Self.object(#"{"$type":"social.popfeed.feed.listItem","creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","listUri":"at://did:plc:reader/social.popfeed.feed.list/3tid000000003","listType":"watched_movies","addedAt":"2026-11-01T00:00:00Z","posterUrl":"https://keep","completedAt":"2026-12-18T02:30:00.000Z","sourceLogUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000001"}"#), swap: "cid-q1"),
        ])
        let kept = Self.with(Self.state) { $0.lists = [Self.watchlist, Self.watched] }                         // 2
        #expect(Self.plan(kept, Self.with(Self.ff) { $0.unwatchlist = false }, tid: tid) == [
            Self.op(.create, Self.log, "3tid000000004", try Self.work(#"{"$type":"social.popfeed.feed.log","experiencedOn":"2026-12-17","isRevisit":false,"createdAt":"T"}"#)),
            Self.op(.create, Self.listItem, "3tid000000005", try Self.work(#"{"$type":"social.popfeed.feed.listItem","listUri":"at://did:plc:reader/social.popfeed.feed.list/wd","listType":"watched_movies","addedAt":"T","completedAt":"T","sourceLogUri":"at://did:plc:reader/social.popfeed.feed.log/3tid000000004"}"#)),
        ])
        let again = FilmState(did: Self.did, items: [Self.seen], lists: [Self.watched])                        // 3
        #expect(Self.plan(again, Self.with(Self.ff) { $0.revisit = true }, tid: tid) == [
            Self.op(.create, Self.log, "3tid000000006", try Self.work(#"{"$type":"social.popfeed.feed.log","experiencedOn":"2026-12-17","isRevisit":true,"createdAt":"T"}"#)),
        ])
        #expect(Self.plan(FilmState(did: Self.did), Self.with(Self.ff) { $0.status = .watchlist }, tid: tid) == [ // 4
            Self.op(.create, Self.list, "3tid000000007", Library.listRecord(.watchlist, now: Self.now)),
            Self.op(.create, Self.listItem, "3tid000000008", try Self.work(#"{"$type":"social.popfeed.feed.listItem","listUri":"at://did:plc:reader/social.popfeed.feed.list/3tid000000007","listType":"movie_watchlist","addedAt":"T"}"#)),
        ])
        #expect(Self.plan(Self.state, Self.with(Self.starred) { $0.status = .watchlist }, tid: tid) == [])     // 5
        #expect(tid.count == 8)
    }

    @Test func aDiaryEntryEdited() throws {
        let tid = Tids(after: 8)
        let form = Library.filmForm(log: Self.oldLog, review: Self.oldReview, today: Self.today)               // 6
        #expect(form == FilmForm(status: .watched, day: "2026-12-01", stars: 6, review: "Ok"))
        let film = try #require(Library.filmFromRecord(Self.oldLog.value))
        #expect(film == FilmWork(tmdbId: "329865", title: "Arrival", poster: ["ref": "p"]))
        #expect(Self.plan(Self.edited, Self.with(form) { $0.stars = 8; $0.day = "2026-12-02" }, film, log: Self.oldLog, tid: tid) == [ // 7
            Self.op(.put, Self.review, "rv", try Self.object(#"{"$type":"social.popfeed.feed.review","creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"rating":8,"text":"Ok","createdAt":"2026-12-01T00:00:00Z","facets":[],"tags":["x"],"logUri":"at://did:plc:reader/social.popfeed.feed.log/lg","isRevisit":false,"containsSpoilers":false}"#), swap: "cid-rv"),
            Self.op(.put, Self.log, "lg", try Self.object(#"{"$type":"social.popfeed.feed.log","creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-02","rating":8,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/rv","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":"2026-12-18T02:30:00.000Z"}"#), swap: "cid-lg"),
        ])
        #expect(Self.plan(Self.edited, Self.with(form) { $0.stars = nil; $0.review = "" }, film, log: Self.oldLog, tid: tid) == [ // 8
            Self.op(.put, Self.log, "lg", try Self.object(#"{"$type":"social.popfeed.feed.log","creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-01","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":"2026-12-18T02:30:00.000Z"}"#), swap: "cid-lg"),
            Self.op(.delete, Self.review, "rv", swap: "cid-rv"),
        ])
        #expect(tid.count == 8)
        let unrated = Self.with(Self.edited) {                                                                 // 9
            $0.logs[0].value["rating"] = nil
            $0.logs[0].value["reviewUri"] = nil
            $0.reviews = []
        }
        let unnamed = Self.with(Self.oldLog) { $0.value["reviewUri"] = nil }
        let later = Self.with(Library.filmForm(log: Self.oldLog, today: Self.today)) { $0.stars = 7 }
        #expect(Self.plan(unrated, later, film, log: unnamed, tid: tid) == [
            Self.op(.create, Self.review, "3tid000000009", try Self.object(#"{"creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","genres":["Sci-Fi"],"$type":"social.popfeed.feed.review","rating":7,"createdAt":"2026-12-18T02:30:00.000Z","logUri":"at://did:plc:reader/social.popfeed.feed.log/lg","isRevisit":false,"containsSpoilers":false}"#)),
            Self.op(.put, Self.log, "lg", try Self.object(#"{"$type":"social.popfeed.feed.log","creativeWorkType":"movie","identifiers":{"tmdbId":"329865"},"title":"Arrival","experiencedOn":"2026-12-01","rating":7,"reviewUri":"at://did:plc:reader/social.popfeed.feed.review/3tid000000009","createdAt":"2026-12-01T00:00:00Z","poster":{"ref":"p"},"genres":["Sci-Fi"],"isRevisit":false,"updatedAt":"2026-12-18T02:30:00.000Z"}"#), swap: "cid-lg"),
        ])
        let wanted = Self.with(Library.filmForm(log: Self.oldLog, today: Self.today)) { $0.status = .watchlist } // 10
        #expect(Self.plan(Self.edited, wanted, film, log: Self.oldLog, tid: tid) == [])
        #expect(tid.count == 9)
        // 15
        #expect(Self.plan(FilmState(did: Self.did, items: [Self.seen, Self.queued], lists: [Self.watched, Self.watchlist]), Self.ff, tid: tid) == [
            Self.op(.create, Self.log, "3tid000000010", try Self.work(#"{"$type":"social.popfeed.feed.log","experiencedOn":"2026-12-17","isRevisit":false,"createdAt":"T"}"#)),
            Self.op(.delete, Self.listItem, "q1", swap: "cid-q1"),
        ])
    }

    @Test func aDiaryEntryDeleted() {
        let byIt = Self.rec(Self.listItem, "wi", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"],
                                                  "listUri": .string(Self.watched.uri), "sourceLogUri": .string(Self.oldLog.uri)])
        let state = Self.with(Self.edited) { $0.items = [byIt]; $0.lists = [Self.watched] }
        let both = [Self.op(.delete, Self.review, "rv", swap: "cid-rv"), Self.op(.delete, Self.log, "lg", swap: "cid-lg")]
        #expect(Library.planFilmDelete(state, log: Self.oldLog) == both + [Self.op(.delete, Self.listItem, "wi", swap: "cid-wi")]) // 11
        let another = Self.rec(Self.log, "lg2", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"], "experiencedOn": "2026-10-01"])
        #expect(Library.planFilmDelete(Self.with(state) { $0.logs.append(another) }, log: Self.oldLog) == both) // 12
        #expect(Library.planFilmDelete(Self.edited, log: nil) == [])                                           // 13
        #expect(Library.planUnwatchlist(Self.state, film: Self.arrival) == [Self.op(.delete, Self.listItem, "q1", swap: "cid-q1")]) // 14
        #expect(Library.planUnwatchlist(FilmState(did: Self.did), film: Self.arrival) == [])
    }

    // MARK: 5.1.14 The head with no goal: this year, this month

    @Test func theHead() {
        func hero(_ t: TrackerRef, _ entries: [EntryRef]) -> LibraryHero? {
            Library.libraryHero(t, entries: entries, now: Self.now, cal: Self.cal)
        }
        let entries = [Self.entry("2026-12-03", 1), Self.entry("2026-12-10", 2), Self.entry("2026-03-01", 1), Self.entry("2025-12-31", 4)]
        #expect(hero(Self.books, entries) == LibraryHero(label: "This year", value: "4", unit: "books", note: "3 this month.")) // 1
        #expect(hero(Self.films, []) == LibraryHero(label: "This year", value: "0", unit: "films", note: "Nothing watched yet.")) // 2
        #expect(hero(Self.films, [Self.entry("2026-03-01", 1)])
            == LibraryHero(label: "This year", value: "1", unit: "film", note: "None watched this month."))
        #expect(hero(Self.books, [Self.entry("2026-03-01", 1)])                                                // 3
            == LibraryHero(label: "This year", value: "1", unit: "book", note: "None finished this month."))
        #expect(hero(Self.plain, []) == nil && Library.libraryApp(Self.films) == "Popfeed")                    // 4
        #expect(hero(Self.books, [Self.entry("2026-12-03", 0)])                                                // 5
            == LibraryHero(label: "This year", value: "0", unit: "books", note: "Nothing finished yet."))
    }

    // MARK: 5.1.15 The row and the tile

    @Test func theRowAndTheTile() {
        let books = Self.tracker("books", name: "Books", ["visibility": "public"])
        let films = Self.tracker("films", name: "Films", ["visibility": "public"])
        let auto: JSONObject = ["auto": true]
        let read = ["2025-11-02", "2026-10-07", "2026-12-03"].map { Self.entry($0, 1, auto) }
        func row(_ t: TrackerRef, _ entries: [EntryRef]) -> String { Library.libraryRowWords(t, entries: entries, now: Self.now, cal: Self.cal) }
        #expect(row(books, read) == "2 books this year")                                                       // 1
        #expect(row(books, [Self.entry("2026-03-01", 1, auto)]) == "1 book this year")                         // 2
        #expect(row(films, [Self.entry("2025-06-01", 1, auto)]) == "None watched this year")                   // 3
        #expect(row(books, []) == "Nothing finished yet")                                                      // 4
        #expect(row(films, []) == "Nothing watched yet" && row(Self.plain, []) == "")                          // 5
        let goal = Self.tracker("books", name: "Books", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 24,
                                                                  "cadence": ["frequency": "yearly"]]])
        #expect(row(goal, read) == "2 books this year")                                                        // 6

        func tile(_ t: TrackerRef, _ entries: [EntryRef]) -> LibraryTile? { Library.libraryTile(t, entries: entries, now: Self.now, cal: Self.cal) }
        #expect(tile(books, read) == LibraryTile(value: "2", unit: "books this year", note: "1 this month",    // 7
                                                 summary: "Books, 2 books this year. 1 this month."))
        #expect(tile(Self.films, []) == LibraryTile(value: "0", unit: "films this year", note: "Nothing watched yet", // 8
                                                    summary: "Films, 0 films this year. Nothing watched yet."))
        #expect(tile(Self.tracker("films"), [Self.entry("2026-12-01", 1)])                                     // 9
            == LibraryTile(value: "1", unit: "film this year", note: "1 this month", summary: "Untitled, 1 film this year. 1 this month."))
        #expect(tile(Self.plain, []) == nil)                                                                   // 10
    }

    // MARK: 5.1.16 Access and the count

    @Test func collectionsAndTheCount() {
        #expect(Library.films.collections == ["social.popfeed.feed.log", "social.popfeed.feed.review",         // 1
                                              "social.popfeed.feed.listItem", "social.popfeed.feed.list"])
        #expect(Library.books.collections == ["buzz.bookhive.book"])                                           // 2
        let rows = [
            LibraryRecord(uri: "at://did:plc:me/buzz.bookhive.book/a",
                          value: ["status": "buzz.bookhive.defs#finished", "finishedAt": "2026-10-07T19:00:00.000Z"]),
            LibraryRecord(uri: "at://did:plc:me/buzz.bookhive.book/b", cid: "c",
                          value: ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-10-01T19:00:00.000Z"]),
        ]
        func counted(_ records: [JSONValue]) -> [String] {
            Connections.deriveEntries(records, connection: Self.config("books"), scale: 0, cal: Self.cal).map { "\($0.date) \($0.value)" }
        }
        #expect(counted(rows.map { .object($0.value) }) == ["2026-10-07 1"])                                   // 3
        #expect(counted(rows.map(\.json)) == [])                                                               // 4
        // The rows as the store takes them.
        #expect(rows[0].json == ["uri": "at://did:plc:me/buzz.bookhive.book/a", "cid": .null, "value": .object(rows[0].value)])
        #expect(rows[1].json == ["uri": "at://did:plc:me/buzz.bookhive.book/b", "cid": "c", "value": .object(rows[1].value)])
    }

    // MARK: 5.1.17 Words: sentence case, no em dash

    @Test func theWords() {
        var words = BookStatus.allCases.flatMap { [$0.label, $0.heading] }                                     // 1
        words += [
            Library.bookProblem(BookForm(status: nil), today: nil, locale: Units.enUS),
            Library.filmProblem(FilmForm(status: .watched, day: Self.today, review: "x"), today: nil, locale: Units.enUS),
            Library.libraryHero(Self.books, entries: [], now: Self.now, cal: Self.cal)!.note,
            Library.libraryRowWords(Self.books, entries: [], now: Self.now, cal: Self.cal),
            Library.libraryTile(Self.books, entries: [], now: Self.now, cal: Self.cal)!.note,
        ]
        #expect(words == ["Reading", "Reading now", "Want to read", "Want to read", "Finished", "Finished", "Didn’t finish",
                          "Didn’t finish", "Choose a shelf for it.",
                          "Give it stars to keep a review: Popfeed keeps a review with its stars.",
                          "Nothing finished yet.", "Nothing finished yet", "Nothing finished yet"])
        let libraries = LibraryID.allCases.map { Library.info($0).words }.flatMap {                            // 4
            [$0.importLabel, $0.importNote, $0.kept, $0.add, $0.find, $0.findHint, $0.empty, $0.none, $0.access]
        }
        #expect(libraries.count == 18)
        for word in words + libraries {                                                                        // 2, 3
            #expect(!word.contains("\u{2014}"))
            #expect(word.first.map { ("A" ... "Z").contains($0) || $0 == "½" || ("0" ... "9").contains($0) } == true)
        }
    }

    /// §2.1's tables, verbatim.
    @Test func theLibraries() {
        func info(_ i: LibraryInfo) -> [String] {
            [i.id.rawValue, i.app, i.appURL, i.name, i.one, i.many, i.glyph.rawValue, i.collection, i.words.importLabel, i.words.importNote,
             i.words.kept, i.words.add, i.words.find, i.words.findHint, i.words.empty, i.words.none, i.words.access]
        }
        #expect(info(Library.books) == [
            "books", "Bookhive", "https://bookhive.buzz", "Books", "book", "books", "book", "buzz.bookhive.book",
            "Count the books you’ve already finished", "From your Bookhive shelf, each on the day you finished it.",
            "Books you add are saved to your Bookhive shelf, where anyone can see them.", "Add a book", "Find a book",
            "Title, author or ISBN", "Nothing on your shelf yet", "No books match.", "Saving to Bookhive needs your account’s say-so once.",
        ])
        #expect(info(Library.films) == [
            "films", "Popfeed", "https://popfeed.social", "Films", "film", "films", "film", "social.popfeed.feed.log",
            "Count the films already in your diary", "From your Popfeed diary, each on the day you watched it.",
            "Films you log are saved to your Popfeed diary, where anyone can see them.", "Log a film", "Find a film",
            "A film’s title", "Nothing in your diary yet", "No films match.", "Saving to Popfeed needs your account’s say-so once.",
        ])
    }
}
