// Who says that the first load failed (docs/ios/port/11-screens-home-checkin.md
// §2.10, §2.16; `src/state/loadErrorStore.js`): the page in front, on its own
// card, or the app's toast. A page behind it says nothing, though the system
// keeps it: under a push, and on an iPad in another place, still drawn.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct LoadErrorPageTests {
    /// The app in a window of its own, its first load failed.
    @MainActor private final class Stage {
        let container: AppContainer
        private let window: UIWindow

        init(_ route: String, isPad: Bool) async throws {
            let words = ["Tracker", "-fixture", "default", "-first-load", "fail", "-cold", "-route", route]
            container = .preview(try PreviewFixture.world(try #require(try PreviewArguments(launch: words))))
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            if isPad {
                window.frame = CGRect(x: 0, y: 0, width: 820, height: 1180)
                window.traitOverrides.horizontalSizeClass = .regular
                window.traitOverrides.userInterfaceIdiom = .pad
            }
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            try await wait("the load to fail") { container.router.phase == .ready && container.store.status == .error }
        }

        isolated deinit { window.isHidden = true }

        var toast: Bool { container.toasts.toasts.contains { $0.message.hasPrefix("Couldn’t read your trackers") && !$0.leaving } }

        func wait(_ what: String, _ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone(), "\(what): \(container.router.currentPath), \(container.store.status)")
        }

        /// The page has its own card: the toast stands aside, and stays aside.
        func pageSaysIt(_ page: String) async throws {
            try await wait("no toast on \(page)") { !toast }
            try await Task.sleep(for: .milliseconds(600))
            #expect(!toast, "\(page) says it itself")
        }
    }

    /// Settings has no card of its own, and You's is under it.
    @Test(arguments: [false, true]) func settingsHasTheToast(isPad: Bool) async throws {
        let stage = try await Stage("/settings", isPad: isPad)
        try await stage.wait("the toast on Settings") { stage.toast }
    }

    @Test(arguments: [false, true]) func theToastGoesWithThePage(isPad: Bool) async throws {
        let stage = try await Stage("/", isPad: isPad), router = stage.container.router
        try await stage.pageSaysIt("Home")
        router.openYou()
        try await stage.pageSaysIt("You")
        router.openSettings()
        try await stage.wait("the toast over You") { stage.toast }
        router.goBack()
        try await stage.pageSaysIt("You again")
        router.openEditProfile()
        try await stage.wait("the toast over Edit profile") { stage.toast }
        router.isEditingProfile = false
        router.openTrackers()
        try await stage.pageSaysIt("Trackers")
        router.openLeaderboard()
        try await stage.wait("the toast on the leaderboard") { stage.toast }
    }
}
