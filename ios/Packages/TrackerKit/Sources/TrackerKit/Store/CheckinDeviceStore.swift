// What a check-in keeps on this device alone (docs/ios/port/02-store.md
// §1.17, §2.22, §3.8; decisions D-1, D-2, D-17; `src/state/checkinDevice.js`).
// The public setup record holds only a schedule's shape. What would publish a
// routine stays here, per account:
//
// - each check-in's clock times, its random window and whether this device
//   reminds you (`tracker-checkin-device-<did>`);
// - Later: the cards put off within one check-in on one day
//   (`tracker-checkin-later-<did>`);
// - Let go: last night's unfinished check-ins this device chose not to catch
//   up on (`tracker-home-letgo-<did>`).
//
// Single-key keyboard shortcuts (`tracker-keyboard-shortcuts`, "1" or "0",
// on by default) are the device's, not the account's: they depend on the
// keyboard in front of you, and the signed-out pages read them too.
//
// `TrackerStore` binds it to the signed-in account and tells it when a
// check-in is deleted; it knows nothing of the store.

import Foundation
import Observation

@MainActor @Observable public final class CheckinDeviceStore {
    public private(set) var did: String?
    /// Each check-in's stored settings, raw: `times`, `window`, `remind`.
    public private(set) var checkins: [String: JSONObject] = [:]
    /// `"<checkinId>|<YYYY-MM-DD>"` → the trackers put off, in the order they were.
    public private(set) var later: [String: [String]] = [:]
    /// `"<checkinId>|<YYYY-MM-DD>|<n>"` keys, in the order they were let go.
    public private(set) var letGo: [String] = []
    public private(set) var keyboardShortcuts = true

    /// Removes every reminder this app has scheduled (03's
    /// `ReminderCenter.removeAll()`), set by the app. Signing out asks for it,
    /// so nothing reminds this device of the account left.
    @ObservationIgnored public var removeReminders: (@MainActor () async -> Void)?

    /// `LATER_KEEP_DAYS`: Later is about today and the morning after.
    static let laterKeepDays = 14
    /// `LET_GO_KEEP_DAYS`: a key only matters until noon the next day.
    static let letGoKeepDays = 3
    /// The most clock times a check-in keeps.
    static let maxTimes = 24

    static let shortcutsKey = "tracker-keyboard-shortcuts"
    nonisolated static func settingsKey(did: String) -> String { "tracker-checkin-device-\(did)" }
    nonisolated static func laterKey(did: String) -> String { "tracker-checkin-later-\(did)" }
    nonisolated static func letGoKey(did: String) -> String { "tracker-home-letgo-\(did)" }

    @ObservationIgnored private let kv: any KeyValueStore
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let timers: any StoreTimers
    /// The reminders' removal still running.
    @ObservationIgnored private var removal: Removal?

    public convenience init(kv: any KeyValueStore, clock: any StoreClock) {
        self.init(kv: kv, clock: clock, timers: SystemStoreTimers())
    }

    init(kv: any KeyValueStore, clock: any StoreClock, timers: any StoreTimers) {
        self.kv = kv
        self.clock = clock
        self.timers = timers
        keyboardShortcuts = kv.string(forKey: Self.shortcutsKey) != "0"
    }

    // MARK: The account

    /// `initCheckinDevice(did)`: reads what this device keeps for the account;
    /// nil (or `""`) when signed out. The one already bound does nothing.
    public func bind(did: String?) {
        let next = did.flatMap { $0.isEmpty ? nil : $0 }
        guard next != self.did else { return }
        self.did = next
        readAll()
    }

    /// `forgetCheckinDeviceAccount(did)`: deletes what this device kept for an
    /// account. The bound one is signing out, so its reminders go too
    /// (`settleSignOut` waits for that); another account's keys only, since
    /// the reminders scheduled are the active account's (P9.1).
    public func forgetAccount(_ did: String) {
        guard !did.isEmpty else { return }
        for key in [Self.settingsKey(did: did), Self.laterKey(did: did), Self.letGoKey(did: did)] {
            kv.setString(nil, forKey: key)
        }
        guard did == self.did else { return }
        startRemoval()
        readAll()
    }

    private func startRemoval() {
        guard let removeReminders else { return }
        let removal = Removal()
        self.removal = removal
        Task { [weak self] in
            await removeReminders()
            removal.finish()
            if self?.removal === removal { self?.removal = nil }
        }
    }

    /// The account the app was in is gone from this device, its settings with
    /// it: its reminders go too, bound or not, and are waited for.
    func clearReminders() async {
        startRemoval()
        await settleSignOut()
    }

    /// `settleDeviceSignOut(ms)`: waits, at most `timeout`, for a sign-out's
    /// reminders to be removed. Returns at once when nothing is being removed.
    public func settleSignOut(timeout: Duration = .seconds(2)) async {
        guard let removal else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let waiter = Waiter(continuation)
            let timer = timers.after(timeout) { waiter.resume() }
            removal.waiters.append {
                timer.cancel()
                waiter.resume()
            }
        }
    }

    /// One removal of the reminders, and who waits for it.
    @MainActor private final class Removal {
        var waiters: [@MainActor () -> Void] = []

        func finish() {
            for resume in waiters { resume() }
            waiters = []
        }
    }

    /// A continuation resumed by whichever comes first.
    @MainActor private final class Waiter {
        private var continuation: CheckedContinuation<Void, Never>?

        init(_ continuation: CheckedContinuation<Void, Never>) {
            self.continuation = continuation
        }

        func resume() {
            continuation?.resume()
            continuation = nil
        }
    }

    // MARK: Times, window and reminders

    /// `deviceSettingsFor(id)`: cleaned, with the defaults filled in (no
    /// times, no window, no reminder).
    public func settings(for id: String) -> CheckinDevice {
        let stored = checkins[id] ?? [:]
        return CheckinDevice(times: Self.cleanTimes(stored["times"]?.arrayValue ?? []),
                             window: Self.cleanWindow(stored["window"]?.objectValue),
                             remind: stored["remind"] == true)
    }

    /// `setCheckinDevice(id, { times, window, remind })`: merges into one
    /// check-in's settings. What is left out is kept; `.some(nil)` clears it,
    /// as do times that clean to none and a window that isn't two different
    /// times (one past midnight, `from` later than `to`, is fine). false only
    /// when no account is bound or `id` is empty.
    @discardableResult
    public func setSettings(_ id: String, times: [String]?? = nil, window: CheckinWindow?? = nil,
                            remind: Bool? = nil) -> Bool {
        guard did != nil, !id.isEmpty else { return false }
        var stored = checkins[id] ?? [:]
        if let times {
            let list = Self.cleanTimes((times ?? []).map(JSONValue.string))
            stored["times"] = list.isEmpty ? nil : .array(list.map(JSONValue.string))
        }
        if let window {
            stored["window"] = Self.cleanWindow(from: window?.from, to: window?.to).map(Self.json)
        }
        if let remind { stored["remind"] = remind ? true : nil }
        var all = checkins
        all[id] = stored.isEmpty ? nil : stored
        write(settings: all)
        return true
    }

    /// `forgetCheckinDevice(id)`: drops everything kept for a deleted check-in.
    public func forgetCheckin(_ id: String) {
        guard did != nil, !id.isEmpty else { return }
        let prefix = "\(id)|"
        var all = checkins
        all[id] = nil
        write(settings: all)
        write(later: later.filter { !$0.key.utf8.starts(with: prefix.utf8) })
        let kept = letGo.filter { !$0.utf8.starts(with: prefix.utf8) }
        if kept.count != letGo.count { write(letGo: kept) }
    }

    // MARK: Later (D-2)

    /// `laterFor(id, date)`.
    public func later(for id: String, date: String) -> [String] {
        laterReading(id, date)
    }

    /// `later(for:date:)` as it stands now, for a model to keep.
    public var laterReading: @Sendable (_ id: String, _ date: String) -> [String] {
        let later = later
        return { later["\($0)|\($1)"] ?? [] }
    }

    /// `setLater(id, date, uri, on)`: puts a tracker off for one check-in on
    /// one day, or takes it back. Days older than `laterKeepDays` go with each
    /// write. false when there is no account, or a part of the key is missing
    /// or `date` isn't `YYYY-MM-DD`.
    @discardableResult
    public func setLater(_ id: String, date: String, trackerUri: String, on: Bool = true) -> Bool {
        guard did != nil, !id.isEmpty, LocalDay.isValid(date), !trackerUri.isEmpty else { return false }
        let current = later(for: id, date: date)
        guard current.contains(where: { JSText.utf8Equal($0, trackerUri) }) != on else { return true }
        var next = later
        next["\(id)|\(date)"] = on ? current + [trackerUri] : current.filter { !JSText.utf8Equal($0, trackerUri) }
        let cutoff = dateDaysAgo(Self.laterKeepDays)
        write(later: next.filter { key, uris in
            let day = key.lastIndex(of: "|").map { String(key[key.index(after: $0)...]) } ?? key
            return !uris.isEmpty && Self.notBefore(day, cutoff)
        })
        return true
    }

    /// `clearLater(id, date)`: the check-in is finished.
    public func clearLater(_ id: String, date: String) {
        guard did != nil, later["\(id)|\(date)"] != nil else { return }
        var next = later
        next["\(id)|\(date)"] = nil
        write(later: next)
    }

    // MARK: Let go (D1b)

    /// `letGoSet()`.
    public var letGoSet: Set<String> { Set(letGo) }

    /// `setLetGo(key, on)`: lets last night's unfinished check-in go, or takes
    /// that back (Undo). `key` is `"<checkinId>|<YYYY-MM-DD>|<n>"`. Keys older
    /// than `letGoKeepDays` go with each write. false when there is no account
    /// or `key` isn't one.
    @discardableResult
    public func setLetGo(_ key: String, on: Bool = true) -> Bool {
        guard did != nil, Self.isLetGoKey(key) else { return false }
        guard letGo.contains(where: { JSText.utf8Equal($0, key) }) != on else { return true }
        let cutoff = dateDaysAgo(Self.letGoKeepDays)
        let kept = letGo.filter { other in
            !JSText.utf8Equal(other, key)
                && Self.notBefore(String(other.split(separator: "|", omittingEmptySubsequences: false)[1]), cutoff)
        }
        write(letGo: on ? kept + [key] : kept)
        return true
    }

    // MARK: Keyboard shortcuts (D-17)

    /// `setKeyboardShortcuts(on)`: device-wide, signed in or out.
    public func setKeyboardShortcuts(_ on: Bool) {
        kv.setString(on ? "1" : "0", forKey: Self.shortcutsKey)
        if on != keyboardShortcuts { keyboardShortcuts = on }
    }

    // MARK: Cleaning

    /// `cleanTime(t)`: `H:MM` or `HH:MM`, trimmed and padded to `HH:MM`; nil
    /// for anything else (`TIME_RE`).
    static func cleanTime(_ t: String?) -> String? {
        let bytes = Array(JSText.trim(t ?? "").utf8)
        guard bytes.count == 4 || bytes.count == 5, bytes[bytes.count - 3] == UInt8(ascii: ":") else { return nil }
        let digits = (bytes.prefix(bytes.count - 3) + bytes.suffix(2)).map { Int($0) - 0x30 }
        guard digits.allSatisfy({ (0 ... 9).contains($0) }) else { return nil }
        let hour = digits.dropLast(2).reduce(0) { $0 * 10 + $1 }
        let minute = digits.suffix(2).reduce(0) { $0 * 10 + $1 }
        guard hour <= 23, minute <= 59 else { return nil }
        return "\(JSEpoch.pad2(hour)):\(JSEpoch.pad2(minute))"
    }

    /// `cleanTimes(list)`: the readable ones, each once, in order, at most 24.
    static func cleanTimes(_ list: [JSONValue]) -> [String] {
        Array(Set(list.compactMap { cleanTime($0.stringValue) }).sorted().prefix(maxTimes))
    }

    /// `cleanWindow(w)` of a stored window, `{ from, to }` or the model's
    /// `{ start, end }`.
    static func cleanWindow(_ w: JSONObject?) -> CheckinWindow? {
        func side(_ key: String, _ other: String) -> String? {
            guard let value = w?[key], !value.isNull else { return w?[other]?.stringValue }
            return value.stringValue
        }
        return cleanWindow(from: side("from", "start"), to: side("to", "end"))
    }

    /// Two readable, different times, or nil.
    static func cleanWindow(from: String?, to: String?) -> CheckinWindow? {
        guard let from = cleanTime(from), let to = cleanTime(to), from != to else { return nil }
        return CheckinWindow(from: from, to: to)
    }

    /// `LET_GO_RE`: `^[^|]+\|\d{4}-\d{2}-\d{2}\|\d+$`.
    static func isLetGoKey(_ key: String) -> Bool {
        let parts = key.split(separator: "|", omittingEmptySubsequences: false)
        return parts.count == 3 && !parts[0].isEmpty && LocalDay.isValid(String(parts[1]))
            && !parts[2].isEmpty && parts[2].utf8.allSatisfy { (0x30 ... 0x39).contains($0) }
    }

    private static func json(_ window: CheckinWindow) -> JSONValue {
        .object(["from": .string(window.from ?? ""), "to": .string(window.to ?? "")])
    }

    /// JS `a >= b` on strings.
    private static func notBefore(_ a: String, _ b: String) -> Bool {
        !a.utf16.lexicographicallyPrecedes(b.utf16)
    }

    /// `dateDaysAgo(days)`: the local day that many calendar days before today.
    private func dateDaysAgo(_ days: Int) -> String {
        let cal = clock.cal
        return cal.dayKey(cal.addingDays(-days, to: clock.now()))
    }

    // MARK: Storage

    /// `freshSnapshot(did)`: everything read again. Unreadable is empty.
    private func readAll() {
        func value(_ key: String) -> JSONValue? {
            kv.string(forKey: key).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }
        }
        checkins = did.flatMap { value(Self.settingsKey(did: $0))?.objectValue }?.compactMapValues(\.objectValue) ?? [:]
        later = did.flatMap { value(Self.laterKey(did: $0))?.objectValue }?
            .compactMapValues { $0.arrayValue?.compactMap(\.stringValue) } ?? [:]
        var seen: Set<String> = []
        letGo = did.flatMap { value(Self.letGoKey(did: $0))?.arrayValue }?.compactMap(\.stringValue)
            .filter { Self.isLetGoKey($0) && seen.insert($0).inserted } ?? []
        keyboardShortcuts = kv.string(forKey: Self.shortcutsKey) != "0"
    }

    private func write(settings all: [String: JSONObject]) {
        store(.object(all.mapValues(JSONValue.object)), Self.settingsKey)
        checkins = all
    }

    private func write(later all: [String: [String]]) {
        store(.object(all.mapValues { .array($0.map(JSONValue.string)) }), Self.laterKey)
        later = all
    }

    private func write(letGo all: [String]) {
        store(.array(all.map(JSONValue.string)), Self.letGoKey)
        letGo = all
    }

    private func store(_ value: JSONValue, _ key: (String) -> String) {
        guard let did, let data = try? TrackerJSON.encode(value) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: key(did))
    }
}
