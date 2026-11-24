import Foundation
import Observation

// state/checkinDevice.js (02 §1.17, §2.22, §3.8; D-1, D-2, D-17): what this
// device keeps about check-ins and never puts in a record.
//
// The `checkins` record holds only the shape of each schedule. What would
// publish a routine stays here, in the device's key-value store, keyed by
// DID so accounts never mix:
// - each check-in's clock times (a `times` schedule), its random window (a
//   `random` schedule) and whether this device reminds;
// - Later: the cards put off in one check-in on one day;
// - Let go: last night's unfinished occurrences this device chose not to
//   catch up on (`HomeLetGo`), so Home, the next check-in and the check-in
//   itself stop offering them.
// A second device starts with nothing here and asks for its own times.
// Keyboard shortcuts on or off (D-17) are here too, for the device and not
// per account.
//
// The keys and the texts are the web's, verbatim. Only this store writes
// them, so what it could not have written is read loosely, where the JS
// would carry it along: a settings entry that is not an object reads as
// none and is not written back, a Later entry that is not a list reads as
// none, and the items of a Later list that are not strings are left out.
//
// A check-in id is a Swift `String` key of `checkins` and `later` (and a
// member of `letGoSet`), so two ids that differ only in normalisation are
// one id here, where the JS keeps them apart; two such keys are one key of
// the stored `JSONObject` anyway (00 §3.1), and the app mints only ASCII
// ids (02's Build corrections). The rest is compared by code unit: tracker
// URIs, let-go keys, prefixes, the DID.
//
// What the JS has that this does not: the `storage` event (another tab of
// the app wrote a key), which has no counterpart on a phone.
//
// Signing out (C-47): `forgetAccount` removes the account's three keys and
// tells the reminders (`ReminderSink`), whose removal of this device's
// pending reminders `settleSignOut` waits for, at most its timeout. The
// web drops its push subscription there (pushService.js's
// `forgetPushAccount` and `dropDeviceSubscription`); the app removes its
// local notifications (`ReminderCenter`, C-75: iOS never registers a web
// push subscription).

/// What the app does with an account's reminders when this device forgets
/// the account at sign-out (C-47). The app's `ReminderCenter` is one: it
/// removes every pending check-in reminder.
///
/// No spec declares this; it stands for the two pushService.js calls of
/// `forgetCheckinDeviceAccount`.
@MainActor public protocol ReminderSink: AnyObject, Sendable {
    /// This account's reminders are gone from this device. Started by
    /// `CheckinDeviceStore.forgetAccount`; `settleSignOut` waits for it.
    func forget(did: String) async
}

/// The device's own check-in settings, Later and Let go for the account it
/// is bound to, and the keyboard shortcuts switch.
@MainActor @Observable public final class CheckinDeviceStore {
    /// `CHECKIN_DEVICE_KEYS`, verbatim.
    public nonisolated enum Keys {
        /// Each check-in's `{ times?, window?, remind? }`, by its id.
        public static func settings(_ did: String) -> String {
            "tracker-checkin-device-\(did)"
        }

        /// `{ "<checkin id>|<YYYY-MM-DD>": [tracker uri] }`.
        public static func later(_ did: String) -> String {
            "tracker-checkin-later-\(did)"
        }

        /// `["<checkin id>|<YYYY-MM-DD>|<n>"]`.
        public static func letGo(_ did: String) -> String {
            "tracker-home-letgo-\(did)"
        }

        /// `"1"` or `"0"`, for the device.
        public static let shortcuts = "tracker-keyboard-shortcuts"
    }

    /// `LATER_KEEP_DAYS`: Later is about today and the morning after; a day
    /// older than this is pruned on the next write.
    public nonisolated static let laterKeepDays = 14
    /// `LET_GO_KEEP_DAYS`: a let-go key matters only until the catch-up
    /// closes, at noon the next day.
    public nonisolated static let letGoKeepDays = 3
    /// The most clock times one check-in keeps.
    nonisolated static let maxTimes = 24

    /// The account this store reads and writes for, or nil.
    public private(set) var did: String?
    /// The stored settings by check-in id, as stored (`times?`, `window?`,
    /// `remind?`, and any key the store does not know). `settings(for:)`
    /// reads one cleaned.
    public private(set) var checkins: [String: JSONObject] = [:]
    /// Later by `"<checkin id>|<YYYY-MM-DD>"`, each list in the order the
    /// cards were put off.
    public private(set) var later: [String: [String]] = [:]
    /// The let-go keys, `"<checkin id>|<YYYY-MM-DD>|<n>"`, each once.
    public private(set) var letGo: [String] = []
    /// Single-key shortcuts (D-17): on unless this device turned them off.
    public private(set) var keyboardShortcuts = true

    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let reminders: (any ReminderSink)?
    @ObservationIgnored private let timers: any StoreTimers
    /// `_dropping`: the reminders' removal started by the last
    /// `forgetAccount`, until it ends.
    @ObservationIgnored private var dropping: Task<Void, Never>?
    @ObservationIgnored private var drops = 0

    /// `reminders` nil is a device with nothing to remove (a preview, a
    /// test): then `settleSignOut` has nothing to wait for.
    public convenience init(kv: any KeyValueStore, clock: any StoreClock, reminders: (any ReminderSink)?) {
        self.init(kv: kv, clock: clock, reminders: reminders, timers: SystemStoreTimers())
    }

    /// With timers of the caller's own: a test that moves time by hand.
    init(kv: any KeyValueStore, clock: any StoreClock, reminders: (any ReminderSink)?, timers: any StoreTimers) {
        self.kv = kv
        self.clock = clock
        self.reminders = reminders
        self.timers = timers
        // The module's `snap = freshSnapshot(null)`: no account, the switch read.
        keyboardShortcuts = Self.readShortcuts(kv)
    }

    // MARK: Lifecycle

    /// `initCheckinDevice(did)`: binds the store to the signed-in account,
    /// or to none (nil or `""`), and reads what is kept for it. Binding the
    /// account already bound does nothing.
    public func bind(did next: String?) {
        let next = next.flatMap { $0.isEmpty ? nil : $0 }
        guard !Self.same(next, did) else { return }
        did = next
        reread()
    }

    /// `forgetCheckinDeviceAccount(did)`: sign-out. Deletes what this
    /// device kept for the account (its times, windows, reminders, Later
    /// and Let go), which D-1 keeps off the PDS because it shows a routine;
    /// the shortcuts switch stays. Starts the reminders' removal, which
    /// `settleSignOut` waits for. An empty DID does nothing.
    public func forgetAccount(_ account: String) {
        guard !account.isEmpty else { return }
        kv.setString(nil, forKey: Keys.settings(account))
        kv.setString(nil, forKey: Keys.later(account))
        kv.setString(nil, forKey: Keys.letGo(account))
        if let reminders {
            drops += 1
            let mine = drops
            dropping = Task { [weak self] in
                await reminders.forget(did: account)
                // p.finally: only the latest removal clears the mark.
                if let self, self.drops == mine { self.dropping = nil }
            }
        }
        if Self.same(account, did) { reread() }
    }

    /// `settleDeviceSignOut(ms)`: waits, at most `timeout`, for the
    /// reminders' removal the last `forgetAccount` started. Returns at once
    /// when none is running.
    public func settleSignOut(timeout: Duration = .seconds(2)) async {
        guard let drop = dropping else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let settle = Settle(continuation)
            let timer = timers.after(timeout) { settle.finish() }
            Task {
                await drop.value
                timer.cancel()
                settle.finish()
            }
        }
    }

    /// The first of the drop's end and the timeout resumes the wait; the
    /// other does nothing.
    @MainActor private final class Settle {
        private var continuation: CheckedContinuation<Void, Never>?

        init(_ continuation: CheckedContinuation<Void, Never>) {
            self.continuation = continuation
        }

        func finish() {
            continuation?.resume()
            continuation = nil
        }
    }

    // MARK: Times, window, reminders

    /// `deviceSettingsFor(id)`: this device's settings for one check-in,
    /// cleaned, with the defaults filled in: `times` (sorted, padded, each
    /// once, at most 24; `[]` for none), `window` (nil for none or a
    /// malformed one) and `remind` (only a stored `true` is true).
    public func settings(for id: String) -> CheckinDevice {
        let stored = checkins[id] ?? [:]
        return CheckinDevice(times: Self.cleanTimes(stored["times"]), window: Self.cleanWindow(stored["window"]),
                             remind: stored["remind"] == .bool(true))
    }

    /// `setCheckinDevice(id, { times, window, remind })` with Swift values:
    /// `.none` leaves a field as it is and `.some(nil)` clears it (the JS
    /// `null`); for `remind`, nil leaves it. Note that a bare `nil` passed
    /// for `times` or `window` is `.none`.
    ///
    /// `times` are cleaned (`settings(for:)`), and a list that cleans to
    /// none removes the key. A `window` must be two different `HH:MM`
    /// times (`from` after `to` is a window past midnight); one that is not
    /// removes the key, and the call is still a success. `remind` true sets
    /// it and false removes it. A check-in left with no key is removed.
    /// False only when no account is bound or `id` is empty.
    @discardableResult
    public func setSettings(_ id: String, times: [String]?? = .none, window: CheckinWindow?? = .none, remind: Bool? = nil) -> Bool {
        var fields: JSONObject = [:]
        if case .some(let list) = times { fields["times"] = list.map { .array($0.map(JSONValue.string)) } ?? .null }
        if case .some(let span) = window { fields["window"] = span.map(\.json) ?? .null }
        if let remind { fields["remind"] = .bool(remind) }
        return setSettings(id, json: fields)
    }

    /// `setCheckinDevice(id, fields)` with the JS's own argument: a key
    /// that is missing is `undefined` (left as it is) and `null` clears.
    /// A `window` may be spelled `{ from, to }` or `{ start, end }` (`from`
    /// first when a side has both: `w.from ?? w.start`), so an editor
    /// seeded from the model's default window saves; it is stored as
    /// `{ from, to }`. `remind` is read for its truthiness.
    @discardableResult
    public func setSettings(_ id: String, json fields: JSONObject) -> Bool {
        guard let account = did, !id.isEmpty else { return false }
        var all = checkins
        var current = all[id] ?? [:]
        if let times = fields["times"] {
            let list = times == .null ? [] : Self.cleanTimes(times)
            if list.isEmpty { current.removeValue(forKey: "times") } else { current["times"] = .array(list.map(JSONValue.string)) }
        }
        if let span = fields["window"] {
            if span != .null, let window = Self.cleanWindow(span) {
                current["window"] = window.json
            } else {
                current.removeValue(forKey: "window")
            }
        }
        if let remind = fields["remind"] {
            if jsTruthy(remind) { current["remind"] = true } else { current.removeValue(forKey: "remind") }
        }
        if current.isEmpty { all.removeValue(forKey: id) } else { all[id] = current }
        write(.object(all.mapValues(JSONValue.object)), Keys.settings(account))
        if all != checkins { checkins = all }
        return true
    }

    /// `forgetCheckinDevice(id)`: drops everything this device kept for a
    /// check-in, its settings, its Later and its Let go (the store's
    /// `deleteCheckin`).
    public func forgetCheckin(_ id: String) {
        guard let account = did, !id.isEmpty else { return }
        var all = checkins
        all.removeValue(forKey: id)
        let prefix = Array("\(id)|".utf8)
        let keptLater = later.filter { !Array($0.key.utf8).starts(with: prefix) }
        let keptLetGo = letGo.filter { !Array($0.utf8).starts(with: prefix) }
        write(.object(all.mapValues(JSONValue.object)), Keys.settings(account))
        write(Self.laterJSON(keptLater), Keys.later(account))
        if keptLetGo.count != letGo.count { write(.array(keptLetGo.map(JSONValue.string)), Keys.letGo(account)) }
        if all != checkins { checkins = all }
        if keptLater != later { later = keptLater }
        if keptLetGo != letGo { letGo = keptLetGo }
    }

    // MARK: Later (D-2)

    /// `laterFor(id, date)`: the trackers put off in one check-in on one
    /// day, in the order they were put off.
    public func later(for id: String, date: String) -> [String] {
        later["\(id)|\(date)"] ?? []
    }

    /// `setLater(id, date, uri, on)`: puts a tracker off (`on`) or takes it
    /// back. False when no account is bound, `id` or `trackerUri` is empty,
    /// or `date` is not `YYYY-MM-DD`; true when it was already so, without a
    /// write. A write prunes every day older than `laterKeepDays` local days
    /// and every empty list.
    @discardableResult
    public func setLater(_ id: String, date: String, trackerUri: String, on: Bool = true) -> Bool {
        guard let account = did, !id.isEmpty, LocalDay.isValid(date), !trackerUri.isEmpty else { return false }
        let current = later(for: id, date: date)
        let has = current.contains { JSText.utf8Equal($0, trackerUri) }
        if has == on { return true }
        var all = later
        all["\(id)|\(date)"] = on ? current + [trackerUri] : current.filter { !JSText.utf8Equal($0, trackerUri) }
        let cutoff = dateDaysAgo(Self.laterKeepDays)
        let pruned = all.filter { key, uris in !uris.isEmpty && jsTextAtLeast(Self.lastPiece(key), cutoff) }
        write(Self.laterJSON(pruned), Keys.later(account))
        if pruned != later { later = pruned }
        return true
    }

    /// `clearLater(id, date)`: forgets one check-in's Later on one day.
    public func clearLater(_ id: String, date: String) {
        guard let account = did else { return }
        let key = "\(id)|\(date)"
        guard later[key] != nil else { return }
        var all = later
        all.removeValue(forKey: key)
        write(Self.laterJSON(all), Keys.later(account))
        later = all
    }

    // MARK: Let go (D1b)

    /// `letGoSet()`: the let-go keys as a set.
    public var letGoSet: Set<String> {
        Set(letGo)
    }

    /// `setLetGo(key, on)`: lets last night's unfinished occurrence go
    /// (`on`), or takes that back (Undo). `key` is
    /// `"<checkin id>|<YYYY-MM-DD>|<n>"` (`HomeLetGo`'s); anything else, or
    /// no account bound, is false. True when it was already so, without a
    /// write. A write prunes the keys whose date is before
    /// `letGoKeepDays` local days ago.
    @discardableResult
    public func setLetGo(_ key: String, on: Bool = true) -> Bool {
        guard let account = did, Self.isLetGoKey(key) else { return false }
        let has = letGo.contains { JSText.utf8Equal($0, key) }
        if has == on { return true }
        let cutoff = dateDaysAgo(Self.letGoKeepDays)
        // k.split('|')[1] || ''
        let kept = letGo.filter { !JSText.utf8Equal($0, key) && jsTextAtLeast(Self.pieces($0).dropFirst().first ?? "", cutoff) }
        let next = on ? kept + [key] : kept
        write(.array(next.map(JSONValue.string)), Keys.letGo(account))
        if next != letGo { letGo = next }
        return true
    }

    // MARK: Keyboard shortcuts (D-17)

    /// `setKeyboardShortcuts(on)`: stored as `"1"` or `"0"`, for the
    /// device.
    public func setKeyboardShortcuts(_ on: Bool) {
        kv.setString(on ? "1" : "0", forKey: Keys.shortcuts)
        if on != keyboardShortcuts { keyboardShortcuts = on }
    }

    // MARK: Reading and writing

    /// `freshSnapshot(did)`: everything read again from storage. Only what
    /// changed is written, so a view is told only of a change.
    private func reread() {
        let readCheckins = did.map { Self.readObject(kv, Keys.settings($0)).compactMapValues(\.objectValue) } ?? [:]
        let readLater = did.map { Self.readLater(kv, $0) } ?? [:]
        let readLetGo = did.map { Self.readLetGo(kv, $0) } ?? []
        let readShortcuts = Self.readShortcuts(kv)
        if readCheckins != checkins { checkins = readCheckins }
        if readLater != later { later = readLater }
        if readLetGo != letGo { letGo = readLetGo }
        if readShortcuts != keyboardShortcuts { keyboardShortcuts = readShortcuts }
    }

    /// `writeJson`: the value's JSON text.
    private func write(_ value: JSONValue, _ key: String) {
        guard let data = try? TrackerJSON.encode(value) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: key)
    }

    /// `dateDaysAgo(days)`: the local day `days` calendar days before today
    /// (`setDate(getDate() - days)`, so a 23 or 25 hour day moves nothing).
    private func dateDaysAgo(_ days: Int) -> String {
        let cal = clock.cal
        return cal.dayKey(cal.addingDays(-days, to: clock.now()))
    }

    /// `readJson(key, {})`: an object, or `{}` for no text, a text that is
    /// not JSON, and any other JSON value.
    private static func readObject(_ kv: any KeyValueStore, _ key: String) -> JSONObject {
        guard let text = kv.string(forKey: key), !text.isEmpty,
              case .object(let object)? = try? TrackerJSON.decode(Data(text.utf8))
        else { return [:] }
        return object
    }

    private static func readLater(_ kv: any KeyValueStore, _ did: String) -> [String: [String]] {
        readObject(kv, Keys.later(did)).compactMapValues { value in
            value.arrayValue.map { list in list.compactMap(\.stringValue) }
        }
    }

    /// `readLetGo(did)`: the strings that are let-go keys, each once, in
    /// order; none when the text is missing, not JSON or not a list.
    private static func readLetGo(_ kv: any KeyValueStore, _ did: String) -> [String] {
        guard let text = kv.string(forKey: Keys.letGo(did)), !text.isEmpty,
              case .array(let list)? = try? TrackerJSON.decode(Data(text.utf8))
        else { return [] }
        var seen = Set<[UInt8]>()
        var out: [String] = []
        for case .string(let key) in list where isLetGoKey(key) && seen.insert(Array(key.utf8)).inserted {
            out.append(key)
        }
        return out
    }

    /// `localStorage[shortcuts] !== '0'`.
    private static func readShortcuts(_ kv: any KeyValueStore) -> Bool {
        kv.string(forKey: Keys.shortcuts) != "0"
    }

    private static func laterJSON(_ later: [String: [String]]) -> JSONValue {
        .object(later.mapValues { .array($0.map(JSONValue.string)) })
    }

    // MARK: Cleaning

    /// `cleanTime(t)`: `/^([01]?\d|2[0-3]):([0-5]\d)$/` on the trimmed
    /// `String(t ?? '')`, as `HH:MM` with the hour padded (`7:00` is
    /// `07:00`), else nil. `24:00`, which `CheckinModel.parseClock` reads,
    /// is no time here.
    nonisolated static func cleanTime(_ value: JSONValue?) -> String? {
        let text: String
        switch value {
        case nil, .null?: text = ""
        default: text = jsString(value)
        }
        let bytes = Array(JSText.trim(text).utf8)
        func digit(_ i: Int, upTo top: UInt8 = UInt8(ascii: "9")) -> Bool {
            bytes[i] >= UInt8(ascii: "0") && bytes[i] <= top
        }
        guard let colon = bytes.firstIndex(of: UInt8(ascii: ":")), colon == 1 || colon == 2, bytes.count == colon + 3,
              digit(colon + 1, upTo: UInt8(ascii: "5")), digit(colon + 2)
        else { return nil }
        let hour: String
        if colon == 1 {
            guard digit(0) else { return nil }
            hour = "0" + String(decoding: bytes[0...0], as: UTF8.self)
        } else {
            // [01]\d or 2[0-3]
            guard (digit(0, upTo: UInt8(ascii: "1")) && digit(1)) || (bytes[0] == UInt8(ascii: "2") && digit(1, upTo: UInt8(ascii: "3")))
            else { return nil }
            hour = String(decoding: bytes[0...1], as: UTF8.self)
        }
        return hour + ":" + String(decoding: bytes[(colon + 1)...], as: UTF8.self)
    }

    /// `cleanTimes(list)`: each item's `cleanTime`, the ones that are
    /// times, each once, sorted, the first 24. Anything but a list is none.
    nonisolated static func cleanTimes(_ list: JSONValue?) -> [String] {
        var seen = Set<String>()
        for item in list?.arrayValue ?? [] {
            if let time = cleanTime(item) { seen.insert(time) }
        }
        // Every time is ASCII: Swift's order is the code units'.
        return Array(seen.sorted().prefix(maxTimes))
    }

    /// `cleanWindow(w)`: `{ from, to }` from `w.from ?? w.start` and
    /// `w.to ?? w.end`, both times (`cleanTime`) and not the same; else
    /// nil. A window past midnight (`from` after `to`) is one.
    nonisolated static func cleanWindow(_ window: JSONValue?) -> CheckinWindow? {
        let object = window?.objectValue
        func side(_ first: String, _ second: String) -> JSONValue? {
            if let value = object?[first], value != .null { return value }
            return object?[second]
        }
        guard let from = cleanTime(side("from", "start")), let to = cleanTime(side("to", "end")), from != to else { return nil }
        return CheckinWindow(from: from, to: to)
    }

    /// `LET_GO_RE`, `/^[^|]+\|\d{4}-\d{2}-\d{2}\|\d+$/`: three pieces
    /// between `|`s, the first not empty, the second a day's shape, the
    /// third ASCII digits.
    nonisolated static func isLetGoKey(_ key: String) -> Bool {
        let parts = pieces(key)
        guard parts.count == 3, !parts[0].isEmpty, LocalDay.isValid(parts[1]), !parts[2].isEmpty else { return false }
        return parts[2].utf8.allSatisfy { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }
    }

    /// `key.split('|')`, by code unit.
    private nonisolated static func pieces(_ key: String) -> [String] {
        key.utf8.split(separator: UInt8(ascii: "|"), omittingEmptySubsequences: false).map { String(decoding: $0, as: UTF8.self) }
    }

    /// `key.slice(key.lastIndexOf('|') + 1)`: what follows the last `|`, or
    /// the whole key.
    private nonisolated static func lastPiece(_ key: String) -> String {
        pieces(key).last ?? key
    }

    /// `a === b` for two DIDs, by code unit.
    private nonisolated static func same(_ a: String?, _ b: String?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (x?, y?): JSText.utf8Equal(x, y)
        default: false
        }
    }
}
