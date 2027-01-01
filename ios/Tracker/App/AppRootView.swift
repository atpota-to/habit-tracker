// The app's one screen (docs/ios/port/11-screens-home-checkin.md §2.1;
// `src/app/AppRoot.jsx`): the gate, the flow over it, the sheets and toasts
// over both, and what is on hand to every view.
//
// The gate's change draws at once. Another account is bound in the same stores,
// and the router starts over; the shell and first run are made again for it, as
// the web's reload makes them, so nothing a screen kept is the last account's.

import SwiftUI
import TrackerIntelligence
import TrackerKit

struct AppRootView: View {
    let container: AppContainer
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.colorScheme) private var colorScheme
    @State private var edges = PageEdges()

    var body: some View {
        // Read here, so each change is a new gate.
        let phase = phase, isSignedOut = container.auth.isReady && !container.auth.isAuthenticated
        Gate(phase: phase, container: container)
            .onChange(of: phase, initial: true) { _, next in container.router.gate(next) }
            .appSheets(container.config, inFlow: false)
            .editProfileSheet()
            .flowCover(container.config)
            .modifier(AppEffects(container: container))
            .saysWindowControls()
            .narrowsWindowForLargeText()
            .toastWindow(container, edges: edges)
            .preferredColorScheme(container.theme.colorScheme)
            .environment(\.pageColorScheme, container.theme.colorScheme ?? colorScheme)
            .environment(\.layoutMode, LayoutMode(width: widthClass, height: heightClass))
            .environment(\.mainColumnFrame, edges.pageColumn)
            .environment(\.pageEdges, edges)
            .environment(\.isSignedOut, isSignedOut)
            .appEnvironment(container)
    }

    private var phase: GatePhase {
        let auth = container.auth, store = container.store
        return GatePhase.of(
            auth: GatePhase.Auth(isReady: auth.isReady, isAuthenticated: auth.isAuthenticated, offline: auth.offline, termsAccepted: auth.termsAccepted),
            store: store.onboardingFacts, sync: GatePhase.Sync(online: container.sync.online),
            onboardingOpen: container.onboarding.open,
            deletion: GatePhase.Deletion(isDone: auth.marks.note != nil, isStuck: auth.marks.stuck != nil,
                                         isUnderWay: auth.marks.isFlagged(auth.session?.did)))
    }
}

extension TrackerStore {
    /// What the gate reads of the account.
    var onboardingFacts: OnboardingFacts {
        OnboardingFacts(load: loadFacts, onboardedAt: preferences?.preferences.onboardedAt,
                        hasTrackers: !trackers.isEmpty, hasFolders: !folders.isEmpty)
    }
}

extension View {
    /// Every store and service a screen reads, and the clock its words are in.
    func appEnvironment(_ container: AppContainer) -> some View {
        environment(container.router)
            .environment(container.auth)
            .environment(container.deletion)
            .environment(container.store)
            .environment(container.spaces)
            .environment(container.groups)
            .environment(container.sync)
            .environment(container.toasts)
            .environment(container.device)
            .environment(container.store.healthDevice)
            .environment(\.healthEngine, container.health)
            .environment(container.reminders)
            .environment(container.notifications)
            .environment(container.libraries)
            .environment(container.onboarding)
            .environment(container.celebrations)
            .environment(container.support)
            .environment(container.appStore)
            .environment(container.leveling)
            .environment(container.theme)
            .environment(container.loadErrors)
            .environment(container.clocks)
            .environment(container.matches)
            .environment(container.focus)
            .environment(container.siriTip)
            .environment(container.intelligence)
            .environment(\.services, container.services)
            .environment(\.social, container.social)
            .environment(\.actorDirectory, container.actors)
            .environment(\.trackThisToo, container.trackThisToo)
            .environment(\.shortcutCenter, container.shortcuts)
            // Through the store, which says when the phone's region or zone changes.
            .environment(\.storeClock, container.store.viewsClock)
            .environment(\.locale, container.store.locale)
            .environment(\.timeZone, container.store.timeZone)
    }
}

private struct Gate: View {
    let phase: GatePhase
    let container: AppContainer

    var body: some View {
        let boot = phase == .booting ? bootScreen : nil
        screen(boot).modifier(SplashCover(isUp: boot == .splash))
    }

    @ViewBuilder private func screen(_ boot: BootScreen?) -> some View {
        switch phase {
        case .booting: if let boot { booting(boot) }
        case .deleted: AccountDeletedView()
        case .deleting: DeletingAccountView()
        case .signedOut: PublicLayout()
        // Made again for the next account, whose tick it isn't.
        case .terms: AcceptTermsView().id(container.auth.session?.did)
        // The next account may be here before a frame is drawn without one, and
        // the phase then never leaves `.ready`.
        case .onboarding: FirstRunView().id(container.store.did)
        case .ready:
            // One view for both, so a window made narrower keeps what is open.
            AppShell().id(container.store.did)
            // Opened at a flow, the web draws no page under it first. The
            // cover rises over its own shape, never over Home.
            .overlay {
                if container.router.isOpeningAtFlow { BootView(shape: GatePhase.bootShape(path: container.router.gatePath)) }
            }
        }
    }

    /// The shell's chrome once someone is known to be in the app, a flow as the
    /// flow, the sidebar without the tabs while it may be first run that comes
    /// next, and the page alone, under the splash, while nobody is known.
    @ViewBuilder private func booting(_ screen: BootScreen) -> some View {
        let shape = GatePhase.bootShape(path: container.router.gatePath)
        switch screen {
        case .splash: BootView(shape: .neutral)
        case .flow: BootView(shape: shape)
        case .shell: BootingShell(shape: shape)
        case .side: BootingShell(shape: shape, hasTabs: false)
        case .offline: BootView(shape: shape, offline: true)
        }
    }

    private var bootScreen: BootScreen {
        let auth = container.auth
        return GatePhase.bootScreen(authReady: auth.isReady, storeIdle: container.store.status == .idle,
                                    onboardedAt: container.store.onboardingFacts.onboardedAt,
                                    isFlow: RouteParser.flowOf(container.router.gatePath) != nil, online: container.sync.online,
                                    hadSession: auth.hadSession, hadSessionAtLaunch: auth.hadSessionAtLaunch)
    }
}

private struct EditProfileSheet: ViewModifier {
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        // Once a flow's cover has gone (`AppRouter.holdsSheets`).
        let isShown = router.isEditingProfile && !router.isCoverUp
        content.sheet(isPresented: Binding(get: { isShown }, set: { router.isEditingProfile = $0 })) {
            EditProfileView().presentationSizing(.form).marksSheet().environment(\.isInEditProfile, true)
        }
    }
}

private extension View {
    /// Edit profile, over You (13 §12).
    func editProfileSheet() -> some View { modifier(EditProfileSheet()) }
}
