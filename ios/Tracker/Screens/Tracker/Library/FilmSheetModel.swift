// The film sheet's draft (docs/ios/port/14-books-and-films.md §8;
// `src/screens/library/FilmSheet.jsx`): the search, the film it chose or the
// diary entry it edits, and what is written of it.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class FilmSheetModel {
    let sheet: LibrarySheetViewModel
    /// What the search was given; kept while a film found is on the form.
    var query = ""
    /// The work of a new entry.
    private(set) var film: FilmWork?
    /// Save was pressed: what is wrong with the draft is said from then on.
    private(set) var tried = false
    var isConfirming = false
    private var draft: FilmForm?
    /// The day's choice, once it is made: a day picked that happens to be today
    /// still shows its date.
    private var choice: DayChoice?

    init(_ sheet: LibrarySheetViewModel) {
        self.sheet = sheet
        film = sheet.film
    }

    // MARK: What it shows

    private var cal: JSCalendar { sheet.clock.cal }
    private func records(_ collection: String) -> [LibraryRecord] { sheet.entry.records(collection) ?? [] }
    private var isRead: Bool { sheet.entry.status == .ready }
    var isEditing: Bool { sheet.uri != nil }
    /// The diary entry being edited.
    var log: LibraryRecord? { sheet.uri.flatMap { uri in records(Library.Popfeed.log).first { $0.uri == uri } } }
    /// A watchlist row's film has no search to go back to.
    var canGoBack: Bool { !isEditing && sheet.film == nil }

    var face: BookSheetModel.Face {
        if isEditing { return log == nil ? .wait : .form }
        return film == nil ? .search : .form
    }

    var work: FilmWork? { isEditing ? Library.filmFromRecord(log?.value) : film }

    /// Whether the film chosen is on the watchlist, once the lists are read.
    var isOnWatchlist: Bool {
        guard !isEditing, let film, isRead else { return false }
        return Library.watchlistItemFor(items: records(Library.Popfeed.listItem), lists: records(Library.Popfeed.list), film: film) != nil
    }

    // MARK: The search

    /// "2016 · Denis Villeneuve · In your diary".
    func line(_ hit: FilmWork) -> String {
        let mark = LibrarySheetState.searchMark(
            film: hit, logs: records(Library.Popfeed.log), items: records(Library.Popfeed.listItem),
            lists: records(Library.Popfeed.list), ready: isRead)
        return [Library.catalogFilmLine(hit), mark].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func choose(_ hit: FilmWork) {
        (film, draft, choice, tried) = (hit, nil, nil, false)
        settle()
    }

    func back() {
        (film, draft, choice, tried) = (nil, nil, nil, false)
    }

    // MARK: The draft

    var form: FilmForm {
        get {
            if let draft { return draft }
            let review = log.flatMap { Library.reviewFor($0, reviews: records(Library.Popfeed.review)) }
            return Library.filmForm(log: log, review: review, onWatchlist: !isEditing && sheet.film != nil, today: Library.dayOf(sheet.clock.now(), cal: cal))
        }
        set { draft = newValue }
    }

    /// Keeps the draft as it is drawn now, once there is something to draw it
    /// from.
    func settle() {
        if draft == nil, face == .form { draft = form }
    }

    func day(now: Date) -> DayChoice { choice ?? LibrarySheetState.dayChoice(form.day, now: now, cal: cal) }

    func pick(_ day: DayChoice, now: Date) {
        choice = day
        switch day {
        case .today: form.day = Library.dayOf(now, cal: cal)
        case .yesterday: form.day = LibrarySheetState.yesterday(now: now, cal: cal)
        case .pick: break
        }
    }

    /// The day it was watched, as a picker holds one.
    var date: Date {
        get { cal.parseLocal(day: form.day) ?? sheet.clock.now() }
        set { form.day = cal.dayKey(newValue) }
    }

    /// It has a review, so it can have spoilers.
    var isReviewed: Bool { !JSText.trim(form.review).isEmpty }
    /// Already on the watchlist: nothing to add, but it can come off.
    var isQueuedOnly: Bool { LibrarySheetState.queuedOnly(editing: isEditing, form: form, onWatchlist: isOnWatchlist) }

    /// Logging it takes the watchlist's row that opened the sheet.
    var takesRow: Bool { sheet.film != nil && isOnWatchlist && form.status == .watched && form.unwatchlist }

    func problem(now: Date) -> String { Library.filmProblem(form, today: Library.dayOf(now, cal: cal), locale: sheet.clock.locale) }

    var blocked: String {
        LibrarySheetState.blocked(.films, online: sheet.online, editing: isEditing, status: sheet.entry.status)
    }

    /// The line under the form.
    func said(now: Date) -> String {
        LibrarySheetState.said(tried: tried, problem: problem(now: now), blocked: blocked, error: sheet.state.error)
    }

    var saveLabel: String {
        if isEditing { return "Save" }
        return form.status == .watched ? "Log it" : "Add to your watchlist"
    }

    // MARK: Writing

    /// Your own diary and lists; nil signed out.
    private var library: FilmState? {
        sheet.did.map {
            FilmState(did: $0, logs: records(Library.Popfeed.log), reviews: records(Library.Popfeed.review),
                      items: records(Library.Popfeed.listItem), lists: records(Library.Popfeed.list))
        }
    }

    /// True once it landed, and the sheet can go.
    func save() async -> Bool {
        tried = true
        let now = sheet.clock.now(), form = form
        guard problem(now: now).isEmpty, blocked.isEmpty, !isQueuedOnly, let library, let work else { return false }
        let ops = Library.planFilmSave(library, form: form, film: work, log: log, now: now, tid: sheet.ids.tid)
        return await sheet.run(ops, done: LibrarySheetState.filmSaveToast(editing: isEditing, form: form, title: work.title))
    }

    func takeOffWatchlist() async -> Bool {
        guard blocked.isEmpty, let library, let work else { return false }
        return await sheet.run(
            Library.planUnwatchlist(library, film: work), done: LibrarySheetState.unwatchlistToast(title: work.title))
    }

    func delete() async -> Bool {
        guard let library, let log else { return false }
        return await sheet.run(Library.planFilmDelete(library, log: log), done: LibrarySheetState.filmDeletedToast)
    }
}
