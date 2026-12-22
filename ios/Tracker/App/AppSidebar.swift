// The iPad's navigation column, filled (docs/ios/port/
// 11-screens-home-checkin.md §2.3; `src/ui/shell/Sidebar.jsx` as
// `src/app/Shell.jsx` fills it): the four places, New tracker, the next
// check-in on every page but Home, the account and the sync words.

import SwiftUI
import TrackerKit

struct AppSidebar: View {
    /// The same column while the session or the first load resolves: its links
    /// wait, there is no check-in to offer and no count.
    var booting = false
    @Environment(AppRouter.self) private var router
    @Environment(AuthSession.self) private var auth
    @Environment(NotificationStore.self) private var notifications
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock
    @Environment(\.services) private var services
    /// The app's own profile's picture, once its address is known.
    @State private var ownAvatar: URL?

    var body: some View {
        TimelineView(.everyMinute) { _ in
            SidebarColumn(
                selection: Binding(get: { current }, set: { router.select($0) }),
                badges: [.you: unread],
                badgeWords: [.you: "\(unread) new \(unread == 1 ? "notification" : "notifications")"],
                newTracker: (DesignStrings.newTracker, "N", { router.openCreate() }),
                checkin: checkin, account: account
            ) {
                SyncStatusView(layout: .sidebar)
            }
        }
        .allowsHitTesting(!booting)
        .toolbar(removing: .sidebarToggle)
        .toolbar(.hidden, for: .navigationBar)
        .task(id: profile?.avatarBlob?.cid) { ownAvatar = await avatar() }
    }

    /// The place of the page that is showing, or of the one that is coming.
    private var current: Place {
        booting ? RouteParser.tabForPath(router.gatePath, me: router.me()) ?? .home : router.selectedTab
    }

    private var unread: Int {
        guard !booting, store.did != nil else { return 0 }
        return NotificationStore.unreadCount(notifications.items, lastSeen: notifications.lastSeen)
    }

    /// The next check-in. Left out on Home, whose first card it is, and while
    /// there is nothing to start.
    private var checkin: SidebarCheckin? {
        guard !booting, router.currentPath != Paths.homePath,
            let next = store.nextCheckin(now: clock.now(), health: [:])
        else { return nil }
        return SidebarCheckin(name: next.name, text: next.text) { router.openCheckin(next.checkin.id ?? "") }
    }

    private var profile: EffectiveProfile? {
        auth.session.map { session in
            EffectiveProfile.resolve(store.profile?.profile, session: ProfileSessionLite(
                handle: session.handle, displayName: session.displayName, avatar: session.avatar, description: nil))
        }
    }

    private var account: SidebarAccount? {
        guard let profile else { return nil }
        return SidebarAccount(
            name: profile.displayName.isEmpty ? DesignStrings.you : profile.displayName,
            handle: profile.handle.isEmpty ? "" : "@\(profile.handle)",
            avatarURL: ownAvatar ?? profile.bskyAvatarUrl.flatMap(URL.init(string:))
        ) { router.openYou() }
    }

    private func avatar() async -> URL? {
        guard let blob = profile?.avatarBlob, let did = auth.session?.did, let services else { return nil }
        var image = EntryImage()
        image.image = blob
        return await services.images.resolveImageUrl(did: did, image: image)
    }
}

extension EnvironmentValues {
    /// The app's services; nil in a drawing with no app round it.
    @Entry var services: AppServices?
}
