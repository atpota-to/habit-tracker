// CheckinDeviceStore (docs/ios/port/02-store.md §1.17, §2.22, §3.8, vectors
// §5.11; check-checkin's "device · what stays on this device" and check-home's
// "let go"). The rows marked Node were computed by driving the real
// `src/state/checkinDevice.js` in Node 22, TZ=Europe/London, the clock pinned
// to 2026-10-18T19:20:00Z, as here.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct CheckinDeviceStoreTests {
    static let did = "did:plc:me"
    static let a = "at://did:plc:me/to.atpota.tracker.number/a"
    static let b = "at://did:plc:me/to.atpota.tracker.number/b"
    static let settingsKey = "tracker-checkin-device-did:plc:me"
    static let laterKey = "tracker-checkin-later-did:plc:me"
    static let letGoKey = "tracker-home-letgo-did:plc:me"

    let kv = MemoryKeyValueStore()
    let timers = ManualStoreTimers()

    /// 2026-10-18 20:20 in London.
    private func make(bound: Bool = true) throws -> CheckinDeviceStore {
        let clock = FixedStoreClock(now: Date(timeIntervalSince1970: 1_792_351_200),
                                    timeZone: try #require(TimeZone(identifier: "Europe/London")),
                                    locale: Locale(identifier: "en_US"))
        let store = CheckinDeviceStore(kv: kv, clock: clock, timers: timers)
        if bound { store.bind(did: Self.did) }
        return store
    }

    private func stored(_ key: String) throws -> JSONValue {
        try TrackerJSON.decode(Data(try #require(kv.string(forKey: key)).utf8))
    }

    private func keep(_ key: String, _ json: String) { kv.setString(json, forKey: key) }

    // MARK: Times, window, reminders

    /// check-checkin's group, in its order.
    @Test func whatStaysOnThisDevice() throws {
        let store = try make()
        let model = try TrackerJSON.decoder.decode(CheckinWindow.self, from: Data(#"{"start":"09:00","end":"20:00"}"#.utf8))
        #expect(store.setSettings("mood-sample", window: model))
        #expect(store.settings(for: "mood-sample").window == CheckinWindow(from: "09:00", to: "20:00"))
        #expect(try stored(Self.settingsKey) == ["mood-sample": ["window": ["from": "09:00", "to": "20:00"]]])

        #expect(store.setSettings("evening", times: ["7:00", "20:30", "07:00"]))
        #expect(store.settings(for: "evening").times == ["07:00", "20:30"])
        #expect(store.setSettings("evening", window: CheckinWindow(from: "nope", to: "20:00")))
        #expect(store.settings(for: "evening").window == nil)
        #expect(store.setSettings("evening", remind: true))
        #expect(store.settings(for: "evening") == CheckinDevice(times: ["07:00", "20:30"], window: nil, remind: true))
        let deviceOnly: Set = ["times", "window", "remind", "reminders", "later"]
        #expect(Set(try #require(store.checkins["evening"]).keys).isSubset(of: deviceOnly))

        store.forgetAccount(Self.did)
        #expect(store.settings(for: "evening").times == [])
        #expect(!kv.keys.contains { $0.contains(Self.did) })
    }

    /// Node: `cleanTime`.
    @Test func timesCleaned() throws {
        let store = try make()
        let rows: [(String, [String])] = [
            ("7:00", ["07:00"]), (" 07:00\n", ["07:00"]), ("24:00", []), ("23:59", ["23:59"]), ("7:5", []),
            ("7:60", []), ("19:00", ["19:00"]), ("29:00", []), ("007:00", []), ("", []), ("x:00", []),
            ("0:00", ["00:00"]), ("１:00", []), ("7.00", []),
        ]
        for (time, want) in rows {
            store.setSettings("t", times: [time])
            #expect(store.settings(for: "t").times == want, "\(time)")
        }
        store.setSettings("t", times: (0 ..< 30).map { "\($0 % 24):\($0 < 10 ? "0" : "")\($0)" })
        #expect(store.settings(for: "t").times == [
            "00:00", "00:24", "01:01", "01:25", "02:02", "02:26", "03:03", "03:27", "04:04", "04:28", "05:05", "05:29",
            "06:06", "07:07", "08:08", "09:09", "10:10", "11:11", "12:12", "13:13", "14:14", "15:15", "16:16", "17:17",
        ], "24 at most")
    }

    /// Node: what is left out is kept, and nothing left is nothing stored.
    @Test func settingsMerge() throws {
        let store = try make()
        store.setSettings("w", times: ["8:00"], window: CheckinWindow(from: "22:00", to: "2:00"), remind: true)
        #expect(store.settings(for: "w")
            == CheckinDevice(times: ["08:00"], window: CheckinWindow(from: "22:00", to: "02:00"), remind: true),
            "a window may run past midnight")
        store.setSettings("w", times: .some(nil))
        #expect(store.settings(for: "w")
            == CheckinDevice(times: [], window: CheckinWindow(from: "22:00", to: "02:00"), remind: true))
        store.setSettings("w", window: CheckinWindow(from: "9:00", to: "09:00"))
        #expect(store.checkins == ["w": ["remind": true]], "the same time twice is no window")
        store.setSettings("w", window: .some(nil), remind: false)
        #expect(store.checkins.isEmpty)
        #expect(kv.string(forKey: Self.settingsKey) == "{}")
        #expect(store.setSettings("w") && store.checkins.isEmpty)
        #expect(!store.setSettings("", remind: true))
        #expect(store.settings(for: "nothing") == CheckinDevice(times: [], window: nil, remind: false))
    }

    /// Node: what doesn't read is nothing; a key it doesn't know is kept.
    @Test func whatIsStored() throws {
        for junk in ["", "{", "[]", "7", "null", #""x""#] {
            for key in [Self.settingsKey, Self.laterKey, Self.letGoKey] { keep(key, junk) }
            let store = try make()
            #expect(store.checkins.isEmpty && store.later.isEmpty && store.letGo.isEmpty, "\(junk)")
            #expect(store.settings(for: "evening") == CheckinDevice(times: [], window: nil, remind: false))
        }
        keep(Self.settingsKey, #"{"evening":7,"morning":{"times":["7:00",8,null],"window":{"from":null,"start":"9:00","end":"10:00"},"remind":1,"other":2}}"#)
        let store = try make()
        #expect(store.settings(for: "evening") == CheckinDevice(times: [], window: nil, remind: false))
        #expect(store.settings(for: "morning")
            == CheckinDevice(times: ["07:00"], window: CheckinWindow(from: "09:00", to: "10:00"), remind: false))
        store.setSettings("morning", remind: true)
        #expect(store.checkins["morning"]?["other"] == 2 && store.settings(for: "morning").remind == true)
        #expect(store.settings(for: "morning").times == ["07:00"])
    }

    // MARK: The account

    @Test func accounts() throws {
        let store = try make(bound: false)
        #expect(!store.setSettings("evening", remind: true) && !store.setLater("evening", date: "2026-10-18", trackerUri: Self.a)
            && !store.setLetGo("evening|2026-10-18|1"))
        store.forgetCheckin("evening")
        store.clearLater("evening", date: "2026-10-18")
        store.bind(did: "")
        #expect(kv.keys.isEmpty && store.did == nil)

        store.bind(did: Self.did)
        store.setSettings("evening", times: ["20:30"])
        store.setLater("evening", date: "2026-10-18", trackerUri: Self.a)
        store.setLetGo("evening|2026-10-18|1")
        store.bind(did: "did:plc:b")
        #expect(store.did == "did:plc:b" && store.checkins.isEmpty && store.later.isEmpty && store.letGo.isEmpty)
        store.setSettings("evening", times: ["8:00"])
        store.bind(did: Self.did)
        #expect(store.settings(for: "evening").times == ["20:30"] && store.letGo.count == 1)
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a])
        store.bind(did: nil)
        #expect(store.checkins.isEmpty && store.later.isEmpty && store.letGo.isEmpty && store.did == nil)

        // Forgetting another account (P9.1): its keys only.
        store.bind(did: "did:plc:b")
        var removals = 0
        store.removeReminders = { removals += 1 }
        store.forgetAccount("")
        store.forgetAccount(Self.did)
        #expect(kv.keys == ["tracker-checkin-device-did:plc:b"] && store.settings(for: "evening").times == ["08:00"])
        #expect(removals == 0)
    }

    /// `settleDeviceSignOut`: at most `timeout`, never failing.
    @Test func signOutRemovesTheReminders() async throws {
        let store = try make()
        await store.settleSignOut()   // nothing being removed
        store.forgetAccount(Self.did) // and nothing to remove with
        await store.settleSignOut()

        var ends: [CheckedContinuation<Void, Never>] = []
        store.removeReminders = { await withCheckedContinuation { ends.append($0) } }
        func removing(_ n: Int) async {
            for _ in 0 ..< 10_000 where ends.count < n { await Task.yield() }
            #expect(ends.count == n)
        }
        /// Started, and waiting on the timeout's timer.
        func settle(_ timeout: Duration?) async -> Task<Void, Never> {
            let task = Task { if let timeout { await store.settleSignOut(timeout: timeout) } else { await store.settleSignOut() } }
            for _ in 0 ..< 10_000 where timers.count == 0 { await Task.yield() }
            #expect(timers.count == 1)
            return task
        }

        // Removed in time.
        store.setSettings("evening", remind: true)
        store.forgetAccount(Self.did)
        #expect(store.checkins.isEmpty)
        await removing(1)
        let first = await settle(nil)
        timers.advance(ms: 1999)
        #expect(timers.count == 1)
        ends[0].resume()
        await first.value
        #expect(timers.count == 0)
        await store.settleSignOut()

        // Not in time: the sign-out goes on, and the end that comes later is
        // nobody's.
        store.forgetAccount(Self.did)
        await removing(2)
        let second = await settle(.milliseconds(50))
        timers.advance(ms: 50)
        await second.value
        ends[1].resume()
        await Task.yield()
        await store.settleSignOut()
        #expect(timers.count == 0)
    }

    // MARK: Later

    @Test func later() throws {
        let store = try make()
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.a))
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a])
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.a))
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a])
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.b))
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a, Self.b], "in the order put off")
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: "at://nowhere", on: false))
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.a, on: false))
        #expect(try stored(Self.laterKey) == ["evening|2026-10-18": [.string(Self.b)]])
        #expect(!store.setLater("evening", date: "2026-1-8", trackerUri: Self.a))
        #expect(!store.setLater("", date: "2026-10-18", trackerUri: Self.a))
        #expect(!store.setLater("evening", date: "2026-10-18", trackerUri: ""))
        store.clearLater("evening", date: "2026-10-17")
        store.clearLater("evening", date: "2026-10-18")
        #expect(store.later.isEmpty && kv.string(forKey: Self.laterKey) == "{}")
        #expect(store.later(for: "evening", date: "2026-10-18") == [])
    }

    /// Node: days before the 4th go with the next write.
    @Test func laterPruned() throws {
        keep(Self.laterKey, #"{"evening|2026-10-03":["A"],"evening|2026-10-04":["A"],"a|b|2026-10-18":["A"],"evening|2026-10-17":"A","x|2026-10-18":[]}"#)
        let store = try make()
        #expect(store.later(for: "evening", date: "2026-10-03") == ["A"], "15 days old, until something is written")
        #expect(store.later(for: "evening", date: "2026-10-17") == [])
        store.setLater("evening", date: "2026-10-18", trackerUri: "A")
        #expect(store.later == ["evening|2026-10-04": ["A"], "a|b|2026-10-18": ["A"], "evening|2026-10-18": ["A"]])
        #expect(try stored(Self.laterKey) == ["evening|2026-10-04": ["A"], "a|b|2026-10-18": ["A"], "evening|2026-10-18": ["A"]])
        #expect(store.setLater("evening", date: "2026-10-03", trackerUri: "A"))
        #expect(store.later(for: "evening", date: "2026-10-03") == [], "too old as it is written")
        store.clearLater("evening", date: "2026-10-04")
        #expect(store.later == ["a|b|2026-10-18": ["A"], "evening|2026-10-18": ["A"]])
    }

    // MARK: Let go

    /// check-home's "let go: kept on this device".
    @Test func letGo() throws {
        let store = try make()
        let key = "evening|2026-10-18|1"
        #expect(store.setLetGo(key, on: true))
        #expect(store.letGoSet.contains(key))
        #expect(kv.string(forKey: Self.letGoKey) == #"["evening|2026-10-18|1"]"#)
        #expect(!store.setLetGo("not a key", on: true))
        #expect(store.setLetGo(key, on: false) && !store.letGoSet.contains(key))
        store.setLetGo(key)
        store.forgetAccount(Self.did)
        #expect(kv.string(forKey: Self.letGoKey) == nil && store.letGo.isEmpty)
    }

    /// Node: keys before the 15th go with the next write; one that isn't a key
    /// is refused.
    @Test func letGoKeys() throws {
        let store = try make()
        let rows: [(String, Bool, [String])] = [
            ("evening|2026-10-14|1", true, ["evening|2026-10-14|1"]),
            ("evening|2026-10-15|1", true, ["evening|2026-10-15|1"]),
            ("evening|2026-10-17|2", true, ["evening|2026-10-15|1", "evening|2026-10-17|2"]),
            ("|2026-10-18|1", false, ["evening|2026-10-15|1", "evening|2026-10-17|2"]),
            ("a|2026-10-18|", false, ["evening|2026-10-15|1", "evening|2026-10-17|2"]),
            ("a|2026-10-18|1x", false, ["evening|2026-10-15|1", "evening|2026-10-17|2"]),
            ("a|b|2026-10-18|1", false, ["evening|2026-10-15|1", "evening|2026-10-17|2"]),
            ("a|2026-10-18|12", true, ["evening|2026-10-15|1", "evening|2026-10-17|2", "a|2026-10-18|12"]),
        ]
        for (key, answer, want) in rows {
            #expect(store.setLetGo(key) == answer, "\(key)")
            #expect(store.letGo == want, "\(key)")
        }
        #expect(store.setLetGo("a|2026-10-18|12") && store.setLetGo("nope|2026-10-18|1", on: false) && store.letGo.count == 3)

        keep(Self.letGoKey, #"["a|2026-10-01|1",7,"x","b|2026-10-18|1","a|2026-10-01|1"]"#)
        let next = try make()
        #expect(next.letGo == ["a|2026-10-01|1", "b|2026-10-18|1"], "each key once")
        next.setLetGo("c|2026-10-18|1")
        #expect(next.letGo == ["b|2026-10-18|1", "c|2026-10-18|1"])
    }

    /// Node: a deleted check-in takes its own only.
    @Test func forgetOneCheckin() throws {
        let store = try make()
        for id in ["evening", "evenings"] {
            store.setSettings(id, times: ["20:30"])
            store.setLater(id, date: "2026-10-18", trackerUri: Self.a)
            store.setLetGo("\(id)|2026-10-18|1")
        }
        store.forgetCheckin("")
        store.forgetCheckin("evening")
        #expect(store.checkins == ["evenings": ["times": ["20:30"]]])
        #expect(store.later == ["evenings|2026-10-18": [Self.a]])
        #expect(store.letGo == ["evenings|2026-10-18|1"])
        #expect(try stored(Self.settingsKey) == ["evenings": ["times": ["20:30"]]])
        #expect(try stored(Self.laterKey) == ["evenings|2026-10-18": [.string(Self.a)]])
        #expect(try stored(Self.letGoKey) == ["evenings|2026-10-18|1"])
    }

    // MARK: Keyboard shortcuts

    @Test func keyboardShortcuts() throws {
        let store = try make(bound: false)
        #expect(store.keyboardShortcuts)
        store.setKeyboardShortcuts(false)
        #expect(!store.keyboardShortcuts && kv.string(forKey: "tracker-keyboard-shortcuts") == "0")
        #expect(try !make(bound: false).keyboardShortcuts, "the next launch, signed out too")
        store.bind(did: Self.did)
        store.forgetAccount(Self.did)
        #expect(!store.keyboardShortcuts && kv.keys == ["tracker-keyboard-shortcuts"], "the device's, not the account's")
        store.setKeyboardShortcuts(true)
        #expect(store.keyboardShortcuts && kv.string(forKey: "tracker-keyboard-shortcuts") == "1")
        for other in ["", "1", "false", "00"] {
            keep("tracker-keyboard-shortcuts", other)
            #expect(try make(bound: false).keyboardShortcuts, "\(other)")
        }
    }

    // MARK: The values

    @Test func windowSpellings() throws {
        func decoded(_ json: String) throws -> CheckinWindow {
            try TrackerJSON.decoder.decode(CheckinWindow.self, from: Data(json.utf8))
        }
        let want = CheckinWindow(from: "09:00", to: "20:00")
        #expect(try decoded(#"{"from":"09:00","to":"20:00"}"#) == want)
        #expect(try decoded(#"{"start":"09:00","end":"20:00"}"#) == want)
        #expect(try decoded(#"{"from":"09:00","start":"1:00","to":null,"end":"20:00"}"#) == want, "from and to first")
        #expect(try decoded("{}") == CheckinWindow(from: nil, to: nil))
        let device = CheckinDevice(times: ["07:00"], window: want, remind: true)
        let data = try TrackerJSON.encoder.encode(device)
        #expect(try TrackerJSON.decode(data)
            == ["times": ["07:00"], "window": ["from": "09:00", "to": "20:00"], "remind": true])
        #expect(try TrackerJSON.decoder.decode(CheckinDevice.self, from: data) == device)
        #expect(try TrackerJSON.decode(TrackerJSON.encoder.encode(CheckinDevice())) == [:])
    }
}
