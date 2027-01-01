// The app's parts together, over a sample account
// (docs/ios/port/00-conventions.md §3.15, C-41, C-127, C-129;
// 02-store.md §3.9, §3.10; 11-screens-home-checkin.md §1.2, §2.1, §7.4): the
// launch arguments, the gate they lead to, what an address does, and an
// account change.

import Foundation
import SwiftUI
import Synchronization
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct AppContainerTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt

    /// The app as the launch arguments start it.
    private func launch(_ words: String) throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        return .preview(try PreviewFixture.world(arguments, timeZone: Self.london))
    }

    private func phase(_ container: AppContainer) -> GatePhase {
        let auth = container.auth
        return .of(auth: GatePhase.Auth(isReady: auth.isReady, isAuthenticated: auth.isAuthenticated, offline: auth.offline,
                                        termsAccepted: auth.termsAccepted),
                   store: container.store.onboardingFacts, sync: GatePhase.Sync(online: container.sync.online),
                   onboardingOpen: container.onboarding.open)
    }

    /// Waits for `isDone`, at most ten seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    // MARK: The launch arguments (A4.3)

    /// Without `-fixture` it is an ordinary launch.
    @Test func anOrdinaryLaunchHasNoFixture() throws {
        #expect(try PreviewArguments(launch: ["Tracker", "-route", "/trackers"]) == nil)
        #expect(throws: PreviewArgumentError.self) { try PreviewArguments(launch: ["Tracker", "-fixture"]) }
    }

    @Test func aFixtureStartsOnItsRoute() async throws {
        let container = try launch("-fixture default -route detail:Run -now 2026-10-18T14:00")
        await container.start()
        try await wait { phase(container) == .ready }
        container.router.gate(phase(container))
        let run = try #require(container.store.trackers.first { $0.tracker.name == "Run" })
        #expect(container.router.trackersPath == [.tracker(uri: run.uri, suffix: nil)])
        #expect(container.auth.session?.did == container.store.did)
        // The moment asked for, and it stays.
        #expect(container.clock.cal.dayKey(container.clock.now()) == "2026-10-18")
        #expect(container.clock.cal.parts(of: container.clock.now()).hour == 14)
        try await wait { container.store.loadedAt != nil }
    }

    /// Ended while it was away, the app opens at the pages it was at, once: one
    /// that ends while it is in use opens at Home.
    @Test func theNextLaunchIsWhereItWas() async throws {
        let kept = MemoryKeyValueStore()
        func launched(_ words: String) async throws -> AppContainer {
            let container = try launch(words)
            container.placesKept = kept
            container.cameIntoView()
            await container.start()
            try await wait { phase(container) == .ready }
            container.router.gate(phase(container))
            return container
        }
        try await launched("-fixture default -route /settings/invites").enteredBackground()
        let next = try await launched("-fixture default")
        #expect(next.router.currentPath == Paths.invitesPath && next.router.youPath == [.settings, .invites])
        #expect(try await launched("-fixture default").router.currentPath == Paths.homePath)
        // Back in view, what was kept is forgotten.
        next.enteredBackground()
        next.cameIntoView()
        #expect(try await launched("-fixture default").router.currentPath == Paths.homePath)
    }

    /// `-terms due`: asked before anything else, and the app once it is agreed
    /// to, with the newsletter as it was ticked.
    @Test func theTermsAreAskedFirst() async throws {
        let container = try launch("-fixture default -terms due -email kept")
        await container.start()
        #expect(phase(container) == .terms && container.auth.contact.isHeld)
        #expect(await container.auth.acceptTerms(news: true) == nil)
        try await wait { phase(container) == .ready }
    }

    /// `-booting`: the session check never answers, in the shape of the page.
    @Test func bootingNeverAnswers() async throws {
        let container = try launch("-fixture default -booting -route /friends")
        let start = Task { await container.start() }
        try await Task.sleep(for: .milliseconds(200))
        #expect(!container.auth.isReady && phase(container) == .booting)
        #expect(container.router.gatePath == "/friends")
        start.cancel()
    }

    /// `-first-load hold`: signed in, and the account never comes.
    @Test func aFirstLoadThatHolds() async throws {
        let container = try launch("-fixture default -first-load hold")
        await container.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(container.auth.isAuthenticated && container.store.loadedAt == nil)
        #expect(phase(container) == .booting)
    }

    /// `-first-load fail`: it fails once, and the app opens to say so.
    @Test func aFirstLoadThatFails() async throws {
        let container = try launch("-fixture default -first-load fail")
        await container.start()
        try await wait { container.store.status == .error }
        #expect(phase(container) == .ready)
        await container.store.refresh()
        #expect(container.store.status == .ready && !container.store.trackers.isEmpty)
    }

    /// `-offline`: the network goes once the account is in.
    @Test func offline() async throws {
        let container = try launch("-fixture default -offline")
        await container.start()
        try await wait { !container.sync.online }
        #expect(container.store.loadedAt != nil && phase(container) == .ready)
        #expect(SyncWords.text(online: container.sync.online, pending: 0, syncing: false, unreachable: container.auth.offline) == "Offline")
    }

    @Test func signedOut() async throws {
        let container = try launch("-fixture signed-out -route /settings")
        await container.start()
        #expect(phase(container) == .signedOut)
        container.router.gate(.signedOut)
        #expect(container.router.visitor == [.signIn(from: "/settings")])
        #expect(container.store.did == nil)
    }

    @Test func firstRunOpensForAnEmptyAccount() async throws {
        let container = try launch("-fixture first-run")
        await container.start()
        try await wait { phase(container) == .onboarding }
    }

    // MARK: Launch

    /// Asked twice, the session is checked once and the stores bound once.
    @Test func startIsOnce() async throws {
        let container = try launch("-fixture default")
        async let first: Void = container.start()
        async let second: Void = container.start()
        _ = await (first, second)
        #expect(container.store.did == container.auth.session?.did)
        #expect(container.store.did != nil)
    }

    // MARK: Spaces

    /// The app asks the account's host whether spaces work, and the store
    /// keeps private values where the answer says. Signing out lets go of them.
    @Test func theSpacesAreAskedFor() async throws {
        let container = try launch("-fixture default -spaces -cold")
        await container.start()
        try await wait { container.spaces.status == .ready }
        let personal = try #require(container.spaces.personal)
        #expect(container.store.privatePartSpace == personal && container.spaces.groups.contains { $0.mine })
        try await wait { container.store.partsAt != nil }
        await container.signOut.sessionEnded()
        #expect(container.spaces.status == .idle && container.spaces.personal == nil)
    }

    /// The groups wait for the spaces, what invites the account is among its
    /// notifications, and signing out lets go of them.
    @Test func theGroupsAreAskedFor() async throws {
        let container = try launch("-fixture default -groups -cold")
        await container.start()
        try await wait { container.groups.status == .ready && !container.groups.invites.isEmpty }
        #expect(container.social.groups === container.groups && container.groups.signIn != nil)
        #expect(container.notifications.items.contains { $0["type"] == "group_invite" })
        await container.signOut.sessionEnded()
        #expect(container.groups.status == .idle && container.groups.mine.isEmpty)
        #expect(!container.notifications.items.contains { $0["type"] == "group_invite" })
    }

    /// A backend that never asks for them: said, and nothing else changes.
    @Test func spacesThatDontWorkHere() async throws {
        let container = try launch("-fixture default -spaces off")
        await container.start()
        try await wait { container.spaces.reason == .backend }
        #expect(container.spaces.status == .unsupported && container.store.privatePartSpace == nil)
    }

    // MARK: Addresses (C-96)

    @Test func anAddressIsReadForWhatItIs() throws {
        let rows: [(String, String)] = [
            ("https://app.example.com/friends", "/friends"),
            ("https://app.example.com", "/"),
            ("https://app.example.com/trackers?group=folder", "/trackers?group=folder"),
            ("https://app.example.com/profile/mira.test?ref=mira.test", "/profile/mira.test?ref=mira.test"),
            // A sign-in's own parameters are never read from a link.
            ("https://app.example.com/friends?session=abc&did=did:plc:x&signin=n", "/friends"),
        ]
        for (url, address) in rows {
            let container = try launch("-fixture default")
            container.open(try #require(URL(string: url)))
            #expect(container.router.address == address, "\(url)")
        }
    }

    /// The invite in a link is kept until someone is signed in to be asked.
    @Test func anInviteIsKept() throws {
        let container = try launch("-fixture signed-out")
        container.open(try #require(URL(string: "https://app.example.com/?ref=mira.test")))
        #expect(container.services.referrals.pendingRef() == "mira.test")
    }

    // MARK: Another account (C-129)

    /// Records what it hears, in one list for every place.
    private final class Listener: AccountChangeHandler {
        let name: String
        let heard: (String) -> Void

        init(_ name: String, _ heard: @escaping (String) -> Void) {
            self.name = name
            self.heard = heard
        }

        func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
            await Task.yield()
            heard("\(name) \(why) \(did)")
        }

        func arrived(_ did: String) async { heard("\(name) arrived \(did)") }
    }

    /// Every part hears in one order, each after the one before is done, and
    /// the stores are the next account's by the time one arrives.
    @Test func everyPartHearsInOrder() async throws {
        let container = try launch("-fixture default")
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let left = try #require(container.store.did)
        var heard: [String] = [], bound: [String?] = []
        for place in AccountChangeHub.Place.allCases.reversed() {
            container.hub[place] = Listener("\(place)") { [weak container] in
                heard.append($0)
                bound.append(container?.store.did)
            }
        }
        let places = AccountChangeHub.Place.allCases.map { "\($0)" }
        #expect(places == ["intentInbox", "shell", "glance", "reminders", "health", "intelligence", "support", "social"])

        await container.signOut.switchStores(to: "did:plc:next")
        #expect(heard == places.map { "\($0) switched \(left)" } + places.map { "\($0) arrived did:plc:next" })
        #expect(bound == Array(repeating: left, count: 8) + Array(repeating: "did:plc:next", count: 8))

        // An account taken off this device while another is in it.
        heard = []
        await container.signOut.forgetAccountOnDevice(left)
        #expect(heard == places.map { "\($0) forgotten \(left)" })
        #expect(container.store.did == "did:plc:next")

        // Signed out: nothing arrives.
        heard = []
        await container.signOut.resetAfterSignOut(carryOn: false)
        #expect(heard == places.map { "\($0) signedOut did:plc:next" })
        #expect(container.store.did == nil)
    }

    /// The shell starts over with the account, and keeps its place when an
    /// account you aren't in is taken off the device.
    @Test func theShellStartsOver() async throws {
        let container = try launch("-fixture default")
        await container.start()
        container.router.gate(.ready)
        container.router.openSettings()
        await container.signOut.forgetAccountOnDevice("did:plc:other")
        #expect(container.router.youPath == [.settings])
        await container.signOut.switchStores(to: "did:plc:next")
        #expect(container.router.youPath.isEmpty && container.router.selectedTab == .home)
    }

    /// The next account's snapshot can be up before a frame is drawn without
    /// one. The shell is made again all the same: what its screens kept was the
    /// last account's.
    @Test func theShellIsMadeAgainForAnotherAccount() async throws {
        let container = try launch("-fixture default")
        await container.start()
        try await wait { phase(container) == .ready }
        let first = try #require(container.store.did)
        container.store.persistNow()

        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.isHidden = false
        defer { window.isHidden = true }
        /// A place's stack, on a phone or an iPad.
        func stack(in controller: UIViewController?) -> UINavigationController? {
            guard let controller else { return nil }
            return controller as? UINavigationController ?? controller.children.lazy.compactMap { stack(in: $0) }.first
        }
        try await wait { stack(in: window.rootViewController) != nil }
        let before = try #require(stack(in: window.rootViewController))

        // Out and straight back in: the first account's snapshot is the next's.
        await container.signOut.switchStores(to: "did:plc:next")
        await container.signOut.switchStores(to: first)
        #expect(phase(container) == .ready)
        try await wait { stack(in: window.rootViewController).map { $0 !== before } ?? false }
    }

    /// The page's end keeps clear of a toast that stays, for as long as it
    /// does: one that goes by itself asks for nothing.
    @Test func thePageKeepsRoomForAToastThatStays() async throws {
        let container = try launch("-fixture default"), edges = PageEdges()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Color.clear.toastWindow(container, edges: edges))
        window.isHidden = false
        defer { window.isHidden = true }

        container.toasts.push("Logged", .success, ttl: .seconds(30))
        try await Task.sleep(for: .milliseconds(300))
        #expect(edges.room == 0)
        let stays = container.toasts.push("Didn’t load", .error, ttl: nil, dismissible: false)
        try await wait { edges.room > 0 }
        container.toasts.dismiss(stays)
        try await wait { edges.room == 0 }
    }

    @Observable final class Turn { var isSecond = false }

    /// The view that finds the scene, made again where it stood, as SwiftUI
    /// does while the app opens.
    private struct MadeAgain: View {
        let turn: Turn, container: AppContainer, edges: PageEdges, keeper: ToastWindowOver.Keeper

        var body: some View { Color.clear.background { if turn.isSecond { finder } else { finder } } }
        private var finder: some View { ToastWindowOver.Finder(keeper: keeper, container: container, edges: edges, colorScheme: nil) }
    }

    /// One window for the toasts all the while, and none once the app has gone.
    @Test func theToastsKeepTheirWindow() async throws {
        let container = try launch("-fixture default"), turn = Turn()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let others = Set(scene.windows.map(ObjectIdentifier.init))
        func over() -> [UIWindow] { scene.windows.filter { !others.contains(ObjectIdentifier($0)) && $0 !== window && !$0.isHidden } }
        var keeper: ToastWindowOver.Keeper? = .init()
        window.rootViewController = UIHostingController(rootView: MadeAgain(turn: turn, container: container, edges: PageEdges(), keeper: try #require(keeper)))
        window.isHidden = false
        defer { window.isHidden = true }
        try await wait { over().count == 1 }
        weak let first = over().first
        turn.isSecond = true
        try await Task.sleep(for: .milliseconds(300))
        #expect(first != nil && over().count == 1 && over().first === first)

        keeper = nil
        window.rootViewController = nil
        try await wait { over().isEmpty }
    }

    // MARK: The phone's region and zone

    /// What a view has of the clock: its own words' locale and zone, those of
    /// the system's words, and the zone a day is picked in.
    private struct Handed: View {
        let container: AppContainer
        let tell: ([String]) -> Void

        var body: some View { Reader(tell: tell).appEnvironment(container) }

        private struct Reader: View {
            let tell: ([String]) -> Void
            @Environment(\.storeClock) private var clock
            @Environment(\.locale) private var locale
            @Environment(\.timeZone) private var timeZone

            var body: some View {
                VStack {
                    Words(tell: tell)
                    DatePicker(selection: .constant(clock.now()), displayedComponents: .date) { Text(verbatim: "Day") }
                }
                .onChange(of: [locale.identifier, timeZone.identifier], initial: true) { tell(["handed"] + $1) }
            }
        }

        /// One that reads the clock alone, as most do.
        private struct Words: View {
            let tell: ([String]) -> Void
            @Environment(\.storeClock) private var clock

            var body: some View {
                Text(verbatim: DateWords(locale: clock.locale, cal: clock.cal).string(clock.now(), .weekdayDayMonth))
                    .onChange(of: [clock.locale.identifier, clock.cal.timeZone.identifier], initial: true) { tell(["words"] + $1) }
            }
        }
    }

    /// Both can change while the app is open. What the views are handed is the
    /// store's clock's at once, so a picker's today is the app's today.
    @Test func theViewsAreWhereThePhoneIs() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-now", "2026-10-18T23:30"]))
        let world = try PreviewFixture.world(arguments, timeZone: Self.london), clock = Abroad(world.clock)
        let container = AppContainer.preview(world, clock: clock)
        await container.start()
        try await wait { container.store.loadedAt != nil }

        var told: [[String]] = []
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Handed(container: container) { told.append($0) })
        window.isHidden = false
        defer { window.isHidden = true }
        func picker(in view: UIView) -> UIDatePicker? { view as? UIDatePicker ?? view.subviews.lazy.compactMap { picker(in: $0) }.first }
        let at = clock.locale.identifier
        try await wait { told.count == 2 && picker(in: window) != nil }
        #expect(Set(told) == [["handed", at, "Europe/London"], ["words", at, "Europe/London"]])
        #expect(picker(in: window)?.timeZone?.identifier == "Europe/London")

        try clock.go(to: "Asia/Tokyo", locale: "de_DE")
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
        try await wait { told.count == 4 && picker(in: window)?.timeZone?.identifier == "Asia/Tokyo" }
        #expect(Set(told.suffix(2)) == [["handed", "de_DE", "Asia/Tokyo"], ["words", "de_DE", "Asia/Tokyo"]])
        #expect(picker(in: window)?.calendar.isDate(clock.now(), inSameDayAs: clock.cal.startOfDay(clock.now())) == true)
    }

    /// What was read of other people for the account left goes with it, and
    /// stays when an account you aren't in is taken off the device.
    @Test func otherPeoplesThingsStartOver() async throws {
        let container = try launch("-fixture default -social")
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let social = container.social
        #expect(social.appView.configured && social.me()?.handle == container.auth.session?.handle)
        social.appView.markLive()
        let before = social.caches.generation
        await container.signOut.forgetAccountOnDevice("did:plc:other")
        #expect(social.caches.generation == before && social.appView.live)
        await container.signOut.switchStores(to: "did:plc:next")
        #expect(social.caches.generation == before + 1 && !social.appView.live && social.appView.configured)
        await container.signOut.resetAfterSignOut(carryOn: false)
        #expect(social.caches.generation == before + 2)
    }

    /// A host that ends the session under the account: the stores let go, and
    /// what the device has of it stays.
    @Test func aSessionThatEnds() async throws {
        let container = try launch("-fixture default")
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let did = try #require(container.store.did)
        container.store.persistNow()
        await container.signOut.sessionEnded()
        #expect(container.store.did == nil && container.store.trackers.isEmpty)
        container.store.initialize(did: did, handle: nil)
        #expect(!container.store.trackers.isEmpty)
    }

    /// The backend over the sample account, able to end its session.
    private final class Backend: HTTPTransport {
        private let host: any HTTPTransport
        private let over = Mutex(false)

        init(_ host: any HTTPTransport) { self.host = host }

        func end(_ ended: Bool = true) { over.withLock { $0 = ended } }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            guard over.withLock({ $0 }), ["/oauth/session", "/oauth/proxy"].contains(request.url.path()) else {
                return try await host.send(request)
            }
            return HTTPResponse(status: 401, headers: ["content-type": "application/json"],
                                body: Data(#"{"authenticated":false,"code":"FRONTEND_SESSION_INVALID"}"#.utf8))
        }
    }

    /// A trip through the host that comes back as the account it began with,
    /// or refused.
    private final class Trips: WebAuthenticator {
        private let sheet: any WebAuthenticator
        private let refusing = Mutex(false)

        init(_ sheet: any WebAuthenticator) { self.sheet = sheet }

        func refuse(_ refused: Bool = true) { refusing.withLock { $0 = refused } }

        func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
            let back = try await sheet.authenticate(url: url, callback: callback)
            guard refusing.withLock({ $0 }) else { return back }
            var parts = URLComponents(url: back, resolvingAgainstBaseURL: false)
            parts?.queryItems = [URLQueryItem(name: "error", value: "Denied")]
            return parts?.url ?? back
        }
    }

    /// The app over the sample account's own host, with its session in hand.
    private func app() throws -> (AppContainer, Backend, Trips) {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let world = try PreviewFixture.world(arguments, timeZone: Self.london)
        let backend = Backend(world.transport), trips = Trips(world.authenticator)
        let container = AppContainer(AppContainer.Parts(
            config: world.config, transport: backend, tokens: world.tokens, web: trips, kv: world.kv, clock: world.clock,
            ids: SystemIDSource(), connectivity: world.connectivity, isKnownOffline: { false },
            outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
            images: PreviewImages.session(world.transport), notifications: PreviewNotifications()))
        return (container, backend, trips)
    }

    /// The host signs the account out under the app: what is changed after
    /// that waits, and goes out once the account signs in again.
    @Test func whatWaitedForASignIn() async throws {
        let (container, backend, _) = try app()
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let did = try #require(container.store.did), before = container.store.trackers.count
        backend.end()
        await container.store.savePreferences(RecordPatch(["haptics": false]))
        try await wait { container.auth.needsSignIn }
        #expect(container.sync.pending == 1 && container.store.did == did && container.auth.signInReason == .expired)

        backend.end(false)
        await container.auth.login(container.auth.session?.handle ?? did)
        try await wait { container.sync.pending == 0 }
        #expect(!container.auth.needsSignIn && container.store.did == did && container.store.trackers.count == before)
        #expect(container.store.preferences?.value["haptics"] == false)
    }

    /// The same account signs in again while the parts are still being told
    /// that its session ended: the stores let go, and are bound to it again.
    @Test func signedInAgainAsItsSessionEnds() async throws {
        let (container, backend, trips) = try app()
        await container.start()
        try await wait { container.store.loadedAt != nil }
        let did = try #require(container.store.did)
        let (opened, open) = AsyncStream.makeStream(of: Void.self)
        var heard: [String] = []
        container.hub[.glance] = Waiting { heard.append($0); for await _ in opened { break } }

        backend.end()
        trips.refuse()
        await container.auth.login("sam.test")
        try await wait { heard == ["switched \(did)"] }
        #expect(!container.auth.isAuthenticated && container.store.did == did)
        backend.end(false)
        trips.refuse(false)
        await container.auth.login("sam.test")
        #expect(container.auth.isAuthenticated)
        container.toasts.push("Still the last session’s")
        open.finish()
        try await wait { container.toasts.toasts.isEmpty && container.store.did == did && container.store.loadedAt != nil }
        #expect(container.device.did == did && container.spaces.status != .idle && !container.store.trackers.isEmpty)
    }

    /// Holds the account change up while it hears of it.
    private final class Waiting: AccountChangeHandler {
        let hear: @MainActor (String) async -> Void
        init(_ hear: @escaping @MainActor (String) async -> Void) { self.hear = hear }
        func leaving(_ did: String, _ why: StoreSignOut.Leaving) async { await hear("\(why) \(did)") }
        func arrived(_ did: String) async {}
    }

    /// The books and films read are the account's you're in (02 §3.10).
    @Test func theLibrariesGoWithTheAccount() async throws {
        let container = try launch("-fixture default")
        await container.start()
        try await wait { container.store.loadedAt != nil }
        for leave in [{ await container.signOut.switchStores(to: "did:plc:next") },
                      { await container.signOut.resetAfterSignOut(carryOn: false) }] {
            await container.libraries.load(.books)
            #expect(!container.libraries.entries.isEmpty)
            await container.signOut.forgetAccountOnDevice("did:plc:other")
            #expect(!container.libraries.entries.isEmpty)
            await leave()
            #expect(container.libraries.entries.isEmpty)
        }
    }
}
