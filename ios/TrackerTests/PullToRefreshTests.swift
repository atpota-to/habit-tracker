// Pull to refresh asks its page, and lets it go once it has been left.

import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor @Suite struct PullToRefreshTests {
    private final class Model { var pulls = 0 }

    private struct Page: View {
        let model: Model
        var body: some View {
            ScrollView { Color.clear.frame(height: 40) }.pullsToRefresh { model.pulls += 1 }
        }
    }

    @Test func aPageThatHasGone() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        var model: Model? = Model()
        weak let left = model
        window.rootViewController = UIHostingController(rootView: model.map(Page.init))
        window.isHidden = false

        func control(in view: UIView?) -> UIRefreshControl? {
            guard let view else { return nil }
            return (view as? UIScrollView)?.refreshControl ?? view.subviews.lazy.compactMap { control(in: $0) }.first
        }
        for _ in 0..<500 where control(in: window) == nil { try await Task.sleep(for: .milliseconds(20)) }
        try #require(control(in: window)).sendActions(for: .valueChanged)
        for _ in 0..<500 where left?.pulls == 0 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(left?.pulls == 1)

        model = nil
        window.rootViewController = UIViewController()
        for _ in 0..<500 where left != nil { try await Task.sleep(for: .milliseconds(20)) }
        #expect(left == nil, "something still holds the page's model")
    }
}
