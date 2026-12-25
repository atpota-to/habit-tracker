// Scratch: pictures of pages in windows of given sizes. Never committed.
import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct F75Windows {
    @Test func pictures() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let file = env["F75_FILE"], let out = env["F75_OUT"] else { return }
        let start = Date(), most = Double(env["F75_MAX"] ?? "") ?? 420, only = env["F75_ONLY"]
        for line in try String(contentsOfFile: file, encoding: .utf8).split(separator: "\n") {
            // name | sizes | arguments
            let parts = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 else { continue }
            if let only, !only.split(separator: ",").contains(where: { $0 == parts[0] }) { continue }
            if Date().timeIntervalSince(start) > most { print("F75 out of time at \(parts[0])"); return }
            let launch = parts[2].split(separator: " ").map { String($0).replacingOccurrences(of: "%20", with: " ") }
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + launch))
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            for word in parts[1].split(separator: " ") {
                let wh = word.split(separator: "x").compactMap { Double($0) }, isWide = wh[0] >= 600
                let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
                await container.start()
                let window = UIWindow(windowScene: scene)
                window.traitOverrides.userInterfaceIdiom = .pad
                window.traitOverrides.horizontalSizeClass = isWide ? .regular : .compact
                window.traitOverrides.verticalSizeClass = .regular
                window.overrideUserInterfaceStyle = env["F75_THEME"] == "dark" ? .dark : .light
                if let type = env["F75_TYPE"] { window.traitOverrides.preferredContentSizeCategory = UIContentSizeCategory(rawValue: type) }
                window.frame = CGRect(x: 0, y: 0, width: wh[0], height: wh[1])
                window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
                window.isHidden = false
                for _ in 0..<100 where container.router.phase == .booting { try await Task.sleep(for: .milliseconds(30)) }
                try await Task.sleep(for: .milliseconds(1400))
                let format = UIGraphicsImageRendererFormat(); format.scale = 1.5
                let picture = UIGraphicsImageRenderer(bounds: window.bounds, format: format).pngData { _ in
                    window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                }
                try picture.write(to: URL(filePath: "\(out)/\(parts[0])-\(word).png"))
                window.isHidden = true
                window.rootViewController = nil
            }
        }
    }

    @Test func lab() async throws {
        guard ProcessInfo.processInfo.environment["F75_LAB"] != nil else { return }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func all(_ c: UIViewController) -> [UIViewController] { [c] + c.children.flatMap(all) + (c.presentedViewController.map(all) ?? []) }
        for (style, away, old, shell) in [(true, true, false, 0), (true, true, false, 1), (true, true, false, 2), (true, true, false, 3), (true, true, false, 4), (true, true, false, 5), (false, false, true, 1)] {
            Lab.shell = shell
            Lab.style = style; Lab.away = away; Lab.old = old
            let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default", "-route", "detail:Run"]))
            let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            await container.start()
            let window = UIWindow(windowScene: scene)
            window.traitOverrides.userInterfaceIdiom = UIDevice.current.userInterfaceIdiom
            window.traitOverrides.horizontalSizeClass = .compact
            window.traitOverrides.verticalSizeClass = .regular
            window.frame = CGRect(x: 0, y: 0, width: 375, height: 812)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            var line = ""
            for _ in 0..<8 {
                try await Task.sleep(for: .milliseconds(300))
                let tabs = window.rootViewController.map(all)?.lazy.compactMap { $0 as? UITabBarController }.first
                line += " \(tabs.map { "\($0.isTabBarHidden) \($0.tabBar.isHidden) \($0.tabBar.alpha) \(Int($0.tabBar.convert($0.tabBar.bounds, to: window).minY))" } ?? "none") |"
            }
            print("F75LAB style \(style) away \(away) old \(old) shell \(shell):\(line)")
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}
