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
        init(_ words: String = "-fixture default", size: CGSize, shape: Shape, starts: Bool = true, text: UIContentSizeCategory? = nil, idiom: UIUserInterfaceIdiom? = nil) async throws {
            let launch = words.split(separator: " ").map { String($0).replacingOccurrences(of: "%20", with: " ") }
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + launch))
            container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            if starts { await container.start() }
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            window.traitOverrides.userInterfaceIdiom = idiom ?? (shape == .wideButLow ? .phone : .pad)
            become(size, shape)
            if let text { window.traitOverrides.preferredContentSizeCategory = text }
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

    /// Counts the frames in which something is so.
    @MainActor private final class Frames: NSObject {
        private(set) var seen = 0, hits = 0
        private let isSo: () -> Bool
        private var link: CADisplayLink?

        init(_ isSo: @escaping () -> Bool) {
            self.isSo = isSo
            super.init()
            link = CADisplayLink(target: self, selector: #selector(count))
            link?.add(to: .main, forMode: .common)
        }

        func stop() { link?.invalidate() }

        @objc private func count() {
            seen += 1
            if isSo() { hits += 1 }
        }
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
        try await stage.wait("one filled, of \(filled())") { filled() == [true, false, false, false] }
        stage.container.router.select(.friends)
        try await stage.wait("the third filled, of \(filled())") { filled() == [false, false, true, false] }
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
    /// not there as the window is first laid out, nor in a frame of the launch,
    /// there once the window is narrow, and away again.
    @Test(arguments: [true, false]) func theBarIsAwayFromTheFirstFrame(isReady: Bool) async throws {
        let wide = CGSize(width: 820, height: 1180), narrow = CGSize(width: 375, height: 1180)
        let stage = try await Stage(size: wide, shape: .wide, starts: isReady)
        let frames = Frames { [weak stage] in stage?.places.map { $0.view.window != nil && !$0.isTabBarHidden } ?? false }
        defer { frames.stop() }
        stage.window.layoutIfNeeded()
        // Without tabs there is no bar either.
        #expect(stage.places?.isTabBarHidden != false, "as it is first laid out")
        if !isReady {
            try await Task.sleep(for: .milliseconds(300))
            await stage.container.start()
        }
        try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.pageX == 232 }
        try await Task.sleep(for: .milliseconds(500))
        #expect(frames.seen > 5 && frames.hits == 0, "the bar in \(frames.hits) of \(frames.seen) frames")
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
            #expect(router.hasOwnFoot(router.selectedTab) == (shape == .narrow))
            #expect(stage.places?.isTabBarHidden == true, "\(route), \(shape)")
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

    // PROBES
    private static let wide = CGSize(width: 820, height: 1180), narrow = CGSize(width: 375, height: 800)

    @MainActor private func bar(_ stage: Stage) -> String {
        guard let places = stage.places else { return "no tabs" }
        let bar = places.tabBar
        let at = bar.convert(bar.bounds, to: stage.window)
        let seen = !places.isTabBarHidden && bar.window != nil && !bar.isHidden && bar.alpha > 0 && at.minY < stage.window.bounds.maxY - 10
        return "hidden=\(places.isTabBarHidden) seen=\(seen) y=\(Int(at.minY)) pageX=\(Int(stage.pageX ?? -1)) inset=\(places.selectedViewController.map { Int($0.view.safeAreaInsets.bottom) } ?? -1)"
    }

    @MainActor private func filled(_ stage: Stage) -> String {
        (stage.places?.tabBar.items ?? []).map { $0.image.map { "\($0)".contains(".fill)") ? "F" : "o" } ?? "-" }.joined()
    }

    @MainActor private func shoot(_ stage: Stage, _ name: String) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: stage.window.bounds.size, format: format).image { _ in
            stage.window.drawHierarchy(in: stage.window.bounds, afterScreenUpdates: true)
        }
        try? image.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/bar-check/shots/\(name).png"))
    }

    @Test func probeFeet() async throws {
        for idiom in [UIUserInterfaceIdiom.pad, .phone] {
            for route in ["detail:Run", "/friends/groups"] {
                for startsWide in [false, true] {
                    let name = "\(idiom == .pad ? "pad" : "phone")-\(route == "detail:Run" ? "run" : "groups")-\(startsWide ? "crossed" : "launched")"
                    let stage = try await Stage("-fixture default -social -route " + route, size: startsWide ? Self.wide : Self.narrow, shape: startsWide ? .wide : .narrow, idiom: idiom)
                    let router = stage.container.router
                    try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                    try await Task.sleep(for: .milliseconds(1500))
                    if startsWide { stage.become(Self.narrow, .narrow) }
                    try await Task.sleep(for: .milliseconds(1500))
                    print("PROBE feet \(name) foot=\(router.hasOwnFoot(router.selectedTab)) \(bar(stage))")
                    shoot(stage, name)
                    router.goBack()
                    try await Task.sleep(for: .milliseconds(1500))
                    print("PROBE feet \(name) back \(router.currentPath) \(bar(stage))")
                    router.open(address: "/friends/groups")
                    try await Task.sleep(for: .milliseconds(1500))
                    print("PROBE feet \(name) again \(router.currentPath) foot=\(router.hasOwnFoot(router.selectedTab)) \(bar(stage))")
                }
            }
        }
    }

    /// The frames with a bar in them, from before the window is up.
    @Test func probeFirstFrames() async throws {
        for (name, starts, route, wait) in [("warm", true, "/", 0), ("cold", false, "/", 0), ("cold", false, "detail:Run", 0), ("cold late", false, "/", 400), ("cold late", false, "/friends", 400), ("warm", true, "/friends", 0)] {
            var told = ""
            let frames = Frames {
                let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                func all(_ c: UIViewController) -> [UIViewController] { [c] + c.children.flatMap(all) }
                let bars = windows.filter { !$0.isHidden && $0.traitOverrides.contains(UITraitHorizontalSizeClass.self) }.compactMap(\.rootViewController).flatMap(all).compactMap { $0 as? UITabBarController }
                guard let tabs = bars.first else { told += "."; return false }
                let isSeen = !tabs.isTabBarHidden && tabs.view.window != nil
                told += isSeen ? "S" : tabs.isTabBarHidden ? "h" : "w"
                return isSeen
            }
            let stage = try await Stage("-fixture default -social -route " + route, size: Self.wide, shape: .wide, starts: starts)
            if wait > 0 { try await Task.sleep(for: .milliseconds(wait)) }
            if !starts { await stage.container.start() }
            try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.pageX == 232 }
            try await Task.sleep(for: .milliseconds(400))
            let router = stage.container.router
            for place in [Place.friends, .you, .home] { told += "|"; router.select(place); try await Task.sleep(for: .milliseconds(300)) }
            frames.stop()
            print("PROBE first \(name) \(route) \(wait): \(frames.hits) of \(frames.seen): \(told)")
        }
    }

    @Test func probeNarrow2() async throws {
        let ax = UIContentSizeCategory.accessibilityExtraExtraExtraLarge, xl = UIContentSizeCategory.extraExtraExtraLarge
        for (screen, width, text, dark, end) in [
            ("landing", 600, xl, false, false), ("landing", 680, xl, false, false), ("landing", 749, xl, true, false), ("landing", 820, xl, false, false),
            ("group", 600, .large, true, false), ("group", 600, xl, true, false), ("group", 749, xl, false, false), ("group", 749, .large, true, false), ("group", 820, ax, true, true),
            ("tracker", 600, xl, true, false), ("tracker", 600, .large, true, false), ("tracker", 600, xl, false, false), ("tracker", 749, xl, false, false),
            ("tracker", 320, ax, true, true), ("tracker", 375, ax, false, true), ("tracker", 375, .large, false, true), ("tracker", 820, ax, false, true),
        ] as [(String, CGFloat, UIContentSizeCategory, Bool, Bool)] {
            let words = screen == "landing" ? "-fixture signed-out -route /" : screen == "group" ? "-fixture default -spaces -social -route /friends/groups/new-group" : "-fixture default -route /trackers/new?kind=books"
            let stage = try await Stage(words, size: CGSize(width: width, height: screen == "landing" ? 2200 : 1400), shape: width < 580 ? .narrow : .wide, text: text)
            if dark { stage.window.overrideUserInterfaceStyle = .dark }
            try await Task.sleep(for: .milliseconds(1100))
            if screen == "group", let field = stage.field {
                field.becomeFirstResponder()
                field.insertText("Straßenbahnhaltestellenfreunde")
                try await Task.sleep(for: .milliseconds(500))
            }
            if end, let page = stage.page {
                page.setContentOffset(CGPoint(x: 0, y: page.contentSize.height - page.bounds.height + page.adjustedContentInset.bottom), animated: false)
                try await Task.sleep(for: .milliseconds(400))
            }
            let front: UIView = stage.window.rootViewController?.presentedViewController?.view ?? stage.window
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: front.bounds.size, format: format).image { _ in front.drawHierarchy(in: front.bounds, afterScreenUpdates: true) }
            let size = text == ax ? "ax" : text == xl ? "xl" : "std"
            try image.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/bar-check/narrow/2-\(screen)-\(Int(width))-\(size)\(dark ? "-dark" : "")\(end ? "-end" : "").png"))
        }
    }

    @Test(arguments: ["landing", "group", "tracker"]) func probeNarrow(screen: String) async throws {
        for largest in [false, true] {
            for dark in [false, true] {
                let widths: [CGFloat] = dark ? [600, 1000] : [320, 375, 507, 580, 620, 680, 720, 747, 749, 820, 981, 1180, 1376]
                for width in widths {
                    let shape: Shape = width < 580 ? .narrow : .wide
                    let words = screen == "landing" ? "-fixture signed-out -route /" : screen == "group" ? "-fixture default -spaces -social -route /friends/groups/new-group" : "-fixture default -route /trackers/new?kind=books"
                    let stage = try await Stage(words, size: CGSize(width: width, height: screen == "landing" ? 2200 : 1400), shape: shape, text: largest ? .accessibilityExtraExtraExtraLarge : .large)
                    if dark { stage.container.theme.sample = .dark; stage.window.overrideUserInterfaceStyle = .dark }
                    try await Task.sleep(for: .milliseconds(1100))
                    if screen == "group", let field = stage.field {
                        field.becomeFirstResponder()
                        field.insertText("Donaudampfschifffahrtsgesellschaftskapitänsmützen am Sonntagvormittag")
                        try await Task.sleep(for: .milliseconds(500))
                    }
                    let name = "\(screen)-\(largest ? "ax" : "std")-\(dark ? "dark" : "light")-\(String(format: "%04d", Int(width)))"
                    let front = stage.window.rootViewController?.presentedViewController?.view ?? stage.window
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    let image = UIGraphicsImageRenderer(size: front.bounds.size, format: format).image { _ in front.drawHierarchy(in: front.bounds, afterScreenUpdates: true) }
                    try image.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/bar-check/narrow/\(name).png"))
                }
            }
        }
    }

    /// For the iPad's one turn: the crossing with a page's own foot, and pictures.
    @Test(arguments: [0, 1]) func probePad(mode: Int) async throws {
        let run = "/profile/did:plc:preview7harness7fixturez/to.atpota.tracker.number/3mr2t7k2s22k2"
        for route in [run, "/settings"] {
            for how in ["warm", "cold"] {
                for ms in [40, 900] {
                    let stage = try await Stage("-fixture default -social -route " + route, size: Self.wide, shape: .wide, starts: how != "cold")
                    let router = stage.container.router, name = "\(how) \(route.suffix(8)) \(ms)"
                    var isWide = true
                    func say(_ what: String) async throws {
                        try await Task.sleep(for: .milliseconds(900))
                        let wanted = !isWide && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
                        print("PROBE pad m\(mode) \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(name) \(what) at \(router.currentPath.suffix(16)) wants=\(wanted) \(now) \(filled(stage))")
                        if ms == 900 { shoot(stage, "ipad-m\(mode)-\(how)-\(route.suffix(8).replacingOccurrences(of: "/", with: ""))-\(what)") }
                    }
                    func cross() { isWide.toggle(); stage.become(isWide ? Self.wide : Self.narrow, isWide ? .wide : .narrow) }
                    if how == "cold" { Task { await stage.container.start() } }
                    try await Task.sleep(for: .milliseconds(ms))
                    cross()
                    try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                    try await say("crossed")
                    router.goBack()
                    try await say("back")
                    router.open(address: "/friends/groups")
                    try await say("groups")
                    cross()
                    try await say("wide")
                    cross()
                    try await say("narrow")
                    router.goBack()
                    try await say("friends")
                    router.select(.home)
                    try await say("home")
                }
            }
        }
    }

    /// Every way in and across, and whether the bar is where the narrow layout has one.
    @Test(arguments: [0]) func probeMatrix(mode: Int) async throws {
        var checked = 0, bad = 0
        func check(_ what: String, _ stage: Stage, ms: Int = 900) async throws {
            try await Task.sleep(for: .milliseconds(ms))
            let router = stage.container.router
            guard router.phase == .ready, router.flow == nil else { return }
            let isWide = stage.window.traitCollection.horizontalSizeClass == .regular
            let wanted = !isWide && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
            checked += 1
            if !now.contains("seen=\(wanted)") { bad += 1; print("PROBE m\(mode) BAD \(what) at \(router.currentPath.suffix(24)) wants=\(wanted) \(now)") }
        }
        let run = "/profile/did:plc:preview7harness7fixturez/to.atpota.tracker.number/3mr2t7k2s22k2"
        for startsWide in [true, false] {
            for route in [run, "/friends/groups", "/settings"] {
                for how in ["warm", "link", "cold"] {
                    for ms in [0, 40, 700] {
                        let stage = try await Stage("-fixture default -social" + (how == "link" ? "" : " -route " + route), size: startsWide ? Self.wide : Self.narrow, shape: startsWide ? .wide : .narrow, starts: how != "cold")
                        let router = stage.container.router, name = "\(startsWide ? "wide" : "narrow") \(how) \(route.suffix(14)) \(ms)"
                        if how == "cold" { Task { await stage.container.start() } }
                        if how == "link" { router.open(address: route) }
                        if ms > 0 { try await Task.sleep(for: .milliseconds(ms)) }
                        if ms == 700 { try await check(name + " launched", stage, ms: 300) }
                        var isWide = startsWide
                        func cross() { isWide.toggle(); stage.become(isWide ? Self.wide : Self.narrow, isWide ? .wide : .narrow) }
                        cross()
                        try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                        try await check(name + " crossed", stage)
                        router.goBack()
                        try await check(name + " back", stage)
                        cross()
                        try await check(name + " crossed again", stage)
                        router.select(.you)
                        try await check(name + " you", stage, ms: 500)
                    }
                }
            }
        }
        print("PROBE m\(mode) launches: \(bad) bad of \(checked)")
    }

    /// Crossed under a flow, whose cover hides the places; and with the text made larger.
    @Test(arguments: [0, 1]) func probeFlows(mode: Int) async throws {
        for startsWide in [true, false] {
            for route in ["/", "detail:Run", "/friends/groups"] {
                for flow in ["/trackers/new", "/check-in/evening"] {
                    let stage = try await Stage("-fixture default -social -route " + route, size: startsWide ? Self.wide : Self.narrow, shape: startsWide ? .wide : .narrow, starts: false)
                    await stage.container.start()
                    let router = stage.container.router
                    var isWide = startsWide
                    func say(_ what: String) {
                        let wanted = !isWide && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
                        print("PROBE m\(mode) flow \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(isWide ? "wide" : "narrow") \(route) \(flow) \(what) at \(router.currentPath.suffix(20)) wants=\(wanted) \(now)")
                    }
                    func cross() { isWide.toggle(); stage.become(isWide ? Self.wide : Self.narrow, isWide ? .wide : .narrow) }
                    try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                    try await Task.sleep(for: .milliseconds(700))
                    router.open(address: flow)
                    try await Task.sleep(for: .milliseconds(1200))
                    cross()
                    try await Task.sleep(for: .milliseconds(700))
                    router.goBack()
                    try await stage.wait("the flow down") { router.flow == nil && !router.isCoverUp }
                    try await Task.sleep(for: .milliseconds(700))
                    say("left")
                    router.select(.friends)
                    try await Task.sleep(for: .milliseconds(500))
                    say("friends")
                    cross()
                    try await Task.sleep(for: .milliseconds(900))
                    say("crossed")
                }
            }
        }
        for route in ["detail:Run", "/"] {
            let stage = try await Stage("-fixture default -social -route " + route, size: CGSize(width: 600, height: 1000), shape: .wide, starts: false)
            await stage.container.start()
            let router = stage.container.router
            for text in [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge, .large, .accessibilityExtraExtraExtraLarge] {
                stage.window.traitOverrides.preferredContentSizeCategory = text
                try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                try await Task.sleep(for: .milliseconds(1200))
                let wanted = text != .large && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
                print("PROBE m\(mode) text \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(text == .large ? "large" : "largest") \(route) wants=\(wanted) \(now)")
            }
        }
    }

    /// The frames the bar is in as an ordinary page with a foot comes and goes, and at a crossing.
    @Test(arguments: [0, 1]) func probeFrames(mode: Int) async throws {
        for how in ["cold", "warm"] {
            let stage = try await Stage("-fixture default -social -route detail:Run", size: Self.narrow, shape: .narrow, starts: how == "warm")
            let router = stage.container.router
            func film(_ what: String, _ act: () async -> Void) async throws {
                let frames = Frames { [weak stage] in stage?.places.map { $0.view.window != nil && !$0.isTabBarHidden } ?? false }
                await act()
                try await Task.sleep(for: .milliseconds(1000))
                frames.stop()
                print("PROBE m\(mode) \(how) \(what): the bar in \(frames.hits) of \(frames.seen) frames, foot=\(router.hasOwnFoot(router.selectedTab))")
            }
            try await film("launch") { await stage.container.start() }
            try await film("back") { router.goBack() }
            try await film("groups") { router.open(address: "/friends/groups") }
            try await film("to wide") { stage.become(Self.wide, .wide) }
            try await film("to narrow") { stage.become(Self.narrow, .narrow) }
            try await film("back") { router.goBack() }
        }
    }

    @Test func probeLargeTextAtLaunch() async throws {
        for starts in [true, false] {
            for width in [600.0, 700, 820] {
                let stage = try await Stage(size: CGSize(width: width, height: 1000), shape: .wide, starts: starts, text: .accessibilityExtraExtraExtraLarge)
                if !starts { try await Task.sleep(for: .milliseconds(300)); print("PROBE large booting \(width) \(bar(stage))"); await stage.container.start() }
                try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.places != nil }
                try await Task.sleep(for: .milliseconds(1500))
                print("PROBE large starts=\(starts) \(width) \(bar(stage)) \(filled(stage)) class=\(stage.window.traitCollection.horizontalSizeClass.rawValue)")
            }
        }
    }

    @Test func probeCrossAtOnce() async throws {
        for starts in [true, false] {
            for ms in [0, 1, 16, 33, 50, 80, 120, 200, 400] {
                for toNarrow in [true, false] {
                    let stage = try await Stage(size: toNarrow ? Self.wide : Self.narrow, shape: toNarrow ? .wide : .narrow, starts: starts)
                    if !starts { Task { await stage.container.start() } }
                    if ms > 0 { try await Task.sleep(for: .milliseconds(ms)) }
                    stage.become(toNarrow ? Self.narrow : Self.wide, toNarrow ? .narrow : .wide)
                    try await stage.wait("the shell") { stage.container.router.phase == .ready && stage.places != nil }
                    try await Task.sleep(for: .milliseconds(900))
                    print("PROBE cross starts=\(starts) \(toNarrow ? "to narrow" : "to wide") after \(ms): \(bar(stage)) \(filled(stage))")
                }
            }
        }
    }

    @Test func probePlaces() async throws {
        for launch in ["", " -route detail:Run", " -route /friends/groups", " -route /settings"] {
            for startsWide in [true, false] {
                let stage = try await Stage("-fixture default -social" + launch, size: startsWide ? Self.wide : Self.narrow, shape: startsWide ? .wide : .narrow)
                let router = stage.container.router
                try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
                try await Task.sleep(for: .milliseconds(900))
                var isWide = startsWide
                func say(_ what: String) {
                    let wanted = !isWide && !router.hasOwnFoot(router.selectedTab)
                    let now = bar(stage)
                    print("PROBE places\(launch) \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(isWide ? "wide" : "narrow") \(what) \(router.currentPath) wants=\(wanted) \(now) \(filled(stage))")
                }
                func cross() async throws {
                    isWide.toggle()
                    stage.become(isWide ? Self.wide : Self.narrow, isWide ? .wide : .narrow)
                    try await Task.sleep(for: .milliseconds(700))
                    say("crossed")
                }
                func go(_ place: Place) async throws {
                    router.select(place)
                    try await Task.sleep(for: .milliseconds(600))
                    say("place")
                }
                say("launched")
                try await cross()
                try await go(.trackers)
                try await cross()
                try await go(.friends)
                try await go(.trackers)
                try await cross()
                try await go(.friends)
                try await go(.you)
                try await cross()
                try await go(.home)
                try await go(.you)
                try await cross()
                try await go(.home)
                router.open(address: "/friends/groups")
                try await Task.sleep(for: .milliseconds(900))
                say("groups")
                try await cross()
                try await cross()
                try await cross()
                router.goBack()
                try await Task.sleep(for: .milliseconds(900))
                say("back")
                try await cross()
                router.open(address: "/friends/groups")
                try await Task.sleep(for: .milliseconds(900))
                say("groups")
                try await cross()
                router.goBack()
                try await Task.sleep(for: .milliseconds(900))
                say("back")
                try await cross()
                try await go(.trackers)
                try await cross()
                try await go(.friends)
            }
        }
    }

    @Test func probeBooting() async throws {
        let stage = try await Stage(size: Self.wide, shape: .wide, starts: false)
        try await Task.sleep(for: .milliseconds(500))
        print("PROBE boot wide \(bar(stage)) \(filled(stage))")
        for _ in 0..<2 {
            stage.become(Self.narrow, .narrow)
            try await Task.sleep(for: .milliseconds(900))
            print("PROBE boot narrow \(bar(stage)) \(filled(stage))")
            stage.become(Self.wide, .wide)
            try await Task.sleep(for: .milliseconds(900))
            print("PROBE boot wide \(bar(stage)) \(filled(stage))")
        }
        stage.become(Self.narrow, .narrow)
        await stage.container.start()
        try await stage.wait("the shell") { stage.container.router.phase == .ready }
        try await Task.sleep(for: .milliseconds(900))
        print("PROBE boot ready \(bar(stage)) \(filled(stage))")
    }

    @Test func probeShells() async throws {
        for startsWide in [true, false] {
            let stage = try await Stage("-fixture default -social -accounts", size: startsWide ? Self.wide : Self.narrow, shape: startsWide ? .wide : .narrow)
            let c = stage.container, router = c.router
            var isWide = startsWide
            func say(_ what: String) async throws {
                try await Task.sleep(for: .milliseconds(1200))
                let wanted = !isWide && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
                print("PROBE shells \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(isWide ? "wide" : "narrow") \(what) \(router.phase as Any) \(router.currentPath) \(now) \(filled(stage))")
            }
            func cross() async throws {
                isWide.toggle()
                stage.become(isWide ? Self.wide : Self.narrow, isWide ? .wide : .narrow)
                try await say("crossed")
            }
            try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
            try await say("launched")
            let me = c.store.did
            print("PROBE accounts \(c.auth.accounts.map { "\($0.entry.did) \($0.active) \($0.signedIn)" })")
            if let other = c.auth.accounts.first(where: { !$0.active && $0.signedIn })?.entry.did {
                print("PROBE switch \(await c.auth.switchAccount(other, leavePending: true).ok)")
                try await say("switched")
                try await cross()
                print("PROBE switch \(await c.auth.switchAccount(me!, leavePending: true).ok)")
                try await say("switched back")
                try await cross()
            }
            c.onboarding.show()
            try await say("first run")
            c.onboarding.close()
            try await say("first run over")
            c.onboarding.show()
            try await cross()
            c.onboarding.close()
            try await say("first run over, crossed")
            try await cross()
            _ = await c.auth.logout()
            _ = await c.auth.logout()
            try await say("signed out")
            try await cross()
        }
    }

    @Test func probeSync() async throws {
        for route in ["-route /", "-route detail:Run", "-social -route /friends/groups"] {
            let stage = try await Stage("-fixture default " + route, size: CGSize(width: 820, height: 1180), shape: .wide)
            func now() -> String { stage.places.map { "hidden=\($0.isTabBarHidden) window=\($0.view.window != nil)" } ?? "no tabs" }
            print("PROBE sync \(route) at once: \(now())")
            stage.window.layoutIfNeeded()
            print("PROBE sync \(route) laid out: \(now())")
            CATransaction.flush()
            print("PROBE sync \(route) flushed: \(now())")
        }
    }

    @Test func probeLast() async throws {
        func say(_ stage: Stage, _ what: String, narrow: Bool) {
            let router = stage.container.router
            let wanted = narrow && !router.hasOwnFoot(router.selectedTab), now = bar(stage)
            print("PROBE last \(now.contains("seen=\(wanted)") ? "ok " : "BAD") \(what) at \(router.currentPath.suffix(20)) wants=\(wanted) \(now) clock=\(stage.container.store.runningTimer != nil)")
        }
        // Its page open in a place that isn't showing as the window crosses.
        for fixture in ["-fixture default -social", "-fixture default -social clock"] {
            let stage = try await Stage(fixture.replacingOccurrences(of: " clock", with: "") + " -route /trackers", size: Self.wide, shape: .wide)
            let router = stage.container.router
            try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
            if fixture.hasSuffix("clock"), let reading = stage.container.store.trackers.first(where: { "\($0)".contains("Reading") && $0.uri.contains("tracker.time") }) {
                _ = stage.container.store.startClock(reading, category: nil)
            }
            router.open(address: "detail:Run"); try await Task.sleep(for: .milliseconds(600))
            router.open(address: "/friends/groups"); try await Task.sleep(for: .milliseconds(600))
            router.select(.home); try await Task.sleep(for: .milliseconds(600))
            for round in 0..<2 {
                stage.become(Self.narrow, .narrow); try await Task.sleep(for: .milliseconds(700))
                say(stage, "\(fixture) \(round) home", narrow: true)
                for place in [Place.trackers, .friends, .you, .friends, .trackers, .home] {
                    router.select(place); try await Task.sleep(for: .milliseconds(500))
                    say(stage, "\(fixture) \(round) \(place)", narrow: true)
                }
                stage.become(Self.wide, .wide); try await Task.sleep(for: .milliseconds(700))
                say(stage, "\(fixture) \(round) wide", narrow: false)
            }
            stage.become(Self.narrow, .narrow); try await Task.sleep(for: .milliseconds(700))
            router.select(.trackers); try await Task.sleep(for: .milliseconds(500))
            router.goBack(); try await Task.sleep(for: .milliseconds(700))
            say(stage, "\(fixture) back in trackers", narrow: true)
        }
        // An iPhone upright, on its side and upright again.
        let up = CGSize(width: 440, height: 956), side = CGSize(width: 956, height: 440)
        for route in ["/", "detail:Run", "/friends/groups"] {
            let stage = try await Stage("-fixture default -social -route " + route, size: up, shape: .narrow, idiom: .phone)
            let router = stage.container.router
            try await stage.wait("the shell") { router.phase == .ready && stage.places != nil }
            try await Task.sleep(for: .milliseconds(700))
            say(stage, "phone \(route) up", narrow: true)
            for _ in 0..<2 {
                stage.become(side, .wideButLow); try await Task.sleep(for: .milliseconds(700))
                say(stage, "phone \(route) side", narrow: true)
                stage.become(up, .narrow); try await Task.sleep(for: .milliseconds(700))
                say(stage, "phone \(route) up", narrow: true)
            }
            if route == "/" { router.open(address: "detail:Run"); try await Task.sleep(for: .milliseconds(700)); say(stage, "phone pushed", narrow: true) }
            stage.become(side, .wideButLow); try await Task.sleep(for: .milliseconds(700))
            router.goBack(); try await Task.sleep(for: .milliseconds(700))
            say(stage, "phone \(route) back on its side", narrow: true)
        }
    }
}
