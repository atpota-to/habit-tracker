// Notifications (docs/ios/port/13-screens-social-you.md §4;
// `src/screens/notifications/Notifications.jsx`; not drawn): what others did
// that concerns you, by day, each line opening what it is about. A line that
// was new when the page opened says so in ink until you leave.
// `NotificationsPageModel` reads the list and marks it seen.

import SwiftUI
import TrackerKit

struct NotificationsView: View {
    @Environment(\.social) private var social
    @Environment(NotificationStore.self) private var notifications
    @State private var page: NotificationsPageModel?

    var body: some View {
        ScreenScaffold("Notifications", isRoot: false) {
            if let page { NotificationsList(page: page) }
        }
        .environment(\.pageColumn, 680)
        .pullsToRefresh { await notifications.refresh() }
        .onAppear {
            if page == nil, let social { page = NotificationsPageModel(social, notifications) }
            page?.start()
        }
        .onDisappear { page?.stop() }
    }
}

private struct NotificationsList: View {
    let page: NotificationsPageModel

    private static let when = "When someone follows you, likes or replies to what you logged, or invites you to a challenge, it shows here"

    var body: some View {
        switch page.body {
        case .comingOnline:
            EmptyState(title: "Notifications are coming online", message: "\(Self.when) once the social side is switched on.", icon: .bell)
        case .loading:
            LoadingRegion(label: "Loading your notifications") { ForEach(0..<3, id: \.self) { _ in SkeletonRow() } }
        case .offline:
            EmptyState(title: "You’re offline", message: "Notifications need a connection. They show here when you’re back.",
                       icon: .offline, live: true)
        case .failed:
            EmptyState(title: "Couldn’t load your notifications", message: "The social feed didn’t answer just now.", icon: .alert,
                       live: true) {
                TryAgainButton(size: .sm, onRetry: page.retry, busy: page.isLoading)
            }
        case .nothing:
            EmptyState(title: "Nothing yet", message: "\(Self.when).", icon: .bell, live: true) {
                Button("Check again", action: page.retry)
                    .buttonStyle(.concept(.secondary, size: .sm, busy: page.isLoading, busyLabel: "Loading again"))
            }
        case .days: days
        }
    }

    private var days: some View {
        VStack(alignment: .leading, spacing: Space.s6) {
            if page.isStale {
                ReadFailed("Couldn’t check for new ones. These are from earlier.", offline: "You’re offline. These are from earlier.",
                           busy: page.isLoading, onRetry: page.retry)
                    .padding(.horizontal, 6)
            }
            // The words that change with the clock: which day is today.
            MinuteClock { now in
                VStack(alignment: .leading, spacing: Space.s6) {
                    ForEach(page.days(now: now)) { NotificationDayList(day: $0, page: page) }
                }
            }
        }
    }
}

/// A day: its name over its lines, and on iPad a panel round them.
private struct NotificationDayList: View {
    let day: NotificationDay
    let page: NotificationsPageModel
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            content
        } else {
            content.padding(.top, Space.s3).padding(.horizontal, Space.s5).padding(.bottom, Space.s2)
                .background(Palette.surface, in: .rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: day.label)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "\(day.label) \(day.countText)"))
                .heading(2)
                .padding(.leading, 6)
                .padding(.bottom, 2)
            ConceptList(label: day.label) {
                ForEach(Array(day.rows.enumerated()), id: \.offset) { NotificationLineRow(n: $0.element.n, page: page) }
            }
        }
    }
}

private struct NotificationLineRow: View {
    let n: NotificationRow
    let page: NotificationsPageModel
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    var body: some View {
        let who = page.actor(n), isNew = page.isNew(n), quote = YouNotifications.quote(n)
        let meta = YouNotifications.meta(n, isNew: isNew, cal: clock.cal), time = Notifications.clock(n, cal: clock.cal)
        let target = target(who)
        let row = ListRow(
            title: YouNotifications.title(n, name: who.displayName),
            a11yValue: [quote, isNew ? "New" : "", time].filter { !$0.isEmpty }.joined(separator: ", "), target: target?.action,
            leading: { face(who) },
            subtitle: {
                VStack(alignment: .leading, spacing: 0) {
                    if !quote.isEmpty {
                        Text(verbatim: quote).type(.body, weight: .regular).foregroundStyle(Palette.ink2).lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 2)
                    }
                    if !meta.isEmpty { words(isNew: isNew, time: time) }
                }
            })
        if let route = target?.route { row.opens(route) } else { row }
    }

    /// "New · 20:15", New in ink.
    private func words(isNew: Bool, time: String) -> Text {
        let after = Text(verbatim: isNew && !time.isEmpty ? " · \(time)" : time)
        guard isNew else { return after }
        return Text("\(Text(verbatim: "New").font(TypeRole.caption.font(weight: .heavy)).foregroundStyle(Palette.ink))\(after)")
    }

    @ViewBuilder private func face(_ who: BskyProfile) -> some View {
        if let group = page.group(n) {
            GroupFace(did: group.did, name: group.name, cid: group.cid)
        } else {
            let name = who.displayName.isEmpty ? n.actorHandle ?? "" : who.displayName
            Avatar(name: name, initials: name.isEmpty ? YouNotifications.actorInitials(n) : nil, imageURL: URL(string: who.avatar))
        }
    }

    /// Where the line leads, and the page that is, for the way back.
    private func target(_ who: BskyProfile) -> (action: ActionTarget, route: AppRoute)? {
        switch Notifications.target(n) {
        case .profile(let did, let handle):
            let actor = handle ?? did
            let hint = PersonRef(did: did, handle: handle, name: who.displayName, avatar: who.avatar)
            return (.perform { router.openProfile(actor, hint: hint) }, .profile(actor: actor, tab: nil))
        case .challenge(let uri): return (.perform { router.openChallenge(uri) }, .challenge(uri: uri))
        case .activity(let uri): return (.perform { router.openActivity(uri) }, .activity(uri: uri))
        case .group(let ref): return (.perform { router.openGroup(ref) }, .group(uri: ref))
        case .record(let uri):
            switch RouteParser.recordKind(Permalinks.splitAtUri(uri)?.collection) {
            case .tracker: return (.perform { router.openTracker(uri) }, .tracker(uri: uri, suffix: nil))
            case .folder: return (.perform { router.openArea(uri: uri) }, .area(uri: uri))
            case .challenge, .entry, nil: return nil
            }
        case nil: return nil
        }
    }
}

#if DEBUG
#Preview("NotificationsView") {
    NavigationStack { NotificationsView() }.appEnvironment(.preview())
}
#endif
