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

        /// - Parameters:
        ///   - words: The app's launch arguments, a space in one as "%20".
        ///   - starts: Whether the app is ready before its window, as when Health woke it.
        init(_ words: String = "-fixture default", size: CGSize, shape: Shape, starts: Bool = true) async throws {
            let launch = words.split(separator: " ").map { String($0).replacingOccurrences(of: "%20", with: " ") }
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + launch))
            container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            if starts { await container.start() }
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

        /// A flow's page, else the place's.
        private var front: UIView {
            controllers.last { $0.presentedViewController != nil }?.presentedViewController?.view ?? window
        }

        /// The page in front that scrolls.
        var page: UIScrollView? {
            views(in: front).compactMap { $0 as? UIScrollView }
                .filter { !($0 is UITextView) && $0.window != nil && $0.bounds.height > 150 && $0.contentSize.height > $0.bounds.height }
                .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
        }

        /// The first field of the page in front.
        var field: (UIView & UITextInput)? {
            views(in: front).lazy.compactMap { $0 as? UIView & UITextInput }.first { $0.window != nil && $0.bounds.width > 40 }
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

    // MARK: The bar of tabs

    /// Filled for the place you are in and in outline for the others, from the
    /// first: also where the app was ready before its window (Health woke it).
    @Test func onlyTheTabYouAreInIsFilled() async throws {
        let stage = try await Stage(size: CGSize(width: 402, height: 874), shape: .narrow)
        func filled() -> [Bool] {
            (stage.places?.tabBar.items ?? []).map { $0.image.map { "\($0)".contains(".fill)") } ?? false }
        }
        try await stage.wait("one filled, of \(filled())") { filled() == [true, false, false, false, false] }
        stage.container.router.select(.friends)
        // The plus is the third, and never filled as a place is.
        try await stage.wait("the fourth filled, of \(filled())") { filled() == [false, false, false, true, false] }
    }

    /// The plus is a tab to the system and no place: pressed, its sheet opens
    /// over the page you are on, and the bar stays where it was (web D-76).
    @Test func thePlusOpensItsSheetAndIsNeverWhereYouAre() async throws {
        let stage = try await Stage(size: CGSize(width: 402, height: 874), shape: .narrow), router = stage.container.router
        router.select(.trackers)
        try await stage.wait("the bar") { router.phase == .ready && stage.places?.tabs.count == 5 && stage.places?.view.window != nil }
        let places = try #require(stage.places), plus = places.tabs[2]
        try await stage.wait("its sheet") {
            places.delegate?.tabBarController?(places, shouldSelectTab: plus) == false && router.overlays.presented?.kind == .add
        }
        #expect(router.overlays.open.count == 1, "asked again, it is still the one sheet")
        #expect(router.selectedTab == .trackers && places.selectedTab !== plus)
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
        // An iPad has no such window, and puts its bar somewhere else in one.
        guard shape != .wideButLow || UIDevice.current.userInterfaceIdiom == .phone else { return }
        let isBarSeen = !places.isTabBarHidden && bar.window != nil && !bar.isHidden && bar.alpha > 0
        #expect(isBarSeen == (shape != .wide))
        if isBarSeen {
            let at = bar.convert(bar.bounds, to: stage.window)
            #expect(at.minY > height / 2 && at.minY < height, "at the foot")
        }
        #expect(abs(places.view.bounds.width - (width - sidebar)) < 0.5, "the page has the rest")
    }

    /// The system's own bar, over the page until it hears that it is to be away:
    /// not there as the window is first laid out, there once it is narrow, and
    /// away again. The app is ready before its window, or draws one meanwhile.
    @Test(arguments: [true, false]) func theBarIsAwayFromTheFirstLayout(isReady: Bool) async throws {
        let wide = CGSize(width: 820, height: 1180), narrow = CGSize(width: 375, height: 1180)
        let stage = try await Stage(size: wide, shape: .wide, starts: isReady)
        // A page that isn't here yet has no tabs in a wide window, and so no bar.
        func isBarAway() -> Bool { stage.places?.isTabBarHidden ?? !isReady }
        stage.window.layoutIfNeeded()
        #expect(isBarAway(), "as it is first laid out")
        if !isReady {
            stage.become(narrow, .narrow)
            try await stage.wait("the bar of a page to come") { stage.places?.isTabBarHidden == false }
            stage.become(wide, .wide)
            try await stage.wait("no bar over a page to come") { isBarAway() }
            await stage.container.start()
        }
        try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.pageX == 232 }
        #expect(stage.places?.isTabBarHidden == true)
        for _ in 0..<2 {
            stage.become(narrow, .narrow)
            try await stage.wait("the bar") { stage.pageX == 0 && stage.places?.isTabBarHidden == false }
            stage.become(wide, .wide)
            try await stage.wait("no bar") { stage.pageX == 232 && stage.places?.isTabBarHidden == true }
        }
    }

    /// A page with a foot of its own has no bar under it: opened as the app
    /// starts, once it is up, or in a window that gets its bar later. Going
    /// back brings the bar.
    @Test(arguments: ["-route detail:Run", "-social -route /friends/groups"], [Shape.narrow, .wide])
    func aPagesOwnFootHasNoBarUnderIt(words: String, shape: Shape) async throws {
        let wide = CGSize(width: 820, height: 1180), narrow = CGSize(width: 375, height: 1180)
        let stage = try await Stage("-fixture default " + words, size: shape == .wide ? wide : narrow, shape: shape)
        let router = stage.container.router
        try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
        let route = router.currentPath
        for (size, shape) in [(narrow, Shape.narrow), (wide, .wide), (narrow, .narrow)] {
            stage.become(size, shape)
            try await Task.sleep(for: .milliseconds(700))
            try await stage.wait("no bar at \(route), \(shape)") {
                router.hasOwnFoot(router.selectedTab) == (shape == .narrow) && stage.places?.isTabBarHidden == true
            }
        }
        router.goBack()
        try await stage.wait("the bar after \(route)") { stage.places?.isTabBarHidden == false }
        router.open(address: route)
        try await stage.wait("no bar at \(route) again") { router.currentPath == route && stage.places?.isTabBarHidden == true }
    }

    /// At the largest text a window that its sidebar would leave no page is a
    /// narrow one, until the text is smaller or the window wider.
    @Test func theLargestTextHasASidebarOnlyWhereThePageHasRoom() async throws {
        #expect(!LargeTextWindow.isNarrow(width: 600, text: .extraExtraExtraLarge))
        #expect(LargeTextWindow.isNarrow(width: 600, text: .accessibilityMedium))
        #expect(!LargeTextWindow.isNarrow(width: 744, text: .accessibilityExtraExtraExtraLarge), "an iPad mini")
        let stage = try await Stage(size: CGSize(width: 600, height: 1000), shape: .wide)
        try await stage.wait("the sidebar") { stage.container.router.phase == .ready && stage.pageX == 232 }
        stage.window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        try await stage.wait("the bar of tabs") { stage.pageX == 0 }
        #expect(stage.window.traitCollection.horizontalSizeClass == .compact)
        stage.window.frame.size.width = 1000
        try await stage.wait("the wider sidebar") { stage.pageX == 332 }
        stage.window.frame.size.width = 600
        try await stage.wait("the bar of tabs again") { stage.pageX == 0 }
        stage.window.traitOverrides.preferredContentSizeCategory = .large
        try await stage.wait("the sidebar again") { stage.pageX == 232 }
    }

    /// SwiftUI makes the view that tells the window again as the app opens. The
    /// next one lets go of what the last one said.
    @Test func aWindowOpenedNarrowForItsTextIsWideWhenMadeSo() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene), told = LargeTextWindow.Told()
        window.frame = CGRect(x: 0, y: 0, width: 600, height: 1000)
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        window.isHidden = false
        defer { window.isHidden = true }
        let first = LargeTextWindow.Anchor(told), next = LargeTextWindow.Anchor(told)
        window.addSubview(first)
        window.addSubview(next)
        first.removeFromSuperview()
        window.updateTraitsIfNeeded()
        #expect(window.traitOverrides.contains(UITraitHorizontalSizeClass.self) && window.traitOverrides.horizontalSizeClass == .compact)
        window.frame.size.width = 1000
        next.setNeedsLayout()
        window.layoutIfNeeded()
        #expect(!window.traitOverrides.contains(UITraitHorizontalSizeClass.self))
    }

    // MARK: Crossing

    /// The page itself, where it was scrolled to: made narrower, then wide again.
    @Test(arguments: [
        "-fixture default -route /", "-fixture default -route /trackers", "-fixture default -route /trackers/board",
        "-fixture default -social -route /friends", "-fixture default -route /profile", "-fixture default -route /settings",
        "-fixture default -route detail:Run", "-fixture default -route history:Run", "-fixture default -route settings:Run",
        "-fixture default -social -route challenge:Autumn%20kilometres", "-fixture default -route /check-ins/evening",
        "-fixture default -route /trackers/new/all",
        "-fixture evening:4 -route /check-in/evening", "-fixture signed-out -route /", "-fixture signed-out -route /create-account",
        "-fixture first-run -route /",
    ])
    func theWindowKeepsItsPage(words: String) async throws {
        let wide = CGSize(width: 820, height: 500), narrow = CGSize(width: 375, height: 500)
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
        "-fixture signed-out -route /sign-in", "-fixture default -social -route challenge:Autumn%20kilometres",
        "-fixture default -route detail:Kitchen%20reno", "-fixture default -route settings:Run",
        "-fixture default -route /trackers/new/all?kind=books",
        "-fixture evening:5 -route /check-in/evening", "-fixture evening:0 -route /check-in/evening", "-fixture first-run -route /",
        "-fixture default -spaces -route /friends/groups/new-group", "-fixture default -social -route /profile/edit",
        "-fixture default -route /check-ins/evening",
    ])
    func theWindowKeepsWhatIsTyped(words: String) async throws {
        let wide = CGSize(width: 820, height: 1000), narrow = CGSize(width: 375, height: 1000)
        let stage = try await Stage(words, size: wide, shape: .wide)
        try await stage.wait("a field") { stage.field != nil }
        try await Task.sleep(for: .milliseconds(400))
        let field = try #require(stage.field)
        field.becomeFirstResponder()
        // A figure takes digits alone.
        field.insertText("7")
        try await Task.sleep(for: .milliseconds(200))
        let typed = Self.text(field)
        #expect(typed.contains("7"))
        for (size, shape) in [(narrow, Shape.narrow), (wide, .wide)] {
            stage.become(size, shape)
            try await Task.sleep(for: .milliseconds(600))
            #expect(field.window === stage.window, "\(words): the same field at \(size.width)")
            #expect(Self.text(field) == typed && field.isFirstResponder, "\(words): what was typed at \(size.width)")
        }
    }

    // MARK: The window's own buttons

    /// As iPadOS 27 says them: a window's three buttons, or its curve alone.
    @Test func onlyAWindowWithButtonsLeavesThemRoom() {
        let curve = CGSize(width: 22, height: 22)
        #expect(CGSize.windowControls(leading: CGSize(width: 66, height: 53), trailing: curve, safeTop: 10) == CGSize(width: 66, height: 43))
        #expect(CGSize.windowControls(leading: curve, trailing: curve, safeTop: 10) == .zero)
        #expect(CGSize.windowControls(leading: .zero, trailing: .zero, safeTop: 24) == .zero)
    }

    /// A page's first line begins under them and a bar's first button after
    /// them, each less the room it leaves anyway.
    @Test(arguments: [CGSize.zero, CGSize(width: 66, height: 43), CGSize(width: 10, height: 8)])
    func wordsStartClearOfTheButtons(_ controls: CGSize) throws {
        var line = CGPoint.zero, button = CGPoint.zero
        let page = ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Color.red.frame(width: 20, height: 20)
                    .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { line = $0 }
                Color.red.frame(width: 20, height: 20)
                    .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { button = $0 }
                    .startsAfterWindowControls(16).padding(.leading, 16)
            }
            .padding(.top, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .startsUnderWindowControls(12)
        .environment(\.windowControls, controls)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
        window.rootViewController = UIHostingController(rootView: page.ignoresSafeArea())
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        #expect(line.y == max(controls.height, 12))
        #expect(button.x == max(controls.width, 16))
    }
}
