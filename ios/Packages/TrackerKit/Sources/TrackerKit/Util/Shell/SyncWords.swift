// app/syncWords.js (11 §2.6; design spec §10.5): the sync status words.
//
//   offline                 "Offline" / "Offline · 3 changes to sync"
//   the server unreachable  "Can’t reach the server" / "… · 3 changes to sync"
//                           (online, but the backend did not answer at
//                           launch: the app runs on the saved session and
//                           writes queue)
//   a flush in flight       "Syncing" / "Syncing 3 changes"
//   queued, online          "3 changes to sync"
//   synced                  "" (nothing is drawn)
//
// The web's first row, "Updating the app" (its launch update gate), is not
// ported: the App Store updates a native app.

/// Which connection state the sync words describe.
public enum SyncConnection: String, Sendable, Hashable, CaseIterable { case online, offline, unreachable }

public enum SyncWords {
    /// syncWords: the words for a sync state, or `""` when synced. The
    /// order above is the precedence: offline beats unreachable beats
    /// syncing beats queued. A count below one is none.
    public static func text(online: Bool, pending: Int, syncing: Bool, unreachable: Bool) -> String {
        let n = pending
        if !online { return n > 0 ? "Offline · \(changes(n)) to sync" : "Offline" }
        if unreachable { return n > 0 ? "Can’t reach the server · \(changes(n)) to sync" : "Can’t reach the server" }
        if syncing { return n > 0 ? "Syncing \(changes(n))" : "Syncing" }
        if n > 0 { return "\(changes(n)) to sync" }
        return ""
    }

    /// syncShown: whether a page draws the words now.
    ///
    /// Where the status takes a line of the page (a phone's title row, a
    /// flow's line under its bar) its coming and going moves what is under
    /// it, so only what lasts is drawn at once: offline and the server
    /// unreachable. The online words wait until changes have waited a few
    /// seconds (`SyncStatus.waited`), so a write that lands in a moment
    /// draws nothing. The sidebar draws at once and does not ask.
    public static func shown(online: Bool, unreachable: Bool, waited: Bool) -> Bool {
        !online || unreachable || waited
    }

    /// connectionOf.
    public static func connection(online: Bool, unreachable: Bool) -> SyncConnection {
        if !online { return .offline }
        if unreachable { return .unreachable }
        return .online
    }

    private static func changes(_ n: Int) -> String {
        "\(n) \(n == 1 ? "change" : "changes")"
    }
}
