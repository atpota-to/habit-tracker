// The shelf and the book sheet (docs/ios/port/14-books-and-films.md §2.5,
// §3.3; vectors §5.1.5 to §5.1.8; `src/utils/library.js`, its books half): a
// catalogue book as the sheet reads it, the sheet's draft and what stops a
// save, the Bookhive record it writes, and the shelf by status.
//
// A SAVE CHANGES ONLY WHAT THE SHEET OWNS: the status, the dates its shelf
// shows, stars, review, a copy you own, pages read. Nothing changed writes
// back exactly what was read, dates and progress included, and every other
// field stays as it was. Library.swift's header has the rules for writing
// another app's records.

import Foundation

/// The shelves, in the order the sheet offers them (`BOOK_STATUSES`).
public enum BookStatus: String, Sendable, Hashable, CaseIterable {
    case reading, wantToRead, finished, abandoned

    public var label: String {
        switch self {
        case .reading: "Reading"
        case .wantToRead: "Want to read"
        case .finished: "Finished"
        case .abandoned: "Didn’t finish"
        }
    }

    /// The shelf's heading on the page.
    public var heading: String {
        self == .reading ? "Reading now" : label
    }

    /// As Bookhive writes it: "buzz.bookhive.defs#reading".
    public var token: String { "buzz.bookhive.defs#" + rawValue }
}

/// A book from Bookhive's catalogue, as the sheet reads it.
public struct CatalogBook: Sendable, Hashable {
    public var hiveId: String
    public var title: String
    /// Tab separated, as Bookhive keeps them.
    public var authors: String
    public var year: Int?
    public var pages: Int?
    /// https only, as is `thumbnail`.
    public var cover: String?
    public var thumbnail: String?
    /// `hiveId`, then `goodreadsId`, `isbn10` and `isbn13` when given.
    public var identifiers: [String: String]

    public init(hiveId: String, title: String, authors: String, year: Int? = nil, pages: Int? = nil,
                cover: String? = nil, thumbnail: String? = nil, identifiers: [String: String]) {
        self.hiveId = hiveId
        self.title = title
        self.authors = authors
        self.year = year
        self.pages = pages
        self.cover = cover
        self.thumbnail = thumbnail
        self.identifiers = identifiers
    }
}

/// The book sheet's draft.
public struct BookForm: Sendable, Hashable {
    /// nil when none is chosen: a record on a shelf this app doesn't know.
    public var status: BookStatus?
    /// `YYYY-MM-DD`, or "".
    public var started: String
    public var finished: String
    public var stars: Int?
    public var review: String
    public var owned: Bool
    /// Pages read and pages in all, digits as typed.
    public var page: String
    public var pages: String

    public init(status: BookStatus?, started: String = "", finished: String = "", stars: Int? = nil,
                review: String = "", owned: Bool = false, page: String = "", pages: String = "") {
        self.status = status
        self.started = started
        self.finished = finished
        self.stars = stars
        self.review = review
        self.owned = owned
        self.page = page
        self.pages = pages
    }
}

/// How far through a book you are, for a bar: pages, or a percentage of 100.
public struct ReadingProgress: Sendable, Hashable {
    public var value: Int
    public var max: Int

    public init(value: Int, max: Int) {
        self.value = value
        self.max = max
    }
}

/// One book as a shelf row.
public struct BookRow: Sendable, Hashable {
    public var uri: String
    public var rkey: String
    public var title: String
    /// In words: "A, B and C".
    public var authors: String
    public var status: BookStatus?
    /// "Page 120 of 245", "Finished 3 Dec · 4½ stars".
    public var line: String
    public var progress: ReadingProgress?
    /// The local day it was finished, or "".
    public var finished: String
    public var hiveId: String
    /// The blob ref as stored.
    public var cover: JSONValue?

    public init(uri: String, rkey: String, title: String, authors: String, status: BookStatus?, line: String,
                progress: ReadingProgress? = nil, finished: String = "", hiveId: String = "",
                cover: JSONValue? = nil) {
        self.uri = uri
        self.rkey = rkey
        self.title = title
        self.authors = authors
        self.status = status
        self.line = line
        self.progress = progress
        self.finished = finished
        self.hiveId = hiveId
        self.cover = cover
    }
}

/// The books by shelf, each in the order its shelf is drawn in.
public struct BookShelf: Sendable, Hashable {
    public var reading: [BookRow]
    public var wantToRead: [BookRow]
    public var finished: [BookRow]
    public var abandoned: [BookRow]
    /// Books on no shelf, or on one this app doesn't know.
    public var other: [BookRow]
    public var finishedThisYear: Int
    public var total: Int

    public init(reading: [BookRow] = [], wantToRead: [BookRow] = [], finished: [BookRow] = [],
                abandoned: [BookRow] = [], other: [BookRow] = [], finishedThisYear: Int = 0, total: Int = 0) {
        self.reading = reading
        self.wantToRead = wantToRead
        self.finished = finished
        self.abandoned = abandoned
        self.other = other
        self.finishedThisYear = finishedThisYear
        self.total = total
    }
}

public extension Library {
    // MARK: Shelves

    /// A record's shelf: what follows the last "#" of its status. nil for
    /// none, or for one this app doesn't know.
    static func bookStatusOf(_ value: JSONObject?) -> BookStatus? {
        let status = text(value?["status"]).unicodeScalars.split(separator: "#", omittingEmptySubsequences: false)
        return status.last.flatMap { BookStatus(rawValue: String($0)) }
    }

    /// A shelf's token, as Bookhive writes it; nil for no shelf of ours.
    static func bookStatusToken(_ id: String) -> String? {
        BookStatus(rawValue: id)?.token
    }

    // MARK: The catalogue

    /// A Bookhive search hit as the sheet reads it. Only a hit with a hiveId,
    /// a title and an author is a book this app can save: Bookhive's record
    /// needs all three.
    static func catalogBook(_ hit: JSONValue?) -> CatalogBook? {
        guard let hit = hit?.objectValue else { return nil }
        let ids = hit["identifiers"]?.objectValue ?? [:]
        let hiveId = JSText.trim(text(truthy(hit["id"]) ?? ids["hiveId"]))
        let title = JSText.trim(text(hit["title"]))
        let authors = JSText.trim(text(hit["authors"]))
        if hiveId.isEmpty || title.isEmpty || authors.isEmpty { return nil }
        var identifiers = ["hiveId": hiveId]
        for key in ["goodreadsId", "isbn10", "isbn13"] {
            if let id = ids[key]?.stringValue.map(JSText.trim), !id.isEmpty { identifiers[key] = id }
        }
        return CatalogBook(hiveId: hiveId, title: title, authors: authors, year: positiveWhole(hit["publicationYear"]),
                           pages: positiveWhole(hit["numPages"]), cover: https(hit["cover"]),
                           thumbnail: https(hit["thumbnail"]), identifiers: identifiers)
    }

    /// "Susanna Clarke · 2020 · 245 pages": a search hit's line.
    static func catalogBookLine(_ b: CatalogBook?) -> String {
        guard let b else { return "" }
        return line(namesText(authorsList(.string(b.authors))), number(b.year), number(b.pages, " pages"))
    }

    /// The record on your shelf for a catalogue book, by its hiveId.
    static func findBook(_ records: [LibraryRecord], hiveId: String?) -> LibraryRecord? {
        guard let hiveId, !hiveId.isEmpty else { return nil }
        return records.first { same($0.value["hiveId"], hiveId) }
    }

    // MARK: The sheet's draft

    /// The book sheet's draft: from the value of the record on your shelf, or
    /// for a new book (nil) starting on Want to read, with the catalogue's
    /// pages.
    static func bookForm(_ value: JSONObject?, pages: Int? = nil, cal: JSCalendar) -> BookForm {
        let progress = value?["bookProgress"]?.objectValue ?? [:]
        return BookForm(
            status: value == nil ? .wantToRead : bookStatusOf(value),
            started: storedDay(value?["startedAt"], cal: cal),
            finished: storedDay(value?["finishedAt"], cal: cal),
            stars: cleanStars(value?["stars"]),
            review: value?["review"]?.stringValue ?? "",
            owned: value?["owned"] == true,
            page: progress["currentPage"]?.intValue.map(String.init) ?? "",
            pages: progress["totalPages"]?.intValue.map(String.init) ?? number(pages))
    }

    /// Choose a shelf: Reading starts today when it has no start yet, Finished
    /// finishes today when it has no finish yet (each can be changed after).
    /// A shelf that isn't ours changes nothing.
    static func setBookStatus(_ form: BookForm, _ status: String, today: String) -> BookForm {
        guard let status = BookStatus(rawValue: status) else { return form }
        var next = form
        next.status = status
        if status == .reading, next.started.isEmpty { next.started = today }
        if status == .finished, next.finished.isEmpty { next.finished = today }
        return next
    }

    static func reviewTooLong(_ most: Int, _ locale: Locale) -> String {
        "A review holds \(JSFormat.formatNum(Double(most), locale: locale)) characters at most."
    }

    /// What stops the book sheet's Save, in words, or "". With no `today`, no
    /// day is still to come.
    static func bookProblem(_ form: BookForm?, today: String?, locale: Locale) -> String {
        guard let form, let status = form.status else { return "Choose a shelf for it." }
        let page = PageCount(form.page), pages = PageCount(form.pages)
        let today = today.flatMap { $0.isEmpty ? nil : $0 }
        if page == .notWhole || page == .whole(0) { return "The page is a whole number, 1 or more." }
        if pages == .notWhole || pages == .whole(0) { return "The pages are a whole number, 1 or more." }
        if let page = page.number, let pages = pages.number, page > pages {
            return "The page is past the last one, \(pages)."
        }
        if !form.started.isEmpty, !isDay(form.started) { return "The day you started isn’t a date." }
        if !form.finished.isEmpty, !isDay(form.finished) { return "The day you finished isn’t a date." }
        if let today, form.started > today { return "The day you started is still to come." }
        if let today, status == .finished, form.finished > today { return "The day you finished is still to come." }
        if status == .finished, !form.started.isEmpty, !form.finished.isEmpty, form.finished < form.started {
            return "It finishes before it starts."
        }
        if graphemeCount(form.review) > bookReviewMax { return reviewTooLong(bookReviewMax, locale) }
        return ""
    }

    // MARK: The record

    /// The record a book sheet saves: the one it replaces (`prev`) with only
    /// what the sheet owns changed, or a new one from the catalogue's `book`,
    /// with `cover` a blob already uploaded. A field the chosen shelf doesn't
    /// show (the finish of a book you are reading again) is left as it was; a
    /// cleared star or review is removed.
    static func bookRecord(prev: JSONObject?, form: BookForm, book: CatalogBook? = nil, cover: JSONValue? = nil,
                           now: Date, cal: JSCalendar) -> JSONObject {
        var out = prev ?? newBook(book, cover: cover, now: now)
        out["$type"] = .string(bookhiveBook)
        if let status = form.status { out["status"] = .string(status.token) }

        if let status = form.status, status != .wantToRead {
            if let started = instantFor(form.started, prev: prev?["startedAt"], now: now, cal: cal) {
                out["startedAt"] = started
            } else if form.started.isEmpty {
                out["startedAt"] = nil
            }
        }
        if form.status == .finished {
            out["finishedAt"] = instantFor(form.finished, prev: prev?["finishedAt"], now: now, cal: cal)
                ?? .string(ISOTime.string(now))
        }

        out["stars"] = cleanStars(form.stars).map(JSONValue.int)
        let review = JSText.trim(form.review)
        out["review"] = review.isEmpty ? nil : .string(review)
        if form.owned {
            out["owned"] = true
        } else if out["owned"] != nil {
            out["owned"] = false
        }
        if form.status == .reading {
            out["bookProgress"] = bookProgress(form, prev: prev?["bookProgress"], now: now)
        }
        return out
    }

    private static func newBook(_ book: CatalogBook?, cover: JSONValue?, now: Date) -> JSONObject {
        // Bookhive's limits, in UTF-16 units as the web cuts them.
        var out: JSONObject = ["title": .string(JSText.utf16Prefix(book?.title ?? "", 512)),
                               "authors": .string(JSText.utf16Prefix(book?.authors ?? "", 2048)),
                               "createdAt": .string(ISOTime.string(now))]
        if let book {
            out["hiveId"] = .string(book.hiveId)
            out["identifiers"] = .object(book.identifiers.mapValues(JSONValue.string))
        }
        out["cover"] = truthy(cover)
        return out
    }

    /// The pages read, as the record keeps them: `prev` untouched while the
    /// form still says the same (its `updatedAt` is Bookhive's newest first),
    /// else rewritten, its other keys (a chapter) kept. Text that isn't a
    /// whole number, which `bookProblem` stops, changes nothing.
    private static func bookProgress(_ form: BookForm, prev: JSONValue?, now: Date) -> JSONValue? {
        let page = PageCount(form.page), pages = PageCount(form.pages)
        let stored = prev?.objectValue
        if page == .notWhole || pages == .notWhole { return prev }
        if page == .blank, pages == .blank, stored == nil { return prev }
        if let stored, page.isStored(stored["currentPage"]), pages.isStored(stored["totalPages"]) { return prev }
        var out = stored ?? [:]
        out["currentPage"] = page.number.map(JSONValue.int)
        out["totalPages"] = pages.number.map(JSONValue.int)
        out["percent"] = nil
        // 0 of 0 is no percentage.
        if let page = page.number, let pages = pages.number, (page, pages) != (0, 0) {
            out["percent"] = .int(Int(jsRound(min(100, max(0, Double(page) / Double(pages) * 100)))))
        }
        out["updatedAt"] = .string(ISOTime.string(now))
        return .object(out)
    }

    // MARK: The shelf

    /// "Page 120 of 245", "Page 120", "40% read", "Started 3 Dec"; "" for none.
    static func readingLine(_ value: JSONObject?, now: Date, cal: JSCalendar) -> String {
        let progress = value?["bookProgress"]?.objectValue ?? [:]
        if let page = progress["currentPage"]?.intValue {
            return "Page \(page)" + (progress["totalPages"]?.intValue.map { " of \($0)" } ?? "")
        }
        if let percent = progress["percent"]?.intValue { return "\(percent)% read" }
        let started = storedDay(value?["startedAt"], cal: cal)
        return started.isEmpty ? "" : "Started \(dayWords(started, now: now, cal: cal))"
    }

    /// How far through a book you are: by its pages, else by its percentage.
    static func readingProgress(_ value: JSONObject?) -> ReadingProgress? {
        let progress = value?["bookProgress"]?.objectValue ?? [:]
        if let page = progress["currentPage"]?.intValue, let pages = progress["totalPages"]?.intValue, pages > 0 {
            return ReadingProgress(value: min(page, pages), max: pages)
        }
        return progress["percent"]?.intValue.map { ReadingProgress(value: min(100, max(0, $0)), max: 100) }
    }

    /// One book as a shelf row: its title, its authors, the line its shelf
    /// says, how far through.
    static func bookRow(_ record: LibraryRecord, now: Date, cal: JSCalendar) -> BookRow {
        let v = record.value
        let status = bookStatusOf(v)
        let finished = storedDay(v["finishedAt"], cal: cal)
        let stars = starWords(v["stars"])
        let words = switch status {
        case .reading: readingLine(v, now: now, cal: cal)
        case .finished: line(finished.isEmpty ? "Finished" : "Finished \(dayWords(finished, now: now, cal: cal))", stars)
        case .abandoned: line("Didn’t finish", stars)
        case .wantToRead, nil: stars
        }
        return BookRow(uri: record.uri, rkey: record.rkey, title: text(v["title"], or: "Untitled"),
                       authors: namesText(authorsList(v["authors"])), status: status, line: words,
                       progress: status == .reading ? readingProgress(v) : nil, finished: finished,
                       hiveId: v["hiveId"]?.stringValue ?? "", cover: truthy(v["cover"]))
    }

    /// The shelf: reading (newest progress first), want to read (newest added
    /// first), finished (newest finish first, with this year's count) and
    /// didn't finish; a book on no shelf this app knows sits in `other`.
    static func bookShelf(_ records: [LibraryRecord], now: Date, cal: JSCalendar) -> BookShelf {
        let books = records.map { (value: $0.value, row: bookRow($0, now: now, cal: cal)) }

        /// One shelf, newest first by the first date its record has of `keys`.
        func shelf(_ status: BookStatus?, by keys: String...) -> [BookRow] {
            newestFirst(books.filter { $0.row.status == status }) { book in
                text(keys.lazy.compactMap { truthy(Connections.getByPath(.object(book.value), $0)) }.first)
            }
            .map(\.row)
        }

        // Newest added first, then by the day finished: the sort is stable.
        let finished = newestFirst(shelf(.finished, by: "createdAt"), by: \.finished)
        let year = String(cal.parts(of: now).year)
        return BookShelf(
            reading: shelf(.reading, by: "bookProgress.updatedAt", "startedAt", "createdAt"),
            wantToRead: shelf(.wantToRead, by: "createdAt"),
            finished: finished,
            abandoned: shelf(.abandoned, by: "finishedAt", "createdAt"),
            other: shelf(nil, by: "createdAt"),
            finishedThisYear: finished.filter { $0.finished.utf8.starts(with: year.utf8) }.count,
            total: books.count)
    }

    /// A number with its words, "" for none and for 0.
    internal static func number(_ n: Int?, _ words: String = "") -> String {
        n.flatMap { $0 == 0 ? nil : "\($0)\(words)" } ?? ""
    }
}

/// A page box's text (`wholeOrNull`): blank, a whole number, or neither.
/// Digits past `Int` are neither.
private enum PageCount: Hashable {
    case blank
    case whole(Int)
    case notWhole

    init(_ typed: String) {
        let digits = JSText.trim(typed)
        self = digits.isEmpty ? .blank : Library.isDigits(digits) ? Int(digits).map(Self.whole) ?? .notWhole : .notWhole
    }

    var number: Int? {
        if case .whole(let n) = self { n } else { nil }
    }

    /// Whether the record already says this, by type too: `"50"` isn't 50.
    func isStored(_ v: JSONValue?) -> Bool {
        guard let v = Library.present(v) else { return self == .blank }
        return number.map { v.doubleValue == Double($0) } ?? false
    }
}
