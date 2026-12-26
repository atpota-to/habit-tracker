// Delete account over the whole app (docs/design/account-deletion.md §4, §7,
// §8.2, §13, §16): from the page's confirmation to Done against the fixture's
// own server, what every module lets go of, what a widget and an intent hear
// meanwhile, and each state's screen at the sizes and in the themes it is read
// in. The rules under them are TrackerKit's `AccountDeletionTests`,
// `AccountDeletionRunnerTests` and `DeletionOnADeviceTests`.

import AppIntents
import Foundation
import SwiftUI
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

        /// The page behind Settings.
        func page() -> DeleteAccountViewModel {
            let c = container
            return DeleteAccountViewModel(.init(store: c.store, spaces: c.spaces, support: c.support, auth: c.auth, sync: c.sync,
                                                deletion: c.deletion, health: nil, clock: c.clock))
        }
    }

    /// The Lock Screen, the widgets and Spotlight.
    @MainActor private final class Glance {
        private(set) var ended: [String] = []
        private(set) var clock: String?

        var system: GlanceSystem {
            var system = GlanceSystem()
            system.showClock = { [self] clock, did in self.clock = clock == nil ? nil : did }
            system.endClock = { [self] did in
                ended.append(did)
                if clock == did { clock = nil }
            }
            return system
        }
    }

    private func launch(_ words: String) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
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
        let reading = try #require(store.trackers.first { $0.uri.contains("/to.atpota.tracker.time/") })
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
        let kinds = ["backend-profile", "checkin-device", "notif-seen", "share", "spaces"].map { "tracker-\($0)-\(app.alex)" }
        #expect(app.named(app.alex) == ["\(app.alex.replacing(":", with: "%3A")).json"] + kinds, "a copy of it, and what is kept by its name")
        #expect(Set(app.naming(app.alex, but: Self.mira)).isSuperset(of: ["outbox.jsonl", "tracker-accounts", "tracker-places", "widget-snapshot.json"]))
        #expect(hers.contains("tracker-share-\(Self.mira)") && hers.contains { $0.hasSuffix(".json") })
        // What Siri and the widgets asked for, as this account and as one that isn't here.
        let inbox = CoordinatedInboxFile(url: app.world.files.intentInbox), stranger = "did:plc:stranger"
        for did in [app.alex, stranger] {
            try inbox.append(try InboxRequest(id: did, at: "2026-10-18T19:00:00.000Z", day: "2026-10-18", kind: .stopClock, did: did).encoded())
        }

        let page = app.page()
        await page.start()
        page.ask()
        #expect(page.isAsking && !c.auth.marks.isFlagged(app.alex) && store.did == app.alex, "nothing goes before the second press")
        await page.confirm()
        #expect(!page.isAsking && page.problem == nil && store.did == nil)
        try await wait { c.auth.marks.note != nil && store.did == Self.mira && store.loadedAt != nil }

        #expect(app.named(app.alex) == [] && app.naming(app.alex, but: Self.mira) == [])
        #expect(Set(hers).subtracting(app.named(Self.mira)) == [], "all of Mira's is still here")
        let asked = try inbox.take { _ in true }.map { try JSONDecoder().decode(InboxRequest.self, from: $0).did }
        #expect(asked == [stranger])
        #expect(app.world.tokens.token(for: app.alex) == nil && app.world.tokens.token(for: Self.mira) != nil)
        #expect(app.glance.clock == nil && app.glance.ended.contains(app.alex))
        #expect(await app.notices.waiting().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: URL.temporaryDirectory.appending(path: "exports").path()))
        #expect(c.auth.accounts.map(\.entry.did).contains(app.alex) == false && c.auth.session?.did == Self.mira)
        #expect(c.auth.marks.note?.left.isNothing == true && c.auth.marks.note?.host == "bsky.social")
        #expect(!c.router.overlays.open.contains { $0.kind == .accounts })
        c.deletion.finish()
        #expect(c.auth.marks.note == nil)
    }

    /// The only account here: the landing is behind Done.
    @Test func theOnlyAccount() async throws {
        let app = try await launch("-fixture default"), c = app.container, page = app.page()
        await page.start()
        page.ask()
        await page.confirm()
        try await wait { c.auth.marks.note != nil }
        #expect(!c.auth.isAuthenticated && c.store.did == nil && app.named(app.alex) == [])
        #expect(app.naming(app.alex, but: Self.mira) == [])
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

    // MARK: While it goes on (§7)

    /// An intent in the app, a widget outside it and what was asked before are
    /// told that the account's data is going, and none of it is done.
    @Test func anIntentMeanwhile() async throws {
        let app = try await launch("-fixture default -deleting"), c = app.container
        #expect(c.store.did == nil && c.auth.session?.did == app.alex)
        c.deletion.attend()
        #expect(c.deletion.stage == .question)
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
