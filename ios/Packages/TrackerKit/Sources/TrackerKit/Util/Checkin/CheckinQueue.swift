// utils/checkin.js, the queue (04 §2.1.15): which of a check-in's trackers
// one occurrence still has to ask, and the numbers behind "6 to go" and
// "Question 3 of 6".
//
// A check-in never asks about a tracker in a space (a public record must
// never hold its URI), nor one that is deleted, archived or logs itself
// (a connection, or an Apple Health link that reads: 00 C-8).
//
// Strings are compared by code unit, as the JS's `===`, `Set` and `Map`
// compare them: a tracker is found by its own `uri`, and a URI is in a
// list when its bytes are.

/// Where a tracker stands in one occurrence.
public enum QueueStatus: String, Sendable {
    /// Still to ask.
    case ask
    case answered
    /// Given a real no ("No run today").
    case skipped
    /// Already logged on the occurrence's day outside it.
    case logged
}

/// A card still to ask.
public struct QueueItem: Sendable, Hashable {
    public var uri: String
    public var tracker: TrackerRef
    /// Put off: it comes after the rest.
    public var later: Bool

    public init(uri: String, tracker: TrackerRef, later: Bool = false) {
        self.uri = uri
        self.tracker = tracker
        self.later = later
    }
}

/// The flow's counters (checkin.js#progressFor).
public struct QueueProgress: Sendable, Hashable {
    /// Cards still to ask.
    public var toGo: Int
    /// `answered + skipped + logged`.
    public var done: Int
    /// `done + toGo`: only trackers the check-in can ask now.
    public var total: Int
    public var answered: Int
    public var skipped: Int
    /// Already logged today outside the check-in.
    public var logged: Int
    /// Put off, still to go.
    public var later: Int
    /// The 1-based card being asked, or `total` when none is left.
    public var position: Int
    /// `toGo` times `CheckinModel.secondsPerCard`.
    public var seconds: Int

    public init(toGo: Int = 0, done: Int = 0, total: Int = 0, answered: Int = 0, skipped: Int = 0, logged: Int = 0, later: Int = 0,
                position: Int = 0, seconds: Int = 0) {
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
    /// Does a check-in still ask for this tracker after it was logged
    /// today outside the check-in? Only a counter: its day is a running
    /// count ("5 of 8" glasses at 20:20 is still a question). Every other
    /// number input is one value a day on the per-day key, so asking again
    /// would write over it.
    static func asksAgainAfterLogging(_ tracker: TrackerRef) -> Bool {
        tracker.substrate == .number && tracker.inputMethod == .counter
    }

    /// The trackers still to ask in one occurrence, in the check-in's
    /// order, with the ones put off (`later`, in the order they were put
    /// off) at the end.
    ///
    /// Left out: a URI listed twice, space trackers, deleted, archived and
    /// self-logging trackers, what this occurrence already answered or
    /// skipped, and a number tracker already logged on the occurrence's
    /// day outside it (except a counter, `asksAgainAfterLogging`). The day
    /// is the record's own date when there is a record (last night's
    /// catch-up is judged on last night), else `day`. With no day at all
    /// nothing counts as logged. `occurrence` is nil before it is started.
    ///
    /// A tracker logs itself when it has a connection or its Apple Health
    /// link reads (`Connections.logsItself`, 00 C-8). `healthDevice` is
    /// this device's Apple Health state, nil where it has none: a sensitive
    /// type's link is kept only there, so without it a tracker Apple
    /// Health fills in would be asked.
    ///
    /// `trackers` is a table by URI, as a JS `Map` is: a tracker is found
    /// under its key.
    func queueFor(_ checkin: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef],
                  entriesByTracker: [String: [EntryRef]], later: [String], day: String?,
                  healthDevice: HealthDeviceState?) -> [QueueItem] {
        Self.queue(classify(checkin, occurrence, Self.lookup(trackers), entriesByTracker, day, healthDevice), later: later)
    }

    /// The same from a list of trackers, each found by its own `uri` (the
    /// last one wins when two share a URI).
    func queueFor(_ checkin: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                  entriesByTracker: [String: [EntryRef]], later: [String], day: String?,
                  healthDevice: HealthDeviceState?) -> [QueueItem] {
        Self.queue(classify(checkin, occurrence, Self.lookup(trackers), entriesByTracker, day, healthDevice), later: later)
    }

    /// The numbers behind "6 to go", "Question 3 of 6" and "Five answered,
    /// one for later", with `queueFor`'s arguments.
    func progressFor(_ checkin: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef],
                     entriesByTracker: [String: [EntryRef]], later: [String], day: String?,
                     healthDevice: HealthDeviceState?) -> QueueProgress {
        Self.progress(classify(checkin, occurrence, Self.lookup(trackers), entriesByTracker, day, healthDevice), later: later)
    }

    func progressFor(_ checkin: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [TrackerRef],
                     entriesByTracker: [String: [EntryRef]], later: [String], day: String?,
                     healthDevice: HealthDeviceState?) -> QueueProgress {
        Self.progress(classify(checkin, occurrence, Self.lookup(trackers), entriesByTracker, day, healthDevice), later: later)
    }
}

// MARK: - The classification behind both

extension CheckinModel {
    private typealias Classified = (uri: String, tracker: TrackerRef, status: QueueStatus)

    /// JS `new Map(list.map((t) => [t.uri, t]))`.
    private static func lookup(_ trackers: [TrackerRef]) -> JSStringMap<TrackerRef> {
        var byUri = JSStringMap<TrackerRef>()
        for tracker in trackers { byUri.set(tracker.uri, tracker) }
        return byUri
    }

    private static func lookup(_ trackers: [String: TrackerRef]) -> JSStringMap<TrackerRef> {
        var byUri = JSStringMap<TrackerRef>()
        for (uri, tracker) in trackers { byUri.set(uri, tracker) }
        return byUri
    }

    /// checkin.js#classify: every tracker the check-in can ask, in its
    /// order, with where it stands in this occurrence. A real no stands
    /// until the day gets a value: a number tracker said no to and then
    /// logged on its page that day is `logged` (a skip writes no entry, so
    /// the entry came from outside).
    private func classify(_ checkin: CheckinDef?, _ occurrence: OccurrenceRecord?, _ byUri: JSStringMap<TrackerRef>,
                          _ entriesByTracker: [String: [EntryRef]], _ day: String?,
                          _ healthDevice: HealthDeviceState?) -> [Classified] {
        let read = readOccurrence(occurrence)
        let date = read?.date ?? (isDay(day) ? day : nil)
        let answered = read?.answered ?? []
        let skipped = read?.skipped ?? []
        var out: [Classified] = []
        for uri in CheckinText.uniqueStrings(checkin?.raw["trackers"]) {
            if SpaceURI.isSpace(uri) { continue }
            guard let tracker = byUri[uri], !jsTruthy(tracker.value["archivedAt"]) else { continue }
            // The JS's `hasConnection`, which means "logs itself" (00 C-8).
            if Connections.logsItself(tracker, device: healthDevice?.trackers[tracker.uri]) { continue }
            var logged = false
            if let date, tracker.substrate.usesDayRkey {
                logged = Self.entries(of: uri, in: entriesByTracker).contains { entry in
                    entry.value["date"]?.stringValue.map { JSText.utf8Equal($0, date) } ?? false
                }
            }
            var status = QueueStatus.ask
            if CheckinText.contains(answered, uri) {
                status = .answered
            } else if CheckinText.contains(skipped, uri) {
                status = logged ? .logged : .skipped
            } else if logged, !Self.asksAgainAfterLogging(tracker) {
                status = .logged
            }
            out.append((uri, tracker, status))
        }
        return out
    }

    /// JS `entriesByTracker[uri]`: the list under exactly that key. A
    /// dictionary finds a key by its text, so the key found is checked to
    /// be the same bytes.
    private static func entries(of uri: String, in entriesByTracker: [String: [EntryRef]]) -> [EntryRef] {
        guard let index = entriesByTracker.index(forKey: uri), JSText.utf8Equal(entriesByTracker[index].key, uri) else { return [] }
        return entriesByTracker[index].value
    }

    /// checkin.js#queueOf: the asks not put off, in the check-in's order,
    /// then the ones put off in the order they were. A put-off URI that is
    /// not an ask (answered since, or gone) is passed over.
    private static func queue(_ items: [Classified], later: [String]) -> [QueueItem] {
        let put = CheckinText.uniqueStrings(later)
        let ask = items.filter { $0.status == .ask }
        let first = ask.filter { !CheckinText.contains(put, $0.uri) }.map { QueueItem(uri: $0.uri, tracker: $0.tracker, later: false) }
        let last = put.compactMap { uri in ask.first { JSText.utf8Equal($0.uri, uri) } }
            .map { QueueItem(uri: $0.uri, tracker: $0.tracker, later: true) }
        return first + last
    }

    private static func progress(_ items: [Classified], later: [String]) -> QueueProgress {
        let queue = queue(items, later: later)
        func count(_ status: QueueStatus) -> Int {
            items.count { $0.status == status }
        }
        let answered = count(.answered)
        let skipped = count(.skipped)
        let logged = count(.logged)
        let done = answered + skipped + logged
        let toGo = queue.count
        let total = done + toGo
        return QueueProgress(toGo: toGo, done: done, total: total, answered: answered, skipped: skipped, logged: logged,
                             later: queue.count { $0.later }, position: toGo > 0 ? done + 1 : total,
                             seconds: toGo * secondsPerCard)
    }
}
