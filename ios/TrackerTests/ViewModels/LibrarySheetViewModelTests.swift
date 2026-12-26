// The book and the film sheets (docs/ios/port/14-books-and-films.md §3.10, §7
// to §9; `src/screens/library/BookSheet.jsx`, `FilmSheet.jsx`,
// `useLibrarySheet.js`, `useCatalogSearch.js`): what each press writes to the
// account, says and leaves up. The words, the plans and the records are
// TrackerKit's, tested there.

import Foundation
import Synchronization
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct LibrarySheetViewModelTests {
    /// The sample account's host, with a say over what the account allows and
    /// what it answers a write; it keeps what was asked of it.
    private final class Host: HTTPTransport {
        struct Write: Hashable {
            /// `putRecord`.
            var method: String
            var collection: String
            var rkey: String
            var record: JSONObject
            var swap: String?
        }

        struct State {
            /// `/oauth/session`'s `grants.collections`; nil leaves them out.
            var grants: [String]?
            /// `/oauth/step-up`'s answer, over the preview's `already`.
            var stepUp: JSONValue?
            /// What a write is refused with: its method, and the error's code.
            var refusals: [(method: String, code: String)] = []
            var writes: [Write] = []
            var covers: [URL] = []
            var uploads = 0
            var searches = 0
            var isSearchDown = false
        }

        private let host: any HTTPTransport
        let state: Mutex<State>

        init(_ host: any HTTPTransport, grants: [String]?) {
            self.host = host
            state = Mutex(State(grants: grants))
        }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let path = request.url.path()
            let body = request.body.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }?.objectValue ?? [:]
            switch path {
            case "/oauth/session":
                let answer = try await host.send(request)
                guard let granted = state.withLock({ $0.grants }),
                      var session = try JSONDecoder().decode(JSONValue.self, from: answer.body).objectValue else { return answer }
                session["grants"] = ["collections": .array(granted.map(JSONValue.string))]
                return try Self.json(.object(session))
            case "/oauth/step-up":
                if let answer = state.withLock({ $0.stepUp }) { return try Self.json(answer) }
            case "/oauth/upload-blob":
                state.withLock { $0.uploads += 1 }
            case "/oauth/proxy":
                let method = request.headers["X-XRPC-Method"] ?? ""
                guard ["createRecord", "putRecord", "deleteRecord"].contains(where: { method == "com.atproto.repo.\($0)" }) else { break }
                let name = String(method.dropFirst("com.atproto.repo.".count))
                if let refusal = state.withLock({ state in
                    state.refusals.firstIndex { $0.method == name }.map { state.refusals.remove(at: $0) }
                }) {
                    return try Self.json(["success": false, "error": "Refused", "code": .string(refusal.code),
                                          "collection": body["collection"] ?? .null], status: 403)
                }
                let write = Write(method: name, collection: body["collection"]?.stringValue ?? "", rkey: body["rkey"]?.stringValue ?? "",
                                  record: body["record"]?.objectValue ?? [:], swap: body["swapRecord"]?.stringValue)
                state.withLock { $0.writes.append(write) }
            default:
                if request.url.host() == "covers.example" {
                    state.withLock { $0.covers.append(request.url) }
                    return HTTPResponse(status: 200, headers: ["content-type": "image/jpeg"], body: Data([0xFF, 0xD8, 0xFF]))
                }
                if path.contains("searchBooks") || request.url.host()?.contains("wikidata") == true {
                    state.withLock { $0.searches += 1 }
                    if state.withLock({ $0.isSearchDown }) { throw URLError(.timedOut) }
                }
            }
            return try await host.send(request)
        }

        private static func json(_ value: JSONValue, status: Int = 200) throws -> HTTPResponse {
            HTTPResponse(status: status, headers: ["content-type": "application/json"], body: try JSONEncoder().encode(value))
        }
    }

    /// The fixture's account and clock, over that host.
    @MainActor private final class Desk {
        let container: AppContainer
        let host: Host

        var toasts: [String] { container.toasts.toasts.filter { !$0.leaving }.map(\.message) }
        /// What reached the account's repo for another app, in order.
        var writes: [Host.Write] {
            host.state.withLock { $0.writes }.filter { !$0.collection.hasPrefix("to.atpota.tracker.") }
        }

        init(grants: [String]? = nil, _ more: String...) async throws {
            let launch = ["Tracker", "-fixture", "library", "-now", "2026-10-18T20:20"] + more
            let world = try PreviewFixture.world(
                try #require(try PreviewArguments(launch: launch)), timeZone: try #require(TimeZone(identifier: "Europe/London")))
            host = Host(world.transport, grants: grants)
            container = AppContainer(AppContainer.Parts(
                config: world.config, transport: host, tokens: world.tokens, web: world.authenticator, kv: world.kv,
                clock: world.clock, ids: SystemIDSource(), connectivity: world.connectivity, isKnownOffline: { false },
                outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
                storeServices: world.services, images: PreviewImages.session(world.transport), notifications: PreviewNotifications()))
            await container.start()
            for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            #expect(container.store.loadedAt != nil)
            container.sync.set(online: true)
        }

        func sheet(_ library: LibraryID, uri: String? = nil, film: FilmWork? = nil) -> LibrarySheetViewModel {
            let services = container.services
            return LibrarySheetViewModel(
                library, uri: uri, film: film, store: container.store, libraries: container.libraries, auth: container.auth,
                sync: container.sync, transport: services.transport, catalog: services.catalog, toasts: container.toasts,
                ids: services.ids, clock: container.clock)
        }

        func records(_ library: LibraryID, _ collection: String) -> [LibraryRecord] {
            container.libraries.entry(library).records(collection) ?? []
        }

        func uri(_ library: LibraryID, _ collection: String, _ title: String) async throws -> String {
            await container.libraries.load(library)
            return try #require(records(library, collection).first { $0.value["title"]?.stringValue == title }?.uri)
        }

        /// The book sheet, open.
        func books(_ title: String? = nil) async throws -> BookSheetModel {
            let model = BookSheetModel(sheet(.books, uri: try await title.asyncMap { try await uri(.books, Library.bookhiveBook, $0) }))
            await model.sheet.open()
            model.settle()
            return model
        }

        /// The film sheet, open.
        func films(_ title: String? = nil, from film: FilmWork? = nil) async throws -> FilmSheetModel {
            let model = FilmSheetModel(
                sheet(.films, uri: try await title.asyncMap { try await uri(.films, Library.Popfeed.log, $0) }, film: film))
            await model.sheet.open()
            model.settle()
            return model
        }

        func queued(_ title: String) async throws -> FilmWork {
            await container.libraries.load(.films)
            let rows = Library.filmWatchlist(
                items: records(.films, Library.Popfeed.listItem), lists: records(.films, Library.Popfeed.list))
            return try #require(rows.first { $0.title == title }).film
        }
    }

    private static let now = "2026-10-18"

    private func until(_ done: () -> Bool) async throws {
        for _ in 0..<500 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(done())
    }

    private func book(_ query: String, _ title: String, in model: BookSheetModel) async throws -> CatalogBook {
        model.sheet.searchChanged(query, online: true)
        try await until { model.sheet.books.status == .done }
        return try #require(model.sheet.books.results.first { $0.title == title })
    }

    private func film(_ query: String, _ title: String, year: String, in model: FilmSheetModel) async throws -> FilmWork {
        model.sheet.searchChanged(query, online: true)
        try await until { model.sheet.films.status == .done }
        return try #require(model.sheet.films.results.first { $0.title == title && Library.catalogFilmLine($0).hasPrefix(year) })
    }

    // MARK: - The search

    /// It waits for the typing to pause, asks once, and says what is already
    /// on the shelf. A letter alone, or no connection, asks nothing.
    @Test func aSearchWaitsForThePauseAndSaysWhatIsKept() async throws {
        let desk = try await Desk(), model = try await desk.books()
        #expect(model.face == .search && model.query.isEmpty)
        model.sheet.searchChanged("p", online: true)
        #expect(model.sheet.books.status == .idle)
        for words in ["pi", "pir", "piranesi"] { model.sheet.searchChanged(words, online: true) }
        #expect(model.sheet.books.status == .searching)
        try await until { model.sheet.books.status == .done }
        #expect(desk.host.state.withLock { $0.searches } == 1)
        let hit = try #require(model.sheet.books.results.first)
        #expect(model.line(hit) == "Susanna Clarke · 2020 · 272 pages · On your shelf · Reading")

        model.sheet.searchChanged("piranesi", online: false)
        #expect(model.sheet.books.status == .offline)
        desk.host.state.withLock { $0.isSearchDown = true }
        model.sheet.searchChanged("the ladies", online: true)
        try await until { model.sheet.books.status == .error }
    }

    @Test func aFilmFoundSaysWhereItIsKept() async throws {
        let desk = try await Desk(), model = try await desk.films()
        let seen = try await film("arrival", "Arrival", year: "2016", in: model)
        #expect(model.line(seen) == "2016 · Denis Villeneuve · In your diary")
        let other = try #require(model.sheet.films.results.first { Library.catalogFilmLine($0).hasPrefix("1996") })
        #expect(model.line(other) == "1996 · David Twohy")
        #expect(try await model.line(film("tokyo", "Tokyo Story", year: "1953", in: model)) == "1953 · Yasujirō Ozu · On your watchlist")
    }

    // MARK: - A book

    /// Found, shelved and added: its cover goes up first, and the record is a
    /// new one on your shelf.
    @Test func aBookIsAddedWithItsCover() async throws {
        let desk = try await Desk(), model = try await desk.books()
        let hit = try await book("grace adieu", "The Ladies of Grace Adieu", in: model)
        model.choose(hit)
        #expect(model.face == .form && !model.isEditing && model.title == hit.title && model.authors == "Susanna Clarke")
        #expect(model.form.status == .wantToRead && model.form.pages == "235")
        model.shelve(.reading, now: desk.container.clock.now())
        #expect(model.form.started == Self.now)
        model.form.page = "12"
        #expect(await model.save())

        let write = try #require(desk.writes.first)
        #expect(desk.writes.count == 1 && write.method == "createRecord" && write.collection == Library.bookhiveBook)
        #expect(write.record["title"] == "The Ladies of Grace Adieu" && write.record["cover"]?.objectValue?["$type"] == "blob")
        #expect(write.record["bookProgress"]?.objectValue?["currentPage"]?.intValue == 12)
        let asked = desk.host.state.withLock { ($0.covers, $0.uploads) }
        #expect(asked.0.count == 1 && asked.1 == 1)
        #expect(desk.toasts == ["The Ladies of Grace Adieu is on your shelf."])
        #expect(desk.records(.books, Library.bookhiveBook).contains { $0.value["title"] == "The Ladies of Grace Adieu" })
        // The sheet is still the one that added it, while it closes.
        #expect(model.face == .form && !model.isEditing)
    }

    /// One already on your shelf opens its own record, so it is never there
    /// twice; Back is the search again, with what was typed.
    @Test func aBookOnTheShelfIsEditedNotAddedAgain() async throws {
        let desk = try await Desk(), model = try await desk.books()
        model.query = "piranesi"
        let hit = try await book(model.query, "Piranesi", in: model)
        model.choose(hit)
        #expect(model.isEditing && model.form.status == .reading && model.form.page == "120" && model.form.pages == "272")
        model.back()
        #expect(model.face == .search && model.query == "piranesi" && !model.isEditing)
        model.choose(hit)
        let kept = try #require(model.record)
        model.shelve(.finished, now: desk.container.clock.now())
        #expect(model.form.finished == Self.now && model.form.started == "2026-10-09")
        model.form.stars = 9
        #expect(await model.save())
        let write = try #require(desk.writes.first)
        #expect(desk.writes.count == 1 && write.method == "putRecord" && kept.uri.hasSuffix("/" + write.rkey) && write.swap == kept.cid)
        #expect(write.record["stars"]?.intValue == 9 && write.record["createdAt"] == kept.value["createdAt"])
        #expect(desk.toasts == ["Saved."])
    }

    @Test func aBookIsRemoved() async throws {
        let desk = try await Desk(), model = try await desk.books("Infinite Jest")
        #expect(model.face == .form && model.isEditing && model.form.status == .abandoned)
        #expect(await model.remove())
        #expect(desk.writes.map(\.method) == ["deleteRecord"] && desk.toasts == ["Removed from your shelf."])
        #expect(!desk.records(.books, Library.bookhiveBook).contains { $0.value["title"] == "Infinite Jest" })
        // Its record is gone, and the sheet still names it as it goes.
        #expect(model.face == .form && model.title == "Infinite Jest")
    }

    /// What is wrong is said once Save is pressed, and nothing goes out.
    @Test func aWrongDraftSaysWhyAndStays() async throws {
        let desk = try await Desk(), model = try await desk.books("Piranesi"), now = desk.container.clock.now()
        model.form.page = "400"
        #expect(model.said(now: now) == "")
        #expect(!(await model.save()))
        #expect(model.said(now: now) == model.problem(now: now) && !model.problem(now: now).isEmpty)
        #expect(desk.writes.isEmpty && desk.toasts.isEmpty && !model.sheet.state.saving)
        model.form.page = "140"
        #expect(model.said(now: now) == "")
        #expect(await model.save())
    }

    /// The viewer's own digits are read too: a number pad in Cairo has no others.
    @Test(arguments: [
        ("12a4", "en_US", "124"), ("١٢", "en_US", ""), ("", "en_US", ""), ("1,006", "en_US", "1006"), ("7", "en_US", "7"),
        ("1.200", "de_DE", "1200"), ("١٢٠", "ar_EG", "120"),
    ])
    func aPageIsDigitsAlone(typed: String, locale: String, kept: String) {
        #expect(BookSheetModel.digits(typed, locale: Locale(identifier: locale)) == kept)
    }

    @Test func aBookOpensItsPageOnBookhive() async throws {
        let desk = try await Desk(), model = try await desk.books("Piranesi")
        let bookhive = desk.container.config.bookhiveURL
        #expect(model.page(on: bookhive)?.absoluteString == "\(bookhive)/books/bk_preview0001")
    }

    // MARK: - A film

    /// Logged from the watchlist, it comes off it, unless you say it stays.
    @Test(arguments: [true, false])
    func aFilmFromTheWatchlistIsLogged(comesOff: Bool) async throws {
        let desk = try await Desk(), film = try await desk.queued("Tokyo Story")
        let model = try await desk.films(from: film)
        // It opens where it is: on your watchlist, to log or to take off.
        #expect(model.face == .form && !model.canGoBack && model.isOnWatchlist && model.isQueuedOnly && !model.takesRow)
        model.form.status = .watched
        #expect(model.saveLabel == "Log it" && !model.isQueuedOnly && model.form.day == Self.now && model.takesRow)
        let now = desk.container.clock.now()
        model.pick(.yesterday, now: now)
        #expect(model.form.day == "2026-10-17" && model.day(now: now) == .yesterday)
        model.form.stars = 10
        model.form.review = "Quiet, and then not."
        #expect(model.isReviewed)
        model.form.unwatchlist = comesOff
        #expect(model.takesRow == comesOff)
        #expect(await model.save())
        #expect(desk.toasts == ["Tokyo Story is in your diary."])
        let log = try #require(desk.writes.first { $0.collection == Library.Popfeed.log })
        #expect(log.record["experiencedOn"] == "2026-10-17" && log.record["rating"]?.intValue == 10)
        #expect(desk.writes.contains { $0.collection == Library.Popfeed.review && $0.method == "createRecord" })
        // It moves to the films watched, or is one of them beside.
        #expect(desk.writes.last?.collection == Library.Popfeed.listItem && desk.writes.last?.method == (comesOff ? "putRecord" : "createRecord"))
        let rows = Library.filmWatchlist(
            items: desk.records(.films, Library.Popfeed.listItem), lists: desk.records(.films, Library.Popfeed.list))
        #expect(rows.contains { $0.title == "Tokyo Story" } != comesOff)
    }

    /// A day picked that is today still shows its date.
    @Test func aDayPickedStaysPicked() async throws {
        let desk = try await Desk(), model = try await desk.films(from: try await desk.queued("Stalker"))
        let now = desk.container.clock.now(), cal = desk.container.clock.cal
        #expect(model.day(now: now) == .today)
        model.pick(.pick, now: now)
        #expect(model.day(now: now) == .pick && model.form.day == Self.now)
        model.date = try #require(cal.parseLocal(day: "2026-09-30"))
        #expect(model.form.day == "2026-09-30" && cal.dayKey(model.date) == "2026-09-30" && model.day(now: now) == .pick)
        model.pick(.today, now: now)
        #expect(model.form.day == Self.now && model.day(now: now) == .today)
    }

    /// One searched for is being logged, on your watchlist or not.
    @Test func aFilmFoundIsLogged() async throws {
        let desk = try await Desk(), model = try await desk.films()
        model.query = "tokyo"
        model.choose(try await film("tokyo", "Tokyo Story", year: "1953", in: model))
        #expect(model.isOnWatchlist && model.form.status == .watched && model.saveLabel == "Log it" && !model.takesRow)
    }

    /// Kept for later: one already there has nothing to add, and can come off.
    @Test func aFilmIsKeptForLaterAndTakenOff() async throws {
        let desk = try await Desk(), model = try await desk.films()
        model.query = "arrival"
        model.choose(try await film("arrival", "Arrival", year: "1996", in: model))
        #expect(model.canGoBack && !model.isOnWatchlist)
        model.form.status = .watchlist
        #expect(model.saveLabel == "Add to your watchlist" && !model.isQueuedOnly)
        #expect(await model.save())
        #expect(desk.toasts == ["Arrival is on your watchlist."])
        #expect(desk.writes.allSatisfy { $0.method == "createRecord" && $0.collection == Library.Popfeed.listItem })
        // While it closes it is still what was added, never "on your watchlist".
        #expect(!model.isOnWatchlist)

        let queued = try await desk.films(from: try await desk.queued("Stalker"))
        #expect(queued.isQueuedOnly)
        #expect(!(await queued.save()))
        #expect(await queued.takeOffWatchlist())
        #expect(desk.toasts.contains("Stalker is off your watchlist."))
        #expect(desk.writes.last?.method == "deleteRecord")
    }

    @Test func aDiaryEntryIsEditedAndDeleted() async throws {
        let desk = try await Desk(), model = try await desk.films("Perfect Days")
        #expect(model.isEditing && model.saveLabel == "Save" && !model.isOnWatchlist && model.form.day == "2026-10-16")
        model.form.stars = 8
        #expect(await model.save())
        #expect(desk.toasts == ["Saved."] && desk.writes.contains { $0.method == "putRecord" && $0.record["rating"]?.intValue == 8 })

        let again = try await desk.films("Perfect Days")
        #expect(again.form.stars == 8)
        #expect(await again.delete())
        #expect(desk.toasts.contains("Deleted from your diary."))
        #expect(!desk.records(.films, Library.Popfeed.log).contains { $0.value["title"] == "Perfect Days" })
        #expect(again.face == .form)
    }

    // MARK: - Offline, a refusal, a record gone

    @Test func offlineItSaysSoAndSavesNothing() async throws {
        let desk = try await Desk(), book = try await desk.books("Piranesi"), film = try await desk.films("Arrival")
        let now = desk.container.clock.now()
        desk.container.sync.set(online: false)
        #expect(book.said(now: now) == "You’re offline. Saving to Bookhive needs a connection.")
        #expect(film.said(now: now) == "You’re offline. Saving to Popfeed needs a connection.")
        #expect(!(await book.save()))
        #expect(!(await film.save()))
        #expect(desk.writes.isEmpty)
        desk.container.sync.set(online: true)
        #expect(book.said(now: now) == "")
    }

    /// Another app changed it first: the sheet stays, says so, and can save
    /// again.
    @Test func aRefusedSaveStaysAndSaysWhy() async throws {
        let desk = try await Desk(), model = try await desk.books("Piranesi"), now = desk.container.clock.now()
        desk.host.state.withLock { $0.refusals = [("putRecord", "InvalidSwap")] }
        model.form.stars = 7
        #expect(!(await model.save()))
        #expect(model.said(now: now) == "It changed in Bookhive while this was open. Close it and try again.")
        #expect(desk.toasts.isEmpty && !model.sheet.state.saving && model.form.stars == 7)
        #expect(await model.save())
        #expect(desk.toasts == ["Saved."] && model.sheet.state.error.isEmpty)
    }

    /// A film half saved leaves nothing behind.
    @Test func aFilmHalfSavedIsTakenBack() async throws {
        let desk = try await Desk(), model = try await desk.films(from: try await desk.queued("Close-Up"))
        model.form.status = .watched
        let before = desk.records(.films, Library.Popfeed.log).count
        desk.host.state.withLock { $0.refusals = [("putRecord", "UpstreamFailure")] }
        #expect(!(await model.save()))
        #expect(!model.sheet.state.error.isEmpty)
        #expect(desk.records(.films, Library.Popfeed.log).count == before)
        #expect(model.isOnWatchlist && model.face == .form)
    }

    @Test func aRecordThatIsGoneSaysSo() async throws {
        let desk = try await Desk()
        let model = BookSheetModel(desk.sheet(.books, uri: "at://did:plc:nobody/\(Library.bookhiveBook)/gone"))
        #expect(model.face == .wait)
        await model.sheet.open()
        #expect(model.face == .wait && model.sheet.entry.status == .ready)
        #expect(!(await model.remove()))
        let film = FilmSheetModel(desk.sheet(.films, uri: "at://did:plc:nobody/\(Library.Popfeed.log)/gone"))
        await film.sheet.open()
        #expect(film.face == .wait)
        #expect(!(await film.delete()))
    }

    // MARK: - The account's say-so

    /// The grant leaves Bookhive out: the save waits for the asking, which
    /// saves nothing by itself.
    @Test func aLibraryNotAllowedYetIsAskedFor() async throws {
        let desk = try await Desk(grants: []), model = try await desk.books("Piranesi")
        #expect(model.sheet.needsAccess && model.sheet.allowed == false)
        model.form.stars = 3
        desk.host.state.withLock { $0.grants = [Library.bookhiveBook] }
        // Already allowed, says the backend: the save goes on without a trip.
        #expect(await model.sheet.ask())
        #expect(!model.sheet.needsAccess && desk.writes.isEmpty && model.form.stars == 3)
        #expect(await model.save())
    }

    /// Asked for too soon: it says when to try again, and the sheet stays.
    @Test func askingThatCantStartSaysWhy() async throws {
        let desk = try await Desk(grants: []), model = try await desk.films("Arrival")
        let line = model.sheet.state.accessLine
        #expect(model.sheet.needsAccess && !line.isEmpty)
        desk.host.state.withLock {
            $0.stepUp = ["success": false, "error": "Later", "code": "SCOPE_PENDING", "retryAfter": 90]
        }
        #expect(!(await model.sheet.ask()))
        #expect(model.sheet.needsAccess && model.sheet.state.asking == false)
        #expect(model.sheet.state.accessLine.contains("Try again in about 2 minutes."))
    }

    /// The grant was thought to cover it, and the account's server says no.
    @Test func aWriteRefusedForItsScopeTurnsToAsking() async throws {
        let desk = try await Desk(grants: [Library.bookhiveBook]), model = try await desk.books("Piranesi")
        #expect(!model.sheet.needsAccess)
        desk.host.state.withLock { $0.refusals = [("putRecord", "SCOPE_MISSING")] }
        model.form.stars = 7
        #expect(!(await model.save()))
        #expect(model.sheet.needsAccess && desk.toasts.isEmpty)
    }
}

extension Optional {
    fileprivate func asyncMap<T>(_ transform: (Wrapped) async throws -> T) async rethrows -> T? {
        switch self {
        case .some(let value): try await transform(value)
        case nil: nil
        }
    }
}
