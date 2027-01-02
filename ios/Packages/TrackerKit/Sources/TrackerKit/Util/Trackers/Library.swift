// Books and films kept in another app (docs/ios/port/14-books-and-films.md
// §2.1 to §2.4, §2.7, §3.2, §3.5, §3.6; vectors §5.1; `src/utils/library.js`).
// A Books tracker keeps your books in Bookhive (`buzz.bookhive.book`) and a
// Films tracker your film diary in Popfeed (`social.popfeed.feed.*`). Their
// records are the record of truth: the tracker is a connected number tracker
// whose connection is fixed at create, counting finished books by
// `finishedAt` or films watched by `experiencedOn`, and its page draws the
// shelf or the diary straight from those records.
//
// Pure: no store, no network, no clock (C-31: `now` and `cal` are passed).
// The one JS file is one namespace, `Library`, in three files: this one has
// what both libraries share (which trackers they are, the other app's
// records and the writes to them, stars, days, text, the page's head, row and
// tile), LibraryBooks.swift the shelf and the book sheet, LibraryFilms.swift
// the diary, the watchlist and the film sheet.
//
// WRITING ANOTHER APP'S RECORDS (architecture rule 16). A record is only ever
// built by `Library`, from the one it replaces, so every field this app
// doesn't own (a cover, a tag, a field the app adds next year) is kept as it
// was. An identifier is only ever one a catalogue gave (a hiveId, a TMDB or
// IMDb id), never made up. A write names the version it replaces
// (`LibraryOp.swap`), so an edit made meanwhile in the other app is never
// overwritten blind.
//
// RAW READS. The records are other apps', so they are read as the JS reads
// them: `x || y` is `jsTruthy`, `String(x)` `jsString`, `Number(x)`
// `jsNumber`, and `===` a string compares its bytes. A connection is read as
// raw JSON too, never through its lens.

import Foundation

// MARK: The libraries

public enum LibraryID: String, Sendable, Hashable, CaseIterable {
    case books, films
}

/// A library's words (`LIBRARY_WORDS`). `kept` is the one sentence a sheet or
/// New tracker says about where what you add goes: it is the other app's
/// record, public, whatever the tracker's Who can see it.
public struct LibraryWords: Sendable, Hashable {
    public let importLabel: String
    public let importNote: String
    public let kept: String
    public let add: String
    /// The title of a sheet whose record isn't there.
    public let item: String
    public let find: String
    public let findHint: String
    public let empty: String
    public let none: String
    public let access: String

    public init(importLabel: String, importNote: String, kept: String, add: String, item: String, find: String,
                findHint: String, empty: String, none: String, access: String) {
        self.importLabel = importLabel
        self.importNote = importNote
        self.kept = kept
        self.add = add
        self.item = item
        self.find = find
        self.findHint = findHint
        self.empty = empty
        self.none = none
        self.access = access
    }
}

/// One library (`LIBRARIES[id]`): the app that keeps it, the collections it
/// reads and writes, and the connection that makes a tracker one.
public struct LibraryInfo: Sendable, Hashable {
    public let id: LibraryID
    /// "Bookhive" or "Popfeed".
    public let app: String
    public let appURL: String
    public let name: String
    public let one: String
    public let many: String
    public let glyph: GlyphName
    /// The collection the tracker counts.
    public let collection: String
    /// Every collection read, and asked for when saving.
    public let collections: [String]
    /// With no `connectedAt`: the draft builder stamps it.
    public let connection: JSONObject
    public let words: LibraryWords

    public init(id: LibraryID, app: String, appURL: String, name: String, one: String, many: String,
                glyph: GlyphName, collection: String, collections: [String], connection: JSONObject,
                words: LibraryWords) {
        self.id = id
        self.app = app
        self.appURL = appURL
        self.name = name
        self.one = one
        self.many = many
        self.glyph = glyph
        self.collection = collection
        self.collections = collections
        self.connection = connection
        self.words = words
    }
}

// MARK: The other app's records

/// Another app's record as a listing gives it, whole: `{ uri, cid, value }`.
public struct LibraryRecord: Sendable, Hashable {
    public var uri: String
    public var cid: String?
    public var value: JSONObject

    public init(uri: String, cid: String? = nil, value: JSONObject) {
        self.uri = uri
        self.cid = cid
        self.value = value
    }

    /// The URI's last segment ("" for none).
    public var rkey: String { Library.lastSegment(uri) }

    /// The listing's row as JSON, for the store's `syncLibraryCount`.
    public var json: JSONValue {
        .object(["uri": .string(uri), "cid": cid.map(JSONValue.string) ?? .null, "value": .object(value)])
    }
}

/// One write to the other app, in a plan's order. Only `Library` builds them.
public struct LibraryOp: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case create, put, delete
    }

    public var op: Kind
    public var collection: String
    public var rkey: String
    /// The whole record, for a create and a put.
    public var record: JSONObject?
    /// The cid a put or a delete replaces (`swapRecord`).
    public var swap: String?

    public init(op: Kind, collection: String, rkey: String, record: JSONObject? = nil, swap: String? = nil) {
        self.op = op
        self.collection = collection
        self.rkey = rkey
        self.record = record
        self.swap = swap
    }
}

// MARK: The page's head

/// The head of a library tracker with no goal: "This year", "14", "books",
/// "2 this month.". It has no progress bar.
public struct LibraryHero: Sendable, Hashable {
    public var label: String
    public var value: String
    public var unit: String
    public var note: String

    public init(label: String, value: String, unit: String, note: String) {
        self.label = label
        self.value = value
        self.unit = unit
        self.note = note
    }
}

/// Its board tile: "14", "books this year", "2 this month", and the tile's
/// name for VoiceOver.
public struct LibraryTile: Sendable, Hashable {
    public var value: String
    public var unit: String
    public var note: String
    public var summary: String

    public init(value: String, unit: String, note: String, summary: String) {
        self.value = value
        self.unit = unit
        self.note = note
        self.summary = summary
    }
}

// MARK: - Library

public enum Library {
    public static let bookhiveBook = "buzz.bookhive.book"

    public enum Popfeed {
        public static let log = "social.popfeed.feed.log"
        public static let review = "social.popfeed.feed.review"
        public static let listItem = "social.popfeed.feed.listItem"
        public static let list = "social.popfeed.feed.list"
    }

    public static let books = LibraryInfo(
        id: .books, app: "Bookhive", appURL: "https://bookhive.buzz", name: "Books", one: "book", many: "books",
        glyph: .book, collection: bookhiveBook, collections: [bookhiveBook],
        connection: ["collection": .string(bookhiveBook), "metric": "count", "dateField": "finishedAt",
                     "filters": [["path": "status", "op": "eq", "equals": .string(BookStatus.finished.token)]]],
        words: LibraryWords(
            importLabel: "Count the books you’ve already finished",
            importNote: "From your Bookhive shelf, each on the day you finished it.",
            kept: "Books you add are saved to your Bookhive shelf, where anyone can see them.",
            add: "Add a book",
            item: "A book",
            find: "Find a book",
            findHint: "Title, author or ISBN",
            empty: "Nothing on your shelf yet",
            none: "No books match.",
            access: "Saving to Bookhive needs your account’s say-so once."))

    public static let films = LibraryInfo(
        id: .films, app: "Popfeed", appURL: "https://popfeed.social", name: "Films", one: "film", many: "films",
        glyph: .film, collection: Popfeed.log,
        collections: [Popfeed.log, Popfeed.review, Popfeed.listItem, Popfeed.list],
        connection: ["collection": .string(Popfeed.log), "metric": "count", "dateField": "experiencedOn",
                     "filters": [["path": "creativeWorkType", "op": "eq", "equals": "movie"]]],
        words: LibraryWords(
            importLabel: "Count the films already in your diary",
            importNote: "From your Popfeed diary, each on the day you watched it.",
            kept: "Films you log are saved to your Popfeed diary, where anyone can see them.",
            add: "Log a film",
            item: "A film",
            find: "Find a film",
            findHint: "A film’s title",
            empty: "Nothing in your diary yet",
            none: "No films match.",
            access: "Saving to Popfeed needs your account’s say-so once."))

    public static func info(_ id: LibraryID) -> LibraryInfo {
        switch id {
        case .books: books
        case .films: films
        }
    }

    /// A library by its id's text, or nil.
    public static func libraryById(_ id: String?) -> LibraryInfo? {
        id.flatMap(LibraryID.init(rawValue:)).map(info)
    }

    /// A library's connection, to write into a draft.
    public static func libraryConnection(_ id: String?) -> JSONObject? {
        libraryById(id)?.connection
    }

    /// Which library a connection is: its collection, a count, and the
    /// library's condition among its conditions. Anything else (a sum, another
    /// collection, Bookhive counted without the finished condition) is a
    /// plain connection. The date field and other conditions don't matter.
    public static func libraryOfConnection(_ conn: JSONValue?) -> LibraryID? {
        guard let conn = conn?.objectValue, jsTruthy(conn["collection"]), !Connections.isLinked(conn),
              !jsTruthy(conn["metric"]) || conn["metric"] == "count" else { return nil }
        let filters = (conn["filters"]?.arrayValue ?? []).compactMap(\.objectValue)
        return LibraryID.allCases.first { id in
            let want = info(id).connection
            guard conn["collection"] == want["collection"] else { return false }
            let wanted = (want["filters"]?.arrayValue ?? []).compactMap(\.objectValue)
            return wanted.allSatisfy { w in
                filters.contains { f in
                    f["path"] == w["path"] && (jsTruthy(f["op"]) ? f["op"] == w["op"] : true)
                        && .string(present(f["equals"]).map(jsString) ?? "") == w["equals"]
                }
            }
        }
    }

    /// A tracker's library: by its connection, never a flag, and only a
    /// number tracker's.
    public static func libraryOf(_ t: RepoRecord?) -> LibraryID? {
        guard let t else { return nil }
        let substrate = t.substrate.map { JSONValue.string($0.rawValue) } ?? t.value["substrate"]
        if jsTruthy(substrate), substrate != "number" { return nil }
        return libraryOfConnection(t.value["connection"])
    }

    /// The same for a New tracker draft, which has no record yet.
    public static func libraryOf(substrate: String?, connection: JSONValue?) -> LibraryID? {
        if let substrate, !substrate.isEmpty, substrate != "number" { return nil }
        return libraryOfConnection(connection)
    }

    /// The page's About row for a library tracker: "Bookhive", "Popfeed"; ""
    /// for a tracker that isn't one.
    public static func libraryApp(_ t: RepoRecord?) -> String {
        libraryOf(t).map(info)?.app ?? ""
    }

    // MARK: Stars

    /// A rating as both apps store it, five stars in halves: a whole number 1
    /// to 10, or nil.
    public static func cleanStars(_ n: JSONValue?) -> Int? {
        let stars = jsRound(jsNumber(n))
        return stars >= 1 && stars <= 10 ? Int(stars) : nil
    }

    /// The same for a form's stars.
    public static func cleanStars(_ n: Int?) -> Int? {
        n.flatMap { (1 ... 10).contains($0) ? $0 : nil }
    }

    /// "4½ stars", "1 star", "½ star"; "" for none.
    public static func starWords(_ n: JSONValue?) -> String {
        starWords(cleanStars(n))
    }

    public static func starWords(_ n: Int?) -> String {
        guard let stars = cleanStars(n) else { return "" }
        let whole = stars / 2
        return "\(whole > 0 ? String(whole) : "")\(stars % 2 == 1 ? "½" : "") \(stars <= 2 ? "star" : "stars")"
    }

    // MARK: Days

    /// `YYYY-MM-DD` of a time, local.
    public static func dayOf(_ d: Date, cal: JSCalendar) -> String {
        cal.dayKey(d)
    }

    /// The local day a stored date names: a bare day is itself, an instant
    /// the day it falls on here; "" when it names none.
    public static func storedDay(_ raw: JSONValue?, cal: JSCalendar) -> String {
        guard let raw, jsTruthy(raw) else { return "" }
        return Connections.recordLocalDate(["d": raw], dateField: "d", cal: cal) ?? ""
    }

    /// Whether `s` is a real `YYYY-MM-DD`, from the year 100 on (the JS
    /// `Date` reads an earlier year as 19xx, so it is no day there either).
    public static func isDay(_ s: String?) -> Bool {
        s.flatMap(dayParts) != nil
    }

    /// A day as an instant to store, as Bookhive stores `startedAt` and
    /// `finishedAt`: `prev`, the stored one, when it is still that day (never
    /// rewritten for nothing); now, when the day is today; else noon that day,
    /// local, so it reads back as that day anywhere nearby. nil for no day.
    public static func instantFor(_ day: String, prev: JSONValue?, now: Date, cal: JSCalendar) -> JSONValue? {
        guard let d = dayParts(day) else { return nil }
        if let prev, storedDay(prev, cal: cal) == day { return prev }
        if day == dayOf(now, cal: cal) { return .string(ISOTime.string(now)) }
        return .string(ISOTime.string(cal.make(d.year, d.month - 1, d.day, 12)))
    }

    /// "3 Dec", or "3 Dec 2024" in another year; "" for no day. English, as
    /// the web writes it, whatever the device's language.
    public static func dayWords(_ day: String, now: Date, cal: JSCalendar) -> String {
        guard let d = dayParts(day) else { return "" }
        return "\(d.day) \(months[d.month - 1].prefix(3))" + (d.year == cal.parts(of: now).year ? "" : " \(d.year)")
    }

    /// "December" for "2026-12", or "December 2024" in another year; "" for
    /// anything that isn't a year and a month.
    public static func monthWords(_ month: String, now: Date, cal: JSCalendar) -> String {
        let parts = month.unicodeScalars.split(separator: "-", omittingEmptySubsequences: false)
            .map { jsNumber(string: String($0)) }
        guard parts.count > 1, let index = Int(exactly: parts[1]), months.indices.contains(index - 1),
              !parts[0].isNaN, parts[0] != 0 else { return "" }
        let name = months[index - 1]
        return parts[0] == Double(cal.parts(of: now).year) ? name : "\(name) \(jsNumberString(parts[0]))"
    }

    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August",
                                 "September", "October", "November", "December"]

    /// A real day's numbers. No zone: a day exists, or doesn't, everywhere.
    private static func dayParts(_ s: String) -> (year: Int, month: Int, day: Int)? {
        guard let d = JSEpoch.isoDay(s), d.year >= 100, (1 ... 12).contains(d.month) else { return nil }
        let real = JSEpoch.civil(fromDays: JSEpoch.daysFromCivil(year: d.year, month: d.month, day: d.day))
        return real == d ? d : nil
    }

    // MARK: Text

    /// The most a book's review holds (Bookhive's `review`, in graphemes).
    public static let bookReviewMax = 15000
    /// The most a film's review holds (Popfeed's `text` takes 100,000 bytes;
    /// this keeps it well under).
    public static let filmReviewMax = 15000

    /// How many graphemes: what a reader counts as characters.
    public static func graphemeCount(_ s: String?) -> Int {
        s?.count ?? 0
    }

    /// Authors as Bookhive stores them (tab separated), as a list.
    public static func authorsList(_ authors: JSONValue?) -> [String] {
        // By scalar, not `Character`: a tab before a combining mark still splits.
        text(authors).unicodeScalars.split(separator: "\t").map { JSText.trim(String($0)) }.filter { !$0.isEmpty }
    }

    /// "Susanna Clarke", "A and B", "A, B and C".
    public static func namesText(_ list: [String]) -> String {
        let names = list.filter { !$0.isEmpty }
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }

    // MARK: The head, the row and the tile

    /// The head with no goal: this year's count, and this month's in the
    /// note. A goal's head is the plain number tracker's. nil for a tracker
    /// that isn't a library.
    public static func libraryHero(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> LibraryHero? {
        counts(t, entries, now: now, cal: cal).map(hero)
    }

    /// The line in a list row, the head's figure in one line: "5 books this
    /// year", "None watched this year", "Nothing finished yet"; "" for a
    /// tracker that isn't a library.
    public static func libraryRowWords(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> String {
        guard let c = counts(t, entries, now: now, cal: cal) else { return "" }
        if c.year != 0 { return "\(jsNumberString(c.year)) \(c.unit) this year" }
        return c.any ? "None \(c.verb) this year" : "Nothing \(c.verb) yet"
    }

    /// The board tile, as the head reads. The week the board shows doesn't
    /// change it: a book takes longer than a week.
    public static func libraryTile(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) -> LibraryTile? {
        guard let h = libraryHero(t, entries: entries, now: now, cal: cal) else { return nil }
        return LibraryTile(value: h.value, unit: "\(h.unit) this year", note: String(h.note.dropLast()),
                           summary: "\(text(t.value["name"], or: "Untitled")), \(h.value) \(h.unit) this year. \(h.note)")
    }

    /// This year's and this month's counts, and whether anything has counted
    /// at all.
    private struct Counts {
        var library: LibraryInfo
        var year = 0.0
        var month = 0.0
        var any = false

        var unit: String { year == 1 ? library.one : library.many }
        var verb: String { library.id == .books ? "finished" : "watched" }
    }

    private static func counts(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar) -> Counts? {
        guard let id = libraryOf(t) else { return nil }
        let today = cal.parts(of: now)
        let year = String(today.year)
        let month = "\(year)-\(JSEpoch.pad2(today.month0 + 1))"
        var c = Counts(library: info(id))
        for entry in entries {
            let date = text(entry.value["date"])
            let n = jsNumber(entry.value["value"])
            guard !date.isEmpty, n > 0 else { continue }
            c.any = true
            if date.utf8.starts(with: year.utf8) { c.year += n }
            if date.utf8.starts(with: month.utf8) { c.month += n }
        }
        return c
    }

    private static func hero(_ c: Counts) -> LibraryHero {
        let note = !c.any ? "Nothing \(c.verb) yet."
            : c.month != 0 ? "\(jsNumberString(c.month)) this month." : "None \(c.verb) this month."
        return LibraryHero(label: "This year", value: jsNumberString(c.year), unit: c.unit, note: note)
    }

    // MARK: Reads the three files share

    /// `String(x || fallback)`.
    static func text(_ v: JSONValue?, or fallback: String = "") -> String {
        jsTruthy(v) ? jsString(v) : fallback
    }

    /// `x || null`.
    static func truthy(_ v: JSONValue?) -> JSONValue? {
        jsTruthy(v) ? v : nil
    }

    /// Newest first by a stamp, compared as `localeCompare` compares it, two
    /// alike in the order given. Each stamp's collation key is worked out once:
    /// a shelf can hold thousands.
    static func newestFirst<T>(_ items: [T], by stamp: (T) -> String) -> [T] {
        items.map { (key: JSCollation.key(stamp($0)), item: $0) }
            .stableSorted { $1.key.compare($0.key) < 0 }
            .map(\.item)
    }

    /// `x ?? undefined`: JSON's null is no value.
    static func present(_ v: JSONValue?) -> JSONValue? {
        v == .null ? nil : v
    }

    /// `v === s`: `v` is a text with the same bytes.
    static func same(_ v: JSONValue?, _ s: String) -> Bool {
        v?.stringValue.map { JSText.utf8Equal($0, s) } ?? false
    }

    /// An address as a text, only when it is https.
    static func https(_ v: JSONValue?) -> String? {
        v?.stringValue.flatMap { $0.utf8.starts(with: "https://".utf8) ? $0 : nil }
    }

    /// `/^\d+$/`, ASCII as in the JS.
    static func isDigits(_ s: some StringProtocol) -> Bool {
        !s.isEmpty && s.utf8.allSatisfy { (0x30 ... 0x39).contains($0) }
    }

    /// A positive whole number (`Number(x)`), else nil.
    static func positiveWhole(_ v: JSONValue?) -> Int? {
        Int(exactly: jsNumber(v)).flatMap { $0 > 0 ? $0 : nil }
    }

    /// A line of the parts there are: "2016 · Denis Villeneuve".
    static func line(_ parts: String...) -> String {
        parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// A URI's last segment.
    static func lastSegment(_ uri: String) -> String {
        // By scalar: a "/" before a combining mark still splits.
        uri.unicodeScalars.split(separator: "/", omittingEmptySubsequences: false).last.map { String($0) } ?? ""
    }
}
