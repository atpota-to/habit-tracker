// The seam between the store and Apple Health (docs/ios/port/20-healthkit.md
// §6, §7, §11; 25-health-opt-in.md §9.5; 00-conventions.md §3.17): what the
// sync asks of HealthKit, as plain values. The app's `HealthSync` implements
// it; the tests and the previews have one in memory. Nil on Linux and where
// there is no Apple Health.
//
// Every query may be refused without a word (Apple never says what may be
// read), so an empty answer is never proof that there is nothing. One that
// throws (the phone is locked, the store is busy) changes nothing: the next
// pass asks again.

import Foundation

/// A workout as Apple Health holds it, without its track.
public struct HealthWorkout: Sendable, Hashable {
    /// `HKWorkout.uuid.uuidString`.
    public var uuid: String
    public var sport: SportID
    /// ISO 8601.
    public var startedAt: String
    public var endedAt: String?
    /// Its figures in base units.
    public var summary: WorkoutSummary
    /// A record's `#route`, of `HealthSource.route`; nil until it is asked for.
    public var route: JSONObject?
    /// This app saved it, for whichever tracker.
    public var fromThisApp: Bool

    public init(uuid: String, sport: SportID, startedAt: String, endedAt: String? = nil, summary: WorkoutSummary,
                route: JSONObject? = nil, fromThisApp: Bool = false) {
        self.uuid = uuid
        self.sport = sport
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.summary = summary
        self.route = route
        self.fromThisApp = fromThisApp
    }
}

/// What `HealthSource` throws beside HealthKit's own errors.
public enum HealthSourceError: Error, Hashable, Sendable {
    /// The person was never asked to share the type, on this device: Apple
    /// Health says nothing until they are.
    case notAsked
}

public protocol HealthSource: Sendable {
    // MARK: Reading

    /// A number tracker's figure for each of `days` that has one: worked out
    /// as the link says over every app's samples, this one's too, in the
    /// tracker's own unit (its dimension's base unit when it measures) and
    /// before its scale. A state of mind is its valence, -1 to 1. A day with
    /// no figure is left out, never a zero.
    func dailyValues(_ link: HealthLink, of tracker: TrackerRef, days: [String], cal: JSCalendar) async throws -> [HealthDayValue]

    /// One entry for each sample since `since`, for a tracker that keeps them
    /// apart: its rkey `HealthDerivation.eventRkey`, its fields the substrate's
    /// own (a session's `value`, `startedAt`, `endedAt` and `choice`, a line's
    /// `value` and `choice`, a row's `fields`). Never one this app saved for
    /// this tracker: its own entry is already there.
    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]

    /// The same, of the samples from before `until`; nil: no end.
    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]

    /// The local day of the first figure another app or device gave it, by the
    /// same rules as its reading (a night's is the day it ends on); nil: none.
    /// `sport`: a workout tracker's, for its workouts alone.
    func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String?

    // MARK: Saving

    /// Saves what was logged by hand, over what an earlier save of the same
    /// entry left. A number tracker's is one sample for the entry's day; a
    /// figure of 0 or less takes it out. An entry that hasn't changed since
    /// its last save, or whose sample the person deleted in Apple Health
    /// since, is left alone.
    func save(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink, editedAt: Date) async throws

    /// Takes out what `save` left for an entry; nothing when it left nothing.
    func delete(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink) async throws

    /// What `save` has left for one day of a number tracker, in the unit of
    /// `dailyValues`; 0 when nothing.
    func contribution(_ link: HealthLink, of tracker: TrackerRef, day: String, cal: JSCalendar) async throws -> Double

    /// The entries `save` has samples of, each with its URI, its rkey and, for
    /// a number tracker, its `date`: enough to `delete` one that is gone here.
    func saved(for tracker: TrackerRef, link: HealthLink) async throws -> [EntryRef]

    /// Takes out everything this app saved for a tracker, and says how many.
    func deleteAll(savedFor tracker: TrackerRef, link: HealthLink) async throws -> Int

    // MARK: Workouts

    /// The workouts of one sport that started in `since ..< until`, oldest
    /// first, without their routes.
    func workouts(sport: SportID, since: Date, until: Date, cal: JSCalendar) async throws -> [HealthWorkout]

    /// One workout's route as a record keeps it (`WorkoutRoute.storedRoute`);
    /// nil when it has none, or none that can be given. It throws
    /// `HealthSourceError.notAsked` where routes were never asked for, and any
    /// other error only while Apple Health can't be read: the pass is then
    /// made again later. Its points live only as long as the call.
    func route(of uuid: String, visibility: RouteVisibility) async throws -> JSONObject?
}

/// For a source that can't say how far back it goes: no first day, and
/// `events` without an end.
public extension HealthSource {
    func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String? { nil }

    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        try await events(link, of: tracker, since: since, cal: cal)
    }
}
