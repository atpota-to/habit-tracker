// 03-services.md §5.2a, and check-shell's "auth · the accounts on this device,
// pure (P9.1)" (`src/utils/accounts.js`).

import Foundation
import Testing
@testable import TrackerKit

struct AccountListTests {
    private let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    private let day = 86_400_000.0

    private func ms(_ iso: String) throws -> Double {
        Double(JSEpoch.ms(try #require(ISO8601DateFormatter().date(from: iso))))
    }

    private func device(_ e: AccountEntry) -> DeviceAccount { DeviceAccount(entry: e, signedIn: false, active: false) }

    // MARK: Words

    @Test func lastHere() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-18T19:20:00Z"))
        let rows = [
            ("2026-10-18T08:00:00Z", "here today"), ("2026-10-17T23:30:00Z", "here today"),
            ("2026-10-17T22:59:00Z", "here yesterday"), ("2026-10-15T12:00:00Z", "here 3 days ago"),
            ("2026-10-11T12:00:00Z", "here a week ago"), ("2026-10-08T12:00:00Z", "here a week ago"),
            ("2026-09-20T12:00:00Z", "here 4 weeks ago"), ("2026-09-01T12:00:00Z", "here 2 months ago"),
            ("2026-07-01T12:00:00Z", "here 4 months ago"), ("2025-10-01T12:00:00Z", "here over a year ago"),
            ("2026-10-19T08:00:00Z", "here today"),
        ]
        for (when, words) in rows { #expect(AccountList.lastHereWords(try ms(when), now, cal: cal) == words, "\(when)") }
        for unknown in [0, Double.nan, .infinity] { #expect(AccountList.lastHereWords(unknown, now, cal: cal) == "") }
        // check-shell's, from 20:00 on 18 October.
        let evening = try #require(ISO8601DateFormatter().date(from: "2026-10-18T19:00:00Z"))
        let t0 = Double(JSEpoch.ms(evening))
        for (ago, words) in [(0.0, "here today"), (1, "here yesterday"), (3, "here 3 days ago"), (8, "here a week ago"), (40, "here a month ago")] {
            #expect(AccountList.lastHereWords(t0 - ago * day, evening, cal: cal) == words)
        }
    }

    @Test func aRowsLine() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-10-18T19:20:00Z"))
        let alex = AccountEntry(did: "did:plc:a", handle: "alex.bsky.social", lastUsed: Double(JSEpoch.ms(now)) - day)
        #expect(AccountList.accountMeta(alex, now, cal: cal) == "@alex.bsky.social · here yesterday")
        #expect(AccountList.accountMeta(AccountEntry(did: "did:plc:a"), now, cal: cal) == "did:plc:a")
        #expect(AccountList.accountMeta(nil, now, cal: cal) == "")
    }

    @Test func names() {
        #expect(AccountList.accountLabel(AccountEntry(did: "did:plc:a", handle: "alex.test", displayName: "Alex")) == "@alex.test")
        #expect(AccountList.accountLabel(AccountEntry(did: "did:plc:a", displayName: "Alex")) == "Alex")
        #expect(AccountList.accountLabel(AccountEntry(did: "did:plc:a")) == "did:plc:a")
        #expect(AccountList.accountLabel(AccountEntry(did: "did:plc:a", handle: "did:plc:a")) == "did:plc:a")
        #expect(AccountList.accountLabel(AccountEntry(did: "")) == "" && AccountList.accountLabel(nil) == "")
        #expect(AccountList.accountName(AccountEntry(did: "did:plc:a", handle: "alex.test", displayName: "Alex")) == "Alex")
        #expect(AccountList.accountName(AccountEntry(did: "did:plc:a", handle: "alex.test", displayName: "did:plc:a")) == "alex.test")
        #expect(AccountList.accountHandle(AccountEntry(did: "did:plc:a", handle: "alex.test")) == "@alex.test")
        #expect(AccountList.accountHandle(AccountEntry(did: "did:plc:a", displayName: "Alex")) == "did:plc:a")
    }

    @Test func sentences() {
        #expect([0, 1, 2, 3, -2].map(AccountList.accountsRowValue) == ["", "", "2 signed in", "3 signed in", ""])
        let mira = AccountEntry(did: "did:plc:m", handle: "mira.test")
        #expect(AccountList.switchPendingWords(0, mira) == "" && AccountList.switchPendingWords(-1, mira) == "")
        #expect(AccountList.switchPendingWords(1, mira)
            == "One change hasn’t synced yet. It stays on this device and syncs when you’re back as @mira.test.")
        #expect(AccountList.switchPendingWords(3, nil)
            == "3 changes haven’t synced yet. They stay on this device and sync when you’re back as this account.")
        #expect(AccountList.switchPendingWords(2, AccountEntry(did: "did:plc:m", displayName: "Mira"))
            == "2 changes haven’t synced yet. They stay on this device and sync when you’re back as Mira.")
        // Those it couldn't store go with the app's memory.
        #expect(AccountList.switchPendingWords(1, mira, unkept: 1)
            == "One change hasn’t synced yet. This device can’t keep it, and coming back as @mira.test won’t bring it back.")
        #expect(AccountList.switchPendingWords(3, nil, unkept: 3)
            == "3 changes haven’t synced yet. This device can’t keep them, and coming back as this account won’t bring them back.")
        #expect(AccountList.switchPendingWords(3, mira, unkept: 1)
            == "2 changes haven’t synced yet. They stay on this device and sync when you’re back as @mira.test. "
            + "This device can’t keep one more, and coming back as @mira.test won’t bring it back.")
        #expect(AccountList.switchPendingWords(1, mira, unkept: 5) == AccountList.switchPendingWords(1, mira, unkept: 1))
        #expect(AccountList.switchPendingWords(0, mira, unkept: 2) == "")
        #expect(AccountList.carryOnWords(AccountEntry(did: "did:plc:j", handle: "jonas.test")) == "You’ll carry on as @jonas.test.")
        #expect(AccountList.carryOnWords(nil) == "")
    }

    // MARK: The list

    private let t0 = 1_792_350_000_000.0
    private var a: AccountEntry {
        AccountEntry(did: "did:plc:a", handle: "a.test", displayName: "Alex", avatar: "https://cdn/a", lastUsed: t0)
    }
    private var b: AccountEntry { AccountEntry(did: "did:plc:b", handle: "b.test", lastUsed: t0 - day) }
    private var c: AccountEntry { AccountEntry(did: "did:plc:c", handle: "c.test", lastUsed: t0 - 9 * day, signedOut: true) }

    @Test func sorts() {
        var older = a
        older.lastUsed = 1
        #expect(AccountList.sortAccounts([c, a, b, AccountEntry(did: "x"), older]) == [a, b, c])
        let odd = AccountList.sortAccounts([
            AccountEntry(did: "did:plc:y", handle: "did:plc:y", displayName: "  Y ", avatar: " ", lastUsed: .infinity),
            AccountEntry(did: "did:plc:z", handle: "handle.invalid", signedOut: false),
        ])
        #expect(odd == [AccountEntry(did: "did:plc:y", displayName: "Y"), AccountEntry(did: "did:plc:z")])
        // Equal times keep the order they came in.
        #expect(AccountList.sortAccounts(["did:3", "did:1", "did:2"].map { AccountEntry(did: $0) }).map(\.did) == ["did:3", "did:1", "did:2"])
    }

    @Test func savesAndReads() throws {
        let kv = MemoryKeyValueStore()
        AccountList.writeAccounts(kv, [b, a, c])
        #expect(AccountList.readAccounts(kv) == [a, b, c])
        #expect(kv.string(forKey: "tracker-accounts") == """
        [{"did":"did:plc:a","handle":"a.test","displayName":"Alex","avatar":"https://cdn/a","lastUsed":1792350000000},\
        {"did":"did:plc:b","handle":"b.test","displayName":null,"avatar":null,"lastUsed":1792263600000},\
        {"did":"did:plc:c","handle":"c.test","displayName":null,"avatar":null,"lastUsed":1791572400000,"signedOut":true}]
        """)
        AccountList.writeAccounts(kv, [])
        #expect(kv.keys.isEmpty)
        for broken in ["{nope", "{}", "7", "null"] {
            kv.setString(broken, forKey: AccountList.key)
            #expect(AccountList.readAccounts(kv).isEmpty)
        }
        // Only public fields are read, and a malformed entry is dropped.
        kv.setString(#"[null,3,{"did":"x"},{"handle":"h"},{"did":"did:plc:z","handle":7,"token":"SECRET","lastUsed":"9","signedOut":"yes"}]"#,
                     forKey: AccountList.key)
        #expect(AccountList.readAccounts(kv) == [AccountEntry(did: "did:plc:z")])
        #expect(try TrackerJSON.decoder.decode([AccountEntry].self, from: TrackerJSON.encoder.encode([a, c])) == [a, c])
    }

    @Test func remembers() {
        var list = AccountList.rememberAccount([b, c], BFFSessionInfo(did: "did:plc:c", handle: "c2.test"), now: t0 + 1)
        #expect(list == [AccountEntry(did: "did:plc:c", handle: "c2.test", lastUsed: t0 + 1), b])
        // A field the session lacks keeps what was saved.
        for handle in [nil, "", " ", "did:plc:a"] {
            list = AccountList.rememberAccount([a], BFFSessionInfo(did: "did:plc:a", handle: handle, displayName: "", avatar: nil), now: t0 + 2)
            #expect(list == [AccountEntry(did: "did:plc:a", handle: "a.test", displayName: "Alex", avatar: "https://cdn/a", lastUsed: t0 + 2)])
        }
        // An invalid handle wins, and reads as none; a DID-shaped name is taken as it is.
        list = AccountList.rememberAccount([a], BFFSessionInfo(did: "did:plc:a", handle: "handle.invalid", displayName: "did:plc:q"), now: t0)
        #expect(list[0].handle == nil && list[0].displayName == "did:plc:q")
        #expect(AccountList.rememberAccount([b, a], BFFSessionInfo(did: "nobody"), now: t0) == [a, b])
    }

    @Test func keepsTwelve() {
        func crowd(_ signedOut: Set<Int>) -> [AccountEntry] {
            (0 ..< 12).map { AccountEntry(did: "did:plc:\($0)", lastUsed: t0 + Double($0) * day, signedOut: signedOut.contains($0) ? true : nil) }
        }
        func dropped(_ signedOut: Set<Int>) -> Set<String> {
            let kept = AccountList.rememberAccount(crowd(signedOut), BFFSessionInfo(did: "did:plc:new"), now: t0 + 99 * day)
            #expect(kept.count == 12 && kept.first?.did == "did:plc:new")
            return Set(crowd([]).map(\.did)).subtracting(kept.map(\.did))
        }
        // The oldest signed-out one, else the oldest.
        #expect(dropped([3, 7]) == ["did:plc:3"])
        #expect(dropped([]) == ["did:plc:0"])
    }

    @Test func marksForgetsAndRefreshes() {
        var gone = b
        gone.signedOut = true
        #expect(AccountList.markSignedOut([a, b], "did:plc:b") == [a, gone])
        #expect(AccountList.markSignedOut([a], "did:plc:b") == [a])
        #expect(AccountList.forgetAccountEntry([a, b], "did:plc:b") == [a])
        let list = AccountList.refreshAccounts([b, c], ["did:plc:c": AccountProfile(handle: "c3.test", displayName: "", avatar: "https://cdn/c")])
        #expect(list == [b, AccountEntry(did: "did:plc:c", handle: "c3.test", avatar: "https://cdn/c", lastUsed: c.lastUsed, signedOut: true)])
        #expect(AccountList.needsRefresh(b) && !AccountList.needsRefresh(a))
        #expect(AccountList.needsRefresh(AccountEntry(did: "did:plc:q", avatar: "https://cdn/q")))
    }

    @Test func parts() {
        let all: Set<String> = ["did:plc:a", "did:plc:b", "did:plc:c"]
        let list = [c, a, b].map(device)
        var parts = AccountList.partitionAccounts(list, activeDid: "did:plc:a", tokens: all, refused: [])
        // A mark beats a token.
        #expect(parts.current?.entry == a && parts.others.map(\.entry) == [b] && parts.signedOut.map(\.entry) == [c])
        parts = AccountList.partitionAccounts([a, b].map(device), activeDid: "did:plc:a", tokens: ["did:plc:b"], refused: ["did:plc:b"])
        #expect(parts.others.isEmpty && parts.signedOut.map(\.id) == ["did:plc:b"])
        parts = AccountList.partitionAccounts([a, b].map(device), activeDid: nil, tokens: ["did:plc:b"], refused: [])
        #expect(parts.current == nil && parts.others.map(\.id) == ["did:plc:b"] && parts.signedOut.map(\.id) == ["did:plc:a"])

        #expect(AccountList.nextAccountAfter(list, "did:plc:a", ["did:plc:b", "did:plc:c"])?.id == "did:plc:b")
        #expect(AccountList.nextAccountAfter([a, c].map(device), "did:plc:a", ["did:plc:c"]) == nil)
        #expect(AccountList.nextAccountAfter(list, nil, all)?.id == "did:plc:a")
    }
}
