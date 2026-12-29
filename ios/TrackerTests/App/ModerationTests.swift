// Block and report as every screen shares them, and the number on the app's
// icon (docs/ios/port/13-screens-social-you.md §3, §18), over a sample account.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct ModerationTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt
    private static let mira = PersonRef(did: "did:plc:somebody", handle: "somebody.test", name: "Somebody Else")

    private func launch(_ words: String, notifications: PreviewNotifications? = nil) async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: Self.london), notifications: notifications)
        await container.start()
        try await wait { container.store.loadedAt != nil }
        return container
    }

    /// Waits for `isDone`, at most ten seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    // MARK: Block

    /// It drops the follow too, and Undo puts back both.
    @Test func aBlockAndItsUndo() async throws {
        let app = try await launch("-fixture default"), did = try #require(Self.mira.did)
        #expect(BlockWithUndo.line(Self.mira, store: app.store) == Moderation.blockWords(following: false))
        app.store.followUser(did)
        #expect(BlockWithUndo.line(Self.mira, store: app.store) == Moderation.blockWords(following: true))
        BlockWithUndo.block(Self.mira, store: app.store, toasts: app.toasts)
        #expect(app.store.isBlocked(did) && !app.store.isFollowing(did))
        let toast = try #require(app.toasts.toasts.last)
        #expect(toast.message == "Blocked Somebody Else" && toast.action?.label == "Undo")

        // Once is enough: a second press says nothing more.
        let said = app.toasts.toasts.count
        BlockWithUndo.block(Self.mira, store: app.store, toasts: app.toasts)
        #expect(app.toasts.toasts.count == said)

        toast.action?.perform()
        #expect(!app.store.isBlocked(did) && app.store.isFollowing(did))
    }

    /// Nobody you didn't follow is followed by an Undo.
    @Test func undoFollowsNobodyNew() async throws {
        let app = try await launch("-fixture default"), did = try #require(Self.mira.did)
        BlockWithUndo.block(Self.mira, store: app.store, toasts: app.toasts)
        try #require(app.toasts.toasts.last).action?.perform()
        #expect(!app.store.isBlocked(did) && !app.store.isFollowing(did))
        BlockWithUndo.block(PersonRef(handle: "no.did"), store: app.store, toasts: app.toasts)
        #expect(app.toasts.toasts.last?.message != "Blocked @no.did")
    }

    @Test func anUnblockAndItsUndo() async throws {
        let app = try await launch("-fixture default"), did = try #require(Self.mira.did), store = app.store
        store.blockUser(did)
        BlockWithUndo.unblock(Self.mira, store: store, toasts: app.toasts, unblock: { store.unblockUser(did) }) { store.blockUser(did) }
        let toast = try #require(app.toasts.toasts.last)
        #expect(!store.isBlocked(did) && toast.message == "Unblocked Somebody Else." && toast.action?.label == "Undo")
        toast.action?.perform()
        #expect(store.isBlocked(did))
    }

    @Test func theBlockItemAsks() {
        let moderation = ModerationController()
        let item = moderation.blockItem(Self.mira)
        #expect(item.title == "Block Somebody Else" && moderation.asking == nil)
        item.action()
        #expect(moderation.asking?.person == Self.mira)
        #expect(moderation.blockItem(PersonRef(did: "did:plc:x", handle: "x.test")).title == "Block @x.test")
        // Nobody to block, nobody to ask about.
        moderation.asking = nil
        moderation.block(PersonRef(handle: "x.test"))
        #expect(moderation.asking == nil)
    }

    // MARK: Report

    @Test func whatMayBeReported() async throws {
        let app = try await launch("-fixture default"), me = try #require(app.store.did)
        let account = ReportTarget(type: "account", did: Self.mira.did, handle: Self.mira.handle, name: Self.mira.name)
        func item(_ target: ReportTarget, viewer: String?, label: String? = nil, services: AppServices?) -> MenuItem? {
            ReportItems.item(target: target, viewerDid: viewer, label: label, services: services, router: app.router)
        }
        let report = try #require(item(account, viewer: me, services: app.services))
        #expect(report.title == "Report Somebody Else" && report.icon == .flag)
        #expect(item(account, viewer: me, label: "Report this tracker", services: app.services)?.title == "Report this tracker")
        // Signed out, no app round it, your own, and a record nobody can find.
        #expect(item(account, viewer: nil, services: app.services) == nil && item(account, viewer: "", services: app.services) == nil)
        #expect(item(account, viewer: me, services: nil) == nil)
        #expect(item(ReportTarget(type: "account", did: me), viewer: me, services: app.services) == nil)
        #expect(item(ReportTarget(type: "tracker", did: Self.mira.did), viewer: me, services: app.services) == nil)
        report.action()
        guard case .report(let asked) = app.router.overlays.presented?.payload else { return #expect(Bool(false), "no sheet") }
        #expect(asked == account)
    }

    // MARK: The icon's number

    /// The You tab's count, there only once the app may notify, gone as the
    /// notifications are read and as the account leaves.
    @Test func theCountOnTheIcon() async throws {
        let system = PreviewNotifications(.notAsked)
        let app = try await launch("-fixture default -social -unread", notifications: system)
        try await wait { app.notifications.unread > 0 }
        await app.badge.sync()
        #expect(system.badges.isEmpty, "nobody was asked, and it never asks")

        // Allowed for a reminder, and back in the app.
        let count = app.notifications.unread
        system.set(.granted)
        app.becameActive()
        try await wait { system.badges.last == count }

        app.notifications.markAllRead()
        try await wait { system.badges.last == 0 }
    }
}
