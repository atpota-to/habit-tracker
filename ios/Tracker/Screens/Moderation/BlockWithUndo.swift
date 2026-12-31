// Blocking someone, with the way back (docs/ios/port/13-screens-social-you.md
// §3.5; `src/screens/moderation/block.js`): the one block every surface uses,
// the confirm and the report sheet's offer. A block also drops your follow of
// them, so Undo puts back both.

import SwiftUI
import TrackerKit

@MainActor enum BlockWithUndo {
    /// How long the toast is up once nothing holds it.
    static let undoTTL = ToastCenter.actionTTL

    /// Blocks them and says so, with Undo.
    ///
    /// - Parameter staying: What asked for it is still there after, so VoiceOver
    ///   stays on it; else it goes to Undo.
    static func block(_ person: PersonRef, staying: Bool = false, store: TrackerStore, toasts: ToastCenter) {
        guard let did = person.did, !did.isEmpty, !store.isBlocked(did) else { return }
        let wasFollowing = store.isFollowing(did)
        store.blockUser(did)
        Haptics.fire(.warning)
        toasts.push("Blocked \(Moderation.personWords(person))", ttl: undoTTL, action: ToastAction(label: "Undo") {
            store.unblockUser(did)
            if wasFollowing { store.followUser(did) }
        }, takesFocus: !staying)
    }

    /// Unblocks them from their profile, and says so with Undo, which blocks
    /// them again.
    static func unblock(_ person: PersonRef, store: TrackerStore, toasts: ToastCenter, unblock: () -> Void, reblock: @escaping @MainActor @Sendable () -> Void) {
        // Asked before it goes.
        let toast = ProfilePage.unblockedToast(person, onBluesky: person.did.map { store.blueskyHas(.block, $0) } ?? false)
        unblock()
        toasts.push(toast, ttl: ProfilePage.undoTTL, action: ToastAction(label: "Undo", perform: reblock))
    }

    /// The words beside a Block: what it does, said honestly.
    static func line(_ person: PersonRef, store: TrackerStore) -> String {
        Moderation.blockWords(following: person.did.map(store.isFollowing) ?? false)
    }
}
