// What the store is built with for Apple Health (docs/ios/port/
// 00-conventions.md §3.17, C-81; 25-health-opt-in.md §9.4, §9.5), and what it
// remembers of it while an account is bound. The actions are
// `TrackerStore+Health*.swift`.

import Foundation

@MainActor public struct StoreHealth {
    /// Apple Health itself; nil where there is none, and then nothing is ever
    /// read, saved or copied.
    public var source: (any HealthSource)?
    public var access: (any HealthAccess)?
    /// Which trackers use it on this device, and what was agreed.
    public var device: HealthDeviceStore
    /// The figures it shows here.
    public var overlay: HealthOverlay
    /// The workouts this device copied or paired.
    public var ledger: HealthWorkoutLedgerStore
    public var flags: HealthFlags
    /// What this device is called in a sentence.
    public var word: DeviceWord
    /// Is the app on the screen, or coming to it? In the background there are
    /// seconds, so a workout tracker reads its last month alone.
    public var isInFront: () -> Bool = { true }
    public var log: LogSink

    /// Whatever isn't given is kept in memory and starts empty.
    public init(source: (any HealthSource)? = nil, access: (any HealthAccess)? = nil, device: HealthDeviceStore? = nil,
                overlay: HealthOverlay? = nil, ledger: HealthWorkoutLedgerStore? = nil, flags: HealthFlags = .shipping,
                word: DeviceWord = .iPhone, log: LogSink = .silent) {
        self.source = source
        self.access = access
        self.device = device ?? HealthDeviceStore(file: nil, log: log)
        self.overlay = overlay ?? HealthOverlay(cacheURL: nil)
        self.ledger = ledger ?? HealthWorkoutLedgerStore(file: nil, log: log)
        self.flags = flags
        self.word = word
        self.log = log
    }

    var isAvailable: Bool { source != nil && access?.isAvailable() != false }
}

/// A tracker and the link it goes by on this device (`HealthGate`'s arguments
/// but the tracker's facts).
struct HealthLinked {
    var tracker: RepoRecord
    var link: HealthLink
    var source: HealthLinkSource
    /// nil when this device keeps nothing about it.
    var entry: HealthDeviceEntry?

    var isWorkout: Bool { Workout.isWorkout(tracker) }
    /// Its link reads Apple Health, on whichever device.
    var reads: Bool { link.direction == .read || link.direction == .both }
    var saves: Bool { link.direction == .write || link.direction == .both }
    /// What it reads are entries of their own rather than one figure a day: a
    /// session, a workout, a blood pressure reading, a day's line of a choice.
    /// Only a number tracker takes a figure.
    var isEvent: Bool { tracker.substrate != .number }
    /// One entry a day, filled in from Apple Health and typed into: the day is
    /// Apple Health's total, with what was typed saved there.
    var isTypedThrough: Bool { link.direction == .both && tracker.substrate == .number }

    /// Is this still what it was, record and device both?
    func isSame(as other: HealthLinked?) -> Bool {
        guard let other else { return false }
        return tracker.value == other.tracker.value && link == other.link && source == other.source && entry == other.entry
    }

    /// Does a figure worked out for this one mean the same of the other: the
    /// same type of Apple Health's, in the same measure?
    func isMeasured(as other: HealthLinked) -> Bool {
        link.metric == other.link.metric && ["scale", "unit", "dimension"].allSatisfy { tracker.value[$0] == other.tracker.value[$0] }
    }
}

/// The days a tracker's figures are to be read again for.
struct HealthDue {
    var days: Set<String> = []
    /// Those of `days` a sample was seen to be added to or deleted from, so a
    /// day with no figure has none; otherwise it may only not be shared.
    var vouched: Set<String> = []
    /// Days of the past, read only to be shown: nothing is copied or deleted
    /// for one that isn't in `days` too (26 §3.5).
    var past: Set<String> = []
    /// Every day typed through Apple Health is read again as one of the past.
    var typed = false
    /// The samples seen to be deleted, by uuid: a workout's says which row may
    /// have been its own (26 §3.6).
    var deleted: Set<String> = []
    /// Today's copy goes now, however lately it last went.
    var force = false
    /// The days whose workouts' routes are asked for again, those known to
    /// have none too.
    var routes: Set<String> = []
    /// Every one of them is.
    var allRoutes = false

    mutating func add(_ other: HealthDue) {
        days.formUnion(other.days)
        vouched.formUnion(other.vouched)
        past.formUnion(other.past)
        typed = typed || other.typed
        deleted.formUnion(other.deleted)
        force = force || other.force
        routes.formUnion(other.routes)
        allRoutes = allRoutes || other.allRoutes
    }

    /// The same but for what the job asks for again by itself.
    var withoutPast: HealthDue {
        var out = self
        out.past = []
        out.typed = false
        return out
    }
}

/// While one account is bound: `forgetSession` starts another.
struct HealthSession {
    /// By tracker URI, as the rest.
    var due: [String: HealthDue] = [:]
    var passes: [String: Task<Void, Never>] = [:]
    /// Read before the account's records were whole, so nothing of them was
    /// copied: copied after the load.
    var awaitingLoad: [String: HealthDue] = [:]
    /// Asked for while Apple Health couldn't be read, as on a locked phone:
    /// asked again with the next pass.
    var unread: [String: HealthDue] = [:]
    /// When today's figure last went to the tracker, on the store's timers.
    var todayCopiedAt: [String: Duration] = [:]
    var todayTimers: [String: StoreTimer] = [:]
    /// Figures being typed through, one after another.
    var typing: [String: Task<Void, Never>] = [:]
    /// Entries to save to Apple Health, by tracker URI and rkey.
    var unsaved: [String: Set<String>] = [:]
    /// An entry was deleted, of whichever tracker.
    var sawDelete = false
    var saving: Task<Void, Never>?
    /// The drain left ops queued until a load says whether their trackers are
    /// still there.
    var heldForLoad = false
    var past = HealthPastJob()
}

/// The past being read and copied (26-health-history.md §5.3, §5.4). None of it
/// is on disk: a relaunch finds what is left from the overlay, the receipt and
/// the outbox.
struct HealthPastJob {
    /// It is running.
    var task: Task<Void, Never>?
    /// `continueHealthPast` was called since the round began.
    var isCalled = false
    /// How many sheets about a tracker are open, by its URI: none of its past
    /// is queued or sent meanwhile.
    var holds: [String: Int] = [:]
    /// Trackers whose step failed or got nowhere, left until it is called
    /// again.
    var waiting: Set<String> = []
    /// The past copy on its way to the host.
    var sending: (uri: String, task: Task<Void, Never>)?
    /// None goes until then: the host's limit is nearly used up.
    var pause: (until: Date, ends: Duration, timer: StoreTimer)?
    /// 429s in a row.
    var limited = 0
    /// The first day Apple Health shares of each tracker's type. One it gives
    /// none for isn't here: that may be a refusal.
    var firstDays: [String: HealthFirstDay] = [:]
    /// The past days a tracker's passes have read and believed since this was
    /// last emptied.
    var read: [String: Set<String>] = [:]
    /// The workouts that Apple Health still gave when they were last asked for,
    /// by rkey, of those copied: none of them once something changed there.
    var given: [String: Set<String>] = [:]
    /// The picked workouts of a tracker, as one question gave them, while the
    /// job runs.
    var found: [String: HealthFoundWorkouts] = [:]
    /// Picks that don't come: Apple Health doesn't give them, or they are a
    /// workout another row has.
    var unanswered: [String: Set<String>] = [:]
    /// The workout trackers whose whole window was read, with a workout in it
    /// or while Apple Health gives one from before.
    var answered: Set<String> = []

    /// A tracker that is unlinked, or gone. Its holds are the sheets'.
    mutating func forget(_ uri: String) {
        firstDays[uri] = nil
        read[uri] = nil
        given[uri] = nil
        found[uri] = nil
        unanswered[uri] = nil
        answered.remove(uri)
    }
}

/// `HealthSource.firstDay`, and what was asked.
struct HealthFirstDay: Hashable {
    struct Asked: Hashable {
        var metric: String
        var sport: String?
        /// Another one may mean another first day.
        var limitedFrom: String?
    }
    var asked: Asked
    var day: String
}

/// `effectiveEntriesByTracker` and `glanceEntriesByTracker` as last worked out,
/// and from what.
struct HealthView {
    /// What one tracker's rows are worked out from.
    struct Source {
        var linked: HealthLinked
        var stored: [RepoRecord]
        var overlay: [EntryRef]
        var heartRate: [String: [JSONValue]]
        var ledger: HealthWorkoutLedger.Entry

        /// Two lists that are one array are told to be so at once, however long.
        func isSame(as other: Source) -> Bool {
            linked.tracker == other.linked.tracker && linked.link == other.linked.link && linked.source == other.linked.source
                && linked.entry == other.linked.entry && ledger == other.ledger && stored == other.stored && overlay == other.overlay
                && heartRate == other.heartRate
        }
    }

    struct Rows {
        var source: Source
        var effective: [RepoRecord]
        /// nil: the stored ones alone.
        var glance: [RepoRecord]?
    }

    var revision: Int
    var overlayRevision: Int
    var trackers: [RepoRecord]
    var device: HealthDeviceState
    var ledger: HealthWorkoutLedger
    var effective: [String: [RepoRecord]]
    var glance: [String: [RepoRecord]]
    /// Those Apple Health has a part in.
    var rows: [String: Rows] = [:]
    /// How many of a tracker's rows are still to copy, once it was asked for
    /// (`countPastToCopy`).
    var toCopy: [String: Int] = [:]
}
