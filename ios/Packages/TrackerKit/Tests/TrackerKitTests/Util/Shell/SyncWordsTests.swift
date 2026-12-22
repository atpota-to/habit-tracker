// SyncWords (docs/ios/port/11-screens-home-checkin.md §2.6;
// scripts/check-shell.mjs `syncWords`, `syncShown`). `Updating the app` and
// its rows belong to the web's update gate; `waited` is 02's `SyncStatus`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SyncWordsTests {
    private func words(online: Bool = true, pending: Int = 0, syncing: Bool = false, unreachable: Bool = false) -> String {
        SyncWords.text(online: online, pending: pending, syncing: syncing, unreachable: unreachable)
    }

    @Test func theWords() {
        #expect(words() == "")
        #expect(words(online: false) == "Offline")
        #expect(words(online: false, pending: 3) == "Offline · 3 changes to sync")
        #expect(words(online: false, pending: 1) == "Offline · 1 change to sync")
        #expect(words(syncing: true) == "Syncing")
        #expect(words(pending: 2, syncing: true) == "Syncing 2 changes")
        #expect(words(pending: 1, syncing: true) == "Syncing 1 change")
        #expect(words(pending: 4) == "4 changes to sync")
        #expect(words(unreachable: true) == "Can’t reach the server")
        #expect(words(pending: 2, unreachable: true) == "Can’t reach the server · 2 changes to sync")
        #expect(words(online: false, unreachable: true) == "Offline")
        #expect(words(pending: 3, syncing: true, unreachable: true) == "Can’t reach the server · 3 changes to sync")
        #expect(words(pending: -1) == "")
    }

    @Test func theConnection() {
        #expect(SyncWords.connection(online: true, unreachable: false) == .online)
        #expect(SyncWords.connection(online: false, unreachable: false) == .offline)
        #expect(SyncWords.connection(online: false, unreachable: true) == .offline)
        #expect(SyncWords.connection(online: true, unreachable: true) == .unreachable)
        #expect(SyncWords.Connection.allCases.map(\.announcement) == [
            "Back online. Your changes are syncing.",
            "You’re offline. Changes are kept and sync when you’re back.",
            "Can’t reach the server. Changes are kept and sync when it answers.",
        ])
    }

    /// A page draws at once only what lasts.
    @Test func whenDrawn() {
        #expect(SyncWords.shown(online: false, unreachable: false, waited: false))
        #expect(SyncWords.shown(online: true, unreachable: true, waited: false))
        #expect(!SyncWords.shown(online: true, unreachable: false, waited: false))
        #expect(SyncWords.shown(online: true, unreachable: false, waited: true))
    }
}
