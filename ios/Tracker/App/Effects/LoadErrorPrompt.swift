// The first load failed and no screen says so itself (docs/ios/port/
// 11-screens-home-checkin.md §2.10, §2.16; `src/app/effects/
// LoadErrorPrompt.jsx`): a toast that stays, with Try again while there is a
// connection. When it shows and what it says are TrackerKit's
// `LoadErrorPrompt`.

import SwiftUI
import TrackerKit

struct LoadErrorPromptEffect: ViewModifier {
    let auth: AuthSession
    let sync: SyncStatus
    let store: TrackerStore
    let router: AppRouter
    let loadErrors: LoadErrorCenter
    /// It has held long enough for a screen's own card to have come up.
    @State private var hasHeld = false

    func body(content: Content) -> some View {
        let shown = LoadErrorPrompt.isShown(
            isAuthenticated: auth.isAuthenticated, needsSignIn: auth.needsSignIn, status: store.status, retrying: store.retrying,
            cardShown: (router.flow == nil ? loadErrors : loadErrors.flow).cardShown(on: router.pageInFront))
        let _ = print("ZZ body shown \(shown) held \(hasHeld) \(router.currentPath)")
        content
            .task(id: shown) {
                hasHeld = false
                guard shown else { return }
                try? await Task.sleep(for: LoadErrorPrompt.delay)
                if !Task.isCancelled { hasHeld = true }
            }
            .stateToast(shown && hasHeld, LoadErrorPrompt.toast(online: sync.online)) {
                Task { await store.refresh() }
            }
    }
}
