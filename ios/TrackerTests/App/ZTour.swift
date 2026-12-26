import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

/// Scratch, never committed: every page of the app, whole, at the sizes of the device it runs on.
@MainActor @Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["ZTOUR"] == "1")) struct ZTour {
    static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/tour/"
    static let pages: [(String, String)] = [
        ("home", "-fixture default -social -route /"), ("home-done", "-fixture evening:done -route /"), ("home-empty", "-fixture no-trackers -route /"),
        ("home-nocheckins", "-fixture no-checkins -route /"),
        ("checkins", "-fixture default -route /check-ins"), ("setup", "-fixture default -route /check-ins/evening"),
        ("list", "-fixture default -route /trackers"), ("list-areas", "-fixture areas -spaces -route /trackers?group=folder"),
        ("list-metrics", "-fixture metrics -route /trackers"), ("board", "-fixture default -route /trackers/board"),
        ("board-custom", "-fixture dashboards -route /trackers/board"),
        ("water", "-fixture default -route detail:Water"), ("run", "-fixture metrics -route detail:Run"), ("mood", "-fixture default -route detail:Mood"),
        ("strength", "-fixture default -route detail:Strength"), ("garden", "-fixture journal -route detail:Garden_log"),
        ("reading", "-fixture default -route detail:Reading"), ("books", "-fixture library -now 2026-10-18T20:20 -route detail:Books"),
        ("reno", "-fixture depth -route detail:Kitchen_reno"), ("darts", "-fixture depth -route detail:Darts"),
        ("running", "-fixture routes -route detail:Running"), ("running-imperial", "-fixture routes -units imperial -route detail:Running"),
        ("posts", "-fixture connected -route detail:Posts"), ("pulse", "-fixture default -spaces -route detail:Resting_pulse"),
        ("body", "-fixture areas -spaces -route area:Body"), ("history", "-fixture default -route history:Run"), ("history-running", "-fixture routes -route history:Running"),
        ("set", "-fixture default -route settings:Run"), ("set-input", "-fixture default -route settings:Strength/input"),
        ("set-goal", "-fixture default -route settings:Run/goal"), ("set-metrics", "-fixture metrics -route settings:Ride/metrics"),
        ("set-sharing", "-fixture default -route settings:Run/sharing"), ("set-conn", "-fixture connected -route settings:Posts/connection"),
        ("set-running", "-fixture routes -route settings:Running/input"),
        ("new", "-fixture default -route /trackers/new"), ("new-all", "-fixture default -route /trackers/new/all"),
        ("card-count", "-fixture evening:0 -route checkin:evening"), ("card-rate", "-fixture evening:2 -route checkin:evening"),
        ("card-amount", "-fixture evening:3 -route checkin:evening"), ("card-form", "-fixture evening:4 -route checkin:evening"),
        ("card-note", "-fixture evening:5 -route checkin:evening"), ("summary", "-fixture evening:done -route /check-in/evening/done"),
        ("friends", "-fixture default -social -route /friends"), ("friends-dark", "-fixture default -route /friends"),
        ("groups", "-fixture default -spaces -social -route /friends/groups"), ("challenge", "-fixture default -social -route challenge:Autumn_kilometres"),
        ("new-challenge", "-fixture default -route /friends/groups/new"), ("new-group", "-fixture default -spaces -route /friends/groups/new-group"),
        ("mira", "-fixture default -social -route person:Mira"), ("mira-swim", "-fixture default -social -route detail:Mira/Swim"),
        ("you", "-fixture default -spaces -social -route /profile"), ("settings", "-fixture default -spaces -route /settings"),
        ("blocked", "-fixture default -social -route /settings/blocked"), ("spaces", "-fixture private-fields -spaces -route /settings/spaces"),
        ("invites", "-fixture default -social -referrals 12 -route /settings/invites"), ("notifications", "-fixture default -social -unread -route /notifications"),
        ("achievements", "-fixture default -social -route /achievements"), ("leaderboard", "-fixture default -social -route /leaderboard"),
        ("landing", "-fixture signed-out -route /"), ("create", "-fixture signed-out -route /create-account"), ("signin", "-fixture signed-out -route /trackers"),
        ("public-mira", "-fixture signed-out -route person:Mira"), ("first-run", "-fixture first-run -route /"), ("notfound", "-fixture default -route /nowhere"),
    ]

    @Test func draw() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let sizes: [(String, CGSize, UIUserInterfaceSizeClass, Bool)] = isPad
            ? [("pad", CGSize(width: 1180, height: 1500), .regular, false), ("padup-dark", CGSize(width: 820, height: 1500), .regular, true),
               ("narrow", CGSize(width: 600, height: 1400), .regular, false)]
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
                    print("ZTOUR", name, at, container.router.currentPath)
                    window.isHidden = true
                } catch { print("ZTOUR FAILED", name, at, error) }
            }
        }
    }
}
