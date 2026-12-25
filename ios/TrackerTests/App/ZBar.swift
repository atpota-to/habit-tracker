import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct ZBar {
    @Test func draw() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "evening:done"]))
        for early in [true, false] {
            let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            if early { await container.start() }
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            if !early { await container.start() }
            for (k, wait) in [60, 200, 300, 600, 900, 1200].enumerated() {
                try await Task.sleep(for: .milliseconds(wait))
                let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
                try picture.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/tour/launch/bar-\(early ? "early" : "late")-\(k).png"))
                func bars(_ v: UIView) -> [UITabBar] { (v as? UITabBar).map { [$0] } ?? v.subviews.flatMap(bars) }
                for bar in bars(window) { print("ZBAR", early, k, bar.items?.map { "\($0.title ?? "-"):\($0.image.map { "\($0)".prefix(140) } ?? "nil")" } ?? []) }
            }
            container.router.select(.trackers)
            try await Task.sleep(for: .milliseconds(500))
            let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
            try picture.pngData()?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/tour/launch/bar-\(early ? "early" : "late")-6.png"))
            func bars(_ v: UIView) -> [UITabBar] { (v as? UITabBar).map { [$0] } ?? v.subviews.flatMap(bars) }
            for bar in bars(window) { print("ZBAR", early, "selected", bar.items?.map { "\($0.title ?? "-"):\($0.image.map { "\($0)".prefix(140) } ?? "nil")" } ?? []) }
            window.isHidden = true
        }
    }
}
