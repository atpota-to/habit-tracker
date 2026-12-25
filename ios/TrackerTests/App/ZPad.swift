import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

/// Scratch, never committed: every page of the app, whole, at the sizes of the device it runs on.
@MainActor @Suite(.serialized) struct ZPad {
    static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/tour/pad/"
    static let pages: [(String, String)] = [
        ("landing", "-fixture signed-out -route /"), ("new-group", "-fixture default -spaces -route /friends/groups/new-group"),
        ("new", "-fixture default -route /trackers/new"), ("set", "-fixture default -route settings:Run"), ("set-water", "-fixture default -route settings:Water"),
        ("set-goal", "-fixture default -route settings:Run/goal"), ("settings", "-fixture default -spaces -route /settings"),
    ]

    @Test func draw() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let sizes: [(String, CGSize, UIUserInterfaceSizeClass, Bool)] = isPad
            ? [("w1180", CGSize(width: 1180, height: 820), .regular, false), ("w820", CGSize(width: 820, height: 1180), .regular, false),
               ("w744", CGSize(width: 744, height: 1133), .regular, false), ("w600", CGSize(width: 600, height: 1400), .regular, false)]
            : [("phone", CGSize(width: 402, height: 1700), .compact, false), ("phone-dark", CGSize(width: 402, height: 1700), .compact, true)]
        for (name, words) in Self.pages {
            for (at, size, width, dark) in sizes {
                do {
                    let launch = ["Tracker"] + words.split(separator: " ").map { $0.replacingOccurrences(of: "_", with: " ") }
                    let arguments = try #require(try PreviewArguments(launch: launch))
                    let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
                    await container.start()
                    let window = UIWindow(windowScene: scene)
                    window.traitOverrides.horizontalSizeClass = width
                    window.traitOverrides.verticalSizeClass = .regular
                    window.overrideUserInterfaceStyle = dark ? .dark : .light
                    window.frame = CGRect(origin: .zero, size: size)
                    window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
                    window.isHidden = false
                    try await Task.sleep(for: .milliseconds(words.contains("-social") || words.contains("signed-out") ? 1900 : 1200))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = isPad ? 1 : 1.5
                    let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    try picture.pngData()?.write(to: URL(filePath: Self.out + name + "." + at + ".png"))
                    print("ZPAD", name, at, container.router.currentPath)
                    func scrolls(_ v: UIView) -> [UIScrollView] { (v as? UIScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
                    for s in scrolls(window) where s.bounds.height > 400 { print("ZPAD   scroll", s.frame, "offset", s.contentOffset.y, "inset", s.adjustedContentInset.top, s.contentInset.top, s.safeAreaInsets.top) }
                    window.isHidden = true
                } catch { print("ZPAD FAILED", name, at, error) }
            }
        }
    }
}
