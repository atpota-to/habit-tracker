// trackerStore.js#resolveClock with `clockFrom`, `sameClock` and
// `isLocalClock` (02 §2.8, §5.6): the running clock after a load, as a pure
// function of what the load saw.
//
// The PDS singleton `timer/self` is the clock across devices, but a load
// can land while a clock just started or stopped here is still in the
// outbox: the read is then stale and would stop a running clock or bring a
// stopped one back. So this device's write wins while it is queued, and
// also once it has reached the PDS after the load began, unless the read
// shows a clock started after it (another device's, which is newer).
//
// A clock on a tracker in a space lives only on this device (it never
// writes the singleton), so the PDS never names it. When the PDS shows
// another clock beside one, the later start runs and the earlier one is
// committed as a session that ends where the later began (`handoff`); a
// singleton naming a space tracker (written before space clocks stayed on
// the device) moves to this device and the public copy goes
// (`dropSingleton`). The store's `settleClock` does both once the load has
// landed, and `commitClockAt` decides whether the session is long enough to
// keep: both are the store's (unit 3k).

/// The running clock after a load.
public enum ClockResolution {
    /// What the load read of the timer singleton: the JS `timerRec`.
    public enum Read: Sendable, Hashable {
        /// The read failed (`undefined`): the clock the store has stands.
        case failed
        /// There is no timer record (`null`).
        case absent
        /// The record the read found.
        case found(TimerRef)
    }

    /// A clock another one replaced, to commit as a session ending at
    /// `endedAt` (an ISO instant, the other clock's start).
    public struct Handoff: Sendable, Hashable {
        public var running: RunningClock
        public var endedAt: String

        public init(running: RunningClock, endedAt: String) {
            self.running = running
            self.endedAt = endedAt
        }
    }

    /// `{ running, handoff?, dropSingleton? }`.
    public struct Result: Sendable, Hashable {
        /// The clock the store runs after the load; nil for none.
        public var running: RunningClock?
        /// A clock to commit as a session.
        public var handoff: Handoff?
        /// Whether to delete the public singleton. nil where the JS answer
        /// has no such key (the clock changed here mid-load, or the read
        /// failed), which the store takes as false.
        public var dropSingleton: Bool?

        public init(running: RunningClock?, handoff: Handoff? = nil, dropSingleton: Bool? = nil) {
            self.running = running
            self.handoff = handoff
            self.dropSingleton = dropSingleton
        }

        /// `if (dropSingleton)`.
        public var dropsSingleton: Bool {
            dropSingleton == true
        }
    }

    /// trackerStore.js `clockFrom(v)`: the clock a timer record (or a timer
    /// op's record) holds, or nil when it names no tracker.
    ///
    /// `tracker` is the time tracker's URI, `startedAt` the start as
    /// written, and `category` and `note` are nil when they are empty
    /// (`|| null`). The lexicon makes `tracker` and `startedAt` strings;
    /// where the JS would hold another kind of value as it is, here a
    /// `tracker` that is not a non-empty string is no clock, a `startedAt`
    /// that is not a string is `""` (which no date parses, as the JS's
    /// `undefined` parses to NaN), and a `category` or `note` that is not a
    /// string is none.
    public static func clockFrom(_ value: JSONObject?) -> RunningClock? {
        guard case .string(let tracker)? = value?["tracker"], !tracker.isEmpty else { return nil }
        func text(_ key: String) -> String? {
            guard case .string(let text)? = value?[key], !text.isEmpty else { return nil }
            return text
        }
        let startedAt: String = if case .string(let started)? = value?["startedAt"] { started } else { "" }
        return RunningClock(trackerUri: tracker, startedAt: startedAt, category: text("category"), note: text("note"))
    }

    /// trackerStore.js `sameClock(a, b)`: the same tracker and the same
    /// start, by code unit. Two missing clocks are the same, as
    /// `undefined === undefined` is.
    public static func sameClock(_ a: RunningClock?, _ b: RunningClock?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): JSText.utf8Equal(a.trackerUri, b.trackerUri) && JSText.utf8Equal(a.startedAt, b.startedAt)
        default: false
        }
    }

    /// trackerStore.js#isLocalClock: whether a clock is kept on this device
    /// only, because its tracker is in a space.
    public static func isLocalClock(_ running: RunningClock?) -> Bool {
        SpaceURI.isSpace(running?.trackerUri)
    }

    /// trackerStore.js#resolveClock.
    ///
    /// - Parameters:
    ///   - current: `state.runningTimer`, the clock the store holds now.
    ///   - read: what the load read of the singleton.
    ///   - local: the load's local write of `timer/self`
    ///     (`localWrites(for:queued:)`'s write under that op's key), or nil.
    ///   - epochMoved: `timerEpoch !== epochAtStart`: a clock was started,
    ///     restored, edited, stopped or cancelled here while the load read.
    ///   - cal: the zone a start written without an offset is read in
    ///     (`Date.parse`); every clock the app writes has one.
    ///
    /// The epoch moved or a failed read keep `current`. Otherwise this
    /// device's op is the clock (its put's, or none for a delete) while it
    /// is queued, when the read shows no clock or the op's own, or when the
    /// read's clock started no later than the op (its put's start, or a
    /// delete's `ts`); else the read is. Then a clock kept on this device
    /// (`current`, when it is local) meets it: none, or the same, keeps the
    /// local one; else the later start runs and the earlier is handed off,
    /// ending where the later began. A start that is no date compares
    /// neither way, as NaN does.
    public static func resolve(current: RunningClock?, read: Read, local: LoadJournal.LocalWrite?, epochMoved: Bool,
                               cal: JSCalendar) -> Result {
        let readValue: JSONObject?
        switch read {
        case .failed: return Result(running: current)
        case .absent: readValue = nil
        case .found(let record): readValue = record.value
        }
        if epochMoved { return Result(running: current) }

        let readClock = clockFrom(readValue)
        let op = local?.op
        let opClock = op?.type == .put ? clockFrom(op?.record) : nil
        let opAt = opClock.map { ms($0.startedAt, cal) } ?? Double(op?.ts ?? 0)
        let keepsLocal = op != nil && (local?.queued == true || readClock == nil || sameClock(readClock, opClock)
            || !(readClock.map { ms($0.startedAt, cal) > opAt } ?? false))
        let remote = keepsLocal ? opClock : readClock
        let leaked = !keepsLocal && isLocalClock(remote)
        guard let mine = isLocalClock(current) ? current : nil else {
            return Result(running: remote, dropSingleton: leaked)
        }
        guard let remote, !sameClock(remote, mine) else {
            return Result(running: mine, dropSingleton: leaked)
        }
        if ms(remote.startedAt, cal) >= ms(mine.startedAt, cal) {
            return Result(running: remote, handoff: Handoff(running: mine, endedAt: remote.startedAt), dropSingleton: leaked)
        }
        return Result(running: mine, handoff: Handoff(running: remote, endedAt: mine.startedAt), dropSingleton: true)
    }

    /// `Date.parse(s)`: milliseconds since 1970, NaN for no date.
    private static func ms(_ text: String, _ cal: JSCalendar) -> Double {
        JSDate.parse(text, cal: cal).map(JSTime.ms) ?? .nan
    }
}
