// The app's entry point (docs/ios/port/00-conventions.md §4.3, C-41, C-44):
// one window over the parts `AppContainer` holds, the links it is handed, and
// its turns in the background.
//
// `.backgroundTask` is what registers those turns. Registering an identifier
// again with `BGTaskScheduler` raises at launch.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit

@main
struct TrackerApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let container = AppContainer.shared

    init() {
        #if DEBUG
        FontCheck.run()
        IdleProbe.launch()
        #endif
        // An intent may be what is launching the app, and runs once this has.
        let backend = TrackerBackend(service: container.intentService)
        let navigator = TrackerNavigator(container.router)
        AppDependencyManager.shared.add(dependency: backend)
        AppDependencyManager.shared.add(dependency: navigator)
        TrackerShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if BarePage.asked == "over" { OverOurs(page: root) } else if let kind = BarePage.asked { BareHost(kind: kind) } else if let place = GalleryPlace.launch { DesignGallery(place) } else { root }
            #else
            root
            #endif
        }
        .commands { ShortcutCommands(center: container.shortcuts) }
        .backgroundTask(.appRefresh(BackgroundTasks.refreshID)) { await BackgroundTasks.refresh(AppContainer.shared) }
        .backgroundTask(.appRefresh(BackgroundTasks.healthRefreshID)) { await BackgroundTasks.healthRefresh(AppContainer.shared) }
    }

    private var root: some View {
        // One session for every picture: they keep their cache between launches.
        AppRootView(container: container)
            .asyncImageURLSession(container.imageSession)
            .environment(\.imageSession, container.imageSession)
            .onOpenURL { container.open($0) }
            .continuesOnscreen(container.router)
    }
}
