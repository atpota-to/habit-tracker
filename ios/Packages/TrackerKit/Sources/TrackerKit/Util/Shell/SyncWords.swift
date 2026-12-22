// The offline and syncing words
// (docs/ios/port/11-screens-home-checkin.md §2.6; `src/app/syncWords.js`,
// `SyncStatus.jsx#NOTICE`). Nothing is said when everything is synced. The
// web's `Updating the app` belongs to its launch update gate and has no
// counterpart here (§2.1).

import Foundation

public enum SyncWords {
    /// `connectionOf`.
    public enum Connection: String, Sendable, Hashable, CaseIterable {
        case online, offline, unreachable

        /// What VoiceOver hears when the connection changes to this one. The
        /// words themselves are never announced: every write would say them.
        public var announcement: String {
            switch self {
            case .online: "Back online. Your changes are syncing."
            case .offline: "You’re offline. Changes are kept and sync when you’re back."
            case .unreachable: "Can’t reach the server. Changes are kept and sync when it answers."
            }
        }
    }

    /// Offline beats the server not answering, which beats online.
    public static func connection(online: Bool, unreachable: Bool) -> Connection {
        if !online { return .offline }
        return unreachable ? .unreachable : .online
    }

    /// `syncWords`: `""` when there is nothing to say. `pending` is the queued
    /// changes, `syncing` a flush in flight, `unreachable` a backend that
    /// didn't answer at launch.
    public static func text(online: Bool, pending: Int, syncing: Bool, unreachable: Bool) -> String {
        let changes = "\(pending) change\(pending == 1 ? "" : "s")"
        let waiting = pending > 0 ? "\(changes) to sync" : ""
        switch connection(online: online, unreachable: unreachable) {
        case .offline: return waiting.isEmpty ? "Offline" : "Offline · \(waiting)"
        case .unreachable: return waiting.isEmpty ? "Can’t reach the server" : "Can’t reach the server · \(waiting)"
        case .online: break
        }
        if syncing { return waiting.isEmpty ? "Syncing" : "Syncing \(changes)" }
        return waiting
    }

    /// `syncShown`: whether the words may take a line of the page now. Only
    /// what lasts is drawn at once; the online words wait until changes have
    /// `waited` (02's `SyncStatus`), so a write that lands in a moment never
    /// moves the page under the finger.
    public static func shown(online: Bool, unreachable: Bool, waited: Bool) -> Bool {
        !online || unreachable || waited
    }
}
