// The app over a sample account (docs/ios/port/00-conventions.md §3.15): the
// real stores, services and router, with a host, an AppView, a clock and files
// of their own. `#Preview`s, the screenshots and the UI tests run in it.

#if DEBUG
import Foundation
import Synchronization
import SwiftUI
import TrackerIntelligence
import TrackerKit

extension AppContainer {
    /// - Parameters:
    ///   - notifications: the stand-in a test looks into; `-push`'s otherwise.
    ///   - health: over samples of a test's own; `-health`'s otherwise.
    ///   - intelligence: the on-device model; `-intelligence`'s otherwise.
    ///   - glance: what shows of the account outside the app; nothing does,
    ///     but for the widgets and the clock with `-glance`.
    static func preview(
        _ world: PreviewWorld, notifications: PreviewNotifications? = nil, health: HealthEngine? = nil, intelligence: (any IntelligenceModel)? = nil,
        glance: GlanceSystem? = nil, clock: (any StoreClock)? = nil
    ) -> AppContainer {
        guard let outbox = try? Outbox(log: OutboxLog(url: world.files.outboxLog)) else {
            preconditionFailure("The preview's folder can't be written")
        }
        let connectivity = world.connectivity, showsWidgets = glance == nil && world.arguments.glance
        let container = AppContainer(Parts(
            config: world.config, transport: world.transport, tokens: world.tokens, web: world.authenticator, kv: world.kv,
            clock: clock ?? world.clock, ids: world.ids, connectivity: connectivity, isKnownOffline: { false }, outbox: outbox,
            snapshots: SnapshotCache(files: world.files), storeServices: world.services,
            images: PreviewImages.session(world.transport), health: health ?? PreviewHealth.engine(world),
            intelligence: intelligence ?? PreviewIntelligence.launch,
            notifications: world.arguments.push == .system ? SystemNotifications()
                : notifications ?? PreviewNotifications(world.arguments.push),
            files: world.files, glance: glance ?? (CommandLine.arguments.contains("-real-places") ? .live : showsWidgets ? .widgets : GlanceSystem()),
            widgetSnapshot: showsWidgets ? SharedContainer.url().map { StoreFiles(container: $0).widgetSnapshot } : nil,
            // A host that doesn't answer has been asked for the last time at
            // once; one that limits is waited for.
            deletionSleep: { try await Task.sleep(for: $0 > .seconds(60) ? $0 : .milliseconds(20)) }))
        container.theme.sample = .light
        container.support.sample = world.arguments.supportState.map { SupportInputs($0, now: world.clock.now()) }
        if world.arguments.storeKit { container.appStore.start() }
        // A sample account's own store is gone with the app.
        if ProcessInfo.processInfo.arguments.contains("-keep-place") { container.placesKept = UserDefaultsKeyValueStore(suiteName: SharedContainer.groupID) }
        if let route = world.route { container.router.open(address: route) }
        Task { await world.follow(container.store) }
        if world.arguments.deleting, let state = world.arguments.deletes { Task { await PreviewDeletionRun.go(to: state, in: container) } }
        return container
    }

    /// The account a variant of the harness's holds, for a `#Preview`.
    static func preview(_ variant: String = "default", route: String? = nil, social: Bool = false) -> AppContainer {
        do {
            return preview(try PreviewFixture.world(PreviewArguments(variant, route: route, social: social)))
        } catch {
            preconditionFailure("\(error)")
        }
    }
}

extension GlanceSystem {
    /// The widgets, the controls and the clock, as they are live. Spotlight
    /// and Siri learn nothing of a sample account.
    fileprivate static var widgets: GlanceSystem {
        let live = live
        var system = GlanceSystem()
        system.reload = live.reload
        system.mirrorClock = live.mirrorClock
        system.showClock = live.showClock
        system.endClock = live.endClock
        system.showsChallenge = live.showsChallenge
        return system
    }
}

/// Pictures over the preview's transport, so an avatar's address reaches no
/// server either. One world at a time: the last one made.
nonisolated final class PreviewImages: URLProtocol, @unchecked Sendable {
    private static let transport = Mutex<(any HTTPTransport)?>(nil)
    private let loading = Mutex<Task<Void, Never>?>(nil)

    static func session(_ transport: any HTTPTransport) -> URLSession {
        self.transport.withLock { $0 = transport }
        let isReal = CommandLine.arguments.contains("-real-places")
        let config = isReal ? URLSessionConfiguration.default : URLSessionConfiguration.ephemeral
        if isReal {
            config.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
            config.httpCookieStorage = nil
            config.httpShouldSetCookies = false
            config.urlCredentialStorage = nil
        }
        config.protocolClasses = [PreviewImages.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let task = Task { await load() }
        loading.withLock { $0 = task }
    }

    private func load() async {
        do {
            guard let url = request.url, let transport = Self.transport.withLock({ $0 }) else { throw URLError(.badURL) }
            let answer = try await transport.send(HTTPRequest(method: .GET, url: url))
            guard let head = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: answer.headers) else {
                throw URLError(.badServerResponse)
            }
            client?.urlProtocol(self, didReceive: head, cacheStoragePolicy: CommandLine.arguments.contains("-real-places") ? .allowed : .notAllowed)
            client?.urlProtocol(self, didLoad: answer.body)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() { loading.withLock { $0?.cancel() } }
}
#endif
