// What the app does whatever is on screen (docs/ios/port/11-screens-home-checkin.md
// §2.11; `src/app/AppRoot.jsx`): the session is checked, coming back to the
// front reads again, the account's theme and haptics are put on, a change of
// connection is said once, the watchers say what was finished, and a toast
// stands for a session that ended or an account that didn't load.

import GameController
import SwiftUI
import TrackerKit

struct AppEffects: ViewModifier {
    let container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // The system may make the scene with the app in the background:
            // coming into view is what reads the account then.
            .task { await container.start(reading: scenePhase != .background) }
            .task { await container.watchers.run() }
            .onChange(of: scenePhase, initial: true) { _, phase in
                // What a pass couldn't send is tried again only in view.
                container.store.setOnScreen(phase != .background)
                if phase != .background { container.cameIntoView() }
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active: container.becameActive()
                case .background: container.enteredBackground()
                case .inactive: break
                @unknown default: break
                }
            }
            .modifier(PreferencesSync(store: container.store, theme: container.theme))
            .modifier(ConnectionAnnouncer(sync: container.sync, auth: container.auth))
            .modifier(SignInPromptEffect(auth: container.auth, sync: container.sync, toasts: container.toasts))
            .modifier(LoadErrorPromptEffect(auth: container.auth, sync: container.sync, store: container.store,
                                            router: container.router, loadErrors: container.loadErrors))
            .modifier(KeyboardWatch(device: container.device))
            .modifier(ShellShortcuts(router: container.router))
            .modifier(TrackersViewScene(router: container.router))
            .modifier(ClockWatch(container: container))
            .modifier(ModeratorQueueLoader(container: container))
    }
}

/// `useModerator`: a moderator's queue is read once a session, whatever is on
/// screen, so every menu knows what stands and Settings' row has its count
/// (docs/ios/port/28-moderation.md §4; web D-66). Nothing is asked for anyone
/// else. Read again for the next account: a change of account clears the
/// caches, and the queue with them.
private struct ModeratorQueueLoader: ViewModifier {
    let container: AppContainer

    func body(content: Content) -> some View {
        let isOn = ModeratorHandle.isModerator(auth: container.auth, backendConfigured: container.services.moderation.isEnabled)
        // A launch opens on the saved session (00 C-332). One that is then
        // refused, or finds no connection, got no queue: asked again once the
        // account is signed in and online. A queue already read isn't.
        let canAsk = !container.auth.offline && !container.auth.needsSignIn
        let did = isOn && canAsk ? container.store.did : nil
        content.task(id: did) {
            guard let did, !did.isEmpty else { return }
            await container.social.caches.moderator.ensure(as: did)
        }
    }
}

/// `PreferencesSync.jsx`: the account's record is the truth, and this device's
/// copy of the theme is only for the first frame.
struct PreferencesSync: ViewModifier {
    let store: TrackerStore
    let theme: ThemeController

    struct Applied: Equatable {
        var theme: ThemePreference
        var haptics: Bool
    }

    func body(content: Content) -> some View {
        content.onChange(of: Self.applied(store), initial: true) { _, next in Self.apply(next, theme) }
    }

    static func applied(_ store: TrackerStore) -> Applied? {
        store.preferences.map { Applied(theme: $0.preferences.effectiveTheme, haptics: $0.preferences.effectiveHaptics) }
    }

    /// With no record, as the next account may have none, haptics are never set
    /// (on), and the device's copy of the theme stands.
    static func apply(_ next: Applied?, _ theme: ThemeController) {
        Haptics.enabled = next?.haptics
        if let next { theme.set(next.theme) }
    }
}

/// Says a change of connection once, whichever of the sync words are drawn
/// (`SyncStatus.jsx#SyncAnnouncer`). Never the words' own changes: every write
/// would say them.
private struct ConnectionAnnouncer: ViewModifier {
    let sync: SyncStatus
    let auth: AuthSession

    @State private var said: SyncWords.Connection?

    func body(content: Content) -> some View {
        let now = SyncWords.connection(online: sync.online, unreachable: auth.offline)
        content.task(id: now) {
            // What it is as the app opens is nothing new.
            guard let was = said else {
                said = now
                return
            }
            guard was != now else { return }
            // After what the change itself moved; one that changes back sooner says nothing.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            said = now
            // Signed out the words would be about changes nobody has.
            // While the account's data is being deleted there are none, and
            // that page says for itself what waits.
            if let did = auth.session?.did, !auth.marks.isFlagged(did) { AccessibilityNotification.Announcement(now.announcement).post() }
        }
    }
}

/// Whether a hardware keyboard is there: the scroll edges lift for one, and key
/// hints are drawn while this device's shortcuts are on (§2.12).
private struct KeyboardWatch: ViewModifier {
    let device: CheckinDeviceStore
    @State private var isConnected = false

    func body(content: Content) -> some View {
        content
            .environment(\.hardwareKeyboard, isConnected)
            .environment(\.keyboardHintsVisible, isConnected && device.keyboardShortcuts)
            // Once the first screen is up: the first to ask waits for the
            // system's own service to start.
            .task { read() }
            .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidConnect)) { _ in read() }
            .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)) { _ in read() }
    }

    private func read() { isConnected = Self.isThere }

    private static var isThere: Bool {
        #if DEBUG
        // A simulator has none until its own window lends the Mac's.
        if ProcessInfo.processInfo.arguments.contains("-keyboard") { return true }
        #endif
        return GCKeyboard.coalesced != nil
    }
}

/// The shell's own keys, under every screen's: N makes a tracker, / goes to the
/// page's search (`Shell.jsx`).
private struct ShellShortcuts: ViewModifier {
    let router: AppRouter
    @Environment(\.searchFocus) private var searchFocus

    func body(content: Content) -> some View {
        content.shortcuts([
            Shortcut("n", "New tracker") { router.openCreate() },
            Shortcut("/", "Search") { searchFocus() ? .handled : .ignored },
        ], isEnabled: router.phase == .ready)
    }
}

/// Keeps what the Trackers tab shows in the scene (12 §1.3). The scene isn't
/// the account's, so an account change puts all three back to their defaults,
/// through the router's own copy.
private struct TrackersViewScene: ViewModifier {
    let router: AppRouter
    @SceneStorage(TrackersViewState.SceneKey.mode) private var mode: String?
    @SceneStorage(TrackersViewState.SceneKey.grouping) private var grouping: String?
    @SceneStorage(TrackersViewState.SceneKey.board) private var board: String?
    @State private var isRestored = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !isRestored else { return }
                isRestored = true
                router.putBack(TrackersViewState(storedMode: mode, storedGrouping: grouping, storedBoard: board))
            }
            .onChange(of: router.trackersView) { _, view in
                mode = view.mode.rawValue
                grouping = view.grouping.rawValue
                board = view.boardKey
            }
    }
}

/// The clock outside the app says what the store's does, wherever it was
/// started or stopped: here, by a load, or on another device (C-73).
private struct ClockWatch: ViewModifier {
    let container: AppContainer

    private struct Reading: Equatable {
        var isKnown: Bool
        var did: String?
        var clock: RunningClockSnapshot?
    }

    func body(content: Content) -> some View {
        let auth = container.auth, store = container.store
        let reading = Reading(isKnown: auth.isReady && (store.did == nil ? !auth.isAuthenticated : store.trackersReady), did: store.did,
                              clock: store.clockSnapshot)
        content.onChange(of: reading, initial: true) { _, next in
            if next.isKnown { Task { await container.glance?.clockChanged() } }
        }
    }
}
