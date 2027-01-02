// Delete account over the whole app (docs/design/account-deletion.md §4, §7,
// §8.2, §13, §16): from the page's confirmation to Done against the fixture's
// own server, what every module lets go of, what a widget and an intent hear
// meanwhile, and each state's screen at the sizes and in the themes it is read
// in. The rules under them are TrackerKit's `AccountDeletionTests`,
// `AccountDeletionRunnerTests` and `DeletionOnADeviceTests`.

import AppIntents
import Foundation
import SwiftUI
import Synchronization
import Testing
import TrackerKit
import UIKit

@testable import Tracker
@testable import TrackerIntents

@MainActor @Suite(.serialized) struct DeleteAccountTests {
    private static let mira = "did:plc:preview7friend7mira"

    @MainActor private struct App {
        let container: AppContainer
        let world: PreviewWorld
        let notices: PreviewNotifications
        let glance: Glance
        /// The account the launch opened in.
        let alex: String

        /// Every file and value this device keeps for the app, by name.
        func kept() -> [String: String] {
            var out: [String: String] = [:]
            let files = FileManager.default.enumerator(at: world.files.root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            for file in files { if let data = try? Data(contentsOf: file) { out[file.lastPathComponent] = String(decoding: data, as: UTF8.self) } }
            for key in world.kv.keys(withPrefix: "") {
                out[key] = world.kv.string(forKey: key) ?? world.kv.data(forKey: key).map { String(decoding: $0, as: UTF8.self) }
            }
            return out
        }

        /// What is kept under an account's name.
        func named(_ did: String) -> [String] {
            let file = did.replacing(":", with: "%3A")
            return kept().keys.filter { $0.contains(did) || $0.contains(file) }.sorted()
        }

        /// The rest of what names it. `other`'s own copies may: they know each other.
        func naming(_ did: String, but other: String) -> [String] {
            let theirs = Set(named(other))
            return kept().filter { !theirs.contains($0.key) && $0.value.contains(did) }.keys.sorted()
        }

        /// The page behind Settings, and someone who takes `reading` over what
        /// it asks.
        func page(reading: Duration = .seconds(1)) -> DeleteAccountViewModel {
            let c = container
            var now = ContinuousClock.now
            return DeleteAccountViewModel(.init(store: c.store, spaces: c.spaces, groups: c.groups, support: c.support, auth: c.auth,
                                                sync: c.sync, deletion: c.deletion, health: nil, clock: c.clock)) {
                now += reading
                return now
            }
        }
    }

    /// The Lock Screen, the widgets and Spotlight.
    @MainActor private final class Glance {
        private(set) var ended: [String] = []
        private(set) var clock: String?
        /// The trackers taken out of the phone's search since this was emptied.
        var unindexed: Set<String> = []

        var system: GlanceSystem {
            var system = GlanceSystem()
            system.showClock = { [self] clock, did in self.clock = clock == nil ? nil : did }
            system.unindex = { [self] in unindexed.formUnion($0) }
            system.endClock = { [self] did in
                ended.append(did)
                if clock == did { clock = nil }
            }
            return system
        }
    }

    private func launch(_ words: String, left: (PreviewWorld) throws -> Void = { _ in }) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
        try left(world)
        let notices = PreviewNotifications(arguments.push), glance = Glance()
        let container = AppContainer(AppContainer.Parts(
            config: world.config, transport: world.transport, tokens: world.tokens, web: world.authenticator, kv: world.kv, clock: world.clock,
            ids: SystemIDSource(), connectivity: world.connectivity, isKnownOffline: { false },
            outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
            images: PreviewImages.session(world.transport), health: PreviewHealth.engine(world), notifications: notices, files: world.files,
            glance: glance.system, deletionSleep: { _ in try await Task.sleep(for: .milliseconds(1)) }))
        let alex = try #require(world.tokens.activeDid())
        await container.start()
        // The network, where a state takes it away.
        Task { await world.follow(container.store) }
        if !arguments.deleting { try await wait { container.store.loadedAt != nil } }
        container.router.gate(container.store.did == nil ? .deleting : .ready)
        return App(container: container, world: world, notices: notices, glance: glance, alex: alex)
    }

    /// Waits for `isDone`, at most twenty seconds: the machine is shared.
    private func wait(_ place: SourceLocation = #_sourceLocation, _ isDone: () -> Bool) async throws {
        for _ in 0..<2000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(), sourceLocation: place)
    }

    // MARK: From the page to Done

    /// Everything of §8.2's table that names the account goes from this phone,
    /// and all of the other account's stays, whatever kept it.
    @Test func nothingOfItIsLeftHere() async throws {
        let app = try await launch("-fixture default -accounts -spaces -social -health linked"), c = app.container, store = c.store
        try await wait { c.spaces.personal != nil && c.reminders.isLive && !c.reminders.waiting.isEmpty }
        let reading = try #require(store.trackers.first { $0.uri.contains("/app.ethogram.time/") })
        store.startClock(reading)
        await c.glance?.clockChanged()
        #expect(app.glance.clock == app.alex)
        for did in [app.alex, Self.mira] { app.world.kv.setString("{}", forKey: "tracker-share-\(did)") }
        // Mira has been here: her own copy is on this phone too.
        #expect(await c.auth.switchAccount(Self.mira).ok)
        try await wait { store.did == Self.mira && store.loadedAt != nil }
        store.persistNow()
        #expect(await c.auth.switchAccount(app.alex).ok)
        try await wait { store.did == app.alex && store.loadedAt != nil && c.sync.pending == 0 && !c.sync.syncing }
        store.persistNow()
        c.glance?.flush()
        KeptPlaces.keep(KeptPlaces(did: app.alex, place: .you, stacks: [:]), in: app.world.kv)
        let file = ExportFile(name: "Zebra.csv", mime: "text/csv", data: Data("zebra".utf8))
        _ = try file.sent()
        let hers = app.named(Self.mira)
        let shown = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: app.world.files.widgetSnapshot))
        let names = Set(shown.trackers.map(\.id))
        #expect(shown.did == app.alex && names.count > 3)
        // `support` is the free limits' copy of what the server last said (web D-43; `DEVICE_KEYS`' `tracker-support-`).
        let kinds = ["backend-profile", "checkin-device", "notif-seen", "share", "spaces", "spaces-support", "support"].map { "tracker-\($0)-\(app.alex)" }
        #expect(app.named(app.alex) == ["\(app.alex.replacing(":", with: "%3A")).json"] + kinds, "a copy of it, and what is kept by its name")
        #expect(Set(app.naming(app.alex, but: Self.mira)).isSuperset(of: ["outbox.jsonl", "tracker-accounts", "tracker-places", "widget-snapshot.json"]))
        #expect(hers.contains("tracker-share-\(Self.mira)") && hers.contains { $0.hasSuffix(".json") })
        // What Siri and the widgets asked for, as this account and as one that isn't here.
        let inbox = CoordinatedInboxFile(url: app.world.files.intentInbox), stranger = "did:plc:stranger"
        for did in [app.alex, stranger] {
            try inbox.append(try InboxRequest(id: did, at: "2026-10-18T19:00:00.000Z", day: "2026-10-18", kind: .stopClock, did: did).encoded())
        }

        // A queue that couldn't be read once, with changes of both.
        let aside = app.world.files.setAsideOutbox(at: 1_792_351_200)
        try Data([app.alex, Self.mira].map { did in
            #"{"put":{"key":"\#(did)::e1","id":"\#(did)","did":"\#(did)","type":"put","collection":"app.ethogram.entry","rkey":"e1","record":{"note":"zebra"},"ts":1}}"#
        }.joined(separator: "\n").utf8).write(to: aside)

        let page = app.page()
        await page.start()
        page.ask()
        #expect(page.isAsking && !c.auth.marks.isFlagged(app.alex) && store.did == app.alex, "nothing goes before the second press")
        app.glance.unindexed = []
        await page.confirm()
        #expect(!page.isAsking && page.problem == nil && store.did == nil)
        try await wait { c.auth.marks.note != nil && store.did == Self.mira && store.loadedAt != nil }

        #expect(app.named(app.alex) == [] && app.naming(app.alex, but: Self.mira) == [])
        #expect(Set(hers).subtracting(app.named(Self.mira)) == [], "all of Mira's is still here")
        #expect(app.kept()[aside.lastPathComponent]?.contains(Self.mira) == true)
        let asked = try inbox.take { _ in true }.map { try JSONDecoder().decode(InboxRequest.self, from: $0).did }
        #expect(asked == [stranger])
        #expect(app.world.tokens.token(for: app.alex) == nil && app.world.tokens.token(for: Self.mira) != nil)
        #expect(app.glance.clock == nil && app.glance.ended.contains(app.alex))
        #expect(app.glance.unindexed.isSuperset(of: names), "nor does a search of the phone find one of its trackers")
        #expect(await app.notices.waiting().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: URL.temporaryDirectory.appending(path: "exports").path()))
        #expect(c.auth.accounts.map(\.entry.did).contains(app.alex) == false && c.auth.session?.did == Self.mira)
        #expect(c.auth.marks.note?.left.isNothing == true && c.auth.marks.note?.host == "bsky.social")
        #expect(!c.router.overlays.open.contains { $0.kind == .accounts })
        c.deletion.finish()
        #expect(c.auth.marks.note == nil)
    }

    /// Someone else's private group keeps you on its list; an Atmosphere Group
    /// is one you can leave, or delete, yourself (C-302).
    @Test(arguments: ["-spaces", "-spaces member", "-groups", "-groups -spaces member"]) func whatItSaysOfGroups(_ words: String) async throws {
        let app = try await launch("-fixture default \(words)"), c = app.container, inAtGroups = words.contains("-groups")
        try await wait { c.spaces.status == .ready && (!inAtGroups || c.groups.status == .ready && !c.groups.mine.isEmpty) }
        let page = app.page(), stays = "Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first."
        #expect(page.goes.contains("You stay on the member list of circles you’re in until their owners remove you.") == words.contains("member"))
        #expect(page.stays.contains(stays) == inAtGroups)
        #expect(page.goes.contains("Your private space, and what you added to groups and circles"))
    }

    /// The files about Apple Health, and the copies of them that couldn't be
    /// read once: this account's part of each goes, and Mira's stays, even in a
    /// copy nobody can read, which may be the only one there is of hers.
    @Test func whatIsKeptAboutAppleHealth() async throws {
        let names = ["health-device.json", "health-device.unreadable.json", "health-overlay.json", "health-hashes.plist", "health-hashes.unreadable.plist"]
        let app = try await launch("-fixture default -accounts -health linked") { world in
            let mine = "at://\(try #require(world.did))/app.ethogram.number/steps", hers = "at://\(Self.mira)/app.ethogram.number/steps"
            let device = HealthDeviceState(trackers: [mine: .init(syncHere: true), hers: .init(syncHere: true)]).encoded()
            let saved = try PropertyListEncoder().encode([
                "1": HealthSync.SavedSample(hash: Data([1]), version: 1, tracker: mine),
                "2": HealthSync.SavedSample(hash: Data([2]), version: 1, tracker: hers),
            ])
            let overlay = Data(#"{"version":1,"knownFrom":{"\#(hers)":"2026-10-01"}}"#.utf8), files = [device, device, overlay, saved, saved]
            for (name, data) in zip(names, files) { try Self.leave(data, name, in: world) }
            try Self.leave(Data("{".utf8), "health-workouts.unreadable.json", in: world)
        }
        // What this phone reads for its trackers now.
        let store = app.container.store
        for tracker in store.trackers where tracker.spaceURI == nil {
            guard case .link(let presets) = store.healthStanding(tracker).offer, let preset = presets.first.flatMap(HealthPresets.preset) else { continue }
            let choice = HealthChoice(preset: preset.id, read: true, save: false, destination: .device, copyPast: false)
            store.applyHealth(HealthApply(choice: choice, linkIn: preset.isSensitive ? .device : .record), to: tracker.uri)
        }
        try await wait { ["health-device.json", "health-overlay.json"].allSatisfy { app.kept()[$0]?.contains(app.alex) == true } }
        let before = app.kept()
        for name in names { #expect(before[name]?.contains(app.alex) == true && before[name]?.contains(Self.mira) == true, "\(name)") }

        let page = app.page()
        await page.start()
        page.ask()
        await page.confirm()
        try await wait { app.container.auth.marks.note != nil }
        let after = app.kept()
        for name in names { #expect(after[name]?.contains(app.alex) == false && after[name]?.contains(Self.mira) == true, "\(name)") }
        #expect(after["health-workouts.unreadable.json"] == "{")
    }

    /// The token its purchases carry is asked for anew should it sign in here
    /// again; one that was only switched from keeps it.
    @Test func whatItsPurchasesCarry() async {
        let server = TokenServer()
        let model = SupportModel(service: SupporterService(config: AppConfig(
            backendURL: URL(string: "https://backend.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
            oauthCallbackURL: AppConfig.defaultOAuthCallback), transport: server, db: nil), connectivity: Online(), sessionToken: { _ in "session" })
        let handler = SupportAccountHandler(model, AppStoreSupport(model: model, toasts: ToastCenter())), mine = "did:plc:me"
        for (why, asked) in [(nil, 1), (.switched, 1), (.erased(inUse: false), 2)] as [(StoreSignOut.Leaving?, Int)] {
            model.accountChanged(to: Self.mira)
            if let why { await handler.leaving(mine, why) }
            model.accountChanged(to: mine)
            await model.loadToken()
            #expect(server.asked.withLock { $0 } == asked, "\(String(describing: why))")
        }
    }

    private final class Online: ConnectivityProvider {
        let isOnline = true
    }

    /// Our server, as far as a purchase's token goes.
    private final class TokenServer: HTTPTransport {
        let asked = Mutex(0)

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            guard request.url.path() == "/api/appstore/account-token" else {
                return HTTPResponse(status: 503, headers: [:], body: Data())
            }
            asked.withLock { $0 += 1 }
            let body = #"{"success":true,"appAccountToken":"8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"}"#
            return HTTPResponse(status: 200, headers: ["content-type": "application/json"], body: Data(body.utf8))
        }
    }

    /// Leaves a file about Apple Health from an earlier launch.
    private static func leave(_ data: Data, _ name: String, in world: PreviewWorld) throws {
        let folder = world.files.root.appending(path: "snapshots/health", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appending(path: name))
    }

    /// The only account here: the landing is behind Done, and a file nobody can
    /// read is nobody else's.
    @Test func theOnlyAccount() async throws {
        let app = try await launch("-fixture default -health samples") {
            try $0.files.prepare()
            try Self.leave(Data("{".utf8), "health-device.unreadable.json", in: $0)
            try Data("{".utf8).write(to: $0.files.setAsideOutbox(at: 1_792_351_200))
        }
        let c = app.container, page = app.page(), aside = app.world.files.setAsideOutbox(at: 1_792_351_200).lastPathComponent
        #expect(app.kept()["health-device.unreadable.json"] == "{" && app.kept()[aside] == "{")
        await page.start()
        page.ask()
        await page.confirm()
        // What the done page says is kept first, and the app is signed out behind it.
        try await wait { c.auth.marks.note != nil && !c.auth.isAuthenticated }
        #expect(c.store.did == nil && app.named(app.alex) == [])
        #expect(app.naming(app.alex, but: Self.mira) == [] && app.kept()["health-device.unreadable.json"] == nil && app.kept()[aside] == nil)
    }

    /// Keep it, the sheet put away, and a device with no connection: nothing
    /// has begun, and the button that would is off.
    @Test func nothingBeginsByItself() async throws {
        let app = try await launch("-fixture default"), c = app.container, page = app.page()
        await page.start()
        page.ask()
        page.keep()
        #expect(!page.isAsking)
        page.ask()
        c.sync.set(online: false)
        #expect(!page.isOnline)
        try await Task.sleep(for: .milliseconds(50))
        #expect(!c.auth.marks.isFlagged(app.alex) && c.store.did == app.alex && c.auth.marks.note == nil)
    }

    /// A double press on "Delete my data" ends on the sheet's own button as it
    /// comes up. Nobody has read what it asks, and nothing begins.
    @Test func theEndOfADoublePressIsNoYes() async throws {
        let app = try await launch("-fixture default"), c = app.container, page = app.page(reading: .milliseconds(250))
        await page.start()
        page.ask()
        await page.confirm()
        #expect(page.isAsking && page.problem == nil)
        #expect(!c.auth.marks.isFlagged(app.alex) && c.store.did == app.alex && c.auth.marks.note == nil)
    }

    /// The app went on as another account while the question was up: a press
    /// answers for the one it was asked of, and hers isn't touched.
    @Test func aPressAnswersForWhoItWasAskedOf() async throws {
        let app = try await launch("-fixture default -accounts"), c = app.container, page = app.page()
        await page.start()
        page.ask()
        #expect(await c.auth.switchAccount(Self.mira).ok)
        try await wait { c.store.did == Self.mira }
        await page.confirm()
        #expect(!page.isAsking && page.problem == nil)
        #expect(c.auth.marks.flags.dids().isEmpty && c.store.did == Self.mira && c.auth.session?.did == Self.mira)
    }

    // MARK: While it goes on (§7)

    /// An intent in the app, a widget outside it and what was asked before are
    /// told that the account's data is going, and none of it is done.
    @Test func anIntentMeanwhile() async throws {
        let app = try await launch("-fixture default -deleting -spaces"), c = app.container
        #expect(c.store.did == nil && c.auth.session?.did == app.alex)
        c.deletion.attend()
        // Long enough for its spaces to have been read, had anyone asked for them.
        try await Task.sleep(for: .milliseconds(400))
        #expect(c.deletion.stage == .question && c.spaces.personal == nil && c.spaces.allSpaceUris.isEmpty)
        func said(_ work: () async throws -> Void) async -> String? {
            do {
                try await work()
                return nil
            } catch let error as AppIntentError { return String(localized: error.localizedStringResource) } catch { return "\(error)" }
        }
        #expect(await said { _ = try await c.intentService.todayProgress(now: c.clock.now()) } == AccountDeletionWords.meanwhile)
        #expect(await said { _ = try await c.intentService.logNumber(trackerID: "at://x/y/z", value: 1, unit: nil, day: c.clock.now()) } == AccountDeletionWords.meanwhile)

        // Outside the app: the file still says whose it is.
        let flags = DeletionFlags(kv: app.world.kv), now = c.clock.now(), cal = c.clock.cal
        let snapshot = WidgetSnapshot(did: app.alex, writtenAt: ISOTime.string(now), day: cal.dayKey(now)), url = app.world.files.widgetSnapshot
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try snapshot.write(to: url)
        let inbox = CoordinatedInboxFile(url: app.world.files.intentInbox)
        let widget = InboxIntentService(reader: WidgetSnapshotReader(url: url), inbox: inbox,
                                        clock: .init(read: { nil }, write: { _ in }, asked: {}), now: { now }, cal: { cal },
                                        locale: { Locale(identifier: "en_GB") }, isDeleting: { flags.isFlagged($0) })
        #expect(await said { _ = try await widget.nextCheckin(now: now) } == AccountDeletionWords.meanwhile)
        #expect(await said { try await widget.setDone(trackerID: "at://x/y/z", done: true, day: now) } == AccountDeletionWords.meanwhile)
        #expect(try inbox.take { _ in true }.isEmpty)
    }

    /// The widgets' file goes on naming the account while its deletion waits,
    /// or a widget would offer what nobody does.
    @Test func theWidgetsFileMeanwhile() async throws {
        let app = try await launch("-fixture default -deletes refused"), c = app.container
        func named() throws -> String? { try JSONDecoder().decode(WidgetSnapshot.self, from: Data(contentsOf: app.world.files.widgetSnapshot)).did }
        c.glance?.flush()
        #expect(try named() == app.alex)
        let page = app.page()
        await page.start()
        page.ask()
        await page.confirm()
        try await wait { if case .halted = c.deletion.stage { true } else { false } }
        #expect(c.store.did == nil)
        c.glance?.flush()
        #expect(try named() == app.alex)
    }

    // MARK: Its states

    /// Where each of the fixture's states comes to stand, and what is offered.
    private nonisolated static let states: [(DeletionSample, DeletionStage, [DeletionButton])] = [
        (.records, .records, [.stop, .accounts]), (.spaces, .spaces, [.stop, .accounts]), (.server, .server, []),
        (.offline, .offline, [.stop, .accounts]),
        (.silent, .halted(.hostSilent), [.tryAgain, .leaveRest, .stop, .accounts]),
        (.refused, .halted(.refused(3)), [.tryAgain, .leaveRest, .stop, .accounts]),
        (.deactivated, .halted(.deactivated), [.openHost, .tryAgain, .leaveRest, .stop, .accounts]),
        (.barred, .halted(.barred), [.openHost, .tryAgain, .leaveRest, .stop, .accounts]),
        (.scope, .halted(.scope), [.signIn, .stop, .accounts]),
        (.signedOut, .halted(.signedOut(canLeave: true)), [.signIn, .leaveRest, .stop, .accounts]),
        (.busy, .halted(.busy), [.tryAgain, .leaveRest, .stop, .accounts]),
        (.noSpaces, .halted(.spaces), [.tryAgain, .stop, .accounts]), (.noServer, .halted(.server), [.tryAgain, .stop, .accounts]),
        (.device, .halted(.device), [.tryAgain, .notNow]),
    ]

    @Test(arguments: states.indices) func eachState(_ index: Int) async throws {
        let (sample, stage, buttons) = Self.states[index]
        let app = try await launch("-fixture default -accounts -deleting \(sample.rawValue)"), deletion = app.container.deletion
        deletion.attend()
        #expect(deletion.stage == .question && deletion.deleted == 640)
        deletion.press(.goOn)
        try await wait { deletion.stage == stage }
        #expect(deletion.stage == stage && deletion.buttons == buttons, "\(sample)")
        #expect(app.container.auth.marks.note == nil && app.container.auth.marks.isFlagged(app.alex), "\(sample): it isn't done")
        #expect(app.world.tokens.token(for: Self.mira) != nil)
    }

    /// The host lets so many go an hour: it says until when, and waits.
    @Test func theLimit() async throws {
        let app = try await launch("-fixture default -deleting limit"), deletion = app.container.deletion
        deletion.attend()
        deletion.press(.goOn)
        try await wait { app.container.auth.marks.note != nil || deletion.stage.isWaiting }
    }

    /// Left as it is at the host's, and said so.
    @Test func leavingTheRest() async throws {
        let app = try await launch("-fixture default -deleting left"), deletion = app.container.deletion
        deletion.attend()
        deletion.press(.goOn)
        try await wait { deletion.buttons.contains(.leaveRest) }
        deletion.press(.leaveRest)
        try await wait { app.container.auth.marks.note != nil }
        #expect(app.container.auth.marks.note?.left == .init(records: .refused, count: 3))
    }

    /// Every state fits its width at the largest text, on a phone and on an
    /// iPad, light and dark, with a title and whatever it offers.
    @Test(arguments: [nil] + DeletionSample.allCases.map(Optional.some)) func everyStateFits(_ sample: DeletionSample?) async throws {
        let words = "-fixture default -accounts -deleting" + (sample.map { " \($0.rawValue)" } ?? "")
        let container = AppContainer.preview(try PreviewFixture.world(
            try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.isHidden = false
        let isDone = sample == .done || sample == .left
        try await wait { container.router.phase == (isDone ? .deleted : .deleting) && (sample == nil || isDone || container.deletion.stage != .question) }
        for (size, isDark) in [(CGSize(width: 375, height: 667), true), (CGSize(width: 820, height: 1180), false)] {
            window.frame = CGRect(origin: .zero, size: size)
            window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            window.overrideUserInterfaceStyle = isDark ? .dark : .light
            window.layoutIfNeeded()
            try await wait { Self.page(in: window) != nil }
            let page = try #require(Self.page(in: window))
            #expect(page.contentSize.width <= size.width + 0.5, "\(words) at \(size.width)")
            #expect(page.contentSize.height > 200)
        }
    }

    private static func page(in view: UIView) -> UIScrollView? {
        if let page = view as? UIScrollView, page.contentSize.height > 0 { return page }
        for child in view.subviews { if let page = page(in: child) { return page } }
        return nil
    }
}
