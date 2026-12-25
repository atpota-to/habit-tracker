import CoreText
import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct TwoWindowsProbe {
    @Test func two() async throws {
        let app = UIApplication.shared
        func scenes() -> [UIWindowScene] { app.connectedScenes.compactMap { $0 as? UIWindowScene } }
        print("PROBE supports \(app.supportsMultipleScenes) scenes \(scenes().count)")
        app.requestSceneSessionActivation(nil, userActivity: nil, options: nil) { print("PROBE error \($0)") }
        for _ in 0..<200 where scenes().count < 2 { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .seconds(2))
        print("PROBE after scenes \(scenes().count)")
        let router = AppContainer.shared.router
        router.openAccounts()
        try await Task.sleep(for: .seconds(3))
        for scene in scenes() {
            for window in scene.windows {
                print("PROBE window \(type(of: window)) \(window.bounds.size) presented \(String(describing: window.rootViewController?.presentedViewController.map { type(of: $0) }))")
            }
        }
        print("PROBE phase \(router.phase)")
    }

    @Test func emoji() {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 20, nil)
        let bad = EmojiCatalog.all.map(\.emoji).filter { emoji in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: font]))
            guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return true }
            var glyphs: [CGGlyph] = []
            for run in runs {
                var some = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run, CFRange(), &some)
                glyphs += some
            }
            return glyphs.count != 1 || glyphs[0] == 0
        }
        print("PROBE emoji \(EmojiCatalog.all.count) not drawn \(bad.count): \(bad.prefix(40))")
    }

    @Test(arguments: ["/", "/check-ins", "/trackers", "/trackers/board", "/friends", "/friends/groups", "/profile", "/notifications", "/leaderboard"])
    func pull(_ path: String) async throws {
        let container = AppContainer.preview()
        await container.start()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.isHidden = false
        defer { window.isHidden = true }
        for _ in 0..<500 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        container.router.open(address: path)
        func views(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(views) }
        var found = false
        for _ in 0..<200 {
            found = views(window).contains { ($0 as? UIScrollView)?.refreshControl != nil }
            if found { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        print("PROBE pull \(path) at \(container.router.currentPath) \(found)")
    }
}
