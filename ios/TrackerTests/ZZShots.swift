import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct ZZShots {
    struct Shot: Sendable { var name: String, variant: String, asks: [String], pad = false, dark = false, route = "", social = false, card = false, paused = false }

    @Test(arguments: [
        Shot(name: "choice", variant: "journal", asks: ["Sky"]),
        Shot(name: "choice-pad", variant: "journal", asks: ["Sky", "Reading"], pad: true),
        Shot(name: "nothing", variant: "evening:done", asks: ["Water", "Stretch", "Mood", "Run", "Strength"]),
        Shot(name: "paused", variant: "default", asks: [], paused: true),
        Shot(name: "empty", variant: "default", asks: ["-"]),
    ]) func shoot(_ s: Shot) async throws {
        let size = s.pad ? CGSize(width: 1180, height: 820) : CGSize(width: 402, height: 874)
        let args = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", s.variant] + (s.social ? ["-social"] : [])))
        let container = AppContainer.preview(try PreviewFixture.world(args, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
        await container.start()
        for _ in 0..<500 where container.store.settledAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        if !s.asks.isEmpty {
            let uris = s.asks.compactMap { n in container.store.trackers.first { $0.tracker.name == n }?.uri }
            print("ZZ", s.name, uris.count, "of", s.asks.count, container.store.trackers.map(\.tracker.name))
            _ = await container.store.updateCheckin("evening", ["trackers": .set(.array(uris.map(JSONValue.string)))])
        }
        if s.paused { _ = await container.store.pauseCheckins(until: container.clock.now().addingTimeInterval(7 * 86400)) }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = s.dark ? .dark : .light
        window.traitOverrides.horizontalSizeClass = s.pad ? .regular : .compact
        if s.pad { window.traitOverrides.userInterfaceIdiom = .pad }
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.frame = CGRect(origin: .zero, size: size)
        window.makeKeyAndVisible()
        try await Task.sleep(for: .milliseconds(800))
        if s.route.isEmpty { container.router.openCheckin("evening", start: CheckinStart(card: s.card ? container.store.trackers.first { $0.tracker.name == s.asks[0] }?.uri : nil)) } else { container.router.open(address: s.route) }
        try await Task.sleep(for: .milliseconds(3500))
        let format = UIGraphicsImageRendererFormat()
        format.scale = s.pad ? 1 : 2
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try image.pngData()?.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a52-checkin/zz-\(s.name).png"))
        window.isHidden = true
    }
}
