// A press on the tab bar, while the page showing has unsaved changes
// (docs/ios/port/11-screens-home-checkin.md §2.3, §7.1). `TabView` moves the bar
// before its selection is written, and the tab already showing, pressed again,
// has its stack emptied by the system before SwiftUI hears of it: either way
// the page would be gone, or out of sight, before its question was put. The tab
// bar controller's delegate is asked first. While the page would ask, the
// press goes to the router, which puts the question, and the bar stays where
// it is; every other press is SwiftUI's own.
//
// The plus in the middle is answered here too (web D-73): it opens its sheet and
// is never the tab you are in, so the bar doesn't move for it.
//
// The same guard puts the bar away on an iPad before a frame is drawn with it:
// `toolbarVisibility` is heard only once the page is up, and until then the
// system's bar was over the page, which stood lower for it.

import SwiftUI
import TrackerKit
import UIKit

extension View {
    /// On each place's stack: a press on the tab bar asks the page showing
    /// first, and a bar that is away is so from the start.
    func guardsTabBar(_ bar: PlacesBar, isAway: Bool) -> some View {
        background { TabPressGuard(bar: bar, isBarAway: isAway).frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

/// The bar of the four places and the plus, as UIKit has it.
@MainActor @Observable final class PlacesBar {
    @ObservationIgnored fileprivate weak var tabs: UITabBarController?
    /// It has appeared.
    fileprivate(set) var isUp = false
    var isShown: Bool { tabs?.isTabBarHidden == false }
}

private struct TabPressGuard: UIViewControllerRepresentable {
    let bar: PlacesBar
    let isBarAway: Bool
    @Environment(AppRouter.self) private var router

    func makeUIViewController(context: Context) -> TabFinder {
        let finder = TabFinder(router: router, bar: bar)
        finder.isBarAway = isBarAway
        return finder
    }

    func updateUIViewController(_ finder: TabFinder, context: Context) { finder.isBarAway = isBarAway }
}

/// Finds the tab bar controller it is in, once it is shown there.
private final class TabFinder: UIViewController {
    var isBarAway = false
    private let router: AppRouter
    private let bar: PlacesBar
    /// The controller holds its delegate weakly.
    private var presses: TabPresses?

    init(router: AppRouter, bar: PlacesBar) {
        self.router = router
        self.bar = bar
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func didMove(toParent parent: UIViewController?) {
        super.didMove(toParent: parent)
        if isBarAway, let tabs = tabBarController, !tabs.isTabBarHidden { tabs.setTabBarHidden(true, animated: false) }
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        // The first place shown does it for all four.
        guard let tabs = tabBarController, !(tabs.delegate is TabPresses) else { return }
        let presses = TabPresses(router: router, inner: tabs.delegate)
        self.presses = presses
        tabs.delegate = presses
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !bar.isUp, let tabs = tabBarController else { return }
        (bar.tabs, bar.isUp) = (tabs, true)
    }
}

/// SwiftUI's own delegate, but for the plus and the presses a page asks about.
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
        if let at = tabs.tabs.firstIndex(where: { $0 === tab }), BarItem.all.indices.contains(at) {
            switch BarItem.all[at] {
            case .add:
                router.openAddSheet()
                return false
            case .place(let place) where router.asks(beforeSelecting: place):
                router.select(place)
                return false
            case .place: break
            }
        }
        return inner?.tabBarController?(tabs, shouldSelectTab: tab) ?? true
    }

    nonisolated override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || inner?.responds(to: selector) == true
    }

    nonisolated override func forwardingTarget(for selector: Selector!) -> Any? { inner }
}
