// A check-in's cards (docs/ios/port/04-utils-core.md §2.1.12, §3.11; vectors
// §5.2; `src/utils/checkin.js`): which trackers one occurrence still asks for,
// in what order, and the numbers behind "6 to go" and "Question 3 of 6".
//
// WHAT IT NEVER ASKS. Duplicates, a tracker in a space (a public record must
// never hold its URI), one that is gone, archived, or logs itself (connected,
// or filled in from Apple Health: C-8, C-214), and a number tracker already
// logged that day outside the check-in: its day is one entry, so asking again
// would overwrite it. A counter is the exception: its day is a running count.
//
// A HEALTH LINK KEPT ON THIS DEVICE isn't in the record, so nothing here can
// see it. Every caller that has the store passes its trackers through
// `askable(_:health:)` first.
//
// THE DAY is the occurrence's own when there is a record (last night's
// catch-up is judged on last night), else the day asked about.

import Foundation

/// Where a tracker stands in one occurrence.
public enum QueueStatus: String, Sendable {
    case ask, answered, skipped
    /// Logged that day outside the check-in.
    case logged
}

/// One card still to ask.
public struct QueueItem: Sendable, Hashable {
    public var uri: String
    public var tracker: TrackerRef
    /// Put off with Later, so at the end.
    public var later: Bool

    public init(uri: String, tracker: TrackerRef, later: Bool = false) {
        self.uri = uri
        self.tracker = tracker
        self.later = later
    }
}

/// How far an occurrence has got.
public struct QueueProgress: Sendable, Hashable {
    public var toGo: Int
    public var done: Int
    /// `done + toGo`: only trackers the check-in can ask now.
    public var total: Int
    public var answered: Int
    public var skipped: Int
    public var logged: Int
    /// Put off, and still to go.
    public var later: Int
    /// The 1-based card being asked; `total` when none is left.
    public var position: Int
    /// `toGo × CheckinModel.secondsPerCard`.
    public var seconds: Int

    public init(toGo: Int = 0, done: Int = 0, total: Int = 0, answered: Int = 0, skipped: Int = 0, logged: Int = 0,
                later: Int = 0, position: Int = 0, seconds: Int = 0) {
        self.toGo = toGo
        self.done = done
        self.total = total
        self.answered = answered
        self.skipped = skipped
        self.logged = logged
        self.later = later
        self.position = position
        self.seconds = seconds
    }
}

public extension CheckinModel {
    /// Does a check-in still ask for it after it was logged that day outside
    /// the check-in? Only a counter ("5 of 8" glasses at 20:20 is still a
    /// question).
    static func asksAgainAfterLogging(_ t: TrackerRef) -> Bool {
        t.substrate == .number && t.tracker.inputMethod == .counter
    }

    /// `trackers` without the ones that fill themselves in here
    /// (`Connections.logsItself`): `health` is `HealthDeviceStore`'s entries,
    /// by the tracker's URI.
    static func askable(_ trackers: [TrackerRef], health: [String: HealthDeviceEntry]) -> [TrackerRef] {
        health.isEmpty ? trackers : trackers.filter { !Connections.logsItself($0, device: health[$0.uri]) }
    }

    /// The trackers still to ask, in the check-in's order, with the ones put
    /// off (`later`, in the order they were put off) at the end.
    func queueFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef],
                  entriesByTracker: [String: [EntryRef]], later: [String], day: String?) -> [QueueItem] {
        Self.queue(standing(c, occurrence, trackers, entriesByTracker, day), later)
    }

    /// The same for a list of trackers; the last one wins a URI held twice.
    func queueFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                  entriesByTracker: [String: [EntryRef]], later: [String], day: String?) -> [QueueItem] {
        queueFor(c, occurrence: occurrence, trackers: Self.byUri(trackers), entriesByTracker: entriesByTracker,
                 later: later, day: day)
    }

    /// The numbers of the same occurrence.
    func progressFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef],
                     entriesByTracker: [String: [EntryRef]], later: [String], day: String?) -> QueueProgress {
        Self.progress(standing(c, occurrence, trackers, entriesByTracker, day), later)
    }

    func progressFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                     entriesByTracker: [String: [EntryRef]], later: [String], day: String?) -> QueueProgress {
        progressFor(c, occurrence: occurrence, trackers: Self.byUri(trackers), entriesByTracker: entriesByTracker,
                    later: later, day: day)
    }
}

extension CheckinModel {
    static func progress(_ items: [Standing], _ later: [String]) -> QueueProgress {
        let queue = queue(items, later)
        func count(_ status: QueueStatus) -> Int { items.count { $0.status == status } }
        let (answered, skipped, logged) = (count(.answered), count(.skipped), count(.logged))
        let done = answered + skipped + logged
        let toGo = queue.count
        return QueueProgress(toGo: toGo, done: done, total: done + toGo, answered: answered, skipped: skipped,
                             logged: logged, later: queue.count { $0.later },
                             position: toGo > 0 ? done + 1 : done + toGo, seconds: toGo * secondsPerCard)
    }

    /// One tracker the check-in can ask, and where it stands.
    struct Standing: Sendable, Hashable {
        var uri: String
        var tracker: TrackerRef
        var status: QueueStatus
    }

    static func byUri(_ trackers: [TrackerRef]) -> [String: TrackerRef] {
        Dictionary(trackers.map { ($0.uri, $0) }, uniquingKeysWith: { _, last in last })
    }

    /// `classify`: every tracker the check-in can ask, in its order. A real no
    /// stands until the day gets a value: a skip writes no entry, so an entry
    /// that day came from outside and the tracker reads as logged.
    func standing(_ c: CheckinDef?, _ occurrence: OccurrenceRecord?, _ trackers: [String: TrackerRef],
                  _ entriesByTracker: [String: [EntryRef]], _ day: String?) -> [Standing] {
        standing(c, readOccurrence(occurrence), trackers, day) { uri, date in
            entriesByTracker[uri]?.contains { $0.value["date"]?.stringValue.map { JSText.utf8Equal($0, date) } ?? false } ?? false
        }
    }

    /// The same of an occurrence already read. `hasEntry`: whether a tracker
    /// has an entry on a day.
    func standing(_ c: CheckinDef?, _ read: ReadOccurrence?, _ trackers: [String: TrackerRef], _ day: String?,
                  hasEntry: (_ uri: String, _ date: String) -> Bool) -> [Standing] {
        let date = read?.date ?? (isDay(day) ? day : nil)
        func holds(_ list: [String]?, _ uri: String) -> Bool { list?.contains { JSText.utf8Equal($0, uri) } ?? false }
        return Self.unique(c?.trackers ?? []).compactMap { uri in
            guard !SpaceURI.isSpace(uri), let t = trackers[uri], !jsTruthy(t.value["archivedAt"]),
                  !Connections.logsItself(t, device: nil) else { return nil }
            let logged = t.substrate?.usesDayRkey == true && date.map { hasEntry(uri, $0) } ?? false
            let status: QueueStatus = if holds(read?.answered, uri) {
                .answered
            } else if holds(read?.skipped, uri) {
                logged ? .logged : .skipped
            } else {
                logged && !Self.asksAgainAfterLogging(t) ? .logged : .ask
            }
            return Standing(uri: uri, tracker: t, status: status)
        }
    }

    /// The ones still to ask, Later's at the end in the order given.
    static func queue(_ items: [Standing], _ later: [String]) -> [QueueItem] {
        let put = unique(later)
        let ask = items.filter { $0.status == .ask }
        let first = ask.filter { a in !put.contains { JSText.utf8Equal($0, a.uri) } }
        let last = put.compactMap { uri in ask.first { JSText.utf8Equal($0.uri, uri) } }
        return first.map { QueueItem(uri: $0.uri, tracker: $0.tracker) }
            + last.map { QueueItem(uri: $0.uri, tracker: $0.tracker, later: true) }
    }
}
