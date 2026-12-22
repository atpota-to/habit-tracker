import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor struct ZZShots {
    struct Shot {
        var name: String
        var route: String
        var fixture = "default"
        var size: CGSize
        var dark = false
        var text: DynamicTypeSize?
        var args: [String] = []
        var scroll: CGFloat = 0
        var inspector: String?
        var waits = true
    }

    static let phone = CGSize(width: 402, height: 874), tall = CGSize(width: 402, height: 2100), pad = CGSize(width: 1180, height: 1500),
        padUp = CGSize(width: 820, height: 1180)

    static let shots: [Shot] = {
        var s: [Shot] = []
        for dark in [false, true] {
            let t = dark ? "-dark" : ""
            s.append(Shot(name: "run-phone\(t)", route: "detail:Run", size: phone, dark: dark))
            s.append(Shot(name: "run-tall\(t)", route: "detail:Run", size: tall, dark: dark))
            s.append(Shot(name: "strength-tall\(t)", route: "detail:Strength", size: tall, dark: dark))
            s.append(Shot(name: "garden-tall\(t)", route: "detail:Garden log", size: tall, dark: dark))
            s.append(Shot(name: "run-pad\(t)", route: "detail:Run", size: pad, dark: dark))
            s.append(Shot(name: "strength-pad\(t)", route: "detail:Strength", size: pad, dark: dark))
            s.append(Shot(name: "history-tall\(t)", route: "history:Run", size: tall, dark: dark))
            s.append(Shot(name: "insp-run\(t)", route: "/trackers", size: CGSize(width: 372, height: 1500), dark: dark, inspector: "Run"))
            s.append(Shot(name: "ride-metrics\(t)", route: "detail:Ride", fixture: "metrics", size: tall, dark: dark))
            s.append(Shot(name: "hold\(t)", route: "detail:Run", size: phone, dark: dark, args: ["-first-load", "hold"], waits: false))
        }
        for name in ["Water", "Mood", "Weight", "Reading", "Meditate", "Kitchen reno", "Stretch"] {
            s.append(Shot(name: "\(name.lowercased().replacingOccurrences(of: " ", with: "-"))-tall", route: "detail:\(name)", size: tall))
        }
        for name in ["Books", "Films", "Sketchbook"] { s.append(Shot(name: "\(name.lowercased())-pace", route: "detail:\(name)", fixture: "pace", size: tall)) }
        s.append(Shot(name: "run-metrics", route: "detail:Run", fixture: "metrics", size: tall))
        s.append(Shot(name: "running-workouts", route: "detail:Running", fixture: "workouts", size: tall))
        s.append(Shot(name: "running-routes", route: "detail:Running", fixture: "routes", size: tall, args: ["-spaces"]))
        s.append(Shot(name: "running-routes-history", route: "history:Running", fixture: "routes", size: tall, args: ["-spaces"]))
        s.append(Shot(name: "ride-pf-off", route: "detail:Ride", fixture: "private-fields", size: tall, args: ["-spaces", "off"]))
        s.append(Shot(name: "ride-pf-on", route: "detail:Ride", fixture: "private-fields", size: tall, args: ["-spaces"]))
        s.append(Shot(name: "books-library", route: "detail:Books", fixture: "library", size: tall))
        s.append(Shot(name: "posts-connected", route: "detail:Posts", fixture: "connected", size: tall))
        s.append(Shot(name: "run-offline", route: "detail:Run", size: phone, args: ["-offline"], waits: false))
        s.append(Shot(name: "run-fail", route: "detail:Run", size: phone, args: ["-first-load", "fail"], waits: false))
        s.append(Shot(name: "gone", route: "/profile/alexrivera.bsky.social/to.atpota.tracker.number/nope", size: phone))
        s.append(Shot(name: "nobody", route: "/profile/nobody.example.com/to.atpota.tracker.number/nope", size: phone))
        s.append(Shot(name: "run-scrolled", route: "detail:Run", size: phone, scroll: 260))
        s.append(Shot(name: "run-foot", route: "detail:Run", size: phone, scroll: 5000))
        for (name, label) in [("Run", "run"), ("Strength", "strength"), ("Mood", "mood")] {
            s.append(Shot(name: "\(label)-ax", route: "detail:\(name)", size: CGSize(width: 402, height: 2600), text: .accessibility3))
        }
        s.append(Shot(name: "run-ax5", route: "detail:Run", size: phone, text: .accessibility5))
        s.append(Shot(name: "history-ax", route: "history:Run", size: tall, text: .accessibility3))
        for name in ["Garden log", "Meditate", "Kitchen reno", "Mood"] {
            s.append(Shot(name: "\(name.lowercased().replacingOccurrences(of: " ", with: "-"))-pad", route: "detail:\(name)", size: pad))
        }
        s.append(Shot(name: "ride-metrics-pad", route: "detail:Ride", fixture: "metrics", size: pad))
        s.append(Shot(name: "hold-pad", route: "detail:Run", size: pad, args: ["-first-load", "hold"], waits: false))
        s.append(Shot(name: "history-pad", route: "history:Run", size: pad))
        s.append(Shot(name: "run-pad-up", route: "detail:Run", size: padUp))
        s.append(Shot(name: "run-pad-ax", route: "detail:Run", size: pad, text: .accessibility3))
        for name in ["Strength", "Garden log", "Mood"] {
            s.append(Shot(name: "insp-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))", route: "/trackers", size: CGSize(width: 372, height: 1500), inspector: name))
        }
        s.append(Shot(name: "insp-ride", route: "/trackers", fixture: "metrics", size: CGSize(width: 372, height: 1500), inspector: "Ride"))
        return s
    }()

    @Test func shoot() async throws {
        let folder = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a58-page/z")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let only = (try? String(contentsOf: folder.appending(path: "only.txt"), encoding: .utf8))?.split(whereSeparator: \.isWhitespace).map(String.init) ?? []
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for shot in Self.shots where only.isEmpty || only.contains(where: { shot.name.hasPrefix($0) }) {
            let words = ["Tracker", "-fixture", shot.fixture, "-route", shot.route, "-now", "2026-10-18T20:20"] + shot.args
            let world: PreviewWorld
            do {
                world = try PreviewFixture.world(try #require(try PreviewArguments(launch: words)), timeZone: TimeZone(identifier: "Europe/London")!)
            } catch { Issue.record("\(shot.name): \(error)"); continue }
            let c = AppContainer.preview(world)
            let window = UIWindow(windowScene: scene)
            window.overrideUserInterfaceStyle = shot.dark ? .dark : .light
            window.traitOverrides.horizontalSizeClass = shot.size.width > 500 ? .regular : .compact
            window.traitOverrides.verticalSizeClass = .regular
            let isPad = shot.size.width > 500
            let root: AnyView
            if let name = shot.inspector {
                await c.start()
                for _ in 0..<500 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
                guard let t = c.store.trackers.first(where: { $0.tracker.name == name }) else { Issue.record("no \(name)"); continue }
                root = AnyView(BoardInspector(tracker: t, onClose: {}).environment(\.layoutMode, .desktop).appEnvironment(c))
            } else {
                root = AnyView(AppRootView(container: c))
            }
            let host = UIHostingController(rootView: root.dynamicTypeSize(shot.text ?? .large))
            window.rootViewController = host
            window.frame = CGRect(origin: .zero, size: shot.size)
            window.isHidden = false
            if shot.waits { for _ in 0..<500 where c.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) } }
            try await Task.sleep(for: .milliseconds(shot.waits ? 900 : 2500))
            if shot.scroll > 0 {
                func scrolls(_ v: UIView) -> [UIScrollView] { (v as? UIScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
                if let s = scrolls(host.view).max(by: { $0.contentSize.height < $1.contentSize.height }) {
                    s.setContentOffset(CGPoint(x: 0, y: min(shot.scroll, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)), animated: false)
                }
                try await Task.sleep(for: .milliseconds(600))
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = isPad ? 1 : 1.5
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(size: shot.size, format: format).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try #require(image.pngData()).write(to: folder.appending(path: "\(shot.name).png"))
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}
