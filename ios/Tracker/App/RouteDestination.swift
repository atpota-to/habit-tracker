// The one table from a page to its screen (docs/ios/port/00-conventions.md
// §3.14; `src/app/routes.jsx`). A screen is built by replacing the view a case
// names, in that view's own file.

import SwiftUI
import TrackerKit

struct RouteDestination: View {
    let route: AppRoute

    var body: some View {
        screen.pageEnd().environment(\.appRoute, route)
    }

    @ViewBuilder private var screen: some View {
        switch route {
        case .checkins: CheckinsListView()
        case .checkinSetup(let id): CheckinSetupView(id: id)
        case .tracker(let uri, let suffix): RecordPage(uri: uri) { TrackerRouteView(record: $0, suffix: suffix) }
        case .trackerSettings(let uri, let section): RecordPage(uri: uri) { TrackerSettingsView(record: $0, section: section) }
        case .area(let uri): RecordPage(uri: uri) { AreaRouteView(record: $0) }
        case .profile(let actor, let tab):
            if tab == .followers || tab == .following {
                PeopleListView(actor: actor, list: tab ?? .followers)
            } else {
                ProfileView(actor: actor, tab: tab)
            }
        case .activity(let uri): RecordPage(uri: uri) { ActivityView(record: $0) }
        case .challenge(let uri): RecordPage(uri: uri) { ChallengeView(record: $0) }
        case .groups: GroupsView()
        // One group's page may lead to another's, which keeps nothing of it.
        case .group(let uri): GroupDestination(uri: uri).id(uri)
        case .notifications: NotificationsView()
        case .achievements: AchievementsView()
        case .leaderboard: LeaderboardView()
        case .settings: SettingsView()
        case .blockedAccounts: BlockedAccountsView()
        case .spaces: PrivateSpacesView()
        case .invites: InvitesView()
        case .deleteAccount: DeleteAccountView()
        // Edit profile is a sheet over You (`AppRouter.isEditingProfile`).
        case .editProfile: EditProfileView()
        case .acknowledgements: AcknowledgementsView()
        case .appleHealth: AppleHealthView()
        case .notFound(let path): NotFoundView(path: path)
        }
    }
}
