// Moving between the accounts on this device (docs/ios/port/
// 11-screens-home-checkin.md §2.1, §11.3; 13-screens-social-you.md §12.10;
// 12-screens-trackers.md §1.6, §10.11; C-127, C-129, C-197, I-79): what the
// Accounts sheet's presses lead to, what goes with the account left, and what
// asks before it does.

import Foundation
import SwiftUI
import Synchronization
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor struct AccountSwitchTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt
    private static let mira = "did:plc:preview7friend7mira"

    /// The sample account's own host, able to refuse a write, to end another
    /// account's session, and to have its sign-in page closed.
    private final class Network: HTTPTransport, WebAuthenticator {
        private struct Faults {
            var refusesWrites = false
            var ended: String?
            var closesPage = false
            var pages = 0
            var held: String?
            var isHolding = false
            var written: [String] = []
        }

        private let world: PreviewWorld
        private let faults = Mutex(Faults())

        init(_ world: PreviewWorld) { self.world = world }

        /// Trips to a sign-in page.
        var pages: Int { faults.withLock(\.pages) }
        func refuseWrites(_ refuses: Bool = true) { faults.withLock { $0.refusesWrites = refuses } }
        func endSession(_ token: String) { faults.withLock { $0.ended = token } }
        func closePage(_ closes: Bool = true) { faults.withLock { $0.closesPage = closes } }
        /// Keeps whatever asks this host, or for this method, waiting; nil lets
        /// it through.
        func hold(_ hostOrMethod: String?) { faults.withLock { $0.held = hostOrMethod } }
        var isHolding: Bool { faults.withLock(\.isHolding) }
        /// Every collection written straight to a repo, in order.
        var written: [String] { faults.withLock(\.written) }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let now = faults.withLock { $0 }
            let token = request.headers.first { $0.key.lowercased() == "authorization" }?.value ?? ""
            if let ended = now.ended, token.hasSuffix(ended) {
                return HTTPResponse(status: 401, headers: ["content-type": "application/json"],
                                    body: Data(#"{"authenticated":false,"code":"FRONTEND_SESSION_INVALID"}"#.utf8))
            }
            let method = request.headers.first { $0.key.lowercased() == "x-xrpc-method" }?.value ?? ""
            if let held = now.held, held == request.url.host() || method.hasSuffix(held) {
                faults.withLock { $0.isHolding = true }
                while faults.withLock({ $0.held }) != nil { try await Task.sleep(for: .milliseconds(5)) }
            }
            if ["createRecord", "putRecord", "deleteRecord"].contains(where: method.hasSuffix),
               let body = request.body.flatMap({ try? JSONDecoder().decode(JSONValue.self, from: $0) })?.objectValue {
                faults.withLock { $0.written.append(body["collection"]?.stringValue ?? "") }
            }
            if now.refusesWrites, method.hasSuffix("putRecord") {
                return HTTPResponse(status: 503, headers: ["content-type": "application/json"], body: Data(#"{"error":"UpstreamFailure"}"#.utf8))
            }
            return try await world.transport.send(request)
        }

        func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
            faults.withLock { $0.pages += 1 }
            if faults.withLock(\.closesPage) { throw WebAuthError.cancelled }
            return try await world.authenticator.authenticate(url: url, callback: callback)
        }
    }

    @MainActor private struct App {
        let container: AppContainer
        let network: Network
        let system: PreviewNotifications
        let lockScreen: LockScreen
        let alex: String

        var router: AppRouter { container.router }

        /// The sheet, opened from Settings' row, and its presses.
        func sheet(_ intent: AccountsIntent? = nil) -> AccountsViewModel {
            let c = container, id = router.overlays.openAccounts(intent: intent)
            return OverlayHold?.some(OverlayHold(id: id, center: router.overlays)).keep {
                AccountsViewModel(intent: intent, id: id, auth: c.auth, router: c.router, sync: c.sync, people: c.services.people, clock: c.clock)
            }
        }

        var other: AccountEntry? { container.auth.accounts.first { !$0.active && $0.signedIn }?.entry }
        var signedOut: AccountEntry? { container.auth.accounts.first { !$0.signedIn }?.entry }
    }

    /// - Parameter held: a method kept waiting from the start, over what the
    ///   last launch saved, with nothing read of the check-ins.
    private func launch(_ words: String = "-fixture default -accounts", holding held: String? = nil) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: Self.london)
        let network = Network(world), system = PreviewNotifications(arguments.push), lockScreen = LockScreen()
        if let held {
            let file = world.files.snapshot(did: try #require(world.did))
            var saved = try #require(try TrackerJSON.decode(Data(contentsOf: file)).objectValue)
            saved["known"] = []
            try JSONEncoder().encode(JSONValue.object(saved)).write(to: file)
            network.hold(held)
        }
        let container = AppContainer(AppContainer.Parts(
            config: world.config, transport: network, tokens: world.tokens, web: network, kv: world.kv, clock: world.clock,
            ids: SystemIDSource(), connectivity: world.connectivity, isKnownOffline: { false },
            outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
            images: PreviewImages.session(world.transport), health: PreviewHealth.engine(world), notifications: system, files: world.files,
            glance: lockScreen.system))
        await container.start()
        try await wait { held == nil ? container.store.loadedAt != nil : container.store.trackersReady }
        container.router.gate(.ready)
        return App(container: container, network: network, system: system, lockScreen: lockScreen, alex: try #require(container.store.did))
    }

    /// Waits for `isDone`, at most twenty seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<2000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    /// The Lock Screen: one running clock, and the account it is.
    private final class LockScreen {
        private(set) var did: String?
        private(set) var ended: [String] = []

        var system: GlanceSystem {
            var system = GlanceSystem()
            system.showClock = { [self] clock, did in self.did = clock == nil ? nil : did }
            system.endClock = { [self] did in
                ended.append(did)
                if self.did == did { self.did = nil }
            }
            return system
        }
    }

    // MARK: What goes with the account

    /// A held post, an open check-in, a running clock on the Lock Screen and
    /// the week's reminders: none survives into the next account.
    @Test func nothingOfTheLastAccountSurvives() async throws {
        let app = try await launch(), c = app.container, router = app.router
        try await wait { c.reminders.isLive && !c.reminders.waiting.isEmpty }
        let reading = try #require(c.store.trackers.first { $0.uri.contains("/to.atpota.tracker.time/") })
        c.store.startClock(reading)
        #expect(c.store.runningTimer?.trackerUri == reading.uri)
        await c.glance?.clockChanged()
        #expect(app.lockScreen.did == app.alex)

        router.openTracker(reading.uri)
        router.trackersView.openBoard(key: "3kweek", grouping: .folder)
        router.trackersView.query = "run"
        c.toasts.push("Still Alex’s")
        router.openCheckin("evening")
        router.overlays.openCompose(SharePayload(kind: .log, message: "Ran 5 km", link: "", ogImageUrl: ""))
        #expect(router.flow != nil && router.overlays.held.count == 1)

        app.sheet().leave(by: .switching(try #require(app.other)))
        try await wait { c.store.did == Self.mira && c.auth.session?.did == Self.mira }
        #expect(router.overlays.open.isEmpty && router.overlays.held.isEmpty)
        #expect(router.flow == nil && router.selectedTab == .home && router.path(of: .trackers).isEmpty)
        // Trackers comes back as the list by check-in, with no board or search.
        #expect(router.trackersView == TrackersViewState())
        #expect(app.lockScreen.ended == [app.alex] && app.lockScreen.did == nil)
        #expect(c.toasts.toasts.isEmpty && c.device.did == Self.mira)
        #expect(c.store.runningTimer?.trackerUri != reading.uri)
        #expect(c.store.trackers.allSatisfy { !$0.uri.contains(app.alex) })
        try await wait { c.store.loadedAt != nil }
        await c.glance?.clockChanged()
        #expect(app.lockScreen.did == nil)
        await c.reminderSync.sync()
        #expect(c.reminders.waiting.isEmpty)
        #expect(await app.system.waiting().isEmpty)
        // Nothing of the one left comes up later.
        router.overlays.settle()
        #expect(router.overlays.presented == nil)
        #expect(c.auth.accounts.first?.entry.did == Self.mira && c.auth.accounts.first?.active == true)
    }

    /// Sign out with another account signed in here carries on as it.
    @Test func signingOutCarriesOn() async throws {
        let app = try await launch(), c = app.container
        try await wait { c.reminders.isLive && !c.reminders.waiting.isEmpty }
        app.router.openSettings()
        let next = try #require(app.other)
        #expect(YouSettings.signOutMessage(0, false, hasHealth: false, next: next) == "You’ll carry on as @\(next.handle ?? "").")
        let result = await c.auth.logout()
        #expect(result.ok)
        #expect(c.auth.isAuthenticated && c.auth.session?.did == Self.mira && c.store.did == Self.mira)
        #expect(app.router.selectedTab == .home && app.router.youPath.isEmpty)
        #expect(await app.system.waiting().allSatisfy { !$0.identifier.contains("evening") })
        #expect(c.auth.accounts.first { $0.entry.did == app.alex }?.signedIn == false)
        // The last one signs out to the landing.
        #expect(await c.auth.logout().ok)
        #expect(!c.auth.isAuthenticated && c.store.did == nil)
    }

    /// Apple asks once for the phone, not for each account; what a tracker
    /// reads is its account's. A switch keeps both, and an account signed out
    /// takes its own and leaves the other's watched (README N6.3b).
    @Test func eachAccountKeepsItsAppleHealth() async throws {
        let app = try await launch("-fixture default -accounts -health samples"), c = app.container
        let health = try #require(c.health), device = c.store.healthDevice
        health.observers.start()

        /// Fills in Run from Apple Health, and whether that was asked about.
        func link() async throws -> (uri: String, wasAsked: Bool) {
            let run = try #require(c.store.trackers.first { $0.tracker.name == "Run" })
            let tools = HealthTools(store: c.store, spaces: c.spaces, toasts: c.toasts, clock: c.clock, engine: health)
            let sheet = try #require(HealthLinkModel(.use, for: run, tools: tools))
            await sheet.askFirst()
            let wasAsked = sheet.flow.step == .explain
            if wasAsked { sheet.send(.continueToSystem) }
            try await wait { sheet.flow.step == .outcome }
            sheet.send(.done)
            try await wait { device.entry(run.uri)?.syncHere == true && c.sync.pending == 0 }
            return (run.uri, wasAsked)
        }

        let alexs = try await link()
        #expect(alexs.wasAsked && alexs.uri.contains(app.alex))
        try await wait { !health.observers.types.isEmpty }
        app.sheet().leave(by: .switching(try #require(app.other)))
        try await wait { c.store.did == Self.mira && c.store.loadedAt != nil && c.store.trackersReady }
        #expect(device.entry(alexs.uri)?.syncHere == true && !health.observers.types.isEmpty)
        let miras = try await link()
        #expect(!miras.wasAsked && miras.uri.contains(Self.mira))
        #expect(device.entry(alexs.uri)?.syncHere == true)

        #expect(await c.auth.logout().ok)
        #expect(c.store.did == app.alex && device.entry(miras.uri) == nil && device.entry(alexs.uri)?.syncHere == true)
        // It watches from the file, and has had time to follow it.
        try await Task.sleep(for: .milliseconds(200))
        #expect(!health.observers.types.isEmpty)
    }

    /// An Apple Account has one subscription, whichever of the accounts here
    /// it was bought for (24 §6.7, C-229): only that one wears the badge.
    @Test func supportIsOneAccounts() async throws {
        let app = try await launch("-fixture default -accounts -stripe configured"), c = app.container, support = c.support
        let bought = AppStoreSubscription(
            plan: .monthly, originalTransactionID: "1", renewal: .subscribed, willAutoRenew: true, expiresAt: c.clock.now(),
            appAccountToken: SupportInputs.sampleToken, environment: "Production", signedTransaction: "a.b.c")
        support.storeChanged(.subscription(bought))
        try await wait { support.isSupporter }
        support.activityChanged(.pending)
        app.sheet().leave(by: .switching(try #require(app.other)))
        // The session is the last to change, and what signs out below.
        try await wait {
            support.did == Self.mira && support.token == .ready(SupportInputs.anothersToken) && c.auth.session?.did == Self.mira
        }
        #expect(!support.isSupporter && support.activity == .idle)
        #expect(SupportSheetModel.resolve(support.inputs(online: true, signedIn: true, backendConfigured: true)) { _ in "" }.state == .linkedElsewhere)
        // Back at once, with nothing to ask for: a switch forgets no token.
        #expect(await c.auth.logout().ok)
        #expect(support.did == app.alex && support.isSupporter)
        #expect(await c.auth.logout().ok)
        #expect(support.did == nil && support.store == .unknown && !support.isSupporter)
    }

    // MARK: In the middle of something

    /// The account changes while a book's cover is on its way: the book is the
    /// first one's, so it goes to nobody, and is said to nobody.
    @Test func aBookHalfAddedStaysBehind() async throws {
        let app = try await launch("-fixture library -accounts"), c = app.container
        let model = BookSheetModel(LibrarySheetViewModel(
            .books, uri: nil, film: nil, store: c.store, libraries: c.libraries, auth: c.auth, sync: c.sync,
            transport: c.services.transport, catalog: c.services.catalog, toasts: c.toasts, ids: c.services.ids, clock: c.clock))
        await model.sheet.open()
        model.settle()
        model.sheet.searchChanged("grace adieu", online: true)
        try await wait { model.sheet.books.status == .done }
        let hit = try #require(model.sheet.books.results.first { $0.title == "The Ladies of Grace Adieu" })
        model.choose(hit)
        app.network.hold(try #require(hit.cover.flatMap { URL(string: $0)?.host() }))
        let saving = Task { await model.save() }
        try await wait { app.network.isHolding }
        app.sheet().leave(by: .switching(try #require(app.other)))
        try await wait { c.store.did == Self.mira && c.store.loadedAt != nil }
        app.network.hold(nil)
        #expect(await !saving.value)
        #expect(!app.network.written.contains(Library.bookhiveBook))
        #expect(c.toasts.toasts.isEmpty && c.libraries.entry(.books) == .empty)
    }

    /// A new tracker that two check-ins are to ask for, and a tracker's
    /// settings saved, as the check-ins are still being read: the other account
    /// has an evening check-in too, and it stays as it is.
    @Test(arguments: [false, true]) func whatTheCheckinsAreToAskStaysBehind(isSettings: Bool) async throws {
        let app = try await launch(holding: "getRecord"), c = app.container
        let tools = TrackerSettingsTools(store: c.store, spaces: c.spaces, sync: c.sync, toasts: c.toasts, router: c.router, clock: c.clock)
        let ids = c.store.checkinList.compactMap(\.id)
        #expect(ids.count > 1 && ids.contains("evening") && c.store.known.isEmpty)
        let work: Task<Void, Never>
        if isSettings {
            let run = try #require(c.store.trackers.first { $0.tracker.name == "Run" }), model = c.router.settingsDrafts.model(for: run, tools: tools)
            let picked = model.checkins(model.standing)
            for id in ids { picked.wrappedValue.set(id, !picked.wrappedValue.contains(id)) }
            work = Task { _ = await model.save(confirmed: true) }
        } else {
            c.router.openCreate(step: .kind, kind: nil, startIn: nil)
            let model = NewTrackerViewModel(step: .kind, kind: nil, startIn: nil, tools: tools)
            model.pickKind(.amount)
            model.make(.next)
            model.draft.name = "Run far"
            model.make(.open(.who))
            for id in ids { model.checkins.set(id, true) }
            work = Task { await model.create() }
        }
        try await wait { app.network.isHolding }
        try await Task.sleep(for: .milliseconds(100))
        #expect(await c.auth.switchAccount(Self.mira, leavePending: true).ok)
        app.network.hold(nil)
        try await wait { c.store.did == Self.mira && c.store.loadedAt != nil }
        await work.value
        try await Task.sleep(for: .milliseconds(300))
        #expect(c.store.checkinList.allSatisfy { ($0.trackers ?? []).allSatisfy { $0.contains(Self.mira) } })
        #expect(c.toasts.toasts.isEmpty && c.store.checkin(byId: "evening") != nil)
    }

    /// Everyone's evening check-in has the same id: deleting one account's,
    /// with the reminders still being taken down as another comes in, leaves
    /// the other's.
    @Test func aCheckinHalfDeletedIsNotTheNextAccounts() async throws {
        let app = try await launch(), c = app.container
        let system = HeldNotifications(), reminders = ReminderCenter(system: system) { _ in }
        let model = CheckinSetupViewModel(
            id: "evening", store: c.store, device: c.device, sync: c.sync, toasts: c.toasts, reminders: reminders, clock: c.clock)
        model.read()
        #expect(model.state.checkin?.id == "evening")
        let deleting = Task { await model.delete() }
        try await wait { system.isHolding.withLock { $0 } }
        app.sheet().leave(by: .switching(try #require(app.other)))
        try await wait { c.store.did == Self.mira && c.store.loadedAt != nil }
        let theirs = try #require(c.store.checkin(byId: "evening"))
        system.isHeld.withLock { $0 = false }
        await deleting.value
        #expect(c.store.checkin(byId: "evening")?.name == theirs.name)
        #expect(c.toasts.toasts.isEmpty)
    }

    /// The system's notifications, slow to say what is waiting.
    nonisolated private final class HeldNotifications: NotificationSystem {
        let isHeld = Mutex(true), isHolding = Mutex(false)
        private let system = PreviewNotifications()

        func waiting() async -> [ReminderNotice] {
            isHolding.withLock { $0 = true }
            while isHeld.withLock({ $0 }) { try? await Task.sleep(for: .milliseconds(5)) }
            return await system.waiting()
        }

        @MainActor func start(open: @escaping @MainActor (String) -> Void) { system.start(open: open) }
        func permission() async -> NotificationPermission { await system.permission() }
        func requestPermission() async -> NotificationPermission { await system.requestPermission() }
        func shown() async -> [ReminderNotice] { await system.shown() }
        func add(_ reminder: PlannedReminder) async -> Bool { await system.add(reminder) }
        func removeWaiting(_ identifiers: [String]) { system.removeWaiting(identifiers) }
        func removeShown(_ identifiers: [String]) { system.removeShown(identifiers) }
        func setBadge(_ count: Int) { system.setBadge(count) }
    }

    // MARK: Asking first

    /// A tracker's settings with unsaved changes, in another tab: they ask
    /// over their own page, with the sheet out of the way.
    @Test func unsavedSettingsAskFirst() async throws {
        let app = try await launch(), c = app.container, router = app.router
        let run = try #require(c.store.trackers.first { $0.tracker.name == "Run" }).uri
        router.openTrackerSettings(run)
        let question = LeaveQuestion<Void>()
        var isDirty = true
        let page = GuardedScreen.page(.trackerSettings(uri: run, section: nil))
        router.guards[page] = LeaveGuard(isDirty: { isDirty }, ask: { await question.ask() })
        router.select(.you)
        router.openSettings()

        // Keep editing: still this account, on the page that asked.
        let mira = try #require(app.other)
        var sheet = app.sheet()
        sheet.leave(by: .switching(mira))
        try await wait { question.isUp }
        #expect(router.overlays.presented == nil && router.overlays.open.count == 1 && router.selectedTab == .trackers)
        question.settle(false)
        try await wait { router.overlays.open.isEmpty }
        #expect(router.selectedTab == .trackers && c.store.did == app.alex)

        // Discarded: the sheet is back while the page host is asked, and stays
        // when that comes to nothing.
        router.select(.you)
        app.network.closePage()
        sheet = app.sheet()
        sheet.leave(by: .back(try #require(app.signedOut)))
        try await wait { question.isUp }
        isDirty = false
        question.settle(true)
        try await wait { sheet.flow.notice != nil }
        #expect(router.overlays.presented?.kind == .accounts && router.selectedTab == .you)
        #expect(sheet.flow.notice?.text == AuthWords.cancelled && sheet.flow.leaving == nil && c.store.did == app.alex)

        // Sign out asks the same, with no sheet to move.
        isDirty = true
        router.overlays.closeAll()
        async let leaves = router.canLeave(under: nil)
        try await wait { question.isUp }
        question.settle(true)
        #expect(await leaves && router.selectedTab == .you)
    }

    /// Changes that couldn't be sent: Stay keeps the account, and Switch
    /// leaves them here for it.
    @Test func unsentChangesAskFirst() async throws {
        let app = try await launch(), c = app.container
        try await wait { c.sync.pending == 0 }
        app.network.refuseWrites()
        await c.store.savePreferences(RecordPatch(["haptics": false]))
        let mira = try #require(app.other), sheet = app.sheet()
        sheet.leave(by: .switching(mira))
        #expect(sheet.flow.busyWords(did: mira.did) == "Switching")
        try await wait { sheet.flow.asking != nil }
        #expect(sheet.flow.asking?.pending == 1 && sheet.flow.asking?.departure == .switching(mira))
        sheet.stay()
        #expect(sheet.flow.asking == nil && c.store.did == app.alex && app.router.overlays.presented?.kind == .accounts)

        sheet.leave(by: .switching(mira))
        try await wait { sheet.flow.asking != nil }
        app.network.refuseWrites(false)
        sheet.confirm()
        try await wait { c.store.did == Self.mira }
        // Back again, they go out.
        #expect(await c.auth.switchAccount(app.alex, leavePending: true).ok)
        try await wait { c.store.loadedAt != nil && c.sync.pending == 0 }
        #expect(c.store.did == app.alex && c.store.preferences?.value["haptics"] == false)
    }

    // MARK: To a host

    /// A session that ended since: straight to that account's host, and what
    /// comes of the trip.
    @Test func aRefusedSwitchGoesToItsHost() async throws {
        let app = try await launch(), c = app.container
        app.network.endSession("preview-account-mira")
        app.network.closePage()
        let mira = try #require(app.other), sheet = app.sheet()
        sheet.leave(by: .switching(mira))
        try await wait { sheet.flow.notice != nil }
        #expect(sheet.flow.notice?.text == AuthWords.cancelled && app.network.pages == 1 && c.store.did == app.alex)
        #expect(sheet.listing.signedOut.contains { $0.did == mira.did } && sheet.listing.others.isEmpty)
    }

    /// Signing back in, and the account found by its handle: the app is it.
    @Test func aTripAddsTheAccount() async throws {
        let app = try await launch(), c = app.container
        let jonas = try #require(app.signedOut), sheet = app.sheet(.add)
        #expect(sheet.flow.step == .add)
        sheet.type("nobody.example")
        sheet.submit()
        try await wait { !sheet.flow.isFinding }
        #expect(sheet.flow.problem == SignInIdentity.notFoundWords("nobody.example") && sheet.fieldTurn == 1)
        sheet.type(jonas.handle ?? "")
        sheet.submit()
        try await wait { sheet.flow.step == .found }
        #expect(sheet.standing == .elsewhere && sheet.flow.identity?.did == jonas.did)
        sheet.goOn()
        try await wait { c.store.did == jonas.did }
        #expect(app.router.overlays.open.isEmpty && c.auth.accounts.filter(\.signedIn).count == 3)
    }

    /// The trip came back as the account you were in: Home, as it.
    @Test func aTripBackToTheSameAccount() async throws {
        let app = try await launch(), c = app.container
        app.router.openSettings()
        let sheet = app.sheet(.add)
        sheet.leave(by: .typed("https://pds.example"))
        try await wait { app.router.overlays.open.isEmpty }
        #expect(c.store.did == app.alex && app.router.selectedTab == .home && c.auth.isAuthenticated)
    }

    // MARK: Editing

    /// Signed out of from here, then forgotten: its things go, and Edit ends
    /// with nothing left to edit.
    @Test func signingOutOfAnother() async throws {
        let app = try await launch(), sheet = app.sheet(), mira = try #require(app.other)
        sheet.toggleEditing()
        sheet.signOut(of: mira)
        try await wait { sheet.listing.others.isEmpty }
        #expect(sheet.listing.signedOut.count == 2 && sheet.flow.isEditing)
        for account in sheet.listing.signedOut { sheet.forget(account) }
        try await wait { !sheet.flow.isEditing }
        #expect(!sheet.listing.canEdit && sheet.listing.current?.did == app.alex && app.container.store.did == app.alex)
    }

    // MARK: Standing aside

    @Test func aSheetThatStandsAside() {
        final class Kept {}
        let overlays = OverlayCenter()
        let id = overlays.openAccounts(), hold: OverlayHold? = OverlayHold(id: id, center: overlays), kept = hold.keep { Kept() }
        overlays.standAside("nothing")
        #expect(overlays.presented?.id == id)
        overlays.standAside(id)
        #expect(overlays.presented == nil && overlays.open.count == 1)
        // A post waits for it as it would behind any sheet.
        overlays.openCompose(SharePayload(kind: .log, message: "Ran 5 km", link: "", ogImageUrl: ""))
        #expect(overlays.presented == nil && overlays.held.count == 1)
        overlays.comeBack(id)
        #expect(overlays.presented?.id == id && hold.keep { Kept() } === kept)
        overlays.standAside(id)
        overlays.close(id)
        #expect(overlays.presented?.kind == .compose && overlays.held.isEmpty)
        overlays.comeBack(id)
        #expect(overlays.presented?.kind == .compose)
        #expect(hold.keep { Kept() } !== kept)
    }

    /// One sheet is down before the next goes up: a page's question over the
    /// sheet that stood aside for it, and that sheet over the question.
    @Test func oneSheetAtATime() async throws {
        // A window of its own: other tests put sheets up over the app's.
        let window = UIWindow(windowScene: try #require(UIWindow.inFront?.windowScene)), page = UIViewController(), sheet = UIViewController()
        window.rootViewController = page
        window.isHidden = false
        defer { window.isHidden = true }
        // Nothing is up: no wait to speak of.
        let clock = ContinuousClock()
        #expect(await clock.measure { await PresentedSheets.areDown(in: window) } < .seconds(1))
        page.present(sheet, animated: true)
        await PresentedSheets.isUp(in: window)
        #expect(page.presentedViewController === sheet && !sheet.isBeingPresented)
        sheet.dismiss(animated: true)
        #expect(page.presentedViewController === sheet && sheet.isBeingDismissed)
        await PresentedSheets.areDown(in: window)
        #expect(page.presentedViewController == nil)
    }
}
