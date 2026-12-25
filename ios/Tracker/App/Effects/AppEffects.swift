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
            .task { await container.start() }
            .task { await container.watchers.run() }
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
            .modifier(PlacesScene(router: container.router))
            .modifier(ClockWatch(container: container))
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
            if auth.isAuthenticated { AccessibilityNotification.Announcement(now.announcement).post() }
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
                // A search Siri opened the app for is there already.
                let query = router.trackersView.query
                router.trackersView = TrackersViewState(storedMode: mode, storedGrouping: grouping, storedBoard: board)
                router.trackersView.query = query
            }
            .onChange(of: router.trackersView) { _, view in
                mode = view.mode.rawValue
                grouping = view.grouping.rawValue
                board = view.boardKey
            }
    }
}

/// Keeps the pages the app is at in the scene, and opens it at them when the
/// system has ended it. Signed out there is nobody to keep them for.
private struct PlacesScene: ViewModifier {
    let router: AppRouter
    @SceneStorage("app.places") private var kept: Data?
    @State private var isRestored = false

    private struct Reading: Equatable {
        var isSignedOut: Bool
        var places: KeptPlaces?
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: kept, initial: true) { _, now in print("PROBE kept now", now.map { String(decoding: $0, as: UTF8.self) } ?? "nil", "phase", String(describing: router.phase)) }
            .onAppear {
                print("PROBE appear", isRestored, kept?.count ?? -1)
                guard !isRestored else { return }
                isRestored = true
                if Self.isOn, let places = kept.flatMap({ try? JSONDecoder().decode(KeptPlaces.self, from: $0) }) { router.putBack(places) }
            }
            .onChange(of: Reading(isSignedOut: router.phase == .signedOut, places: router.placesNow)) { _, now in
                if let places = now.places { kept = try? JSONEncoder().encode(places) } else if now.isSignedOut { kept = nil }
            }
    }

    private static var isOn: Bool {
        #if DEBUG
        // The sample account opens at Home, or at `-route`, unless it is asked.
        let arguments = ProcessInfo.processInfo.arguments
        return !arguments.contains("-fixture") || arguments.contains("-keep-place")
        #else
        return true
        #endif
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
