import Foundation
import Observation
import Synchronization
import Testing
@testable import TrackerKit

/// The device's check-in store (02 §2.22): 02 §5.11's vectors (check-checkin's
/// device group and check-home's Let go), what the Swift reads loosely, the
/// wait for the reminders at sign-out (C-47), and every step of
/// `js-store-device-settings.json` (London) and
/// `js-store-device-settings-santiago.json`, which ran state/checkinDevice.js
/// itself.
@Suite struct CheckinDeviceStoreTests {
    private static let did = "did:plc:me"
    private static let other = "did:plc:other"
    private static let a = "at://did:plc:me/to.atpota.tracker.number/a"
    private static let deviceOnly = ["times", "window", "remind", "reminders", "later"]

    /// The reminders as a test sees them: every account they were told to
    /// forget, done at once.
    @MainActor final class RecordingReminders: ReminderSink {
        var forgot: [String] = []

        func forget(did: String) async {
            forgot.append(did)
        }
    }

    /// Reminders whose removal runs until the test lets it end.
    @MainActor final class HangingReminders: ReminderSink {
        var forgot: [String] = []
        private var waiting: [String: CheckedContinuation<Void, Never>] = [:]

        func forget(did: String) async {
            forgot.append(did)
            await withCheckedContinuation { waiting[did] = $0 }
        }

        func release(_ did: String) {
            waiting.removeValue(forKey: did)?.resume()
        }
    }

    @MainActor private final class Flag {
        var on = false
    }

    @MainActor private static func store(_ kv: MemoryKeyValueStore = MemoryKeyValueStore(), now: String = "2026-10-18T19:20:00.000Z",
                                         reminders: (any ReminderSink)? = nil, timers: ManualStoreTimers = ManualStoreTimers())
        throws -> (CheckinDeviceStore, JSStoreDeviceFixture.MovableClock) {
        let clock = try JSStoreDeviceFixture.MovableClock(now: try JSStoreDeviceFixture.date(now), zone: "Europe/London")
        return (CheckinDeviceStore(kv: kv, clock: clock, reminders: reminders, timers: timers), clock)
    }

    /// Yields to the main actor until `done` or a thousand turns have gone.
    @MainActor private static func turn(until done: () -> Bool) async {
        var turns = 0
        while !done(), turns < 1000 {
            await Task.yield()
            turns += 1
        }
    }

    // MARK: 02 §5.11

    @Test func theKeysAreTheWebs() {
        #expect(CheckinDeviceStore.Keys.settings(Self.did) == "tracker-checkin-device-did:plc:me")
        #expect(CheckinDeviceStore.Keys.later(Self.did) == "tracker-checkin-later-did:plc:me")
        #expect(CheckinDeviceStore.Keys.letGo(Self.did) == "tracker-home-letgo-did:plc:me")
        #expect(CheckinDeviceStore.Keys.shortcuts == "tracker-keyboard-shortcuts")
        #expect(CheckinDeviceStore.laterKeepDays == 14 && CheckinDeviceStore.letGoKeepDays == 3)
    }

    /// check-checkin "device · what stays on this device".
    @MainActor @Test func theTimesAndTheWindowStayOnThisDevice() throws {
        let kv = MemoryKeyValueStore()
        let (store, _) = try Self.store(kv)
        store.bind(did: Self.did)
        // The model's { start, end } spelling, through CheckinWindow's decoding and as raw JSON.
        let modelWindow = try #require(CheckinWindow(json: ["start": "09:00", "end": "20:00"]))
        #expect(store.setSettings("mood-sample", window: .some(modelWindow)))
        #expect(store.settings(for: "mood-sample").window == CheckinWindow(from: "09:00", to: "20:00"))
        #expect(store.setSettings("mood-sample", json: ["window": ["start": "09:30", "end": "20:00"]]))
        #expect(store.settings(for: "mood-sample").window == CheckinWindow(from: "09:30", to: "20:00"))
        // The stored window draws the moments the model's spelling draws.
        let model = CheckinModel(cal: JSCoreFixture.london)
        let mood = CheckinDef(raw: ["id": "mood-sample", "name": "Mood", "trackers": [], "schedule": ["kind": "random", "count": 3]])
        #expect(model.occurrencesFor(mood, device: store.settings(for: "mood-sample"), day: "2026-10-18")
            == model.occurrencesFor(mood, device: CheckinDevice(window: CheckinWindow(from: "09:30", to: "20:00")), day: "2026-10-18"))

        store.setSettings("evening", times: .some(["7:00", "20:30", "07:00"]))
        #expect(store.settings(for: "evening").times == ["07:00", "20:30"])
        #expect(store.setSettings("evening", window: .some(CheckinWindow(from: "nope", to: "20:00"))))
        #expect(store.settings(for: "evening").window == nil)
        store.setSettings("evening", remind: true)
        #expect(store.settings(for: "evening").remind == true)
        let kept = try #require(store.checkins["evening"])
        #expect(kept.keys.allSatisfy { Self.deviceOnly.contains($0) })

        store.forgetAccount(Self.did)
        #expect(store.settings(for: "evening").times == [])
        for key in [CheckinDeviceStore.Keys.settings(Self.did), CheckinDeviceStore.Keys.later(Self.did), CheckinDeviceStore.Keys.letGo(Self.did)] {
            #expect(kv.string(forKey: key) == nil)
        }
    }

    /// check-home "let go: kept on this device, read by the sidebar as by Home".
    @MainActor @Test func letGoIsKeptPerAccount() throws {
        let kv = MemoryKeyValueStore()
        let (store, _) = try Self.store(kv)
        store.bind(did: Self.did)
        let key = "evening|2026-10-18|1"
        #expect(store.setLetGo(key, on: true))
        #expect(store.letGoSet.contains(key))
        #expect(JSStoreDeviceFixture.json(kv.string(forKey: CheckinDeviceStore.Keys.letGo(Self.did))) == [.string(key)])
        #expect(!store.setLetGo("not a key"))
        store.setLetGo(key, on: false)
        #expect(!store.letGoSet.contains(key))
        store.setLetGo(key, on: true)
        store.forgetAccount(Self.did)
        #expect(kv.string(forKey: CheckinDeviceStore.Keys.letGo(Self.did)) == nil)
    }

    @MainActor @Test func keyboardShortcutsAreOnUnlessTurnedOff() throws {
        let kv = MemoryKeyValueStore()
        let (store, _) = try Self.store(kv)
        #expect(store.keyboardShortcuts)
        store.setKeyboardShortcuts(false)
        #expect(kv.string(forKey: CheckinDeviceStore.Keys.shortcuts) == "0" && !store.keyboardShortcuts)
        store.setKeyboardShortcuts(true)
        #expect(kv.string(forKey: CheckinDeviceStore.Keys.shortcuts) == "1" && store.keyboardShortcuts)
        for text in ["1", "x", "", "false", "00"] {
            let seeded = MemoryKeyValueStore()
            seeded.setString(text, forKey: CheckinDeviceStore.Keys.shortcuts)
            #expect(try Self.store(seeded).0.keyboardShortcuts, "\(text)")
        }
        let off = MemoryKeyValueStore()
        off.setString("0", forKey: CheckinDeviceStore.Keys.shortcuts)
        #expect(try !Self.store(off).0.keyboardShortcuts)
    }

    @MainActor @Test func laterIsKeptForTwoWeeks() throws {
        let (store, clock) = try Self.store()
        store.bind(did: Self.did)
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.a))
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a])
        #expect(store.setLater("evening", date: "2026-10-18", trackerUri: Self.a))
        #expect(store.later(for: "evening", date: "2026-10-18") == [Self.a])
        // A day 15 local days old is pruned by the next write; 14 is kept.
        store.setLater("evening", date: "2026-10-04", trackerUri: Self.a)
        store.setLater("evening", date: "2026-10-03", trackerUri: Self.a)
        #expect(store.later.keys.sorted() == ["evening|2026-10-04", "evening|2026-10-18"])
        clock.set(try JSStoreDeviceFixture.date("2026-10-19T08:00:00.000Z"))
        store.setLater("morning", date: "2026-10-19", trackerUri: Self.a)
        #expect(store.later.keys.sorted() == ["evening|2026-10-18", "morning|2026-10-19"])
        #expect(!store.setLater("evening", date: "2026-1-8", trackerUri: Self.a))
        store.clearLater("evening", date: "2026-10-18")
        #expect(store.later(for: "evening", date: "2026-10-18").isEmpty)
    }

    @MainActor @Test func nothingIsWrittenWithNoAccount() throws {
        let kv = MemoryKeyValueStore()
        let (store, _) = try Self.store(kv)
        #expect(!store.setSettings("evening", times: .some(["07:00"])))
        #expect(!store.setLater("evening", date: "2026-10-18", trackerUri: Self.a))
        #expect(!store.setLetGo("evening|2026-10-18|1"))
        store.bind(did: "")
        #expect(store.did == nil)
        #expect(!store.setSettings("evening", remind: true))
        store.bind(did: Self.did)
        #expect(!store.setSettings("", remind: true))
        #expect(kv.string(forKey: CheckinDeviceStore.Keys.settings(Self.did)) == nil)
    }

    /// `.none` leaves a field and `.some(nil)` clears it.
    @MainActor @Test func aFieldLeftOutIsKeptAndANilOneCleared() throws {
        let (store, _) = try Self.store()
        store.bind(did: Self.did)
        store.setSettings("evening", times: .some(["20:30"]), window: .some(CheckinWindow(from: "18:00", to: "22:00")), remind: true)
        store.setSettings("evening", remind: false)
        #expect(store.settings(for: "evening") == CheckinDevice(times: ["20:30"], window: CheckinWindow(from: "18:00", to: "22:00"), remind: false))
        store.setSettings("evening", times: .some(nil))
        #expect(store.settings(for: "evening").times == [] && store.settings(for: "evening").window != nil)
        store.setSettings("evening", window: .some(nil))
        #expect(store.checkins["evening"] == nil)                                // no key left: the entry goes
    }

    // MARK: What the Swift reads loosely

    /// Only this store writes its keys; what it could not have written is
    /// read as none (CheckinDeviceStore.swift's header).
    @MainActor @Test func whatTheStoreCouldNotHaveWrittenReadsAsNone() throws {
        let kv = MemoryKeyValueStore()
        kv.setString(#"{"evening":5,"morning":{"times":["7:00"],"extra":1}}"#, forKey: CheckinDeviceStore.Keys.settings(Self.did))
        kv.setString(#"{"evening|2026-10-18":"x","morning|2026-10-18":["a",5]}"#, forKey: CheckinDeviceStore.Keys.later(Self.did))
        kv.setString(#"["evening|2026-10-18|1",5,"no","evening|2026-10-18|1"]"#, forKey: CheckinDeviceStore.Keys.letGo(Self.did))
        let (store, _) = try Self.store(kv)
        store.bind(did: Self.did)
        #expect(store.checkins == ["morning": ["times": ["7:00"], "extra": 1]])
        #expect(store.settings(for: "evening") == CheckinDevice(times: [], window: nil, remind: false))
        #expect(store.settings(for: "morning").times == ["07:00"])
        #expect(store.later == ["morning|2026-10-18": ["a"]])
        #expect(store.letGo == ["evening|2026-10-18|1"])
    }

    // MARK: Observation

    @MainActor @Test func aViewIsToldOnlyOfAChange() throws {
        let (store, _) = try Self.store()
        let told = Flag()
        func watch() {
            told.on = false
            withObservationTracking({ _ = (store.did, store.checkins, store.later, store.letGo, store.keyboardShortcuts) },
                                    onChange: { MainActor.assumeIsolated { told.on = true } })
        }
        watch()
        store.bind(did: Self.did)
        #expect(told.on)
        watch()
        store.bind(did: Self.did)                                                 // the same account
        store.setLater("evening", date: "2026-10-18", trackerUri: Self.a, on: false)   // already so
        store.setKeyboardShortcuts(true)                                         // already on
        store.clearLater("evening", date: "2026-10-18")                           // nothing there
        #expect(!told.on)
        store.setLater("evening", date: "2026-10-18", trackerUri: Self.a)
        #expect(told.on)
    }

    // MARK: Sign-out (C-47)

    @MainActor @Test func settleReturnsAtOnceWithNothingToWaitFor() async throws {
        let timers = ManualStoreTimers()
        let (store, _) = try Self.store(timers: timers)
        await store.settleSignOut()
        #expect(timers.waiting == 0)
        // No reminders to tell: forgetting starts nothing.
        store.forgetAccount(Self.did)
        await store.settleSignOut()
        #expect(timers.waiting == 0)
    }

    @MainActor @Test func settleWaitsForTheRemindersToGo() async throws {
        let timers = ManualStoreTimers()
        let reminders = RecordingReminders()
        let (store, _) = try Self.store(reminders: reminders, timers: timers)
        store.bind(did: Self.did)
        store.forgetAccount("")
        store.forgetAccount(Self.did)
        await store.settleSignOut()
        #expect(reminders.forgot == [Self.did])
        #expect(timers.waiting == 0)                                              // the timeout was cancelled
    }

    @MainActor @Test func settleWaitsAtMostItsTimeout() async throws {
        let timers = ManualStoreTimers()
        let reminders = HangingReminders()
        let (store, _) = try Self.store(reminders: reminders, timers: timers)
        store.forgetAccount(Self.did)
        let settled = Flag()
        let waiter = Task {
            await store.settleSignOut(timeout: .seconds(2))
            settled.on = true
        }
        await Self.turn { timers.waiting == 1 && reminders.forgot == [Self.did] }
        #expect(timers.waiting == 1 && reminders.forgot == [Self.did])
        timers.advance(by: .milliseconds(1999))
        await Self.turn { settled.on }
        #expect(!settled.on)
        timers.advance(by: .milliseconds(1))
        await waiter.value
        #expect(settled.on)
        reminders.release(Self.did)
    }

    @MainActor @Test func settleWaitsForTheLatestForget() async throws {
        let timers = ManualStoreTimers()
        let reminders = HangingReminders()
        let (store, _) = try Self.store(reminders: reminders, timers: timers)
        store.forgetAccount(Self.did)
        store.forgetAccount(Self.other)
        let settled = Flag()
        let waiter = Task {
            await store.settleSignOut()
            settled.on = true
        }
        await Self.turn { reminders.forgot.count == 2 && timers.waiting == 1 }
        reminders.release(Self.did)
        await Self.turn { settled.on }
        #expect(!settled.on)                                                      // the first one's end is not the latest's
        reminders.release(Self.other)
        await waiter.value
        #expect(settled.on && timers.waiting == 0)
    }

    // MARK: js-store-device-settings*.json

    @MainActor @Test(arguments: ["js-store-device-settings", "js-store-device-settings-santiago"])
    func everyStepMatchesTheJS(_ name: String) async throws {
        let f: JSStoreDeviceFixture.Settings = try JSStoreDeviceFixture.load(name)
        typealias Keys = CheckinDeviceStore.Keys
        let candidates = [Self.did, Self.other].flatMap { [Keys.settings($0), Keys.later($0), Keys.letGo($0)] } + [Keys.shortcuts]
        var steps = 0
        for sequence in f.sequences {
            let kv = MemoryKeyValueStore()
            for (key, text) in sequence.stored { kv.setString(text, forKey: key) }
            let clock = try JSStoreDeviceFixture.MovableClock(now: try JSStoreDeviceFixture.date(sequence.now), zone: f.zone)
            let reminders = RecordingReminders()
            let store = CheckinDeviceStore(kv: kv, clock: clock, reminders: reminders, timers: ManualStoreTimers())
            for (index, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(index) (\(step.do))"
                reminders.forgot = []
                var result: Bool?
                switch step.do {
                case "clock": clock.set(try JSStoreDeviceFixture.date(try #require(step.now)))
                case "bind": store.bind(did: step.did)
                case "set": result = store.setSettings(try #require(step.id), json: try #require(step.fields))
                case "forgetCheckin": store.forgetCheckin(try #require(step.id))
                case "setLater":
                    result = store.setLater(try #require(step.id), date: try #require(step.date), trackerUri: try #require(step.uri),
                                            on: step.on ?? true)
                case "clearLater": store.clearLater(try #require(step.id), date: try #require(step.date))
                case "setLetGo": result = store.setLetGo(try #require(step.key), on: step.on ?? true)
                case "shortcuts":
                    guard let on = step.on else {
                        Issue.record("\(at): no on")
                        continue
                    }
                    store.setKeyboardShortcuts(on)
                case "forgetAccount":
                    store.forgetAccount(try #require(step.did))
                    await store.settleSignOut()
                    #expect(reminders.forgot == step.forgot, "\(at): the reminders told")
                default: Issue.record("\(at): no such step")
                }
                #expect(result == step.result, "\(at): the answer")
                let snap = step.snapshot
                #expect(store.did == snap.did, "\(at): did")
                #expect(store.checkins == snap.checkins, "\(at): checkins")
                #expect(store.later == snap.later, "\(at): later")
                #expect(store.letGo == snap.letGo, "\(at): letGo")
                #expect(store.keyboardShortcuts == snap.keyboardShortcuts, "\(at): keyboardShortcuts")
                for (id, device) in step.settings {
                    let window = device.window.map { CheckinWindow(from: $0.from, to: $0.to) }
                    #expect(store.settings(for: id) == CheckinDevice(times: device.times, window: window, remind: device.remind), "\(at): settings of \(id)")
                }
                #expect(step.stored.keys.allSatisfy { candidates.contains($0) }, "\(at): a key the test does not look at")
                for key in candidates {
                    #expect(JSStoreDeviceFixture.sameText(kv.string(forKey: key), step.stored[key]), "\(at): stored \(key)")
                }
                steps += 1
            }
        }
        #expect(steps > (name.hasSuffix("santiago") ? 150 : 400))
    }
}
