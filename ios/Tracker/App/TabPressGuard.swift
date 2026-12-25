// A press on the tab bar, while the page showing has unsaved changes
// (docs/ios/port/11-screens-home-checkin.md §2.3, §7.1). `TabView` moves the bar
// before its selection is written, and the tab already showing, pressed again,
// has its stack emptied by the system before SwiftUI hears of it: either way
// the page would be gone, or out of sight, before its question was put. The tab
// bar controller's delegate is asked first. While the page would ask, the
// press goes to the router, which puts the question, and the bar stays where
// it is; every other press is SwiftUI's own.

import SwiftUI
import TrackerKit
import UIKit

extension View {
    /// On each place's stack: a press on the tab bar asks the page showing first.
    func asksOnTabPress() -> some View {
        background { TabPressGuard().frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

private struct TabPressGuard: UIViewControllerRepresentable {
    @Environment(AppRouter.self) private var router

    func makeUIViewController(context: Context) -> TabFinder { TabFinder(router: router) }
    func updateUIViewController(_ finder: TabFinder, context: Context) {}
}

/// Finds the tab bar controller it is in, once it is shown there.
private final class TabFinder: UIViewController {
    private let router: AppRouter
    /// The controller holds its delegate weakly.
    private var presses: TabPresses?

    init(router: AppRouter) {
        self.router = router
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        if let tabs = tabBarController, view.window!.bounds.width >= 1000 || view.window!.bounds.width >= 800, ["1", "2"].contains(ProcessInfo.processInfo.environment["ZFIX"] ?? "") {
            ZBarProbe.say("GUARD at appearing, was \(tabs.isTabBarHidden)")
            tabs.setTabBarHidden(true, animated: false)
        }
        // The first place shown does it for all four.
        guard let tabs = tabBarController, !(tabs.delegate is TabPresses) else { return }
        let presses = TabPresses(router: router, inner: tabs.delegate)
        self.presses = presses
        tabs.delegate = presses
    }
}

/// SwiftUI's own delegate, but for the presses a page asks about.
private final class TabPresses: NSObject, UITabBarControllerDelegate {
    private let router: AppRouter
    /// Read by Objective-C's questions of what this answers, which NSObject
    /// doesn't say come on the main thread.
    nonisolated private weak let inner: (any UITabBarControllerDelegate)?

    init(router: AppRouter, inner: (any UITabBarControllerDelegate)?) {
        self.router = router
        self.inner = inner
    }

    func tabBarController(_ tabs: UITabBarController, shouldSelectTab tab: UITab) -> Bool {
        let at = tabs.tabs.firstIndex { $0 === tab }
        if let at, at < Place.allCases.count, case let place = Place.allCases[at], router.asks(beforeSelecting: place) {
            router.select(place)
            return false
        }
        return inner?.tabBarController?(tabs, shouldSelectTab: tab) ?? true
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || inner?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { inner }
}
