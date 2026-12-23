import SwiftUI
import Synchronization
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct ZZLibraryShots {
    final class Host: HTTPTransport {
        struct State {
            var grants: [String]?
            var empty: Set<String> = []
            var fails = false, holds = false, holdsWrites = false, failsWrites = false, holdsSearch = false, failsSearch = false
            var stepUp: JSONValue?
        }
        static let jpeg = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 320)).jpegData(withCompressionQuality: 0.8) { c in
            UIColor.systemTeal.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 200, height: 320))
            UIColor.systemOrange.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 30, y: 90, width: 140, height: 140))
        }
        let host: any HTTPTransport
        let state: Mutex<State>
        init(_ host: any HTTPTransport, _ state: State) { self.host = host; self.state = Mutex(state) }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let s = state.withLock { $0 }
            let path = request.url.path()
            let query = request.url.query() ?? ""
            let outside = query.contains("buzz.bookhive") || query.contains("social.popfeed")
            func json(_ value: JSONValue, _ status: Int = 200) throws -> HTTPResponse {
                HTTPResponse(status: status, headers: ["content-type": "application/json"], body: try JSONEncoder().encode(value))
            }
            func forever() async throws { try await Task.sleep(for: .seconds(3600)) }
            switch path {
            case "/oauth/session":
                let answer = try await host.send(request)
                guard let granted = s.grants, var session = try JSONDecoder().decode(JSONValue.self, from: answer.body).objectValue else { return answer }
                session["grants"] = ["collections": .array(granted.map(JSONValue.string))]
                return try json(.object(session))
            case "/oauth/step-up": if let step = s.stepUp { return try json(step) }
            case "/oauth/proxy":
                let method = request.headers["X-XRPC-Method"] ?? ""
                if method.hasSuffix("listRecords"), outside {
                    if s.holds { try await forever() }
                    if s.fails { return try json(["success": false, "error": "no", "code": "UpstreamFailure"], 503) }
                    if s.empty.contains(where: { query.contains("collection=\($0)&") || query.hasSuffix("collection=\($0)") }) {
                        return try json(["success": true, "data": ["records": []]])
                    }
                }
                let body = request.body.map { String(decoding: $0, as: UTF8.self) } ?? ""
                if body.contains("buzz.bookhive") || body.contains("social.popfeed"), !method.hasSuffix("listRecords") {
                    if s.holdsWrites { try await forever() }
                    if s.failsWrites { return try json(["success": false, "error": "no", "code": "UpstreamFailure"], 503) }
                }
            default:
                if request.url.host() == "covers.example" {
                    return HTTPResponse(status: 200, headers: ["content-type": "image/jpeg"], body: Self.jpeg)
                }
                if path.contains("searchBooks") || request.url.host()?.contains("wikidata") == true {
                    if s.holdsSearch { try await forever() }
                    if s.failsSearch { throw URLError(.timedOut) }
                }
            }
            return try await host.send(request)
        }
    }

    final class Line: ConnectivityProvider { var isOnline = true }

    static let phone = CGSize(width: 402, height: 874), long = CGSize(width: 402, height: 1300), tall = CGSize(width: 402, height: 1900)
    static let pad = CGSize(width: 820, height: 1180)

    struct Shot {
        var name: String
        var size = CGSize(width: 402, height: 874)
        var dark = false
        var text: DynamicTypeSize = .large
        var args: [String] = []
        var host = Host.State()
        /// A whole page by its route; else `make`.
        var route: String?
        var make: (@MainActor (AppContainer) async throws -> AnyView)?
        var act: (@MainActor (AppContainer) async throws -> Void)?
        var settles = 900
        var offline = false
    }

    private static func model(_ library: LibraryID, _ c: AppContainer, uri: String? = nil, film: FilmWork? = nil) -> LibrarySheetViewModel {
        LibrarySheetViewModel(library, uri: uri, film: film, store: c.store, libraries: c.libraries, auth: c.auth, sync: c.sync,
                              transport: c.services.transport, catalog: c.services.catalog, toasts: c.toasts, ids: c.services.ids, clock: c.clock)
    }

    private static func uri(_ library: LibraryID, _ title: String, _ c: AppContainer) async throws -> String {
        await c.libraries.load(library)
        let records = c.libraries.entry(library).records(library == .books ? Library.bookhiveBook : Library.Popfeed.log)
        return try #require(records?.first { $0.value["title"]?.stringValue == title }?.uri)
    }

    private static func queued(_ title: String, _ c: AppContainer) async throws -> FilmWork {
        await c.libraries.load(.films)
        let entry = c.libraries.entry(.films)
        return try #require(Library.filmWatchlist(
            items: entry.records(Library.Popfeed.listItem) ?? [], lists: entry.records(Library.Popfeed.list) ?? []).first { $0.title == title }).film
    }

    private static func book(_ edit: String? = nil, query: String = "", open: Bool = true,
                             _ change: (@MainActor (BookSheetModel, AppContainer) async throws -> Void)? = nil) -> @MainActor (AppContainer) async throws -> AnyView {
        { c in
            var at: String?
            if let edit { at = edit == "gone" ? "at://did:plc:x/buzz.bookhive.book/gone" : try await uri(.books, edit, c) }
            let m = BookSheetModel(model(.books, c, uri: at))
            m.query = query
            if open { await m.sheet.open() } else { Task { await m.sheet.open() } }
            m.settle()
            try await change?(m, c)
            return AnyView(BookSheet(model: m, color: .plum, close: {}))
        }
    }

    private static func film(_ edit: String? = nil, from: String? = nil, query: String = "",
                             _ change: (@MainActor (FilmSheetModel, AppContainer) async throws -> Void)? = nil) -> @MainActor (AppContainer) async throws -> AnyView {
        { c in
            var at: String?, work: FilmWork?
            if let edit { at = try await uri(.films, edit, c) }
            if let from { work = try await queued(from, c) }
            let m = FilmSheetModel(model(.films, c, uri: at, film: work))
            m.query = query
            await m.sheet.open()
            m.settle()
            try await change?(m, c)
            return AnyView(FilmSheet(model: m, color: .slate, close: {}))
        }
    }

    private static func found(_ query: String, _ title: String) -> @MainActor (BookSheetModel, AppContainer) async throws -> Void {
        { m, _ in
            m.sheet.searchChanged(query, online: true)
            for _ in 0..<300 where m.sheet.books.results.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            m.choose(try #require(m.sheet.books.results.first { $0.title == title }))
        }
    }

    static func shots() -> [Shot] {
        var s: [Shot] = []
        for dark in [false, true] {
            let t = dark ? "-dark" : ""
            s.append(Shot(name: "p-books\(t)", size: tall, dark: dark, route: "detail:Books"))
            s.append(Shot(name: "p-films\(t)", size: tall, dark: dark, route: "detail:Films"))
            s.append(Shot(name: "b-search\(t)", dark: dark, make: book()))
            s.append(Shot(name: "b-results\(t)", dark: dark, make: book(query: "ishiguro"), settles: 1600))
            s.append(Shot(name: "b-new\(t)", dark: dark, make: book(query: "grace", found("grace adieu", "The Ladies of Grace Adieu"))))
            s.append(Shot(name: "b-reading\(t)", size: long, dark: dark, make: book("Piranesi")))
            s.append(Shot(name: "b-finished\(t)", size: long, dark: dark, make: book("Station Eleven")))
            s.append(Shot(name: "f-watch\(t)", size: long, dark: dark, make: film(from: "Tokyo Story")))
            s.append(Shot(name: "f-edit\(t)", size: long, dark: dark, make: film("Perfect Days")))
            s.append(Shot(name: "f-results\(t)", dark: dark, make: film(query: "arrival"), settles: 1600))
            s.append(Shot(name: "b-confirm\(t)", dark: dark, make: book("Piranesi") { m, _ in m.isConfirming = true }, settles: 1500))
            s.append(Shot(name: "f-confirm\(t)", dark: dark, make: film("Perfect Days") { m, _ in m.isConfirming = true }, settles: 1500))
            s.append(Shot(name: "b-access\(t)", size: long, dark: dark, host: Host.State(grants: []), make: book("Piranesi")))
            s.append(Shot(name: "p-error\(t)", dark: dark, host: Host.State(fails: true), route: "detail:Books"))
            s.append(Shot(name: "p-hold\(t)", dark: dark, host: Host.State(holds: true), route: "detail:Books"))
            s.append(Shot(name: "s-import\(t)", dark: dark, make: { c in
                await c.libraries.load(.books)
                var value = try #require(c.store.trackers.first { $0.tracker.name == "Books" })
                var record = value.value
                if var connection = record["connection"]?.objectValue { connection["backfilledAt"] = nil; record["connection"] = .object(connection) }
                value.value = record
                return AnyView(ScrollView {
                    VStack(spacing: Space.s8) {
                        LibrarySectionView(tracker: value)
                        LibraryDraftFields(library: .books, backfill: .constant(true))
                        LibraryDraftFields(library: .films, backfill: .constant(false))
                    }.padding()
                }.background(Palette.page))
            }))
        }
        s.append(Shot(name: "b-none", make: book(query: "zzzzqq"), settles: 1600))
        s.append(Shot(name: "b-looking", host: Host.State(holdsSearch: true), make: book(query: "ishiguro"), settles: 1600))
        s.append(Shot(name: "b-search-failed", host: Host.State(failsSearch: true), make: book(query: "ishiguro"), settles: 1600))
        s.append(Shot(name: "b-search-offline", make: book(query: "ishiguro") { _, c in c.sync.set(online: false) }))
        s.append(Shot(name: "b-gone", make: book("gone")))
        s.append(Shot(name: "b-wait", host: Host.State(holds: true), make: book("gone", open: false)))
        s.append(Shot(name: "b-wait-error", host: Host.State(fails: true), make: book("gone")))
        s.append(Shot(name: "b-offline", size: long, make: book("Piranesi") { _, c in c.sync.set(online: false) }))
        s.append(Shot(name: "b-saving", size: long, host: Host.State(holdsWrites: true), make: book("Piranesi") { m, _ in Task { await m.save() } }))
        s.append(Shot(name: "b-failed", size: long, host: Host.State(failsWrites: true), make: book("Piranesi") { m, _ in _ = await m.save() }))
        s.append(Shot(name: "b-wrong", size: long, make: book("Piranesi") { m, _ in m.form.page = "900"; _ = await m.save() }))
        s.append(Shot(name: "b-shelf-down", size: long, host: Host.State(fails: true), make: book(query: "grace", found("grace adieu", "The Ladies of Grace Adieu"))))
        s.append(Shot(name: "b-access-later", size: long, host: Host.State(grants: [], stepUp: ["success": false, "error": "Later", "code": "SCOPE_PENDING", "retryAfter": 90]),
                      make: book("Piranesi") { m, _ in await m.sheet.ask() }))
        s.append(Shot(name: "f-search", make: film()))
        s.append(Shot(name: "f-queued", make: film(from: "Tokyo Story") { m, _ in m.form.status = .watchlist }))
        s.append(Shot(name: "f-later", make: film { m, _ in
            m.sheet.searchChanged("arrival", online: true)
            for _ in 0..<300 where m.sheet.films.results.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
            m.choose(try #require(m.sheet.films.results.first { Library.catalogFilmLine($0).hasPrefix("1996") }))
            m.form.status = .watchlist
        }))
        s.append(Shot(name: "f-pick", size: long, make: film(from: "Tokyo Story") { m, c in m.pick(.pick, now: c.clock.now()); m.form.review = "Quiet, and then not." }))
        s.append(Shot(name: "p-offline", route: "detail:Books", offline: true))
        s.append(Shot(name: "p-films-offline", dark: true, route: "detail:Films", offline: true))
        s.append(Shot(name: "p-films-error", host: Host.State(fails: true), route: "detail:Films"))
        s.append(Shot(name: "p-books-empty", host: Host.State(empty: ["buzz.bookhive.book"]), route: "detail:Books"))
        s.append(Shot(name: "p-films-empty", host: Host.State(empty: ["social.popfeed.feed.log", "social.popfeed.feed.listItem", "social.popfeed.feed.list", "social.popfeed.feed.review"]), route: "detail:Films"))
        s.append(Shot(name: "p-films-queue", host: Host.State(empty: ["social.popfeed.feed.log", "social.popfeed.feed.review"]), route: "detail:Films"))
        let ax = DynamicTypeSize.accessibility5, axSize = CGSize(width: 402, height: 2600)
        s.append(Shot(name: "ax-p-books", size: CGSize(width: 402, height: 2700), text: ax, route: "detail:Books"))
        s.append(Shot(name: "ax-p-films", size: CGSize(width: 402, height: 2700), text: ax, route: "detail:Films"))
        s.append(Shot(name: "ax-b-results", size: axSize, text: ax, make: book(query: "ishiguro"), settles: 1600))
        s.append(Shot(name: "ax-b-reading", size: axSize, text: ax, make: book("Piranesi")))
        s.append(Shot(name: "ax-b-finished", size: axSize, text: ax, make: book("Station Eleven")))
        s.append(Shot(name: "ax-f-watch", size: axSize, text: ax, make: film(from: "Tokyo Story")))
        s.append(Shot(name: "ax-b-access", size: axSize, text: ax, host: Host.State(grants: []), make: book("Piranesi")))
        func opens(_ library: LibraryID, _ title: String? = nil, from: String? = nil) -> @MainActor (AppContainer) async throws -> Void {
            { c in
                let tracker = try #require(c.store.trackers.first { $0.tracker.name == (library == .books ? "Books" : "Films") })
                var at: String?, work: FilmWork?
                if let title { at = try await uri(library, title, c) }
                if let from { work = try await queued(from, c) }
                c.router.overlays.openLibrarySheet(tracker.uri, uri: at, film: work)
            }
        }
        for pad in [false, true] {
            let size = pad ? Self.pad : phone, n = pad ? "pad" : "up"
            for dark in [false, true] {
                let t = dark ? "-dark" : ""
                s.append(Shot(name: "\(n)-b-search\(t)", size: size, dark: dark, route: "detail:Books", act: opens(.books), settles: 1500))
                s.append(Shot(name: "\(n)-b-reading\(t)", size: size, dark: dark, route: "detail:Books", act: opens(.books, "Piranesi"), settles: 1500))
                s.append(Shot(name: "\(n)-f-watch\(t)", size: size, dark: dark, route: "detail:Films", act: opens(.films, from: "Tokyo Story"), settles: 1500))
                s.append(Shot(name: "\(n)-settings\(t)", size: size, dark: dark, route: "settings:Books/connection"))
                if pad {
                    s.append(Shot(name: "pad-books\(t)", size: size, dark: dark, route: "detail:Books"))
                    s.append(Shot(name: "pad-films\(t)", size: size, dark: dark, route: "detail:Films"))
                }
            }
        }
        s.append(Shot(name: "pad-wide-books", size: CGSize(width: 1180, height: 820), route: "detail:Books"))
        s.append(Shot(name: "pad-wide-films", size: CGSize(width: 1180, height: 820), route: "detail:Films"))
        s.append(Shot(name: "pad-ax-f-watch", size: Self.pad, text: ax, route: "detail:Films", act: opens(.films, from: "Tokyo Story"), settles: 1500))
        return s
    }

    @Test func shoot() async throws {
        let folder = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a510a-library/z")
        let only = (try? String(contentsOf: folder.appending(path: "only.txt"), encoding: .utf8))?.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        for shot in Self.shots() where shot.name.hasPrefix("pad") == isPad && (only.isEmpty || only.contains(where: { shot.name.hasPrefix($0) })) {
            do { try await take(shot, scene, folder) } catch { Issue.record("\(shot.name): \(error)") }
        }
    }

    private func take(_ shot: Shot, _ scene: UIWindowScene, _ folder: URL) async throws {
        var words = ["Tracker", "-fixture", "library", "-now", "2026-10-18T20:20"] + shot.args
        if let route = shot.route { words += ["-route", route] }
        let world = try PreviewFixture.world(try #require(try PreviewArguments(launch: words)), timeZone: TimeZone(identifier: "Europe/London")!)
        let transport = Host(world.transport, shot.host), line = Line()
        let c = AppContainer(AppContainer.Parts(
            config: world.config, transport: transport, tokens: world.tokens, web: world.authenticator, kv: world.kv, clock: world.clock,
            ids: SystemIDSource(), connectivity: line, isKnownOffline: { false },
            outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
            storeServices: world.services, images: PreviewImages.session(transport), notifications: PreviewNotifications()))
        c.theme.sample = .light
        if shot.offline {
            await c.start()
            for _ in 0..<800 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            line.isOnline = false
            c.sync.set(online: false)
        }
        if let route = world.route { c.router.open(address: route) }
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = shot.dark ? .dark : .light
        window.traitOverrides.horizontalSizeClass = shot.size.width > 700 ? .regular : .compact
        window.traitOverrides.verticalSizeClass = .regular
        let root: AnyView
        if let make = shot.make {
            await c.start()
            for _ in 0..<800 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            c.sync.set(online: true)
            root = AnyView(try await make(c).appEnvironment(c))
        } else {
            root = AnyView(AppRootView(container: c))
        }
        let host = UIHostingController(rootView: root.dynamicTypeSize(shot.text))
        window.rootViewController = host
        window.frame = CGRect(origin: .zero, size: shot.size)
        window.isHidden = false
        if shot.route != nil { for _ in 0..<800 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) } }
        if let act = shot.act {
            try await Task.sleep(for: .milliseconds(700))
            try await act(c)
        }
        try await Task.sleep(for: .milliseconds(shot.settles))
        let format = UIGraphicsImageRendererFormat()
        format.scale = shot.size.height > 2000 ? 1 : 1.5
        format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(size: shot.size, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try #require(image.pngData()).write(to: folder.appending(path: "\(shot.name).png"))
        window.isHidden = true
        window.rootViewController = nil
    }
}
