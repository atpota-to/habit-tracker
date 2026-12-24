// The book sheet's draft (docs/ios/port/14-books-and-films.md §7;
// `src/screens/library/BookSheet.jsx`): the search, the book it chose or the
// record it edits, and what is written of it.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class BookSheetModel {
    enum Face: Hashable {
        case search
        /// An edit whose record isn't read yet, or is gone.
        case wait
        case form
    }

    let sheet: LibrarySheetViewModel
    /// What the search was given; kept while a book found is on the form.
    var query = ""
    /// A catalogue's book, not on the shelf.
    private(set) var book: CatalogBook?
    /// The record being edited.
    private(set) var picked: String?
    /// Save was pressed: what is wrong with the draft is said from then on.
    private(set) var tried = false
    var isConfirming = false
    /// The draft, once there is something to draw it from. A later read never
    /// replaces it.
    private var draft: BookForm?

    init(_ sheet: LibrarySheetViewModel) {
        self.sheet = sheet
        picked = sheet.uri
    }

    // MARK: What it shows

    private var cal: JSCalendar { sheet.clock.cal }
    private var records: [LibraryRecord]? { sheet.entry.records(Library.bookhiveBook) }
    var record: LibraryRecord? { picked.flatMap { uri in records?.first { $0.uri == uri } } }
    var isEditing: Bool { picked != nil }

    var face: Face {
        if picked == nil { return book == nil ? .search : .form }
        return record == nil ? .wait : .form
    }

    /// Its own title, as Bookhive keeps it, or the catalogue's.
    var title: String {
        for title in [record?.value["title"]?.stringValue, book?.title] { if let title, !title.isEmpty { return title } }
        return "A book"
    }

    /// "Susanna Clarke", or "" when nobody is named.
    var authors: String {
        let own = record?.value["authors"]
        return Library.namesText(Library.authorsList(jsTruthy(own) ? own : book.map { .string($0.authors) }))
    }

    /// Its page on Bookhive.
    func page(on bookhive: URL) -> URL? {
        let own = record?.value["hiveId"]?.stringValue ?? ""
        let id = own.isEmpty ? book?.hiveId ?? "" : own
        return id.isEmpty ? nil : URL(string: "\(bookhive)/books/\(URIComponent.encode(id))")
    }

    // MARK: The search

    /// "Susanna Clarke · 2020 · 245 pages · On your shelf · Reading".
    func line(_ hit: CatalogBook) -> String {
        [Library.catalogBookLine(hit), held(hit).map(LibrarySheetState.onShelfWords) ?? ""].filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private func held(_ hit: CatalogBook) -> LibraryRecord? { records.flatMap { Library.findBook($0, hiveId: hit.hiveId) } }

    /// Opens the form on a book found: on the shelf's own record of it where
    /// there is one, so it is never added twice.
    func choose(_ hit: CatalogBook) {
        if let held = held(hit) { picked = held.uri } else { book = hit }
        draft = nil
        tried = false
        settle()
    }

    func back() {
        (book, picked, draft, tried) = (nil, nil, nil, false)
    }

    // MARK: The draft

    var form: BookForm {
        get { draft ?? Library.bookForm(record?.value, pages: book?.pages, cal: cal) }
        set { draft = newValue }
    }

    /// Keeps the draft as it is drawn now, once there is something to draw it
    /// from.
    func settle() {
        if draft == nil, face == .form { draft = form }
    }

    /// Moves it to a shelf. Reading starts today and Finished finishes today,
    /// where no day says otherwise.
    func shelve(_ status: BookStatus, now: Date) {
        form = Library.setBookStatus(form, status.rawValue, today: Library.dayOf(now, cal: cal))
    }

    /// A page number as it is typed: digits alone.
    static func digits(_ typed: String) -> String {
        String(String.UnicodeScalarView(typed.unicodeScalars.filter { ("0"..."9").contains($0) }))
    }

    func problem(now: Date) -> String { Library.bookProblem(form, today: Library.dayOf(now, cal: cal)) }

    var blocked: String {
        LibrarySheetState.blocked(.books, online: sheet.online, editing: isEditing, status: sheet.entry.status)
    }

    /// The line under the form.
    func said(now: Date) -> String {
        LibrarySheetState.said(tried: tried, problem: problem(now: now), blocked: blocked, error: sheet.state.error)
    }

    // MARK: Writing

    /// True once it landed, and the sheet can go.
    func save() async -> Bool {
        tried = true
        let now = sheet.clock.now(), form = form
        guard problem(now: now).isEmpty, blocked.isEmpty,
              let write = LibrarySheetState.bookSave(
                editing: record, book: book, form: form, shelf: records ?? [], now: now, cal: cal)
        else { return false }
        return switch write {
        case .put(let op, let toast): await sheet.run([op], done: toast)
        case .create(let book, let toast): await sheet.runBookCreate(book, form: form, done: toast)
        }
    }

    func remove() async -> Bool {
        guard let record else { return false }
        return await sheet.run([LibrarySheetState.bookRemoveOp(record)], done: LibrarySheetState.bookRemovedToast)
    }
}
