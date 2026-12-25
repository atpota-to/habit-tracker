// The app in windows of every width and shape (docs/ios/port/
// 10-design-system.md §6.1, 11-screens-home-checkin.md §2.3): which frame each
// gets, and that a window made narrower, or wider, keeps the page it is on,
// where it was scrolled to, and the field being typed in with its words.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct WindowSizeTests {
    /// A window, and what an iPad or an iPhone calls it.
    enum Shape {
        case wide, narrow, wideButLow

        var classes: (width: UIUserInterfaceSizeClass, height: UIUserInterfaceSizeClass) {
            switch self {
            case .wide: (.regular, .regular)
            case .narrow: (.compact, .regular)
            // The largest iPhones on their side.
            case .wideButLow: (.regular, .compact)
            }
        }
    }

    @MainActor private final class Stage {
        let container: AppContainer
        let window: UIWindow

        /// - Parameter words: The app's launch arguments, a space in one as "%20".
        init(_ words: String = "-fixture default", size: CGSize, shape: Shape) async throws {
            let launch = words.split(separator: " ").map { String($0).replacingOccurrences(of: "%20", with: " ") }
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + launch))
            container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            await container.start()
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            window.traitOverrides.userInterfaceIdiom = shape == .wideButLow ? .phone : .pad
            become(size, shape)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
        }

        isolated deinit { window.isHidden = true }

        func become(_ size: CGSize, _ shape: Shape) {
            window.traitOverrides.horizontalSizeClass = shape.classes.width
            window.traitOverrides.verticalSizeClass = shape.classes.height
            window.frame = CGRect(origin: .zero, size: size)
        }

        func wait(_ what: String, _ isDone: () -> Bool) async throws {
            for _ in 0..<500 where !isDone() { try await Task.sleep(for: .milliseconds(20)) }
            try #require(isDone(), "\(what), in \(window.bounds.size), at \(container.router.currentPath)")
        }

        /// The place's own tab controller, and where its page starts.
        var places: UITabBarController? { controllers.lazy.compactMap { $0 as? UITabBarController }.first }
        var pageX: CGFloat? { places.map { $0.view.convert($0.view.bounds, to: window).minX } }

        /// The page in front that scrolls: a flow's, else the place's.
        var page: UIScrollView? {
            let front = controllers.last { $0.presentedViewController != nil }?.presentedViewController
            return views(in: front?.view ?? window).compactMap { $0 as? UIScrollView }
                .filter { !($0 is UITextView) && $0.window != nil && $0.bounds.height > 300 && $0.contentSize.height > $0.bounds.height }
                .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
        }

        /// A field on screen, by its prompt or its label's words.
        func field(_ words: String) -> (UIView & UITextInput)? {
            views(in: window).lazy.compactMap { $0 as? UIView & UITextInput }.first {
                let prompt = ($0 as? UITextField)?.placeholder ?? ""
                return $0.window != nil && (prompt.contains(words) || ($0.accessibilityLabel ?? "").contains(words))
            }
        }

        private var controllers: [UIViewController] {
            func all(_ controller: UIViewController) -> [UIViewController] {
                [controller] + controller.children.flatMap(all) + (controller.presentedViewController.map(all) ?? [])
            }
            return window.rootViewController.map(all) ?? []
        }

        private func views(in view: UIView) -> [UIView] { [view] + view.subviews.flatMap { views(in: $0) } }
    }

    private static func text(_ field: UIView & UITextInput) -> String {
        field.textRange(from: field.beginningOfDocument, to: field.endOfDocument).flatMap { field.text(in: $0) } ?? ""
    }

    // MARK: Which frame

    @Test func aRegularWidthIsTheIPadsUnlessItIsLow() {
        #expect(LayoutMode(width: .regular, height: .regular) == .desktop)
        #expect(LayoutMode(width: .compact, height: .regular) == .phone)
        #expect(LayoutMode(width: .compact, height: .compact) == .phone)
        #expect(LayoutMode(width: .regular, height: .compact) == .phone, "the largest iPhones on their side")
        #expect(LayoutMode(width: nil, height: nil) == .phone)
    }

    /// iPad windows from the narrowest to a 13-inch's own, and the largest
    /// iPhone both ways up: the bar of tabs, or the sidebar, never both.
    @Test(arguments: [
        (320, 700, Shape.narrow), (375, 1000, .narrow), (507, 1000, .narrow), (600, 1000, .wide), (678, 1000, .wide),
        (820, 1180, .wide), (981, 1000, .wide), (1376, 1032, .wide), (440, 956, .narrow), (956, 440, .wideButLow),
    ])
    func oneWayAbout(width: CGFloat, height: CGFloat, shape: Shape) async throws {
        let stage = try await Stage(size: CGSize(width: width, height: height), shape: shape)
        let sidebar = shape == .wide ? DesignMetrics.Size.sidebarW : 0
        try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.pageX == sidebar }
        let places = try #require(stage.places), bar = places.tabBar
        let isBarSeen = !places.isTabBarHidden && bar.window != nil && !bar.isHidden && bar.alpha > 0
        #expect(isBarSeen == (shape != .wide))
        if isBarSeen {
            let at = bar.convert(bar.bounds, to: stage.window)
            #expect(at.minY > height / 2 && at.minY < height, "at the foot")
        }
        #expect((stage.page ?? places.view).bounds.width == width - sidebar)
    }

    // MARK: Crossing

    /// The page itself, where it was scrolled to: made narrower, then wide again.
    @Test(arguments: [
        "-fixture default -route /", "-fixture default -route /trackers", "-fixture default -route /trackers/board",
        "-social -route /friends", "-fixture default -route /profile", "-fixture default -route /settings",
        "-fixture default -route detail:Run", "-fixture default -route history:Run", "-fixture default -route settings:Run",
        "-social -route challenge:Autumn%20kilometres", "-fixture default -route /check-ins/evening",
        "-fixture default -route /trackers/new/all", "-fixture default -route /friends/groups/new",
        "-fixture evening:4 -route /check-in/evening", "-fixture signed-out -route /", "-fixture signed-out -route /create-account",
        "-fixture first-run -route /",
    ])
    func theWindowKeepsItsPage(words: String) async throws {
        let wide = CGSize(width: 820, height: 640), narrow = CGSize(width: 375, height: 640)
        let stage = try await Stage(words, size: wide, shape: .wide)
        try await stage.wait("a page that scrolls") { stage.page != nil }
        try await Task.sleep(for: .milliseconds(400))
        let page = try #require(stage.page)
        page.setContentOffset(CGPoint(x: 0, y: 60 - page.adjustedContentInset.top), animated: false)
        for (size, shape) in [(narrow, Shape.narrow), (wide, .wide)] {
            stage.become(size, shape)
            try await stage.wait("the page at its new width") { page.window != nil && page.bounds.width <= size.width }
            try await Task.sleep(for: .milliseconds(300))
            #expect(page.window === stage.window, "\(words): the same page at \(size.width)")
            #expect(page.contentOffset.y + page.adjustedContentInset.top > 20, "\(words): where it was scrolled to at \(size.width)")
        }
    }

    /// A field with words in it, and the keyboard.
    @Test(arguments: [
        ("-fixture signed-out -route /sign-in", "andle"), ("-social -route challenge:Autumn%20kilometres", "note"),
        ("-fixture default -route detail:Kitchen%20reno", "step"), ("-fixture default -route settings:Run", "Name"),
        ("-fixture default -route /trackers/new/all", "Name"), ("-fixture evening:5 -route /check-in/evening", "garden"),
        ("-fixture first-run -route /", "dea"), ("-fixture default -route /friends/groups/new-group", "ame"),
    ])
    func theWindowKeepsWhatIsTyped(words: String, prompt: String) async throws {
        let wide = CGSize(width: 820, height: 1000), narrow = CGSize(width: 375, height: 1000)
        let stage = try await Stage(words, size: wide, shape: .wide)
        try await stage.wait("a field called \(prompt)") { stage.field(prompt) != nil }
        let field = try #require(stage.field(prompt))
        field.becomeFirstResponder()
        field.insertText("Peas")
        try await Task.sleep(for: .milliseconds(200))
        let typed = Self.text(field)
        #expect(typed.contains("Peas"))
        for (size, shape) in [(narrow, Shape.narrow), (wide, .wide)] {
            stage.become(size, shape)
            try await Task.sleep(for: .milliseconds(600))
            #expect(field.window === stage.window, "\(words): the same field at \(size.width)")
            #expect(Self.text(field) == typed && field.isFirstResponder, "\(words): what was typed at \(size.width)")
        }
    }
}
