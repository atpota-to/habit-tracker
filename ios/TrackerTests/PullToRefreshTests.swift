// Pull to refresh asks its page, and lets it go once it has been left: under a
// navigation bar, `.refreshable` alone keeps it for as long as the app runs.

import SwiftUI
import Testing
import UIKit
@testable import Tracker

@MainActor @Suite struct PullToRefreshTests {
    private final class Model { var pulls = 0 }

    private struct Page: View {
        let model: Model
        var body: some View {
            NavigationStack {
                ScrollView { Color.clear.frame(height: 40) }
                    .pullsToRefresh { model.pulls += 1 }
                    .navigationTitle("Page")
            }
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

    /// So no page has the system's own.
    @Test(.enabled(if: SourceFiles.isHere)) func everyPageHasIt() throws {
        var pages = 0
        for (path, line, code) in try SourceFiles.lines(under: "Tracker/Screens") {
            #expect(!code.contains(".refreshable"), "\(path):\(line) keeps its page: \(code)")
            if code.contains(".pullsToRefresh") { pages += 1 }
        }
        #expect(pages > 10)
    }
}
