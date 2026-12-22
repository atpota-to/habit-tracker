// Scratch, never committed: tall pictures of the check-in screens.
import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite(.serialized) struct ScratchCheckinShots {
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a53-checkins/tall/"

    private func launch(_ words: String, _ change: (AppContainer) async throws -> Void = { _ in }) async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let c = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone), notifications: PreviewNotifications(arguments.push))
        await c.start()
        for _ in 0..<150 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(20)) }
        await c.reminderSync.sync()
        try await change(c)
        return c
    }

    private func shoot(_ name: String, _ route: AppRoute, _ c: AppContainer, height: CGFloat, pad: Bool = false,
                       dark: Bool = false, type: DynamicTypeSize = .large) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let style: UIUserInterfaceStyle = dark ? .dark : .light
        let host = UIHostingController(rootView: RouteDestination(route: route)
            .environment(\.layoutMode, pad ? .desktop : .phone)
            .environment(\.mainColumnFrame, MainColumnFrame())
            .environment(\.pageColorScheme, dark ? .dark : .light)
            .appEnvironment(c).dynamicTypeSize(type))
        host.safeAreaRegions = []
        window.overrideUserInterfaceStyle = style
        window.rootViewController = host
        window.frame = CGRect(x: 0, y: 0, width: pad ? 940 : 402, height: height)
        window.isHidden = false
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(900))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        if type == .accessibility5, let scroller = Self.scroller(in: host.view) {
            // A layer this tall isn't drawn: a screen at a time.
            var y: CGFloat = 0, i = 0
            while y < scroller.contentSize.height, i < 12 {
                scroller.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                try await Task.sleep(for: .milliseconds(150))
                let image = UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in
                    host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
                }
                try #require(image.pngData()).write(to: URL(filePath: Self.out + name + "-\(i).png"))
                y += height
                i += 1
            }
            return
        }
        let image = UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in
            host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
        }
        try #require(image.pngData()).write(to: URL(filePath: Self.out + name + ".png"))
    }

    private static func scroller(in view: UIView) -> UIScrollView? {
        if let found = view as? UIScrollView { return found }
        for child in view.subviews { if let found = scroller(in: child) { return found } }
        return nil
    }

    private func schedule(_ c: AppContainer, _ value: JSONValue) async {
        await c.store.updateCheckin("evening", ["schedule": .set(value)])
    }

    @Test func setup() async throws {
        let c = try await launch("-fixture default")
        try await shoot("evening-phone-light", .checkinSetup(id: "evening"), c, height: 2700)
        try await shoot("evening-phone-dark", .checkinSetup(id: "evening"), c, height: 2700, dark: true)
        try await shoot("evening-pad-light", .checkinSetup(id: "evening"), c, height: 2700, pad: true)
        try await shoot("evening-pad-dark", .checkinSetup(id: "evening"), c, height: 2700, pad: true, dark: true)
        try await shoot("evening-phone-ax5", .checkinSetup(id: "evening"), c, height: 1500, type: .accessibility5)
        try await shoot("new-pad-light", .checkinSetup(id: "new"), c, height: 1900, pad: true)
        await schedule(c, ["kind": "count", "count": 2, "period": "week"])
        try await shoot("count-phone", .checkinSetup(id: "evening"), c, height: 2700)
        try await shoot("count-pad", .checkinSetup(id: "evening"), c, height: 2700, pad: true)
        try await shoot("count-phone-ax5", .checkinSetup(id: "evening"), c, height: 1500, type: .accessibility5)
        await schedule(c, ["kind": "times", "count": 4, "days": [1, 2, 3]])
        try await shoot("four-times-phone", .checkinSetup(id: "evening"), c, height: 2700)
        try await shoot("mood-phone", .checkinSetup(id: "mood-sample"), c, height: 2000)
        try await shoot("mood-phone-ax5", .checkinSetup(id: "mood-sample"), c, height: 1500, type: .accessibility5)
        try await shoot("mood-pad-dark", .checkinSetup(id: "mood-sample"), c, height: 2000, pad: true, dark: true)
        try await shoot("gone-phone", .checkinSetup(id: "nowhere"), c, height: 700)
    }

    @Test func push() async throws {
        for push in ["default", "denied"] {
            let c = try await launch("-fixture default -push \(push)")
            try await shoot("evening-phone-\(push)", .checkinSetup(id: "evening"), c, height: 2700)
        }
    }

    @Test func list() async throws {
        let c = try await launch("-fixture default")
        try await shoot("list-pad-light", .checkins, c, height: 900, pad: true)
        try await shoot("list-pad-dark", .checkins, c, height: 900, pad: true, dark: true)
        try await shoot("list-phone-dark", .checkins, c, height: 1000, dark: true)
        try await shoot("list-phone-ax5", .checkins, c, height: 1500, type: .accessibility5)
        _ = await c.store.pauseCheckins(until: c.clock.now().addingTimeInterval(7 * 86400))
        try await shoot("list-paused-phone", .checkins, c, height: 1000)
        let none = try await launch("-fixture no-checkins")
        try await shoot("list-none-phone", .checkins, none, height: 900)
        try await shoot("list-none-pad", .checkins, none, height: 900, pad: true)
        for i in 1...32 { _ = await none.store.createCheckin(name: "Check-in \(i)") }
        try await shoot("new-full-phone", .checkinSetup(id: "new"), none, height: 700)
        try await shoot("list-full-phone", .checkins, none, height: 2900)
        for load in ["hold", "fail"] {
            let c = try await launch("-fixture default -cold -first-load \(load)")
            try await shoot("list-\(load)-phone", .checkins, c, height: 800)
            try await shoot("evening-\(load)-phone", .checkinSetup(id: "evening"), c, height: 800)
        }
        let off = try await launch("-fixture default -cold -offline")
        try await shoot("list-offline-phone", .checkins, off, height: 800)
        try await shoot("evening-offline-phone", .checkinSetup(id: "evening"), off, height: 800)
        let warm = try await launch("-fixture default -offline")
        try await shoot("list-offline-warm-phone", .checkins, warm, height: 1000)
    }
}
