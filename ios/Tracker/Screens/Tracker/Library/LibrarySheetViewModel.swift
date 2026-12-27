// What the book and the film sheets share (docs/ios/port/
// 14-books-and-films.md §3.10, §9; `src/hooks/useLibrarySheet.js`,
// `useCatalogSearch.js`, `useWriteAccess.js`): the library as it is read, a
// search of its catalogue, one save at a time, and the asking for a write this
// account hasn't allowed yet. `LibrarySheetState` (TrackerKit) decides and
// says; this reads, writes and asks.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class LibrarySheetViewModel {
    /// The record the sheet was opened on.
    let uri: String?
    /// The work it was opened on, a watchlist row's.
    let film: FilmWork?
    private(set) var state: LibrarySheetState
    private(set) var books = CatalogSearchState<CatalogBook>()
    private(set) var films = CatalogSearchState<FilmWork>()
    /// Whether every one of the library's collections may be written; nil
    /// until that is known.
    private(set) var allowed: Bool?

    /// The library as it was when a save began: what the save makes of it must
    /// not turn the sheet into another one while it closes.
    private var held: LibraryEntry?
    @ObservationIgnored private var looking: Task<Void, Never>?

    @ObservationIgnored let clock: any StoreClock
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let libraries: LibraryStore
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let transport: any HTTPTransport
    @ObservationIgnored private let catalog: CatalogService
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored let ids: any IDSource

    init(_ library: LibraryID, uri: String?, film: FilmWork?, store: TrackerStore, libraries: LibraryStore, auth: AuthSession,
         sync: SyncStatus, transport: any HTTPTransport, catalog: CatalogService, toasts: ToastCenter, ids: any IDSource,
         clock: any StoreClock) {
        state = LibrarySheetState(library: library)
        self.uri = uri
        self.film = film
        self.store = store
        self.libraries = libraries
        self.auth = auth
        self.sync = sync
        self.transport = transport
        self.catalog = catalog
        self.toasts = toasts
        self.ids = ids
        self.clock = clock
    }

    var library: LibraryID { state.library }
    var info: LibraryInfo { Library.info(state.library) }
    var entry: LibraryEntry { held ?? libraries.entry(state.library) }
    var online: Bool { sync.online }
    var did: String? { store.did }
    /// The save waits on the account's say-so.
    var needsAccess: Bool { state.needsAccess(allowed: allowed) }

    // MARK: Reading

    /// Reads the library, unless it has been this session, and what the
    /// account lets the app write.
    func open() async {
        async let read = libraries.load(library)
        allowed = await auth.hasWriteAccess(info.collections)
        _ = await read
    }

    /// The connection is back, for a library that waited for it.
    func reconnected() async {
        if libraries.entry(library).status == .offline { await libraries.load(library) }
    }

    /// Try again, after a read that failed.
    func reload() async { await libraries.load(library, force: true) }

    // MARK: Searching

    /// The words in the field, or the connection, as they are now. The search
    /// waits for the typing to pause.
    func searchChanged(_ words: String, online: Bool) {
        switch library {
        case .books: look(\.books, words, online) { [catalog] in try await catalog.searchBooks($0) }
        case .films: look(\.films, words, online) { [catalog] in try await catalog.searchFilms($0) }
        }
    }

    private func look<Hit>(
        _ search: ReferenceWritableKeyPath<LibrarySheetViewModel, CatalogSearchState<Hit>>, _ words: String, _ online: Bool,
        ask: @escaping @Sendable (String) async throws -> [Hit]
    ) {
        let before = self[keyPath: search].ticket
        let step = self[keyPath: search].update(query: words, online: online)
        // Another question, or none: nobody waits for the last one's answer.
        if self[keyPath: search].ticket != before { looking?.cancel() }
        guard case .start(let ticket, let query) = step else { return }
        looking = Task { [weak self] in
            guard (try? await Task.sleep(for: CatalogSearchState<Hit>.pause)) != nil else { return }
            do {
                let hits = try await ask(query)
                self?[keyPath: search].answer(hits, ticket: ticket)
            } catch {
                self?[keyPath: search].failed(ticket: ticket)
            }
        }
    }

    // MARK: Saving

    /// Writes a plan over the network and says `done`. False while another save
    /// runs, and when it didn't land: then the sheet stays, and says why.
    func run(_ ops: [LibraryOp], done: String) async -> Bool {
        await save(done) { await self.libraries.save(self.library, as: $0, ops: ops) }
    }

    /// Puts a new book on the shelf, its cover uploaded first where there is
    /// one, all of it one save.
    func runBookCreate(_ book: CatalogBook, form: BookForm, done: String) async -> Bool {
        await save(done) { did in
            var cover: JSONValue?
            if let did {
                cover = await LibraryService.uploadCover(self.auth.client.agent(as: did), transport: self.transport, url: book.cover)
            }
            let op = LibrarySheetState.bookCreateOp(
                book: book, form: form, cover: cover, rkey: self.ids.tid(), now: self.clock.now(), cal: self.clock.cal)
            return await self.libraries.save(.books, as: did, ops: [op])
        }
    }

    /// `work` is given the account the save began as: another one signed in
    /// meanwhile gets none of its writes, and none of its news.
    private func save(_ done: String, _ work: (String?) async -> LibraryRunResult) async -> Bool {
        guard state.beginSave() else { return false }
        let did = did
        held = libraries.entry(library)
        let landed = state.finishSave(await work(did), online: online)
        guard self.did == did else { return false }
        if landed { toasts.push(done, .success, ttl: .milliseconds(2500)) } else { held = nil }
        return landed
    }

    // MARK: The account's say-so

    /// Asks the account to let the app write this library. The sheet stays as
    /// it is, whatever comes back, and nothing is saved until Save is pressed.
    @discardableResult func ask() async -> Bool {
        guard state.beginAsking(collections: info.collections) else { return false }
        let outcome = await auth.requestAccess(info.collections)
        state.accessAnswered(outcome)
        // Allowed since this session was read, on another device.
        if outcome == .already { await auth.revalidate() }
        allowed = await auth.hasWriteAccess(info.collections)
        switch outcome {
        case .already, .granted: return true
        case .refused, .cancelled, .failed: return false
        }
    }
}
