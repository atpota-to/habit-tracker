// The diary, the watchlist and the film sheet (docs/ios/port/
// 14-books-and-films.md §2.6, §3.4; vectors §5.1.5, §5.1.9 to §5.1.12;
// `src/utils/library.js`, its films half): a film from the catalogue or as a
// record names it, the diary by month, the watchlist, the sheet's draft and
// what stops a save, and every write a save, a delete or "off the watchlist"
// makes, in order.
//
// POPFEED'S RECORDS. A diary entry is a log. Its review is a record of its
// own that keeps the stars again (Popfeed keeps none without them), each
// naming the other. The watchlist and Watched Movies are two system lists,
// found by their `listType`, and a film in one is a list item. Works match
// by TMDB id, else by IMDb id (`WorkIDs`), never by title.
//
// THE PLANS (`planFilmSave`, `planFilmDelete`, `planUnwatchlist`) only build
// the writes; the service sends them in order and undoes the creates when
// one fails, so no record ever names one that isn't there. Library.swift's
// header has the rules for writing another app's records.

import Foundation

/// A film: from the catalogue (`catalogFilm`, no poster), or as a record
/// names it (`filmFromRecord`).
public struct FilmWork: Sendable, Hashable {
    /// "" when a record has none.
    public var tmdbId: String
    public var imdbId: String?
    public var title: String
    public var year: Int?
    public var directors: [String]
    /// The catalogue's `YYYY-MM-DDT00:00:00.000Z`, or the record's as stored.
    public var releaseDate: String?
    /// The blob ref as stored.
    public var poster: JSONValue?

    public init(tmdbId: String, imdbId: String? = nil, title: String, year: Int? = nil, directors: [String] = [],
                releaseDate: String? = nil, poster: JSONValue? = nil) {
        self.tmdbId = tmdbId
        self.imdbId = imdbId
        self.title = title
        self.year = year
        self.directors = directors
        self.releaseDate = releaseDate
        self.poster = poster
    }
}

/// The ids `sameWork` compares.
public struct WorkIDs: Sendable, Hashable {
    public var tmdbId: JSONValue?
    public var imdbId: JSONValue?

    public init(tmdbId: JSONValue? = nil, imdbId: JSONValue? = nil) {
        self.tmdbId = tmdbId
        self.imdbId = imdbId
    }

    /// A record's: its `identifiers`, else its own keys when it has a TMDB id
    /// there, else none.
    public static func of(_ value: JSONObject?) -> WorkIDs {
        let ids = jsTruthy(value?["identifiers"]) ? value?["identifiers"]?.objectValue
            : jsTruthy(value?["tmdbId"]) ? value : nil
        return WorkIDs(tmdbId: ids?["tmdbId"], imdbId: ids?["imdbId"])
    }

    /// A film's: none without a TMDB id.
    public static func of(_ film: FilmWork?) -> WorkIDs {
        guard let film, !film.tmdbId.isEmpty else { return WorkIDs() }
        return WorkIDs(tmdbId: .string(film.tmdbId), imdbId: film.imdbId.map(JSONValue.string))
    }
}

/// Popfeed's own system lists, named and described as Popfeed names them
/// (`FILM_LISTS`).
public enum FilmListKind: String, Sendable, Hashable, CaseIterable {
    case watched, watchlist

    public var listType: String {
        switch self {
        case .watched: "watched_movies"
        case .watchlist: "movie_watchlist"
        }
    }

    public var name: String {
        switch self {
        case .watched: "Watched Movies"
        case .watchlist: "Movie Watchlist"
        }
    }

    public var description: String {
        switch self {
        case .watched: "A list of movies I have watched"
        case .watchlist: "A list of movies I want to watch"
        }
    }
}

public enum FilmStatus: String, Sendable, Hashable {
    case watched, watchlist
}

/// The film sheet's draft.
public struct FilmForm: Sendable, Hashable {
    public var status: FilmStatus?
    /// The day it was watched, `YYYY-MM-DD` or "".
    public var day: String
    public var stars: Int?
    public var review: String
    public var spoilers: Bool
    /// Seen before.
    public var revisit: Bool
    /// Whether logging a film on your watchlist takes it off.
    public var unwatchlist: Bool

    public init(status: FilmStatus?, day: String, stars: Int? = nil, review: String = "", spoilers: Bool = false,
                revisit: Bool = false, unwatchlist: Bool = true) {
        self.status = status
        self.day = day
        self.stars = stars
        self.review = review
        self.spoilers = spoilers
        self.revisit = revisit
        self.unwatchlist = unwatchlist
    }
}

/// One film watched, as a diary row.
public struct FilmDiaryRow: Sendable, Hashable {
    public var uri: String
    public var rkey: String
    public var title: String
    public var day: String
    public var dayWords: String
    /// "2016 · Denis Villeneuve".
    public var line: String
    public var stars: Int?
    public var revisit: Bool
    /// Whether it has a written review.
    public var reviewed: Bool
    public var poster: JSONValue?
    /// A poster some apps keep as an address beside, or instead of, a blob.
    public var posterUrl: String?

    public init(uri: String, rkey: String, title: String, day: String, dayWords: String, line: String,
                stars: Int? = nil, revisit: Bool = false, reviewed: Bool = false, poster: JSONValue? = nil,
                posterUrl: String? = nil) {
        self.uri = uri
        self.rkey = rkey
        self.title = title
        self.day = day
        self.dayWords = dayWords
        self.line = line
        self.stars = stars
        self.revisit = revisit
        self.reviewed = reviewed
        self.poster = poster
        self.posterUrl = posterUrl
    }
}

/// One month of the diary: "2026-12", "December".
public struct FilmMonth: Sendable, Hashable {
    public var month: String
    public var label: String
    public var rows: [FilmDiaryRow]

    public init(month: String, label: String, rows: [FilmDiaryRow]) {
        self.month = month
        self.label = label
        self.rows = rows
    }
}

public struct FilmDiary: Sendable, Hashable {
    public var months: [FilmMonth]
    public var total: Int

    public init(months: [FilmMonth] = [], total: Int = 0) {
        self.months = months
        self.total = total
    }
}

/// One film on your watchlist.
public struct WatchlistRow: Sendable, Hashable {
    public var uri: String
    public var rkey: String
    public var title: String
    public var line: String
    /// For the sheet a tap opens.
    public var film: FilmWork
    public var poster: JSONValue?
    public var posterUrl: String?

    public init(uri: String, rkey: String, title: String, line: String, film: FilmWork, poster: JSONValue? = nil,
                posterUrl: String? = nil) {
        self.uri = uri
        self.rkey = rkey
        self.title = title
        self.line = line
        self.film = film
        self.poster = poster
        self.posterUrl = posterUrl
    }
}

/// What a plan reads: whose repo, and its Popfeed records.
public struct FilmState: Sendable, Hashable {
    public var did: String
    public var logs: [LibraryRecord]
    public var reviews: [LibraryRecord]
    public var items: [LibraryRecord]
    public var lists: [LibraryRecord]

    public init(did: String, logs: [LibraryRecord] = [], reviews: [LibraryRecord] = [], items: [LibraryRecord] = [],
                lists: [LibraryRecord] = []) {
        self.did = did
        self.logs = logs
        self.reviews = reviews
        self.items = items
        self.lists = lists
    }
}

public extension Library {
    // MARK: A film

    /// A film from the catalogue (a Wikidata answer) as the sheet reads it.
    /// Only one with a TMDB id is a film this app can save: Popfeed matches
    /// works by it.
    static func catalogFilm(_ hit: JSONValue?) -> FilmWork? {
        guard let hit = hit?.objectValue else { return nil }
        let tmdbId = JSText.trim(text(hit["tmdbId"]))
        let title = JSText.trim(text(hit["title"]))
        guard isDigits(tmdbId), !title.isEmpty else { return nil }
        let imdbId = JSText.trim(text(hit["imdbId"]))
        // The first ten characters are a day's shape; what follows is dropped.
        let release = hit["releaseDate"]?.stringValue.map { String($0.unicodeScalars.prefix(10)) }
        return FilmWork(
            tmdbId: tmdbId,
            imdbId: imdbId.hasPrefix("tt") && isDigits(imdbId.dropFirst(2)) ? imdbId : nil,
            title: title,
            year: positiveWhole(hit["year"]),
            directors: (hit["directors"]?.arrayValue ?? []).map { JSText.trim(text($0)) }.filter { !$0.isEmpty },
            releaseDate: release.flatMap { LocalDay.isValid($0) ? $0 + "T00:00:00.000Z" : nil })
    }

    /// "2016 · Denis Villeneuve": a film's line.
    static func catalogFilmLine(_ f: FilmWork?) -> String {
        guard let f else { return "" }
        return line(number(f.year), namesText(f.directors))
    }

    /// A film's identifiers as Popfeed stores them, each only when known.
    static func filmIdentifiers(_ f: FilmWork) -> JSONObject {
        var ids: JSONObject = [:]
        if !f.tmdbId.isEmpty { ids["tmdbId"] = .string(f.tmdbId) }
        if let imdbId = f.imdbId, !imdbId.isEmpty { ids["imdbId"] = .string(imdbId) }
        return ids
    }

    /// Whether two name the same work: the same TMDB id when both have one,
    /// else the same IMDb id.
    static func sameWork(_ a: WorkIDs, _ b: WorkIDs) -> Bool {
        if jsTruthy(a.tmdbId), jsTruthy(b.tmdbId) { return JSText.utf8Equal(jsString(a.tmdbId), jsString(b.tmdbId)) }
        if jsTruthy(a.imdbId), jsTruthy(b.imdbId) { return JSText.utf8Equal(jsString(a.imdbId), jsString(b.imdbId)) }
        return false
    }

    /// A film as a stored record names it (a log, a review or a list item),
    /// for the sheet's head.
    static func filmFromRecord(_ value: JSONObject?) -> FilmWork? {
        guard let value else { return nil }
        let ids = value["identifiers"]?.objectValue ?? [:]
        let release = value["releaseDate"]?.stringValue ?? ""
        let year = String(release.unicodeScalars.prefix(4))
        let credit = JSText.trim(text(value["mainCredit"]))
        return FilmWork(
            tmdbId: text(ids["tmdbId"]),
            imdbId: truthy(ids["imdbId"]).map(jsString),
            title: text(value["title"], or: "Untitled"),
            year: year.utf8.count == 4 && isDigits(year) ? Int(year) : nil,
            directors: credit.isEmpty ? [] : [credit],
            releaseDate: release.isEmpty ? nil : release,
            poster: truthy(value["poster"]))
    }

    // MARK: The lists

    /// The list of a system type in your repo, the oldest when there are
    /// several.
    static func systemList(_ lists: [LibraryRecord], listType: String) -> LibraryRecord? {
        lists.filter { same($0.value["listType"], listType) }
            .stableSorted {
                let order = jsLocaleCompare(text($0.value["createdAt"]), text($1.value["createdAt"]))
                return (order != 0 ? order : jsLocaleCompare($0.uri, $1.uri)) < 0
            }
            .first
    }

    /// Your watchlist: the films in Movie Watchlist, newest added first.
    static func filmWatchlist(items: [LibraryRecord], lists: [LibraryRecord]) -> [WatchlistRow] {
        newestFirst(films(items, in: .watchlist, lists: lists)) { text($0.value["addedAt"]) }
            .compactMap { item in
                filmFromRecord(item.value).map { film in
                    WatchlistRow(uri: item.uri, rkey: item.rkey, title: film.title, line: catalogFilmLine(film),
                                 film: film, poster: film.poster, posterUrl: https(item.value["posterUrl"]))
                }
            }
    }

    /// The watchlist's item for a film.
    static func watchlistItemFor(items: [LibraryRecord], lists: [LibraryRecord], film: FilmWork) -> LibraryRecord? {
        films(items, in: .watchlist, lists: lists).first { sameWork(.of($0.value), .of(film)) }
    }

    /// The Watched Movies item for a film.
    static func watchedItemFor(items: [LibraryRecord], lists: [LibraryRecord], film: FilmWork) -> LibraryRecord? {
        films(items, in: .watched, lists: lists).first { sameWork(.of($0.value), .of(film)) }
    }

    /// The films in a system list: by each item's `listUri`, else (no list
    /// read, or an item that names none) by its own `listType`.
    private static func films(_ items: [LibraryRecord], in kind: FilmListKind, lists: [LibraryRecord]) -> [LibraryRecord] {
        let list = systemList(lists, listType: kind.listType)
        return items.filter { item in
            guard isMovie(item) else { return false }
            if let list, jsTruthy(item.value["listUri"]) { return same(item.value["listUri"], list.uri) }
            return same(item.value["listType"], kind.listType)
        }
    }

    private static func isMovie(_ r: LibraryRecord) -> Bool {
        same(r.value["creativeWorkType"], "movie")
    }

    // MARK: The diary

    /// A log's review: the one the log names (`reviewUri`), else the first
    /// that names the log (`logUri`).
    static func reviewFor(_ log: LibraryRecord?, reviews: [LibraryRecord]) -> LibraryRecord? {
        guard let log else { return nil }
        let named = truthy(log.value["reviewUri"])
        return reviews.first { same(named, $0.uri) } ?? reviews.first { same($0.value["logUri"], log.uri) }
    }

    /// The diary: the films watched, newest first, by month. A log of anything
    /// else, or on no real day, isn't in it.
    static func filmDiary(logs: [LibraryRecord], reviews: [LibraryRecord], now: Date, cal: JSCalendar) -> FilmDiary {
        let written = ReviewIndex(reviews)
        let rows = logs.compactMap { log -> FilmDiaryRow? in
            let v = log.value
            guard isMovie(log), let day = v["experiencedOn"]?.stringValue, isDay(day),
                  let film = filmFromRecord(v) else { return nil }
            let review = written.review(of: log)?.value
            return FilmDiaryRow(
                uri: log.uri, rkey: log.rkey, title: film.title, day: day,
                dayWords: dayWords(day, now: now, cal: cal), line: catalogFilmLine(film),
                stars: cleanStars(present(v["rating"]) ?? review?["rating"]), revisit: v["isRevisit"] == true,
                reviewed: !JSText.trim(text(review?["text"])).isEmpty, poster: film.poster,
                posterUrl: https(v["posterUrl"]))
        }
        .stableSorted { a, b in a.day != b.day ? a.day > b.day : jsLocaleCompare(b.uri, a.uri) < 0 }

        var months: [FilmMonth] = []
        for row in rows {
            let month = String(row.day.prefix(7))
            if months.last?.month != month {
                months.append(FilmMonth(month: month, label: monthWords(month, now: now, cal: cal), rows: []))
            }
            months[months.count - 1].rows.append(row)
        }
        return FilmDiary(months: months, total: rows.count)
    }

    // MARK: The sheet's draft

    /// The film sheet's draft: from a diary entry and its review, or for a
    /// new one watched today, or wanted when it is on your watchlist.
    static func filmForm(log: LibraryRecord? = nil, review: LibraryRecord? = nil, onWatchlist: Bool = false,
                         today: String?) -> FilmForm {
        let day = log?.value["experiencedOn"]?.stringValue
        return FilmForm(
            status: log == nil && onWatchlist ? .watchlist : .watched,
            day: day.flatMap { isDay($0) ? $0 : nil } ?? today ?? "",
            stars: cleanStars(present(log?.value["rating"]) ?? review?.value["rating"]),
            review: review?.value["text"]?.stringValue ?? "",
            spoilers: review?.value["containsSpoilers"] == true,
            revisit: log?.value["isRevisit"] == true)
    }

    /// What stops the film sheet's Save, in words, or "". With no `today`, no
    /// day is still to come.
    static func filmProblem(_ form: FilmForm?, today: String?, locale: Locale) -> String {
        guard let form, let status = form.status else { return "Choose watched or want to watch." }
        if status == .watchlist { return "" }
        if !isDay(form.day) { return "Choose the day you watched it." }
        if let today, !today.isEmpty, form.day > today { return "That day is still to come." }
        if !JSText.trim(form.review).isEmpty, cleanStars(form.stars) == nil {
            return "Give it stars to keep a review: Popfeed keeps a review with its stars."
        }
        if graphemeCount(form.review) > filmReviewMax { return reviewTooLong(filmReviewMax, locale) }
        return ""
    }

    // MARK: The writes

    /// The system list to make when it isn't in your repo yet.
    static func listRecord(_ kind: FilmListKind, now: Date) -> JSONObject {
        ["$type": .string(Popfeed.list), "name": .string(kind.name), "listType": .string(kind.listType),
         "description": .string(kind.description), "ordered": false, "tags": [],
         "createdAt": .string(ISOTime.string(now))]
    }

    /// Every write a film sheet's Save makes, in order.
    ///
    /// - Want to watch: the Movie Watchlist list when you have none, then the
    ///   film's item in it. None when it is there already, or for a diary
    ///   entry, which stays one.
    /// - Watched: the review first when it has stars (it names the log), then
    ///   the log (it names the review), then the film's Watched Movies item:
    ///   the watchlist's item moved there when Take it off your watchlist is
    ///   on, else a new one, else the one already there is left alone (a film
    ///   seen again keeps its first).
    /// - An edit (`log`): that log and its review only. Stars cleared take the
    ///   review away, after the log that named it.
    ///
    /// The work's fields come from `film` for a new record and stay as stored
    /// on an edit. `tid()` gives each new record's key, called in that order:
    /// the log's before its review's, a list's before its item's.
    static func planFilmSave(_ state: FilmState, form: FilmForm, film: FilmWork, log: LibraryRecord? = nil,
                             now: Date, tid: () -> String) -> [LibraryOp] {
        let iso = JSONValue.string(ISOTime.string(now))
        var ops: [LibraryOp] = []

        /// The system list's URI, the list made first when it isn't there.
        func listUri(_ kind: FilmListKind) -> JSONValue {
            if let list = systemList(state.lists, listType: kind.listType) { return .string(list.uri) }
            let op = LibraryOp(op: .create, collection: Popfeed.list, rkey: tid(), record: listRecord(kind, now: now))
            ops.append(op)
            return .string(buildAtUri(did: state.did, collection: Popfeed.list, rkey: op.rkey))
        }

        /// A new item in a system list, naming the film.
        func addItem(to kind: FilmListKind, _ fields: JSONObject) {
            var record = workFields(film)
            record["$type"] = .string(Popfeed.listItem)
            record["listUri"] = listUri(kind)
            record["listType"] = .string(kind.listType)
            record["addedAt"] = iso
            record.merge(fields) { _, new in new }
            ops.append(LibraryOp(op: .create, collection: Popfeed.listItem, rkey: tid(), record: record))
        }

        let queued = watchlistItemFor(items: state.items, lists: state.lists, film: film)
        // The JS plans nothing but a watchlist's item for "watchlist", and
        // reads any other status as watched.
        if form.status == .watchlist {
            if log == nil, queued == nil { addItem(to: .watchlist, [:]) }
            return ops
        }

        let stars = cleanStars(form.stars)
        let logRkey = log?.rkey ?? tid()
        let logUri = JSONValue.string(buildAtUri(did: state.did, collection: Popfeed.log, rkey: logRkey))
        let prevReview = reviewFor(log, reviews: state.reviews)

        var reviewUri: JSONValue?
        if let stars {
            let rkey = prevReview?.rkey ?? tid()
            reviewUri = .string(buildAtUri(did: state.did, collection: Popfeed.review, rkey: rkey))
            // A review added to an entry later takes the work as the log has it.
            var record = prevReview?.value ?? log.map { workFrom($0.value) } ?? workFields(film)
            let review = JSText.trim(form.review)
            record["$type"] = .string(Popfeed.review)
            record["rating"] = .int(stars)
            record["createdAt"] = truthy(record["createdAt"]) ?? iso
            record["logUri"] = logUri
            record["isRevisit"] = .bool(form.revisit)
            record["text"] = review.isEmpty ? nil : .string(review)
            record["containsSpoilers"] = .bool(!review.isEmpty && form.spoilers)
            ops.append(LibraryOp(op: prevReview == nil ? .create : .put, collection: Popfeed.review, rkey: rkey,
                                 record: record, swap: prevReview?.cid))
        }

        var record = log?.value ?? workFields(film)
        record["$type"] = .string(Popfeed.log)
        record["experiencedOn"] = .string(form.day)
        record["isRevisit"] = .bool(form.revisit)
        record["createdAt"] = truthy(record["createdAt"]) ?? iso
        record["rating"] = stars.map(JSONValue.int)
        record["reviewUri"] = reviewUri
        if log != nil { record["updatedAt"] = iso }
        ops.append(LibraryOp(op: log == nil ? .create : .put, collection: Popfeed.log, rkey: logRkey, record: record,
                             swap: log?.cid))

        if let prevReview, stars == nil { ops.append(delete(prevReview, from: Popfeed.review)) }
        if log != nil { return ops }

        let watched = watchedItemFor(items: state.items, lists: state.lists, film: film)
        if watched == nil, let queued, form.unwatchlist {
            var moved = queued.value
            moved["listUri"] = listUri(.watched)
            moved["listType"] = .string(FilmListKind.watched.listType)
            moved["completedAt"] = iso
            moved["sourceLogUri"] = logUri
            ops.append(LibraryOp(op: .put, collection: Popfeed.listItem, rkey: queued.rkey, record: moved,
                                 swap: queued.cid))
            return ops
        }
        if watched == nil { addItem(to: .watched, ["completedAt": iso, "sourceLogUri": logUri]) }
        if let queued, form.unwatchlist { ops.append(delete(queued, from: Popfeed.listItem)) }
        return ops
    }

    /// Every write deleting a diary entry makes: its review, the log, and the
    /// film's Watched Movies item when this log put it there and no other
    /// entry of the film is left in the diary.
    static func planFilmDelete(_ state: FilmState, log: LibraryRecord?) -> [LibraryOp] {
        guard let log else { return [] }
        var ops: [LibraryOp] = []
        if let review = reviewFor(log, reviews: state.reviews) { ops.append(delete(review, from: Popfeed.review)) }
        ops.append(delete(log, from: Popfeed.log))
        guard let film = filmFromRecord(log.value),
              let watched = watchedItemFor(items: state.items, lists: state.lists, film: film),
              same(watched.value["sourceLogUri"], log.uri) else { return ops }
        let seenAgain = state.logs.contains {
            !JSText.utf8Equal($0.uri, log.uri) && isMovie($0) && sameWork(.of($0.value), .of(film))
        }
        if !seenAgain { ops.append(delete(watched, from: Popfeed.listItem)) }
        return ops
    }

    /// Taking a film off your watchlist: its item goes.
    static func planUnwatchlist(_ state: FilmState, film: FilmWork) -> [LibraryOp] {
        watchlistItemFor(items: state.items, lists: state.lists, film: film)
            .map { [delete($0, from: Popfeed.listItem)] } ?? []
    }

    private static func delete(_ r: LibraryRecord, from collection: String) -> LibraryOp {
        LibraryOp(op: .delete, collection: collection, rkey: r.rkey, swap: r.cid)
    }

    /// The work, as each Popfeed record names it, cut to Popfeed's 1,000
    /// UTF-16 units.
    private static func workFields(_ film: FilmWork) -> JSONObject {
        var out: JSONObject = ["creativeWorkType": "movie", "identifiers": .object(filmIdentifiers(film)),
                               "title": .string(JSText.utf16Prefix(film.title, 1000))]
        let credit = JSText.utf16Prefix(namesText(film.directors), 1000)
        if !credit.isEmpty {
            out["mainCredit"] = .string(credit)
            out["mainCreditRole"] = "director"
        }
        if let release = film.releaseDate, !release.isEmpty { out["releaseDate"] = .string(release) }
        return out
    }

    /// The work's fields a log already carries, for a review added to it later.
    private static func workFrom(_ value: JSONObject) -> JSONObject {
        let keys: Set = ["creativeWorkType", "identifiers", "title", "mainCredit", "mainCreditRole", "releaseDate", "genres"]
        return value.filter { keys.contains($0.key) }
    }
}

/// `Library.reviewFor` for a whole diary: where each review stands, by its own
/// address and by the log it names, so a long diary isn't read against every
/// review for each of its rows. Addresses are matched byte for byte.
private struct ReviewIndex {
    private let reviews: [LibraryRecord]
    private var byURI: [CodeUnits: Int] = [:]
    private var byLog: [CodeUnits: Int] = [:]

    init(_ reviews: [LibraryRecord]) {
        self.reviews = reviews
        for (i, review) in reviews.enumerated() {
            Self.note(i, at: review.uri, in: &byURI)
            if let log = review.value["logUri"]?.stringValue { Self.note(i, at: log, in: &byLog) }
        }
    }

    /// The first of them wins, as `find` takes it.
    private static func note(_ i: Int, at address: String, in index: inout [CodeUnits: Int]) {
        let key = CodeUnits(address)
        if index[key] == nil { index[key] = i }
    }

    func review(of log: LibraryRecord) -> LibraryRecord? {
        let named = Library.truthy(log.value["reviewUri"])?.stringValue.flatMap { byURI[CodeUnits($0)] }
        return (named ?? byLog[CodeUnits(log.uri)]).map { reviews[$0] }
    }
}
