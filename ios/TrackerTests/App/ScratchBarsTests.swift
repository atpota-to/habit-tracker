// Scratch, never committed: does the system's own bar show for a frame?
import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct ScratchBarsTests {
    @MainActor final class Watch: NSObject {
        let window: UIWindow
        var link: CADisplayLink?
        var frames = 0
        var seen: [String: Int] = [:]
        var label = ""
        init(_ window: UIWindow) {
            self.window = window
            super.init()
            link = CADisplayLink(target: self, selector: #selector(tick))
            link?.add(to: .main, forMode: .common)
        }
        func stop() { link?.invalidate() }
        static func all<K: UIView>(_ k: K.Type, in v: UIView) -> [K] { ((v as? K).map { [$0] } ?? []) + v.subviews.flatMap { all(k, in: $0) } }
        static func shows(_ v: UIView, in w: UIWindow) -> Bool {
            guard v.window != nil else { return false }
            var at: UIView? = v
            while let a = at { if a.isHidden || a.alpha < 0.01 { return false }; at = a.superview }
            let r = v.convert(v.bounds, to: w)
            return r.height > 1 && r.width > 1 && r.intersects(w.bounds)
        }
        @objc func tick() {
            frames += 1
            for b in Self.all(UINavigationBar.self, in: window) where Self.shows(b, in: window) { seen["\(label) nav \(b.topItem?.title ?? "-") \(Int(b.frame.height))", default: 0] += 1 }
            for b in Self.all(UITabBar.self, in: window) where Self.shows(b, in: window) { seen["\(label) tab", default: 0] += 1 }
            // The iPad's floating bar isn't a UITabBar on every build.
            func names(_ v: UIView) { let n = String(describing: type(of: v)); if n.contains("FloatingTabBar"), Self.shows(v, in: window) { seen["\(label) \(n)", default: 0] += 1 }; v.subviews.forEach(names) }
            names(window)
        }
    }

    @Test(arguments: ["launch", "sheet", "account", "tabs"]) func bars(_ what: String) async throws {
        var total: [String: Int] = [:], frames = 0
        for n in 0..<25 {
            let words = what == "account" ? "-fixture default -accounts" : "-fixture workouts"
            let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
            let container = AppContainer.preview(try PreviewFixture.world(arguments))
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            window.frame = scene.screen.bounds
            window.traitOverrides.horizontalSizeClass = .regular
            window.traitOverrides.userInterfaceIdiom = .pad
            let watch = Watch(window)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            if n % 2 == 0 { await container.start() } else { Task { await container.start() } }
            container.router.open(address: ["/trackers", "/profile", "/friends", "/"][n % 4])
            for _ in 0..<500 where container.router.phase != .ready || container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(5)) }
            watch.label = what
            switch what {
            case "sheet":
                if let t = container.store.trackers.first(where: { $0.tracker.name == "Cycling" }) { container.router.overlays.openLogSheet(trackerUri: t.uri) }
                try await Task.sleep(for: .milliseconds(500))
                container.router.overlays.closeAll()
            case "account":
                if let other = container.auth.accounts.first(where: { !$0.active && $0.signedIn })?.entry {
                    _ = await container.auth.switchAccount(other.did, leavePending: true)
                }
            case "tabs":
                for p in [Place.you, .friends, .trackers, .home, .you] { container.router.select(p); try await Task.sleep(for: .milliseconds(60)) }
            default: break
            }
            try await Task.sleep(for: .milliseconds(600))
            for (k, v) in watch.seen { total["\(k) [\(n % 4)]", default: 0] += v }
            frames += watch.frames
            watch.stop()
            window.isHidden = true
        }
        print("BARS \(what): \(frames) frames; \(total.sorted { $0.key < $1.key })")
    }
}
