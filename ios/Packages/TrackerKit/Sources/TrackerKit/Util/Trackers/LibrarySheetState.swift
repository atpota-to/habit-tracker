// The book and film sheets' model, and the words of a library's page
// (docs/ios/port/14-books-and-films.md §2.7, §2.11, §3.10; vectors §5.5;
// `src/hooks/useLibrarySheet.js`, `src/screens/library/*.jsx`): which sheet
// opens, a save and how it went, asking to write the other app's records, what
// stops Save, what each button writes, and what is said.
//
// Pure. The app's view model holds one of these with the store and runs the
// network: `beginSave`, then `LibraryStore.save`, then `finishSave`;
// `beginAsking`, then the step-up, then `accessAnswered`.

import Foundation

/// What a library sheet opens on.
public enum LibrarySheetRoute: Sendable, Hashable {
    /// A tracker that is gone, archived, or no library's: a title, one line
    /// and Close.
    case gone(title: String, line: String)
    case book
    case film
}

/// What the book sheet's Save does.
public enum BookSave: Sendable, Hashable {
    /// Onto a record already on the shelf.
    case put(LibraryOp, toast: String)
    /// A new book: its cover is uploaded, then `LibrarySheetState.bookCreateOp`.
    case create(CatalogBook, toast: String)
}

public struct LibrarySheetState: Sendable, Hashable {
    public let library: LibraryID
    public var saving = false
    /// Why the last save didn't land; "" for none.
    public var error = ""
    /// A write was refused for want of the grant, whatever the session said.
    public var refusedScope = false
    /// The account's server is being asked for the grant.
    public var asking = false
    /// Why asking didn't start or was refused; "" for none.
    public var accessError = ""
    /// Seconds to wait before asking again, when the server named them.
    public var retryAfter: Int?

    public init(library: LibraryID) {
        self.library = library
    }

    private var info: LibraryInfo { Library.info(library) }

    // MARK: Saving

    /// Whether the access button stands in Save's place. `allowed` is
    /// `AuthSession.hasWriteAccess`, nil while it isn't known: then the write
    /// is tried.
    public func needsAccess(allowed: Bool?) -> Bool {
        allowed == false || refusedScope
    }

    /// Save, or another write, was pressed. False while one is running:
    /// nothing is sent.
    public mutating func beginSave() -> Bool {
        guard !saving else { return false }
        saving = true
        error = ""
        return true
    }

    /// How the save ended. True when it landed: the sheet says so and closes.
    public mutating func finishSave(_ result: LibraryRunResult, online: Bool) -> Bool {
        switch result {
        case .ok:
            saving = false
            return true
        case .failed(let failure):
            if failure.error.code == "SCOPE_MISSING" { refusedScope = true }
            saveThrew(code: failure.error.code, online: online)
            return false
        }
    }

    /// The save never got as far as a result.
    public mutating func saveThrew(code: String?, online: Bool) {
        error = LibraryWriteWords.words(code: code, app: info.app, online: online)
        saving = false
    }

    // MARK: The grant

    /// The access button was pressed. False when there is nothing to ask for:
    /// no request.
    public mutating func beginAsking(collections: [String]) -> Bool {
        guard collections.contains(where: { !$0.isEmpty }) else { return false }
        asking = true
        accessError = ""
        retryAfter = nil
        return true
    }

    /// How asking ended. With the grant, Save is back; nothing is sent until
    /// it is pressed again.
    public mutating func accessAnswered(_ outcome: RequestAccessOutcome) {
        asking = false
        switch outcome {
        case .already, .granted:
            refusedScope = false
        case .refused(let words):
            accessError = words
        case .cancelled:
            break
        case .failed(let failure):
            accessError = AccessWords.words(for: failure)
            retryAfter = failure.retryAfter
        }
    }

    public var accessLine: String { accessError.isEmpty ? info.words.access : accessError }
    /// "Let Ethogram save to Bookhive".
    public var accessButton: String { "Let \(AppInfo.name) save to \(info.app)" }
    public static let accessBusy = "Opening your account"

    // MARK: What is shown

    /// The sheet a tracker's button or row opens; nil is a tracker the store
    /// no longer holds.
    public static func route(tracker: TrackerRef?) -> LibrarySheetRoute {
        guard let tracker else { return .gone(title: "This tracker", line: "This tracker is gone.") }
        let title = Library.text(tracker.value["name"], or: "This tracker")
        if jsTruthy(tracker.value["archivedAt"]) { return .gone(title: title, line: "This tracker is archived.") }
        if let limit = tracker.overLimit { return .gone(title: title, line: LimitsWords.readOnly(limit)) }
        switch Library.libraryOf(tracker) {
        case .books: return .book
        case .films: return .film
        case nil: return .gone(title: title, line: "Only a Books or Films tracker keeps these.")
        }
    }

    /// What a search hit already on the shelf says: "On your shelf · Reading".
    public static func onShelfWords(_ record: LibraryRecord) -> String {
        Library.line("On your shelf", Library.bookStatusOf(record.value)?.label ?? "")
    }

    /// The one line of an edit whose record isn't there: gone, or not read yet.
    public static func editWait(_ id: LibraryID, status: LibraryStatus) -> String {
        let (gone, place) = switch id {
        case .books: ("This book isn’t on your shelf any more.", "shelf")
        case .films: ("This entry isn’t in your diary any more.", "diary")
        }
        return switch status {
        case .ready: gone
        case .offline: LibraryPartsWords.offlineLine(id)
        case .error: "Your \(place) didn’t load."
        case .idle, .loading: "Loading your \(place)…"
        }
    }

    /// What stops Save whatever the form says, or "". Something new needs the
    /// library read first, so nothing is made twice.
    public static func blocked(_ id: LibraryID, online: Bool, editing: Bool, status: LibraryStatus) -> String {
        guard online else { return "You’re offline. Saving to \(Library.info(id).app) needs a connection." }
        if editing || status == .ready { return "" }
        let failed = status == .error
        return switch id {
        case .books: failed ? "Your shelf didn’t load, so this can’t be added yet." : "Your shelf is still loading."
        case .films: failed ? "Your diary didn’t load, so this can’t be saved yet." : "Your diary is still loading."
        }
    }

    /// The line under the form: what is wrong with it once Save was tried,
    /// else what blocks Save, else why the last save didn't land.
    public static func said(tried: Bool, problem: String, blocked: String, error: String) -> String {
        if tried, !problem.isEmpty { return problem }
        return blocked.isEmpty ? error : blocked
    }

    /// What a film found says about itself: "In your diary", "On your
    /// watchlist" (once the diary is read, `ready`), or "".
    public static func searchMark(film: FilmWork, logs: [LibraryRecord], items: [LibraryRecord],
                                  lists: [LibraryRecord], ready: Bool) -> String {
        let seen = logs.contains {
            Library.same($0.value["creativeWorkType"], "movie") && Library.sameWork(.of($0.value), .of(film))
        }
        if seen { return "In your diary" }
        return ready && Library.watchlistItemFor(items: items, lists: lists, film: film) != nil ? "On your watchlist" : ""
    }

    // MARK: What is written

    /// What Save does with a book: `record` is the one being edited, else
    /// `book` the catalogue's. A new book the shelf already holds, read
    /// meanwhile, is saved onto that record, never beside it. nil with neither:
    /// the sheet is still searching.
    public static func bookSave(editing record: LibraryRecord?, book: CatalogBook?, form: BookForm,
                                shelf: [LibraryRecord], now: Date, cal: JSCalendar) -> BookSave? {
        if let held = record ?? book.flatMap({ Library.findBook(shelf, hiveId: $0.hiveId) }) {
            return .put(LibraryOp(op: .put, collection: Library.bookhiveBook, rkey: held.rkey,
                                  record: Library.bookRecord(prev: held.value, form: form, now: now, cal: cal),
                                  swap: held.cid), toast: "Saved.")
        }
        return book.map { .create($0, toast: "\($0.title) is on your shelf.") }
    }

    /// A new book's write: `cover` is the blob its cover was uploaded as, if
    /// it was; `now` is taken after that.
    public static func bookCreateOp(book: CatalogBook, form: BookForm, cover: JSONValue?, rkey: String,
                                    now: Date, cal: JSCalendar) -> LibraryOp {
        LibraryOp(op: .create, collection: Library.bookhiveBook, rkey: rkey,
                  record: Library.bookRecord(prev: nil, form: form, book: book, cover: cover, now: now, cal: cal))
    }

    /// Remove from your shelf.
    public static func bookRemoveOp(_ record: LibraryRecord) -> LibraryOp {
        LibraryOp(op: .delete, collection: Library.bookhiveBook, rkey: record.rkey, swap: record.cid)
    }

    /// Want to watch, for a film already on the watchlist: nothing to add, and
    /// Save's place is taken by Take it off your watchlist.
    public static func queuedOnly(editing: Bool, form: FilmForm, onWatchlist: Bool) -> Bool {
        !editing && form.status != .watched && onWatchlist
    }

    public static func filmSaveToast(editing: Bool, form: FilmForm, title: String) -> String {
        if editing { return "Saved." }
        return form.status == .watched ? "\(title) is in your diary." : "\(title) is on your watchlist."
    }

    public static let bookRemovedToast = "Removed from your shelf."
    public static let filmDeletedToast = "Deleted from your diary."

    public static func unwatchlistToast(title: String) -> String {
        "\(title) is off your watchlist."
    }

    // MARK: The day it was watched

    /// The day picker's choice for a draft's day. A day not chosen yet is
    /// neither today nor yesterday (`TrackerPageLog.dayChoice` reads it as
    /// today).
    public static func dayChoice(_ day: String, now: Date, cal: JSCalendar) -> DayChoice {
        if day == Library.dayOf(now, cal: cal) { return .today }
        return day == yesterday(now: now, cal: cal) ? .yesterday : .pick
    }

    public static func yesterday(now: Date, cal: JSCalendar) -> String {
        let today = cal.parts(of: now)
        return Library.dayOf(cal.make(today.year, today.month0, today.day - 1), cal: cal)
    }
}

/// The words of the shelf and the diary on a library tracker's page.
public enum LibraryPartsWords {
    /// How many rows a section shows before Show all.
    public static let firstRows = 6
    /// How many months the diary shows first, and how many more a press adds.
    public static let firstMonths = 3, moreMonthsStep = 6

    /// "Your Bookhive shelf didn’t load".
    public static func didNotLoad(_ id: LibraryID) -> String {
        "Your \(Library.info(id).app) \(place(id)) didn’t load"
    }

    /// Offline, with nothing of it on this device: "Your shelf loads once
    /// you’re back online.".
    public static let offline = "You’re offline"
    public static func offlineLine(_ id: LibraryID) -> String {
        "Your \(place(id)) loads once you’re back online."
    }

    public static func notLoadedLine(_ id: LibraryID) -> String {
        "\(Library.info(id).app) keeps it in your account, and it didn’t answer."
    }

    /// "Loading your shelf".
    public static func loading(_ id: LibraryID) -> String {
        "Loading your \(place(id))"
    }

    /// "Show all 7".
    public static func showAll(_ n: Int) -> String {
        "Show all \(n)"
    }

    /// The note under a library whose older records were left out.
    public static func capped() -> String {
        let most = JSLocaleNumber.fixed(Double(LibraryService.maxPages * LibraryService.pageSize), digits: 0,
                                        locale: Locale(identifier: "en"))
        return "Only your latest \(most) show here."
    }

    /// "15 Dec · Seen before · Reviewed".
    public static func filmRowLine(_ row: FilmDiaryRow) -> String {
        Library.line(row.dayWords, row.revisit ? "Seen before" : "", row.reviewed ? "Reviewed" : "")
    }

    /// The button under the diary, with `left` months not shown.
    public static func moreMonths(left: Int) -> String {
        left == 1 ? "Show the month before" : "Show earlier months"
    }

    private static func place(_ id: LibraryID) -> String {
        id == .books ? "shelf" : "diary"
    }
}
