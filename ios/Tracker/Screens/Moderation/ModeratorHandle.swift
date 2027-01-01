// The viewer as a moderator (docs/ios/port/28-moderation.md §6;
// `src/hooks/useModerator.js`, `src/screens/moderation/items.jsx`; web D-64):
// nil for everyone else, so nothing of a moderator's is drawn for them. The
// server checks the account at every call; this only decides what is drawn.
//
//     @AsModerator private var staff
//     …
//     items + (staff?.items(target) ?? [])

import SwiftUI
import TrackerKit

@MainActor struct ModeratorHandle {
    let actions: ModeratorActions
    let router: AppRouter

    /// The moderator.
    var did: String { actions.did }
    /// What stands now, as their queue has it.
    var index: StandingIndex { actions.index }

    /// `capabilities.moderator`, for an account that is signed in, on a
    /// build that has a backend to ask.
    static func isModerator(auth: AuthSession?, backendConfigured: Bool) -> Bool {
        guard let auth else { return false }
        return auth.isAuthenticated && auth.moderator && backendConfigured
    }

    /// `moderatorItems`: the moderator's part of a More menu, after Report
    /// and Block. Empty for your own things, and for what names nobody.
    ///
    /// - Parameters:
    ///   - account: false leaves out the two that act on the whole account
    ///     (a tile's menu on their own profile, whose head has them).
    ///   - named: "Keep Mira off feeds" rather than "Keep off feeds".
    ///   - label: which record, where a menu has several: "Hide Run".
    ///   - separated: a rule above the first.
    func items(_ target: ReportTarget, account: Bool = true, named: Bool = false, label: String = "", separated: Bool = true) -> [MenuItem] {
        guard Moderator.canModerateTarget(target, viewerDid: did, moderator: true) else { return [] }
        return Moderator.moderatorChoices(target, index, account: account, named: named, label: label).enumerated().map { n, choice in
            MenuItem(title: choice.label, icon: Self.icon(choice.key), separated: separated && n == 0) {
                // Keep off feeds and Stop showing ask first; a hide, and
                // every undo, is one press with Undo in its toast.
                if choice.confirm { router.overlays.openModerate(target, choice) } else { run(choice, on: target) }
            }
        }
    }

    /// Does it, and says so with Undo. The person isn't told.
    func run(_ choice: ModeratorChoice, on target: ReportTarget) {
        Task { await actions.run(choice, on: target) }
    }

    private static func icon(_ key: String) -> ConceptIcon {
        switch key {
        case "hide", "limit": .eyeOff
        case "stop": .block
        default: .globe
        }
    }
}

/// The viewer's `ModeratorHandle`, nil unless they are a moderator.
@MainActor @propertyWrapper struct AsModerator: DynamicProperty {
    @Environment(AuthSession.self) private var auth: AuthSession?
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.services) private var services
    @Environment(\.social) private var social
    @Environment(\.isSignedOut) private var isSignedOut

    var wrappedValue: ModeratorHandle? {
        guard !isSignedOut, ModeratorHandle.isModerator(auth: auth, backendConfigured: services?.moderation.isEnabled == true),
              let social, let did = store.did, !did.isEmpty else { return nil }
        return ModeratorHandle(actions: ModeratorActions(store: social.caches.moderator, did: did, toasts: toasts, sync: sync), router: router)
    }
}
