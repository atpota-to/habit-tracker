// The session ended (docs/ios/port/11-screens-home-checkin.md §2.10;
// `src/app/effects/SignInPrompt.jsx`): a toast that stays says that nothing is
// lost and offers the way back in. When it shows and what it says are
// TrackerKit's `SignInPrompt`.

import SwiftUI
import TrackerKit

struct SignInPromptEffect: ViewModifier {
    let auth: AuthSession
    let sync: SyncStatus
    let toasts: ToastCenter

    func body(content: Content) -> some View {
        // An account being deleted says so on its own screen.
        let isShown = SignInPrompt.isShown(isAuthenticated: auth.isAuthenticated, needsSignIn: auth.needsSignIn)
            && !auth.marks.isFlagged(auth.session?.did)
        content.stateToast(isShown,
                           SignInPrompt.toast(reason: auth.signInReason?.rawValue, online: sync.online)) {
            Task { await Self.signIn(auth, toasts) }
        }
    }

    /// Signs in again as the account you're in, and says what went wrong, if
    /// anything did. By its DID: a handle may be someone else's by now. `login`
    /// throws nothing: `authError` is its answer (C-137).
    static func signIn(_ auth: AuthSession, _ toasts: ToastCenter) async {
        guard let session = auth.session else { return }
        await auth.login(session.did)
        let words = AuthWords.signInErrorWords(auth.authError)
        if !words.isEmpty, words != AuthWords.cancelled { toasts.push(words, .error) }
    }
}
