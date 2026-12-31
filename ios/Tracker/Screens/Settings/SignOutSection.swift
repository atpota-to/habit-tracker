// Sign out, under the rows on You and on Settings (docs/ios/port/
// 13-screens-social-you.md §12.10; `src/screens/settings/SignOut.jsx`). It asks
// first whenever signing out would lose or hold back something, or lands in
// another account, and says what; otherwise it signs out at once. Changes this
// phone's storage wouldn't take are sent before it asks. A page left with
// unsaved changes, in any tab, asks about them before that.

import SwiftUI
import TrackerKit

struct SignOutSection: View {
    /// The page's head prints the handle already (You).
    var handleInHead = false
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(ToastCenter.self) private var toasts
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @State private var isAsking = false
    @State private var isLeaving = false
    /// The changes the question says are lost.
    @State private var unkept = 0

    var body: some View {
        let warning = warning
        FlowLayout(spacing: Space.s4, lineSpacing: Space.s2) {
            Button("Sign out") { Task { await signOut() } }
                .buttonStyle(.concept(.secondary, size: .sm, busy: isLeaving && !isAsking, busyLabel: "Signing out"))
            if let handle = auth.session?.handle, !handle.isEmpty, !handleInHead {
                let words = "Signed in as @\(handle)"
                Text(verbatim: HandleBreaks.within(words)).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .accessibilityLabel(Text(verbatim: words))
            }
        }
        .padding(.top, Space.s6)
        .padding(.horizontal, 6)
        .sheet(isPresented: $isAsking) {
            ConfirmSheet(
                title: "Sign out?", message: warning.isEmpty ? "Everything has synced now." : warning,
                keep: ConfirmAnswer("Stay signed in") { isAsking = false },
                confirm: ConfirmAnswer("Sign out") { await leave() }, busyLabel: "Signing out")
        }
    }

    private var warning: String {
        YouSettings.signOutMessage(
            sync.pending, YouSettings.hasDeviceCheckinSettings(checkins: device.checkins, later: device.later),
            hasHealth: auth.session.flatMap { health?.state.hasLinks(did: $0.did) } == true,
            next: auth.accounts.first { $0.signedIn && !$0.active }?.entry, unkept: unkept)
    }

    private func signOut() async {
        guard !isLeaving, await router.canLeave(under: nil) else { return }
        isLeaving = true
        unkept = await auth.unkeptChanges()
        isLeaving = false
        // What a page just saved may be waiting to sync.
        if warning.isEmpty { await leave() } else { isAsking = true }
    }

    private func leave() async {
        guard !isLeaving else { return }
        isLeaving = true
        let result = await auth.logout(losing: isAsking ? unkept : 0)
        isLeaving = false
        // Some would be lost that the question didn't say: it asks.
        if result.unkept > 0 { unkept = result.unkept }
        isAsking = result.reason == "unkept"
        // A second press within a minute discards it.
        if result.reason == "clock" { toasts.push(YouSettings.signOutClockWords, ttl: .seconds(6)) }
    }
}
