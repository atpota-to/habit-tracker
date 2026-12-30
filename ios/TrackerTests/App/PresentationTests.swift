// What is up over the pages, as the system has it (docs/ios/port/
// 11-screens-home-checkin.md §2.1, §2.2, §2.8): UIKit drops a cover or a sheet
// asked for while another is going, so the app's own word for what is open is
// not enough. The whole app in a window of its own, and the controllers over it.

import SwiftUI
import Testing
import TrackerKit
import UIKit
@testable import Tracker

@MainActor @Suite(.serialized) struct PresentationTests {
    @MainActor private final class Stage {
        let container = AppContainer.preview()
        private let window: UIWindow

        init() async throws {
            await container.start()
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: AppRootView(container: container))
            window.isHidden = false
            try await wait("the shell") { container.router.currentPath == Paths.homePath && container.store.loadedAt != nil }
        }

        isolated deinit { window.isHidden = true }

        /// What is over the page, the lowest first: a flow's cover, or a sheet.
        var over: [String] {
            var out: [String] = [], next = window.rootViewController?.presentedViewController
            while let up = next {
                if !up.isBeingDismissed, !up.isBeingPresented { out.append(up.isCover ? "flow" : "sheet") } else { out.append("moving") }
                next = up.presentedViewController
            }
            return out
        }

        /// What pulling the middle of the window down would read again.
        var pulled: UIScrollView? {
            var next = window.hitTest(CGPoint(x: window.bounds.midX, y: window.bounds.midY), with: nil)
            while let view = next {
                if let page = view as? UIScrollView, page.refreshControl != nil { return page }
                next = view.superview
            }
            return nil
        }

        /// The page's one text field.
        var field: UITextField? {
            var views: [UIView] = [window]
            while let view = views.popLast() {
                if let field = view as? UITextField { return field }
                views += view.subviews
            }
            return nil
        }

        func wait(_ what: String, _ isDone: () -> Bool) async throws {
            for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(isDone(), "\(what): \(over), \(container.router.currentPath), \(container.router.overlays.open.count) open")
        }

        func logRun() throws {
            let run = try #require(container.store.trackers.first { $0.tracker.name == "Run" })
            container.router.overlays.openLogSheet(trackerUri: run.uri)
        }
    }

    /// Pulling a page down reads it again wherever there is something to read
    /// (C-65).
    @Test(arguments: [
        "/", "/check-ins", "/trackers", "/trackers/board", "/friends", "/friends/groups", "/profile", "/profile/did%3Aplc%3Apreview7friend7mira", "/notifications",
        "/leaderboard",
    ]) func pullToRefresh(_ path: String) async throws {
        let stage = try await Stage()
        try await stage.wait("Home") { stage.pulled != nil }
        guard path != Paths.homePath else { return }
        let home = stage.pulled
        stage.container.router.open(address: path)
        try await stage.wait("a page to pull at \(path)") {
            stage.container.router.currentPath == path && stage.pulled != nil && stage.pulled !== home
        }
    }

    /// A link may put one project's page straight over another's: a step being
    /// typed on the first is not on the second, where Add would write it.
    @Test func aStepBeingTypedStaysOnItsProject() async throws {
        let stage = try await Stage(), store = stage.container.store, router = stage.container.router
        let projects = try ["Shed", "Fence"].map { name in
            try #require(store.createTracker(.project, fields: [
                "name": .string(name), "milestones": .array([.object(["id": .string("a"), "title": .string("Plan it")])]),
            ]))
        }
        router.openTracker(projects[0].uri)
        try await stage.wait("the first project") { stage.field != nil }
        let first = try #require(stage.field)
        first.becomeFirstResponder()
        first.insertText("Order the taps")
        try await stage.wait("what is typed") { stage.field?.text == "Order the taps" }
        router.openTracker(projects[1].uri, replace: true)
        try await stage.wait("the second project's own field") { stage.field != nil && stage.field !== first }
        #expect(stage.field?.text == "")
    }

    /// A reminder tapped with the log sheet up: the check-in comes, and the
    /// sheet is over it, as the web's stays over whatever page is under it.
    @Test func aFlowComesUnderASheet() async throws {
        let stage = try await Stage(), router = stage.container.router
        try stage.logRun()
        try await stage.wait("the sheet") { stage.over == ["sheet"] && !router.overlays.kept.isEmpty }
        let typed = try #require(router.overlays.kept.values.first)
        router.open(address: "/check-in/evening")
        try await stage.wait("the check-in under it") { stage.over == ["flow", "sheet"] }
        #expect(router.overlays.kept.values.first === typed, "what was typed goes with it")
        for overlay in router.overlays.open { router.overlays.close(overlay.id) }
        try await stage.wait("the check-in alone") { stage.over == ["flow"] }
    }

    /// A link to a page takes the flow away and leaves the sheet up.
    @Test func aFlowGoesFromUnderASheet() async throws {
        let stage = try await Stage(), router = stage.container.router
        router.open(address: "/trackers/new")
        try await stage.wait("New tracker") { stage.over == ["flow"] }
        try stage.logRun()
        try await stage.wait("the sheet over it") { stage.over == ["flow", "sheet"] && !router.overlays.kept.isEmpty }
        let typed = try #require(router.overlays.kept.values.first)
        router.open(address: "/settings")
        try await stage.wait("the sheet over Settings") { router.currentPath == "/settings" && stage.over == ["sheet"] }
        #expect(router.overlays.kept.values.first === typed && router.overlays.open.count == 1)
        for overlay in router.overlays.open { router.overlays.close(overlay.id) }
        try await stage.wait("Settings alone") { stage.over.isEmpty }
        #expect(router.overlays.kept.isEmpty, "a closed sheet holds nothing")
    }

    /// Edit profile and a flow are never up together.
    @Test func aFlowComesAfterEditProfile() async throws {
        let stage = try await Stage(), router = stage.container.router
        router.open(address: "/profile/edit")
        try await stage.wait("Edit profile") { stage.over == ["sheet"] }
        router.open(address: "/trackers/new")
        try await stage.wait("New tracker") { stage.over == ["flow"] }
        router.open(address: "/profile/edit")
        try await stage.wait("Edit profile again") { stage.over == ["sheet"] }
    }

    /// Nothing of one account's is left over the next one's Home.
    @Test func anotherAccountHasNothingOver() async throws {
        let stage = try await Stage(), container = stage.container
        container.router.open(address: "/check-in/evening")
        try await stage.wait("the check-in") { stage.over == ["flow"] }
        try stage.logRun()
        try await stage.wait("the sheet over it") { stage.over == ["flow", "sheet"] }
        let first = try #require(container.store.did)
        container.store.persistNow()
        await container.signOut.switchStores(to: "did:plc:next")
        await container.signOut.switchStores(to: first)
        try await stage.wait("Home alone") { container.router.currentPath == Paths.homePath && stage.over.isEmpty }
        // And a sheet comes up as ever.
        try stage.logRun()
        try await stage.wait("a sheet of its own") { stage.over == ["sheet"] }
    }
}
