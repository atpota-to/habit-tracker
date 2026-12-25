// Scratch, never committed: what is still alive once every page has been left?
import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct ScratchLeaksTests {
    @Test(.timeLimit(.minutes(6))) func leaks() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + "-fixture routes -social -spaces".split(separator: " ").map(String.init)))
        let container = AppContainer.preview(try PreviewFixture.world(arguments))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.makeKeyAndVisible()
        await container.start()
        for _ in 0..<1000 where container.router.phase != .ready || container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        let r = container.router, store = container.store
        func rest(_ ms: Int = 350) async throws { try await Task.sleep(for: .milliseconds(ms)) }
        func home() async throws { r.overlays.closeAll(); r.endFlow(); try await rest(); r.openTrackers(); r.openFriends(); r.openYou(); r.openHome(); for p in Place.allCases { while !r.path(of: p).isEmpty { r.select(p); _ = r.goBack() } }; r.select(.home); try await rest() }
        for _ in 0..<1 {
            for t in store.trackers {
                r.openTracker(t.uri); try await rest(); r.openTrackerHistory(t.uri); try await rest(); try await home()
                r.openTrackerSettings(t.uri); try await rest(); try await home()
                _ = r.openLogSheet(trackerUri: t.uri); try await rest(); try await home()
            }
            for f in store.folders { r.openArea(f); try await rest(); try await home() }
            for go in [{ r.openGroups() }, { r.openCheckins() }, { r.openCheckinSetup("evening") }, { r.openCheckinSetup() }, { r.openNotifications() },
                       { r.openAchievements() }, { r.openLeaderboard() }, { r.openSettings() }, { r.openSpaces() }, { r.openInvites() }, { r.openBlockedAccounts() },
                       { r.openEditProfile() }, { r.openCreate() }, { r.openCheckin("evening") }, { r.openNewChallenge() }, { r.openNewGroup() }, { r.openBoard() },
                       { r.openProfile("did:plc:mira") }, { r.openAppleHealth() }] as [() -> Bool] {
                _ = go(); try await rest(600); try await home()
            }
            for c in store.challenges { r.openChallenge(c.uri); try await rest(600); try await home() }
            if let run = store.trackers.first(where: { $0.tracker.name == "Running" }) { _ = r.overlays.openImportSheet(run.uri); try await rest(); try await home() }
            _ = r.overlays.openAccounts(); try await rest(); try await home()
        }
        try await rest(3000)
        try await hand("pages", container)
        window.isHidden = true
    }

    /// Every place opened, then another account, five times over.
    @Test(.timeLimit(.minutes(6))) func accounts() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + "-fixture default -accounts -social".split(separator: " ").map(String.init)))
        let container = AppContainer.preview(try PreviewFixture.world(arguments))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
        window.makeKeyAndVisible()
        await container.start()
        for _ in 0..<6 {
            for _ in 0..<1000 where container.router.phase != .ready || container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
            for p in [Place.home, .trackers, .friends, .you, .home] { container.router.select(p); try await Task.sleep(for: .milliseconds(500)) }
            if let other = container.auth.accounts.first(where: { !$0.active && $0.signedIn })?.entry { print("LEAKS switch \(await container.auth.switchAccount(other.did, leavePending: true).ok)") }
        }
        try await Task.sleep(for: .seconds(3))
        try await hand("accounts", container)
        window.isHidden = true
    }

    private func hand(_ what: String, _ container: AppContainer) async throws {
        let folder = URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/fin-code/heap/\(what)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "\(ProcessInfo.processInfo.processIdentifier)".write(to: folder.appending(path: "pid"), atomically: true, encoding: .utf8)
        print("LEAKS \(what) paths \(Place.allCases.map { container.router.path(of: $0).count }) flow \(container.router.flow == nil)")
        for _ in 0..<1200 where !FileManager.default.fileExists(atPath: folder.appending(path: "done").path) { try await Task.sleep(for: .milliseconds(100)) }
    }
}
