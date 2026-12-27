// What leaves the app, and what stays on the phone once an account has left it
// (docs/ios/port/00-conventions.md C-103, C-129, C-216, C-236; 25-health-opt-in.md
// §9; docs/ios/app-review.md, the privacy page's "On your device"). The whole
// app over a scripted network that keeps every request, with marks on what is
// private: the marks are looked for in each request, in every file and value
// the app keeps, and in what it tells the system.

import AppIntents
import Foundation
import Synchronization
import Testing
import TrackerIntents
import TrackerKit

@testable import Tracker

@MainActor @Suite(.serialized) struct PrivacyExitsTests {
    private static let mira = "did:plc:preview7friend7mira"
    /// The sample account's session, and the only host that may see it.
    nonisolated private static let session = "preview-harness-session-token", backend = "https://bff.preview.test/"

    /// The sample account's hosts, and every request they were sent.
    nonisolated private final class Recorder: HTTPTransport, WebAuthenticator {
        private let world: PreviewWorld
        private let sent = Mutex<[HTTPRequest]>([])

        init(_ world: PreviewWorld) { self.world = world }

        var requests: [HTTPRequest] { sent.withLock { $0 } }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            sent.withLock { $0.append(request) }
            return try await world.transport.send(request)
        }

        func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
            try await world.authenticator.authenticate(url: url, callback: callback)
        }
    }

    /// What the system was told.
    @MainActor private final class System {
        var indexed: [String] = []
        var donated: [String] = []

        var glance: GlanceSystem {
            var system = GlanceSystem()
            system.index = { [self] trackers in indexed += trackers.map { "\($0)" } }
            system.donate = { [self] intent in donated.append("\(intent)") }
            return system
        }
    }

    @MainActor private struct App {
        let container: AppContainer
        let world: PreviewWorld
        let network: Recorder
        let system: System
        let notices: PreviewNotifications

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
    }

    private func launch(_ words: String) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let world = try PreviewFixture.world(arguments, timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
        let network = Recorder(world), system = System(), notices = PreviewNotifications(arguments.push)
        let container = AppContainer(AppContainer.Parts(
            config: world.config, transport: network, tokens: world.tokens, web: network, kv: world.kv, clock: world.clock,
            ids: SystemIDSource(), connectivity: world.connectivity, isKnownOffline: { false },
            outbox: try Outbox(log: OutboxLog(url: world.files.outboxLog)), snapshots: SnapshotCache(files: world.files),
            images: PreviewImages.session(world.transport), health: PreviewHealth.engine(world), notifications: notices, files: world.files,
            glance: system.glance))
        await container.start()
        try await wait { container.store.loadedAt != nil }
        container.router.gate(.ready)
        return App(container: container, world: world, network: network, system: system, notices: notices)
    }

    /// Waits for `isDone`, at most twenty seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<2000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    /// Every tracker Apple Health can fill in, filled in here alone.
    private func link(_ c: AppContainer) {
        for tracker in c.store.trackers where !tracker.tracker.isArchived && tracker.spaceURI == nil {
            guard case .link(let presets) = c.store.healthStanding(tracker).offer, let id = presets.first, let preset = HealthPresets.preset(id) else { continue }
            let choice = HealthChoice(preset: id, read: true, save: false, destination: .device, copyPast: false)
            c.store.applyHealth(HealthApply(choice: choice, linkIn: preset.isSensitive ? .device : .record), to: tracker.uri)
        }
    }

    private static func text(_ r: HTTPRequest) -> String {
        let url = r.url.absoluteString
        return ([url, url.removingPercentEncoding ?? ""] + r.headers.map { "\($0.key): \($0.value)" }
            + [String(decoding: r.body ?? Data(), as: UTF8.self)]).joined(separator: "\n")
    }

    private static func method(_ r: HTTPRequest) -> String {
        r.headers.first { $0.key.lowercased() == "x-xrpc-method" }?.value ?? r.url.path()
    }

    // MARK: Out of the app

    /// A private column and a private tracker, logged: their values are sent to
    /// the personal space, kept out of what widgets, Siri and Spotlight are
    /// told, and the session's token is only ever the backend's.
    @Test func whatIsPrivateGoesNowhereElse() async throws {
        let app = try await launch("-fixture private-fields -spaces -social"), c = app.container, store = c.store
        try await wait { store.partsAt != nil && c.spaces.personal != nil }
        let ride = try #require(store.trackers.first { !FieldPrivacy.privateFieldKeys($0).isEmpty && $0.spaceURI == nil })
        let column = try #require(FieldPrivacy.privateFieldKeys(ride).first)
        let marks = ["7770001", "zebra words"]
        #expect(store.addRow(ride, fields: [FieldValue(raw: ["key": .string(column), "value": 7_770_001])]).ok)
        let finch = try #require(store.createTracker(.list, fields: ["name": "Finches", "inputMethod": "note"], space: c.spaces.personal))
        #expect(store.addListEntry(finch, text: "zebra words").ok)
        try await wait { c.sync.pending == 0 && !c.sync.syncing }
        c.glance?.flush()
        await c.glance?.clockChanged()

        var toTheSpace = 0, signed = 0
        for request in app.network.requests {
            let text = Self.text(request), method = Self.method(request)
            if text.contains(Self.session) {
                signed += 1
                #expect(request.url.absoluteString.hasPrefix(Self.backend) && !request.url.absoluteString.contains(Self.session))
            }
            let found = marks.filter { text.contains($0) }
            if method.hasPrefix("com.atproto.space.") { toTheSpace += found.count } else { #expect(found.isEmpty, "\(method): \(text.prefix(500))") }
        }
        #expect(toTheSpace == marks.count, "and each went to the space once")
        #expect(signed > 0)
        let widgets = try String(decoding: Data(contentsOf: app.world.files.widgetSnapshot), as: UTF8.self)
        #expect(marks.allSatisfy { !widgets.contains($0) })
        #expect(!app.system.indexed.isEmpty && !app.system.donated.isEmpty)
        #expect(marks.allSatisfy { mark in !app.system.indexed.contains { $0.contains(mark) } && !app.system.donated.contains { $0.contains(mark) } })
    }

    /// Figures Apple Health has and nobody agreed to copy are in no request, and
    /// a sensitive one in nothing read without unlocking; signing out takes them.
    @Test func healthStaysHere() async throws {
        let app = try await launch("-fixture default -accounts -spaces -health linked"), c = app.container, store = c.store
        let overlay = try #require(c.health?.health.overlay)
        #expect(store.createTracker(.number, fields: ["name": "Resting pulse", "inputMethod": "value", "unit": "bpm", "visibility": "unlisted"]) != nil)
        link(c)
        let linked = store.trackers.filter { store.healthStanding($0).link != nil && store.healthStanding($0).isUsedHere }
        try await wait { linked.count { overlay.entriesByTracker[$0.uri]?.isEmpty == false } > 1 && c.sync.pending == 0 }
        try await Task.sleep(for: .milliseconds(600))
        c.glance?.flush()
        // Nothing was logged here, so an entry sent is one of Apple Health's.
        for request in app.network.requests {
            let body = String(decoding: request.body ?? Data(), as: UTF8.self)
            #expect(!body.contains("\"to.atpota.tracker.entry\"") && !body.contains("to.atpota.tracker.entryPart"), "\(Self.method(request)): \(body.prefix(300))")
        }
        let sensitive = linked.filter { tracker in
            overlay.entriesByTracker[tracker.uri]?.isEmpty == false
                && HealthPresets.all.contains { $0.isSensitive && $0.metric == store.healthStanding(tracker).link?.metric }
        }
        #expect(!sensitive.isEmpty)
        for tracker in sensitive {
            #expect(store.glanceEntriesByTracker[tracker.uri] == store.entriesByTracker[tracker.uri], "\(tracker.tracker.name)")
            #expect(store.effectiveEntriesByTracker[tracker.uri] != store.entriesByTracker[tracker.uri])
        }
        #expect(app.kept()["health-overlay.json"] != nil)

        #expect(await c.auth.logout().ok)
        for (name, text) in app.kept() where name.hasPrefix("health") {
            #expect(!text.contains(app.world.did ?? "?"), "\(name) still names the account left")
        }
    }

    /// A check-in's clock times never leave the device but as its own
    /// notifications.
    @Test func aCheckinsTimesStayHere() async throws {
        let app = try await launch("-fixture default -accounts"), c = app.container
        try await wait { c.reminders.isLive }
        #expect(c.device.setSettings("evening", times: .some(["03:47"])))
        await c.store.saveCheckins([:])
        await c.reminderSync.sync()
        try await wait { c.sync.pending == 0 && !c.sync.syncing }
        #expect(app.kept().values.contains { $0.contains("03:47") }, "it is kept on the device")
        for request in app.network.requests { #expect(!Self.text(request).contains("03:47"), "\(Self.method(request))") }
        #expect(await c.auth.logout().ok)
        #expect(!app.kept().values.contains { $0.contains("03:47") })
        #expect(await app.notices.waiting().allSatisfy { !$0.identifier.contains("evening") })
    }

    /// A report goes to the app's own server, once, and is in no record; one
    /// begun and not sent goes with the account.
    @Test func aReportIsNoRecord() async throws {
        let app = try await launch("-fixture default -accounts -social"), c = app.container
        let services = c.services, client = services.client
        let target = ReportTarget(type: "account", did: Self.mira, handle: "mira.bsky.social", name: "Mira")
        let form = ReportFormModel(target, service: services.reports, drafts: c.social.caches.reportDrafts, sync: c.sync, token: { await client.sessionToken })
        form.reason = "harassment"
        form.details = "zebra report"
        form.keep()
        #expect(app.kept().values.contains { $0.contains("zebra report") })
        await form.send()
        let said = app.network.requests.filter { Self.text($0).contains("zebra report") }
        #expect(said.count == 1 && said.allSatisfy { $0.url.path() == "/moderation/report" })
        #expect(!app.kept().values.contains { $0.contains("zebra report") })
        let another = ReportFormModel(target, service: services.reports, drafts: c.social.caches.reportDrafts, sync: c.sync, token: { await client.sessionToken })
        another.details = "zebra draft"
        another.keep()
        #expect(await c.auth.logout().ok)
        #expect(!app.kept().values.contains { $0.contains("zebra") })
    }

    // MARK: What a sign-out leaves

    /// Nothing the account left logged, read or wrote is on the phone, but the
    /// row that lists the account and the marks of what it has seen and shared.
    @Test(arguments: ["-accounts", ""]) func aSignOutLeavesNothing(others: String) async throws {
        let app = try await launch("-fixture routes \(others) -spaces -social -health linked"), c = app.container, store = c.store
        try await wait { store.partsAt != nil && c.spaces.personal != nil }
        let alex = try #require(store.did)
        link(c)
        let finch = try #require(store.createTracker(.list, fields: ["name": "Zebrafinch", "inputMethod": "note"], space: c.spaces.personal))
        #expect(store.addListEntry(finch, text: "zebra words").ok)
        let challenge = try #require(store.challenges.first)
        let notes = ChallengeNotesModel(c.social, uri: challenge.uri)
        #expect(notes.post("zebra note"))
        try await wait { c.sync.pending == 0 && !c.sync.syncing }
        store.persistNow()
        c.glance?.flush()
        #expect(app.kept().values.contains { $0.localizedCaseInsensitiveContains("zebra") })

        #expect(await c.auth.logout().ok)
        try await wait { store.did == (others.isEmpty ? nil : Self.mira) }
        for (name, text) in app.kept() {
            #expect(!text.localizedCaseInsensitiveContains("zebra"), "\(name) still says it")
            guard !["tracker-accounts", "tracker-share-\(alex)", "tracker-last-clock"].contains(name) else { continue }
            #expect(!text.contains(alex), "\(name) still names \(alex): \(text.prefix(300))")
        }
    }

    /// The same of one that wasn't the account you're in.
    @Test func oneTakenOffTheListLeavesNothing() async throws {
        let app = try await launch("-fixture default -accounts -social"), c = app.container, store = c.store
        let alex = try #require(store.did), challenge = try #require(store.challenges.first)
        #expect(ChallengeNotesModel(c.social, uri: challenge.uri).post("zebra note"))
        try await wait { c.sync.pending == 0 && !c.sync.syncing }
        #expect(await c.auth.switchAccount(Self.mira).ok)
        try await wait { store.did == Self.mira }
        #expect(await c.auth.signOutAccount(alex).ok)
        for (name, text) in app.kept() { #expect(!text.contains("zebra"), "\(name) still says it") }
    }

    // MARK: Files made to be shared

    /// A tracker's export is written for the share sheet: it doesn't stay in
    /// the app once the account has left, nor past the next launch.
    @Test func anExportDoesNotStay() async throws {
        func left() -> [String] {
            let files = FileManager.default.enumerator(at: .temporaryDirectory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            return files.map(\.lastPathComponent).filter { $0 == "Zebra.csv" }
        }
        let app = try await launch("-fixture default -accounts")
        let file = ExportFile(name: "Zebra.csv", mime: "text/csv", data: Data("date,heart rate\n2026-10-18,zebra export".utf8))
        _ = try file.sent()
        #expect(left() == ["Zebra.csv"], "it waits for whoever asked")
        #expect(await app.container.auth.logout().ok)
        #expect(left().isEmpty)
        _ = try file.sent()
        ExportFile.clearSent()
        #expect(left().isEmpty)
    }

    /// The app itself, launched after one that was closed over a share sheet or
    /// a picker, and after an older build whose every save given up left the
    /// whole account behind. The folder is the test's own.
    @Test func theNextLaunchTakesWhatWasLeft() throws {
        let manager = FileManager.default, temporary = URL.temporaryDirectory.appending(path: "launch-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? manager.removeItem(at: temporary) }
        for path in ["exports/\(UUID().uuidString)/ride.csv", "\(UUID().uuidString)/tracker-data.json", "outbox-\(UUID().uuidString).jsonl"] {
            let file = temporary.appending(path: path)
            try manager.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("zebra".utf8).write(to: file)
        }
        _ = AppContainer.live(temporary: temporary)
        #expect(try manager.contentsOfDirectory(atPath: temporary.path()) == [])
    }

    // MARK: Pictures

    /// Pictures come from anyone's host, so they carry no cookie to it and keep
    /// none from it, whoever is signed in; what was seen goes with the account.
    @Test func picturesTellNobodyWhoLooks() async throws {
        let config = ImageSession.shared.configuration
        #expect(config.httpCookieStorage == nil && !config.httpShouldSetCookies && config.urlCredentialStorage == nil)

        let app = try await launch("-fixture default -accounts"), cache = try #require(app.container.imageSession.configuration.urlCache)
        let address = try #require(URL(string: "https://cdn.example/avatar.jpg")), seen = URLRequest(url: address)
        let answer = try #require(HTTPURLResponse(url: address, statusCode: 200, httpVersion: nil, headerFields: ["Cache-Control": "max-age=600"]))
        cache.storeCachedResponse(CachedURLResponse(response: answer, data: Data("picture".utf8)), for: seen)
        #expect(cache.cachedResponse(for: seen) != nil)
        #expect(await app.container.auth.logout().ok)
        #expect(cache.cachedResponse(for: seen) == nil)
    }
}
