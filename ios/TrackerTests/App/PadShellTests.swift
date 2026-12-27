// The iPad's frame in a window of any width (docs/ios/port/
// 11-screens-home-checkin.md §2.3): the sidebar has the four places and nothing
// on the page opens it, so it can never be out of reach. And each place has its
// own pages, as UIKit has them: a router with the right paths is not enough.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct PadShellTests {
    @MainActor private final class Stage {
        let container = AppContainer.preview()
        let window: UIWindow
        private(set) var places: UITabBarController?

        init(width: CGFloat) async throws {
            await container.start()
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: width, height: 1000)
            window.traitOverrides.horizontalSizeClass = .regular
            window.traitOverrides.userInterfaceIdiom = .pad
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            try await wait("the shell") {
                places = Self.first(UITabBarController.self, in: window.rootViewController)
                return places != nil && container.router.phase == .ready && page.width > 0
            }
        }

        isolated deinit { window.isHidden = true }

        /// Where the place you are in is drawn.
        var page: CGRect { places.map { $0.view.convert($0.view.bounds, to: window) } ?? .zero }

        /// The pages of the place on screen, its own among them.
        var pages: Int? {
            guard let places, let shown = places.selectedViewController else { return nil }
            return Self.first(UINavigationController.self, in: shown)?.viewControllers.count
        }

        func wait(_ what: String, _ isDone: () -> Bool) async throws {
            for _ in 0..<500 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
            #expect(isDone(), "\(what): \(page), \(pages ?? -1) pages, \(container.router.currentPath)")
        }

        private static func first<Kind: UIViewController>(_ kind: Kind.Type, in controller: UIViewController?) -> Kind? {
            guard let controller else { return nil }
            return controller as? Kind ?? controller.children.lazy.compactMap { first(kind, in: $0) }.first
        }
    }

    /// The narrowest window that is still the iPad's layout, an iPad mini upright,
    /// and an 11-inch both ways.
    @Test(arguments: [600, 680, 744, 820, 1180] as [CGFloat])
    func theSidebarIsBesideThePage(width: CGFloat) async throws {
        let stage = try await Stage(width: width)
        #expect(stage.window.bounds.width == width)
        try await stage.wait("beside the sidebar") { abs(stage.page.minX - DesignMetrics.Size.sidebarW) < 1 && abs(stage.page.maxX - width) < 1 }
        #expect(stage.page.width >= 320, "the page has room")
        let places = try #require(stage.places), bar = places.tabBar
        #expect(places.isTabBarHidden, "the sidebar is the only way about")
        // An iPad takes the bar off the page; an iPhone leaves it there, out of sight.
        #expect(bar.window == nil || bar.isHidden || bar.alpha == 0 || bar.convert(bar.bounds, to: stage.window).minY >= stage.window.bounds.maxY)
    }

    /// A page open under one place is not under the next, and is there again.
    @Test func eachPlaceKeepsItsOwnPages() async throws {
        let stage = try await Stage(width: 820), router = stage.container.router
        router.open(address: "/settings")
        try await stage.wait("Settings over You") { router.selectedTab == .you && stage.pages == 2 }
        router.select(.friends)
        try await stage.wait("Friends alone") { router.selectedTab == .friends && stage.pages == 1 }
        router.open(address: "/friends/groups")
        try await stage.wait("Groups over Friends") { router.selectedTab == .friends && stage.pages == 2 }
        router.select(.trackers)
        try await stage.wait("Trackers alone") { router.selectedTab == .trackers && stage.pages == 1 }
        router.select(.you)
        try await stage.wait("Settings as it was left") { router.currentPath == "/settings" && stage.pages == 2 }
        router.select(.friends)
        try await stage.wait("Groups as it was left") { router.currentPath == "/friends/groups" && stage.pages == 2 }
    }
}
