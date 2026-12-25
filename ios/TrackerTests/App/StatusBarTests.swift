// The clock over a coloured page (`UIViewController.statusBarOverSolid`,
// App/Toasts/ToastHost.swift): the toasts' window is the one the system asks
// for the status bar, and it answers as the page's own bar is drawn.

import Testing
import UIKit
@testable import Tracker

@MainActor struct StatusBarTests {
    /// A page in a tab's stack, as the shell has it, its bar given a scheme.
    private func app(_ page: UIUserInterfaceStyle, bar: UIUserInterfaceStyle) -> (UIWindow, UIViewController) {
        let stack = UINavigationController(rootViewController: UIViewController()), tabs = Tabs()
        tabs.viewControllers = [stack]
        stack.navigationBar.overrideUserInterfaceStyle = bar
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
        window.overrideUserInterfaceStyle = page
        window.rootViewController = tabs
        window.isHidden = false
        window.layoutIfNeeded()
        return (window, tabs)
    }

    private final class Tabs: UITabBarController {
        override var childForStatusBarStyle: UIViewController? { selectedViewController }
    }

    @Test func theClockIsWhiteWhereTheBarsWordsAre() {
        let (window, tabs) = app(.light, bar: .dark)
        #expect(tabs.statusBarOverSolid == .lightContent)
        window.isHidden = true
    }

    @Test func theClockIsInkOverMustardInTheDark() {
        let (window, tabs) = app(.dark, bar: .light)
        #expect(tabs.statusBarOverSolid == .darkContent)
        window.isHidden = true
    }

    /// Past the colour, and on every other page, it is the system's to choose.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark]) func aBarInThePagesThemeSaysNothing(_ theme: UIUserInterfaceStyle) {
        let (window, tabs) = app(theme, bar: .unspecified)
        #expect(tabs.statusBarOverSolid == nil)
        window.isHidden = true
    }
}
