// Create an account (docs/ios/port/11-screens-home-checkin.md §11.2;
// `src/screens/auth/CreateAccount.jsx`): a host is picked, and the handle and
// the password are chosen on its own page. The app sees neither. One press at
// a time: the rest wait while a host's page is on its way.

import SwiftUI
import TrackerKit

struct CreateAccountView: View {
    /// Where a sign-in started here returns to.
    let from: String
    /// Over nothing: a link opened it, and there is no page to go back to.
    let isRoot: Bool
    @State private var flow = CreateAccountFlow()
    /// The trip to a host, until its sheet is up.
    @State private var trip: Task<Void, Never>?
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        AuthFrame(
            title: "Create an account",
            lede: "Your account lives on a host you pick, the server that keeps your handle and your data. "
                + "You can move to another host later and keep everything.",
            wayBack: isRoot ? .landing { router.openLanding() } : .system
        ) {
            if let error = flow.error { AuthAlert(error) }
            if !sync.online { AuthAlert(CreateAccountFlow.offlineWords, turn: flow.offlineTries) }
            ConceptList(label: "Choose a host") {
                ForEach(PDSHosts.all, id: \.id) { row($0) }
            }
            AuthNote("You choose a handle and a password on the host’s own page, then come back here signed in. "
                + "The same account works in Bluesky and other Atmosphere apps.")
            VStack(alignment: .leading, spacing: Space.s3) {
                AuthNote("Already have an account?")
                Button("Sign in") { router.openSignIn() }.buttonStyle(.concept(.secondary, full: true))
            }
        }
        .onDisappear {
            // Its sheet isn't to open over the page after this one.
            trip?.cancel()
            flow.giveUp()
        }
    }

    private func row(_ host: PDSHost) -> some View {
        let value = flow.value(for: host)
        return ListRow(title: host.name, subtitle: host.region, value: value.map { ListRowValue($0) }, target: .perform { pick(host) })
            .disabled(flow.isLocked(host))
            .accessibilityLabel(Text(verbatim: host.label(value: value)))
            .accessibilityValue(Text(verbatim: ""))
    }

    private func pick(_ host: PDSHost) {
        guard flow.pick(host, online: sync.online) else { return }
        let number = flow.trip
        trip = Task {
            await auth.login(host.host, redirectPath: from)
            if !auth.isAuthenticated { flow.cameBack(from: number, auth.authError) }
        }
    }
}
