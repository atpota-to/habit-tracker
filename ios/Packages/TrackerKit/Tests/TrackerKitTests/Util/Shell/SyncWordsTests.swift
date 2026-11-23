import Foundation
import Testing
import TrackerKit

/// check-shell's `syncWords` and `syncShown` groups and 11 §2.6's vectors,
/// then every row of `js-shell-words.json`'s `sync`.
@Suite struct SyncWordsTests {
    private static func text(online: Bool = true, pending: Int = 0, syncing: Bool = false, unreachable: Bool = false) -> String {
        SyncWords.text(online: online, pending: pending, syncing: syncing, unreachable: unreachable)
    }

    @Test func words() {
        // Synced says nothing.
        #expect(Self.text() == "")
        #expect(Self.text(online: false) == "Offline")
        #expect(Self.text(online: false, pending: 3) == "Offline · 3 changes to sync")
        #expect(Self.text(online: false, pending: 1) == "Offline · 1 change to sync")
        #expect(Self.text(syncing: true) == "Syncing")
        #expect(Self.text(pending: 2, syncing: true) == "Syncing 2 changes")
        #expect(Self.text(pending: 3, syncing: true) == "Syncing 3 changes")
        #expect(Self.text(pending: 4) == "4 changes to sync")
        #expect(Self.text(pending: 3) == "3 changes to sync")
        // The server unreachable, with a curly apostrophe.
        #expect(Self.text(unreachable: true) == "Can\u{2019}t reach the server")
        #expect(Self.text(pending: 2, unreachable: true) == "Can\u{2019}t reach the server · 2 changes to sync")
        // Offline wins over unreachable.
        #expect(Self.text(online: false, unreachable: true) == "Offline")
        // 11 §2.6: offline beats unreachable beats syncing beats queued.
        #expect(Self.text(online: true, pending: 3, syncing: true, unreachable: true) == "Can\u{2019}t reach the server · 3 changes to sync")
        // A count below one is none.
        #expect(Self.text(pending: -1) == "")
        #expect(Self.text(online: false, pending: -2) == "Offline")
    }

    @Test func connection() {
        #expect(SyncWords.connection(online: true, unreachable: false) == .online)
        #expect(SyncWords.connection(online: false, unreachable: false) == .offline)
        #expect(SyncWords.connection(online: true, unreachable: true) == .unreachable)
        #expect(SyncWords.connection(online: false, unreachable: true) == .offline)
        #expect(SyncConnection.allCases.map(\.rawValue) == ["online", "offline", "unreachable"])
    }

    /// A page draws only what lasts at once.
    @Test func shown() {
        // Offline, with a queue or without, and the server unreachable: at once.
        #expect(SyncWords.shown(online: false, unreachable: false, waited: false))
        #expect(SyncWords.shown(online: true, unreachable: true, waited: false))
        // A write just made: not yet (it lands in a moment).
        #expect(!SyncWords.shown(online: true, unreachable: false, waited: false))
        // Changes that have waited.
        #expect(SyncWords.shown(online: true, unreachable: false, waited: true))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var sync: [Row]

        struct Row: Decodable {
            var online: Bool; var pending: Int; var syncing: Bool; var unreachable: Bool; var waited: Bool
            var text: String; var shown: Bool; var connection: String
        }
    }

    @Test func matchesJS() throws {
        let fixture: Fixture = try JSShellFixture.load("js-shell-words")
        var rows = Mismatches()
        var said: Set<String> = []
        for row in fixture.sync {
            let name = "online \(row.online), pending \(row.pending), syncing \(row.syncing), unreachable \(row.unreachable), waited \(row.waited)"
            rows.checkText(SyncWords.text(online: row.online, pending: row.pending, syncing: row.syncing, unreachable: row.unreachable), row.text, "syncWords(\(name))")
            rows.check(SyncWords.shown(online: row.online, unreachable: row.unreachable, waited: row.waited), row.shown, "syncShown(\(name))")
            rows.check(SyncWords.connection(online: row.online, unreachable: row.unreachable).rawValue, row.connection, "connectionOf(\(name))")
            said.insert(row.text)
        }
        rows.report("SyncWords")
        #expect(rows.checked >= 300)
        #expect(said.count >= 20, "the different words the rows say")
    }
}
