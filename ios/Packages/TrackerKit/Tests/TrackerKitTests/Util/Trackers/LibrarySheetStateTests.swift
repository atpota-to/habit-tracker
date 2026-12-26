// The book and film sheets' model (docs/ios/port/14-books-and-films.md §5.5,
// every row; `src/hooks/useLibrarySheet.js`, `useWriteAccess.js`,
// `src/screens/library/*.jsx`). Rows 13 to 15 are 03 §5.17's asking rows. The
// fixtures are `LibraryTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LibrarySheetStateTests {
    typealias Fixtures = LibraryTests

    static func state(_ library: LibraryID = .books, _ change: (inout LibrarySheetState) -> Void = { _ in }) -> LibrarySheetState {
        var s = LibrarySheetState(library: library)
        change(&s)
        return s
    }
    static func failure(_ code: String?) -> LibraryRunResult {
        .failed(LibraryRunFailure(error: XRPCError(status: nil, code: code, message: ""), done: 0))
    }

    // MARK: A save

    @Test func atTheStart() {                                                                                   // 1, 2
        let s = Self.state()
        #expect(!s.saving && s.error == "" && !s.refusedScope && !s.asking && s.accessError == "" && s.retryAfter == nil)
        #expect(s.accessLine == "Saving to Bookhive needs your account’s say-so once.")
        #expect(s.accessButton == "Let [App name] save to Bookhive" && Self.state(.films).accessButton == "Let [App name] save to Popfeed")
        #expect(LibrarySheetState.accessBusy == "Opening your account")
        #expect(s.needsAccess(allowed: false) && !s.needsAccess(allowed: nil) && !s.needsAccess(allowed: true))
        #expect(Self.state { $0.refusedScope = true }.needsAccess(allowed: true))
    }

    @Test func oneSaveAtATime() {                                                                               // 3, 4
        var s = Self.state { $0.error = "x" }
        #expect(s.beginSave() && s.saving && s.error == "")
        #expect(!s.beginSave() && s.saving)
        #expect(s.finishSave(.ok(written: []), online: true) && !s.saving && s.error == "")
    }

    @Test func aSaveThatFailed() {                                                                              // 5 to 8
        var s = Self.state()
        #expect(s.beginSave() == true)
        #expect(s.finishSave(Self.failure("SCOPE_MISSING"), online: true) == false)
        #expect(s.refusedScope && s.error == "Let [App name] save to Bookhive first." && !s.saving)
        var films = Self.state(.films)
        #expect(!films.finishSave(Self.failure("InvalidSwap"), online: true) && !films.refusedScope)
        #expect(films.error == "It changed in Popfeed while this was open. Close it and try again.")
        #expect(films.finishSave(Self.failure(nil), online: false) == false)
        #expect(films.error == "You’re offline. This needs a connection.")
        #expect(films.beginSave() == true)
        films.saveThrew(code: nil, online: true)
        #expect(films.error == "That didn’t save. Check your connection and try again." && !films.saving)
    }

    // MARK: The grant

    @Test func asking() {                                                                                       // 9, 10, 15
        var s = Self.state(.films) { $0.accessError = "x"; $0.retryAfter = 5 }
        #expect(!s.beginAsking(collections: []) && !s.asking && s.accessError == "x")
        #expect(s.beginAsking(collections: [""]) == false)
        #expect(s.beginAsking(collections: Library.films.collections) == true)
        #expect(s.asking && s.accessError == "" && s.retryAfter == nil)
    }

    @Test func howAskingEnded() {                                                                               // 11 to 14, 16
        func ended(_ library: LibraryID, _ outcome: RequestAccessOutcome) -> LibrarySheetState {
            var s = Self.state(library) { $0.refusedScope = true }
            #expect(s.beginAsking(collections: Library.info(library).collections) == true)
            s.accessAnswered(outcome)
            #expect(!s.asking)
            return s
        }
        let refused = ended(.books, .refused("No."))
        #expect(refused.accessError == "No." && refused.accessLine == "No." && refused.refusedScope)
        let cancelled = ended(.books, .cancelled)
        #expect(cancelled.refusedScope && cancelled.accessError == "")
        #expect(!ended(.films, .already).refusedScope && !ended(.films, .granted).refusedScope)
        let pending = ended(.books, .failed(XRPCError(status: 503, code: "SCOPE_PENDING", message: "", retryAfter: 600)))
        #expect(pending.accessError == "Your account’s server needs a moment to see this connection. Try again in about 10 minutes.")
        #expect(pending.retryAfter == 600 && pending.refusedScope)
    }

    // MARK: What is shown

    @Test func whichSheet() {                                                                                   // 17
        typealias S = LibrarySheetState
        #expect(S.route(tracker: nil) == .gone(title: "This tracker", line: "This tracker is gone."))
        let archived: JSONObject = ["archivedAt": "2026-12-01T00:00:00Z"]
        #expect(S.route(tracker: Fixtures.tracker("books", name: "Books", archived)) == .gone(title: "Books", line: "This tracker is archived."))
        #expect(S.route(tracker: Fixtures.plain) == .gone(title: "This tracker", line: "Only a Books or Films tracker keeps these."))
        #expect(S.route(tracker: Fixtures.number("p", ["name": "Run"].merging(archived) { $1 })) == .gone(title: "Run", line: "This tracker is archived."))
        #expect(S.route(tracker: Fixtures.books) == .book && S.route(tracker: Fixtures.films) == .film)
    }

    @Test func aHitAlreadyOnTheShelf() {                                                                        // 18
        func words(_ status: JSONValue?) -> String {
            LibrarySheetState.onShelfWords(Fixtures.book("x", status.map { ["status": $0] } ?? [:]))
        }
        #expect(words("buzz.bookhive.defs#reading") == "On your shelf · Reading")
        #expect(words("buzz.bookhive.defs#abandoned") == "On your shelf · Didn’t finish")
        #expect(words("reading") == "On your shelf · Reading", "a bare word, as an old record has it")
        for status: JSONValue? in ["buzz.bookhive.defs#owned", nil, 5, .null, ""] {
            #expect(words(status) == "On your shelf")
        }
    }

    @Test func anEditWithNoRecord() {                                                                           // 19, 20
        func words(_ id: LibraryID) -> [String] {
            [LibraryStatus.ready, .offline, .error, .loading, .idle].map { LibrarySheetState.editWait(id, status: $0) }
        }
        #expect(words(.books) == ["This book isn’t on your shelf any more.", "Your shelf loads once you’re back online.",
                                  "Your shelf didn’t load.", "Loading your shelf…", "Loading your shelf…"])
        #expect(words(.films) == ["This entry isn’t in your diary any more.", "Your diary loads once you’re back online.",
                                  "Your diary didn’t load.", "Loading your diary…", "Loading your diary…"])
    }

    @Test func whatBlocksSave() {                                                                               // 21, 22
        func words(_ id: LibraryID) -> [String] {
            [(false, false, LibraryStatus.ready), (true, false, .error), (true, false, .loading), (true, true, .loading),
             (true, false, .ready), (true, false, .offline), (false, true, .ready)].map {
                LibrarySheetState.blocked(id, online: $0.0, editing: $0.1, status: $0.2)
            }
        }
        #expect(words(.books) == ["You’re offline. Saving to Bookhive needs a connection.",
                                  "Your shelf didn’t load, so this can’t be added yet.", "Your shelf is still loading.", "",
                                  "", "Your shelf is still loading.", "You’re offline. Saving to Bookhive needs a connection."])
        #expect(words(.films) == ["You’re offline. Saving to Popfeed needs a connection.",
                                  "Your diary didn’t load, so this can’t be saved yet.", "Your diary is still loading.", "",
                                  "", "Your diary is still loading.", "You’re offline. Saving to Popfeed needs a connection."])
    }

    @Test func theLineUnderTheForm() {                                                                          // 23
        func said(_ tried: Bool, _ problem: String, _ blocked: String, _ error: String) -> String {
            LibrarySheetState.said(tried: tried, problem: problem, blocked: blocked, error: error)
        }
        #expect(said(false, "P", "", "") == "" && said(true, "P", "B", "E") == "P")
        #expect(said(false, "P", "B", "E") == "B" && said(false, "", "", "E") == "E" && said(true, "", "B", "E") == "B")
    }

    @Test func aFilmFound() {                                                                                   // 24
        let seen = Fixtures.rec(Fixtures.log, "l", ["creativeWorkType": "movie", "identifiers": ["tmdbId": "329865"]])
        let queued = Fixtures.item("i", "movie", "329865", "Arrival", Fixtures.watchlist, "2026-12-01T00:00:00Z")
        func mark(logs: [LibraryRecord] = [], ready: Bool) -> String {
            LibrarySheetState.searchMark(film: Fixtures.arrival, logs: logs, items: [queued], lists: [Fixtures.watchlist], ready: ready)
        }
        #expect(mark(logs: [seen], ready: false) == "In your diary" && mark(logs: [seen], ready: true) == "In your diary")
        #expect(mark(ready: true) == "On your watchlist" && mark(ready: false) == "")
        var show = seen
        show.value["creativeWorkType"] = "tv_show"
        #expect(mark(logs: [show], ready: false) == "")
    }

    // MARK: What is written

    private static func save(editing record: LibraryRecord?, book: CatalogBook?, form: BookForm, shelf: [LibraryRecord] = []) -> BookSave? {
        LibrarySheetState.bookSave(editing: record, book: book, form: form, shelf: shelf, now: Fixtures.now, cal: Fixtures.cal)
    }
    private static func put(_ rkey: String, _ prev: JSONObject, _ form: BookForm) -> BookSave {
        .put(LibraryOp(op: .put, collection: "buzz.bookhive.book", rkey: rkey,
                       record: Library.bookRecord(prev: prev, form: form, now: Fixtures.now, cal: Fixtures.cal), swap: "cid-\(rkey)"),
             toast: "Saved.")
    }

    @Test func aBookSaved() throws {                                                                            // 25 to 28
        let held = Fixtures.book("x", ["status": "buzz.bookhive.defs#reading", "startedAt": "2026-11-02T18:00:00Z"])
        var form = Library.bookForm(held.value, cal: Fixtures.cal)
        form.stars = 8
        #expect(Self.save(editing: held, book: nil, form: form) == Self.put("x", held.value, form))
        // Read meanwhile and already on the shelf: onto that record.
        let nine = Fixtures.book("9", ["hiveId": "bk_9"])
        let wanted = Library.bookForm(nil, cal: Fixtures.cal)
        #expect(Self.save(editing: nil, book: Fixtures.piranesi, form: wanted, shelf: [held, nine]) == Self.put("9", nine.value, wanted))
        #expect(Self.save(editing: nil, book: Fixtures.piranesi, form: wanted) == .create(Fixtures.piranesi, toast: "Piranesi is on your shelf."))
        #expect(Self.save(editing: nil, book: nil, form: wanted, shelf: [nine]) == nil)

        func made(_ cover: JSONValue?) -> LibraryOp {
            LibrarySheetState.bookCreateOp(book: Fixtures.piranesi, form: wanted, cover: cover, rkey: "3tid000000001",
                                           now: Fixtures.now, cal: Fixtures.cal)
        }
        var record = try Fixtures.object(#"{"$type":"buzz.bookhive.book","title":"Piranesi","authors":"Susanna Clarke","hiveId":"bk_9","createdAt":"2026-12-18T02:30:00.000Z","identifiers":{"hiveId":"bk_9","isbn13":"9781526622426"},"status":"buzz.bookhive.defs#wantToRead"}"#)
        #expect(made(nil) == LibraryOp(op: .create, collection: "buzz.bookhive.book", rkey: "3tid000000001", record: record))
        record["cover"] = ["$type": "blob"]
        #expect(made(["$type": "blob"]).record == record)
        #expect(LibrarySheetState.bookRemoveOp(Fixtures.book("x"))
            == LibraryOp(op: .delete, collection: "buzz.bookhive.book", rkey: "x", swap: "cid-x"))
    }

    @Test func aFilmsButtonsAndToasts() {                                                                       // 29, 30, 32
        func form(_ status: FilmStatus?) -> FilmForm { FilmForm(status: status, day: Fixtures.today) }
        func queued(_ editing: Bool, _ status: FilmStatus?, _ onWatchlist: Bool) -> Bool {
            LibrarySheetState.queuedOnly(editing: editing, form: form(status), onWatchlist: onWatchlist)
        }
        #expect(queued(false, .watchlist, true) && !queued(false, .watchlist, false))
        #expect(!queued(true, .watchlist, true) && !queued(false, .watched, true))
        func toast(_ editing: Bool, _ status: FilmStatus) -> String {
            LibrarySheetState.filmSaveToast(editing: editing, form: form(status), title: "Arrival")
        }
        #expect(toast(true, .watched) == "Saved." && toast(false, .watched) == "Arrival is in your diary.")
        #expect(toast(false, .watchlist) == "Arrival is on your watchlist.")
        #expect(LibrarySheetState.bookRemovedToast == "Removed from your shelf.")
        #expect(LibrarySheetState.filmDeletedToast == "Deleted from your diary.")
        #expect(LibrarySheetState.unwatchlistToast(title: "Arrival") == "Arrival is off your watchlist.")
    }

    @Test func theDayPicked() {                                                                                 // 31
        func choice(_ day: String) -> DayChoice { LibrarySheetState.dayChoice(day, now: Fixtures.now, cal: Fixtures.cal) }
        #expect(["2026-12-17", "2026-12-16", "2026-12-10", ""].map(choice) == [.today, .yesterday, .pick, .pick])
        #expect(LibrarySheetState.yesterday(now: Fixtures.cal.make(2027, 0, 1, 9), cal: Fixtures.cal) == "2026-12-31")
        // The days the clocks change, 23 hours and 25.
        #expect(LibrarySheetState.yesterday(now: Fixtures.cal.make(2026, 2, 9, 0, 30), cal: Fixtures.cal) == "2026-03-08")
        #expect(LibrarySheetState.yesterday(now: Fixtures.cal.make(2026, 10, 1, 23, 30), cal: Fixtures.cal) == "2026-10-31")
    }

    // MARK: The page's words

    @Test func thePartsWords() throws {                                                                         // 33, 34
        typealias W = LibraryPartsWords
        #expect(W.didNotLoad(.books) == "Your Bookhive shelf didn’t load" && W.didNotLoad(.films) == "Your Popfeed diary didn’t load")
        #expect(W.offline == "You’re offline" && W.offlineLine(.books) == "Your shelf loads once you’re back online.")
        #expect(W.offlineLine(.films) == "Your diary loads once you’re back online.")
        #expect(Library.info(.books).words.item == "A book" && Library.info(.films).words.item == "A film")
        #expect(W.notLoadedLine(.films) == "Popfeed keeps it in your account, and it didn’t answer.")
        #expect(W.loading(.books) == "Loading your shelf" && W.loading(.films) == "Loading your diary")
        #expect(W.showAll(7) == "Show all 7" && W.capped() == "Only your latest 4,000 show here.")
        #expect(W.moreMonths(left: 1) == "Show the month before" && W.moreMonths(left: 2) == "Show earlier months")
        #expect(W.firstRows == 6 && W.firstMonths == 3 && W.moreMonthsStep == 6)
        let months = Library.filmDiary(logs: Fixtures.logs, reviews: Fixtures.reviews, now: Fixtures.now, cal: Fixtures.cal).months
        #expect(months.flatMap(\.rows).map(W.filmRowLine) == ["15 Dec · Reviewed", "30 Nov · Seen before", "31 Dec 2025"])
        var both = try #require(months.first?.rows.first)
        both.revisit = true
        #expect(W.filmRowLine(both) == "15 Dec · Seen before · Reviewed")
    }
}
