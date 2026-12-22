// The iPad's navigation column (docs/ios/port/11-screens-home-checkin.md §2.3;
// `src/ui/shell/Sidebar.jsx` as `src/app/Shell.jsx` fills it): the mark, the
// four places, New tracker, the next check-in on every page but Home, the
// account and the sync words.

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

    var body: some View {
        ViewThatFits(in: .vertical) {
            column
            ScrollView { column }.scrollBounceBehavior(.basedOnSize)
        }
        .background { Palette.surface.ignoresSafeArea() }
        .overlay(alignment: .trailing) { Palette.rule.frame(width: 1).ignoresSafeArea().accessibilityHidden(true) }
        .toolbar(removing: .sidebarToggle)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: Space.s6) {
            brand
            VStack(spacing: Space.s1) {
                ForEach(Place.allCases, id: \.self) { PlaceRow(place: $0, isCurrent: $0 == current, badge: badge($0)) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Main"))
            NewTrackerButton()
            if !booting, router.currentPath != Paths.homePath { NextCheckinBlock() }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Space.s1) {
                if auth.session != nil { AccountButton() }
                SyncStatusView(layout: .sidebar)
            }
        }
        .padding(EdgeInsets(top: 28, leading: Space.s4, bottom: Space.s6, trailing: Space.s4))
        .allowsHitTesting(!booting)
    }

    /// The place of the page that is showing, or of the one that is coming.
    private var current: Place {
        booting ? RouteParser.tabForPath(router.gatePath, me: router.me()) ?? .home : router.selectedTab
    }

    private func badge(_ place: Place) -> Int {
        guard place == .you, !booting, store.did != nil else { return 0 }
        return NotificationStore.unreadCount(notifications.items, lastSeen: notifications.lastSeen)
    }

    private var brand: some View {
        HStack(spacing: 10) {
            AppMark()
            Text(verbatim: AppInfo.name).type(.buttonSm, weight: .heavy, face: .display).foregroundStyle(Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, Space.s2)
        .accessibilityHidden(true)
    }
}

/// The four places' words and glyphs.
extension Place {
    var label: String {
        switch self {
        case .home: "Home"
        case .trackers: "Trackers"
        case .friends: "Friends"
        case .you: "You"
        }
    }

    var symbol: String {
        switch self {
        case .home: "house"
        case .trackers: "square.grid.2x2"
        case .friends: "person.2"
        case .you: "person"
        }
    }
}

private struct PlaceRow: View {
    let place: Place
    let isCurrent: Bool
    let badge: Int
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.select(place) } label: {
            HStack(spacing: Space.s3) {
                Image(systemName: isCurrent ? "\(place.symbol).fill" : place.symbol)
                    .font(.system(size: 17, weight: .semibold)).frame(width: 20, height: 20)
                    .accessibilityHidden(true)
                Text(verbatim: place.label).type(.rowSm, weight: isCurrent ? .heavy : .bold)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if badge > 0 {
                    Text(verbatim: A11yText.badgeText(badge)).type(.micro, weight: .heavy)
                        .foregroundStyle(Palette.onInk)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Palette.ink, in: .capsule)
                }
            }
            .foregroundStyle(isCurrent ? Palette.ink : Palette.ink3)
            .padding(.horizontal, Space.s3)
            .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
            .background(isCurrent ? Palette.fillOn : .clear, in: .rounded(Radius.nav))
        }
        .buttonStyle(SidebarButtonStyle())
        .accessibilityLabel(Text(verbatim: badge > 0 ? "\(place.label), \(A11yText.badgeWords(badge))" : place.label))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct SidebarButtonStyle: ButtonStyle {
    var radius: CGFloat = Radius.nav

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(.rounded(radius)).pressState(configuration.isPressed, in: .rounded(radius))
    }
}

private struct NewTrackerButton: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button { router.openCreate() } label: {
            HStack(spacing: Space.s2) {
                ConceptIconView(.plus, size: 18)
                Text(verbatim: "New tracker").type(.rowSm, weight: .bold).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize { KbdHint("N") }
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.s3)
            .frame(maxWidth: .infinity, minHeight: Size.target)
            .innerRing(Palette.line, width: 1.5, in: .rounded(Radius.nav))
        }
        .buttonStyle(SidebarButtonStyle())
    }
}

/// The next check-in, the column's one dark thing. Left out while there is
/// nothing to start.
private struct NextCheckinBlock: View {
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        TimelineView(.everyMinute) { _ in
            if let next = store.nextCheckin(now: clock.now(), health: [:]) { block(next) }
        }
    }

    private func block(_ next: NextCheckin) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: next.name).type(.micro, weight: .bold).foregroundStyle(Palette.dim).lineLimit(1)
                .padding(.leading, Space.s1)
                .accessibilityHidden(true)
            Button { router.openCheckin(next.checkin.id ?? "") } label: {
                HStack(spacing: Space.s2) {
                    Text(verbatim: next.text).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    HStack(spacing: Space.s1) {
                        Text(verbatim: "Start").fixedSize()
                        ConceptIconView(.arrowRight, size: 14)
                    }
                    .type(.secondary, weight: .bold)
                    .foregroundStyle(Palette.checkinSidebarGoInk)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 28)
                    .background(Palette.checkinSidebarGo, in: .capsule)
                    .padding(.trailing, -6)
                }
                .type(.secondary, weight: .heavy)
                .foregroundStyle(Palette.checkinInk)
                .padding(.horizontal, Space.s3)
                .frame(maxWidth: .infinity, minHeight: Size.target)
                .background(Palette.checkinSidebar, in: .rounded(Radius.nav))
                .solidRing(in: .rounded(Radius.nav))
            }
            .buttonStyle(SidebarButtonStyle())
            .accessibilityLabel(Text(verbatim: "\(next.text), Start \(next.name)"))
        }
        .padding(.horizontal, Space.s1)
    }
}

private struct AccountButton: View {
    @Environment(AppRouter.self) private var router
    @Environment(AuthSession.self) private var auth
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let session = auth.session
        let profile = EffectiveProfile.resolve(store.profile?.profile, session: session.map {
            ProfileSessionLite(handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar, description: nil)
        })
        let name = profile.displayName.isEmpty ? "You" : profile.displayName
        Button { router.openYou() } label: {
            HStack(spacing: 10) {
                AccountPicture(did: session?.did ?? "", name: name, profile: profile)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: name).type(.secondary, weight: .heavy).foregroundStyle(Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if !profile.handle.isEmpty {
                        Text(verbatim: "@\(profile.handle)").type(.micro, weight: .medium).foregroundStyle(Palette.dim).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Space.s2)
        }
        .buttonStyle(SidebarButtonStyle())
    }
}

/// Your picture: the app's own profile's, else Bluesky's, else your initials.
private struct AccountPicture: View {
    let did: String
    let name: String
    let profile: EffectiveProfile
    @Environment(\.services) private var services
    @State private var own: URL?

    var body: some View {
        AsyncImage(url: own ?? profile.bskyAvatarUrl.flatMap(URL.init(string:))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Palette.avatar.overlay {
                    Text(verbatim: A11yText.initials(of: name)).type(.initials36).foregroundStyle(Palette.ink3)
                }
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(.circle)
        .accessibilityHidden(true)
        .task(id: profile.avatarBlob?.cid) {
            guard let blob = profile.avatarBlob, let services else {
                own = nil
                return
            }
            var image = EntryImage()
            image.image = blob
            own = await services.images.resolveImageUrl(did: did, image: image)
        }
    }
}

extension EnvironmentValues {
    /// The app's services; nil in a drawing with no app round it.
    @Entry var services: AppServices?
}
