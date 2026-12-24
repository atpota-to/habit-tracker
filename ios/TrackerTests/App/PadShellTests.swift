// The iPad's frame in a window of any width (docs/ios/port/
// 11-screens-home-checkin.md §2.3): the sidebar has the four places and nothing
// on the page opens it, so it can never be out of reach.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor struct PadShellTests {
    /// The narrowest window that is still the iPad's layout, an iPad mini upright,
    /// and an 11-inch both ways.
    @Test(arguments: [600, 680, 744, 820, 1180] as [CGFloat])
    func theSidebarIsBesideThePage(width: CGFloat) async throws {
        let container = AppContainer.preview()
        await container.start()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 1000)
        window.traitOverrides.horizontalSizeClass = .regular
        window.traitOverrides.userInterfaceIdiom = .pad
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.isHidden = false
        defer { window.isHidden = true }

        var split: UISplitViewController?
        for _ in 0..<250 where split == nil {
            try await Task.sleep(for: .milliseconds(20))
            split = Self.split(in: window.rootViewController)
        }
        let columns = try #require(split)
        // Each way it has them, and when: a busy machine lays them out late.
        var modes: [String] = []
        for turn in 0..<100 {
            let mode = "\(columns.displayMode.rawValue)/\(columns.splitBehavior.rawValue)/\(columns.isCollapsed)/\(Int(columns.view.bounds.width))"
            if modes.last?.hasSuffix(mode) != true { modes.append("\(turn): \(mode)") }
            try await Task.sleep(for: .milliseconds(20))
        }
        print("sidebar at \(Int(width)): \(modes)")
        let sidebar = try #require(columns.viewController(for: .primary)?.view), page = try #require(columns.viewController(for: .secondary)?.view)
        let beside = sidebar.convert(sidebar.bounds, to: window), at = page.convert(page.bounds, to: window)
        #expect(window.bounds.width == width)
        #expect(columns.displayMode == .oneBesideSecondary && !columns.isCollapsed, "\(modes)")
        #expect(beside.minX >= 0 && beside.width >= DesignMetrics.Size.sidebarWMin, "\(beside)")
        #expect(at.maxX <= width + 1 && at.maxX - beside.maxX >= 320, "the page has room: \(at)")
    }

    private static func split(in controller: UIViewController?) -> UISplitViewController? {
        guard let controller else { return nil }
        return controller as? UISplitViewController ?? controller.children.lazy.compactMap { split(in: $0) }.first
    }
}
