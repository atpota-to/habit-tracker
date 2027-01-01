// What answers an intent in a process that has no store, such as the widget
// extension's (docs/ios/port/00-conventions.md §4.2, C-16, C-219, C-223). It
// reads the snapshot the app wrote and puts what is asked for in the inbox, for
// the app to do. It works out a figure as the app would, and refuses what the
// app would refuse, as far as the snapshot says.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct InboxIntentService: TrackerIntentService {
    private let reader: WidgetSnapshotReader
    private let inbox: any InboxFile
    private let clock: Clock
    private let now: @Sendable () -> Date
    private let cal: @Sendable () -> JSCalendar
    private let locale: @Sendable () -> Locale
    /// Whether an account's data is being deleted
    /// (docs/design/account-deletion.md §7).
    private let isDeleting: @Sendable (_ did: String) -> Bool

    /// Where the running clock is read and written, and whom a request is said
    /// to.
    struct Clock: Sendable {
        var read: @Sendable () -> RunningClockSnapshot?
        var write: @Sendable (RunningClockSnapshot?) async -> Void
        var asked: @Sendable () -> Void

        static let shared = Clock(read: { SharedClockMirror.read() }, write: { await SharedClockMirror.write($0) },
                                  asked: { InboxSignal.post() })
    }

    init(reader: WidgetSnapshotReader, inbox: any InboxFile, clock: Clock, now: @escaping @Sendable () -> Date,
         cal: @escaping @Sendable () -> JSCalendar, locale: @escaping @Sendable () -> Locale,
         isDeleting: @escaping @Sendable (_ did: String) -> Bool = { _ in false }) {
        self.reader = reader
        self.inbox = inbox
        self.clock = clock
        self.now = now
        self.cal = cal
        self.locale = locale
        self.isDeleting = isDeleting
    }

    /// Over the App Group's files; nil outside the group.
    public init?() {
        guard let files = SharedContainer.url().map(StoreFiles.init(container:)) else { return nil }
        self.init(reader: WidgetSnapshotReader(url: files.widgetSnapshot), inbox: CoordinatedInboxFile(url: files.intentInbox),
                  clock: .shared, now: { Date() }, cal: { .current }, locale: { .autoupdatingCurrent },
                  isDeleting: { DeletionFlags(kv: UserDefaultsKeyValueStore(suiteName: SharedContainer.groupID)).isFlagged($0) })
    }

    // MARK: What it knows

    /// The snapshot of the account you're in; nil signed out, or before the app
    /// has ever written one.
    private var snapshot: WidgetSnapshot? { reader.read().flatMap { $0.did == nil ? nil : $0 } }

    private func signedIn() throws -> (did: String, snapshot: WidgetSnapshot) {
        guard let snapshot, let did = snapshot.did else { throw IntentFailure.signedOut }
        if isDeleting(did) { throw IntentFailure.deleting }
        return (did, snapshot)
    }

    /// The tracker a request is about.
    private func tracker(_ id: String) throws -> (did: String, tracker: TrackerSnapshot) {
        let (did, snapshot) = try signedIn()
        if IntentLogging.isAnothers(id, than: did) { throw IntentFailure.otherAccount }
        guard let found = snapshot.trackers.first(where: { $0.id == id }) else { throw IntentFailure.gone }
        return (did, found)
    }

    /// The same, for one that is logged by hand.
    private func loggable(_ id: String, _ substrate: Substrate, called kind: String) throws -> (did: String, tracker: TrackerSnapshot) {
        let found = try tracker(id)
        guard found.tracker.substrate == substrate else { throw IntentFailure.refused(.wrongKind(name: found.tracker.name, expected: kind)) }
        if found.tracker.isConnected { throw IntentFailure.connected(found.tracker.name) }
        return found
    }

    private func ask(_ kind: InboxRequest.Kind, day: String? = nil, as did: String) throws {
        let at = now()
        try inbox.append(InboxRequest(id: UUID().uuidString, at: ISOTime.string(at), day: day ?? cal().dayKey(at), kind: kind, did: did)
            .encoded())
        clock.asked()
    }

    private func value<T>(_ result: Result<T, IntentLogRefusal>) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let why): throw IntentFailure.refused(why)
        }
    }

    private func day(_ day: Date) throws -> String { try value(IntentLogging.day(day, now: now(), cal: cal())) }

    // MARK: Reading

    public func accountDID() async -> String? { snapshot?.did }
    public func trackers() async throws -> [TrackerSnapshot] { snapshot?.trackers ?? [] }

    public func trackers(ids: [String]) async throws -> [TrackerSnapshot] {
        let held = snapshot?.trackers ?? []
        return ids.compactMap { id in held.first { $0.id == id } }
    }

    public func folders() async throws -> [FolderSnapshot] { snapshot?.folders ?? [] }
    public func checkins() async throws -> [CheckinSnapshot] { snapshot?.checkins ?? [] }

    public func nextCheckin(now: Date) async throws -> CheckinSnapshot? {
        let snapshot = try signedIn().snapshot
        return snapshot.nextCheckin(at: now).flatMap { next in snapshot.checkins.first { $0.id == next.id } }
    }

    public func todayProgress(now: Date) async throws -> DayProgressSnapshot { try signedIn().snapshot.progress(now: now, cal: cal()) }

    public func runningClock() async throws -> RunningClockSnapshot? {
        let (did, _) = try signedIn()
        return running(as: did)
    }

    private func running(as did: String) -> RunningClockSnapshot? {
        clock.read().flatMap { IntentLogging.isAnothers($0.trackerID, than: did) ? nil : $0 }
    }

    /// Only the app can work one out.
    public func streak(trackerID: String, now: Date) async throws -> StreakReading {
        let (_, tracker) = try tracker(trackerID)
        if tracker.figuresInApp { throw IntentFailure.figuresInApp(tracker.name) }
        throw IntentFailure.seeInApp
    }

    /// The snapshot holds the one ending soonest.
    public func challenges() async throws -> [ChallengeSnapshot] { (snapshot?.challenge).map { [$0.challenge] } ?? [] }

    public func challengeStanding(id: String, now: Date) async throws -> ChallengeStandingSnapshot? {
        guard let held = try signedIn().snapshot.challenge, held.challenge.id == id else { throw IntentFailure.seeInApp }
        return held
    }

    public func inviteLink(challengeID: String?) async throws -> URL? { throw try outOfReach() }
    public func newNotifications() async throws -> Int? { throw try outOfReach() }
    public func exportAll(now: Date) async throws -> AccountExport { throw try outOfReach() }

    private func outOfReach() throws -> any Error {
        _ = try signedIn()
        return IntentFailure.seeInApp
    }

    // MARK: Writing

    public func logNumber(trackerID: String, value: Double, unit: String?, day: Date) async throws -> LoggedNumber {
        let (did, tracker) = try loggable(trackerID, .number, called: "number")
        let date = try self.day(day)
        let logged = try self.value(IntentLogging.resolveNumber(tracker, value: value, unit: unit, locale: locale()))
        try ask(.logNumber(trackerID: tracker.id, stored: logged.stored), day: date, as: did)
        return logged
    }

    /// A row may hold a private figure, and only the store may place it.
    public func logWorkout(trackerID: String, distance: Double?, distanceUnit: String?, moving: String?, elevation: Double?,
                           elevationUnit: String?, day: Date) async throws -> LoggedRow {
        _ = try tracker(trackerID)
        throw IntentFailure.openApp
    }

    public func logRow(trackerID: String, values: String, note: String?, day: Date) async throws -> LoggedRow {
        _ = try tracker(trackerID)
        throw IntentFailure.openApp
    }

    @discardableResult public func setDone(trackerID: String, done: Bool, day: Date) async throws -> DayBefore? {
        let (did, tracker) = try loggable(trackerID, .number, called: "number")
        guard tracker.inputMethod == InputMethod.toggle.rawValue else {
            throw IntentFailure.refused(.wrongKind(name: tracker.name, expected: "yes or no"))
        }
        try ask(.setDone(trackerID: tracker.id, done: done), day: self.day(day), as: did)
        return snapshot?.isDone(tracker.id, now: day, cal: cal()) == done ? nil : DayBefore(trackerID: tracker.id, day: day, isDone: !done)
    }

    /// The snapshot says whether a day is done, and not what else it held.
    public func putBack(_ before: DayBefore) async throws {
        try await setDone(trackerID: before.trackerID, done: before.isDone, day: before.day)
    }

    public func clearDay(trackerID: String, day: Date) async throws {
        let (did, tracker) = try loggable(trackerID, .number, called: "number")
        try ask(.clearDay(trackerID: tracker.id), day: self.day(day), as: did)
    }

    /// Which was started last only the app knows.
    public func usualTimer() async throws -> TrackerSnapshot? {
        let (did, snapshot) = try signedIn()
        if let running = running(as: did), let tracker = snapshot.trackers.first(where: { $0.id == running.trackerID }) { return tracker }
        let timers = snapshot.trackers.filter(TimeTrackerEntity.accepts)
        return timers.count == 1 ? timers[0] : nil
    }

    public func startClock(trackerID: String, category: String?) async throws -> ClockChange {
        let (did, tracker) = try loggable(trackerID, .time, called: "time")
        let category = try value(IntentLogging.pick(category, of: tracker.categories, name: tracker.name))
        let at = now(), before = running(as: did)
        if let before, before.trackerID == tracker.id, category == nil || category == before.category {
            // It runs already, and its time so far is one session.
            return ClockChange(started: before, stoppedPrevious: nil, accountDID: did)
        }
        let started = RunningClockSnapshot(trackerID: tracker.id, trackerName: tracker.name, category: category, startedAt: at,
                                           labelID: tracker.labelID)
        try ask(.startClock(trackerID: tracker.id, category: category), as: did)
        await clock.write(started)
        return ClockChange(started: started, stoppedPrevious: before.flatMap { session($0, endedAt: at) }, accountDID: did)
    }

    public func stopClock() async throws -> SessionSnapshot? {
        let (did, _) = try signedIn()
        guard let running = running(as: did) else { return nil }
        let at = now()
        try ask(.stopClock, as: did)
        await clock.write(nil)
        return session(running, endedAt: at)
    }

    /// nil for one under a second, which logs nothing.
    private func session(_ running: RunningClockSnapshot, endedAt: Date) -> SessionSnapshot? {
        let seconds = Int(endedAt.timeIntervalSince(running.startedAt).rounded())
        return seconds < 1 ? nil : SessionSnapshot(trackerName: running.trackerName, seconds: seconds, category: running.category)
    }

    public func addListEntry(trackerID: String, text: String, title: String?, choice: String?) async throws {
        let (did, tracker) = try loggable(trackerID, .list, called: "list")
        let entry = try value(IntentLogging.listEntry(tracker, text: text, title: title, choice: choice))
        try ask(.addListEntry(trackerID: tracker.id, text: entry.text, title: entry.title, choice: entry.choice), as: did)
    }
}
#endif
