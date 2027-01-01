// What answers an intent in the app's own process (docs/ios/port/
// 21-appintents-siri.md §3.5; C-16, C-103, C-222, C-224): the store, by the
// same actions a tap uses. What the app refuses is refused here, and said in
// the app's words.
//
// The intent may be what launched the app, with no window, so everything
// waits for the account to be bound, and for anything of it to be here.

import Foundation
import Observation
import TrackerIntents
import TrackerKit

@MainActor final class IntentServiceAdapter {
    /// The parts of the app it answers from.
    struct Parts {
        var store: TrackerStore
        var social: SocialContext
        var notifications: NotificationStore
        var links: AppLinks
        var clock: any StoreClock
        /// Whose code a link carries.
        var session: () -> ShareSession?
        var donations: IntentDonations
        /// The app's own invite.
        var invite: () -> URL?
        /// Which timer this device started last.
        var memory: ClockMemory
        /// Checks the session and binds the stores, once.
        var start: () async -> Void
        /// Something was logged, or a clock started or stopped. A widget or a
        /// control is drawn again the moment its intent returns, so what it
        /// reads is written by then.
        var logged: () -> Void
    }

    private let parts: Parts
    private let patience: Patience

    /// How long each is waited for. The system gives an intent thirty seconds.
    struct Patience {
        var load: Duration = .seconds(12)
        var challenge: Duration = .seconds(8)
        /// An export runs for as long as it needs.
        var privateParts: Duration = .seconds(60)
    }

    init(_ parts: Parts, patience: Patience = Patience()) {
        self.parts = parts
        self.patience = patience
    }

    private var store: TrackerStore { parts.store }
    private var clock: any StoreClock { parts.clock }

    // MARK: Whose, and which

    /// The account you're in, once something of it is here.
    private func signedIn() async throws -> String {
        await parts.start()
        // An account being deleted is bound to nothing.
        if let did = parts.session()?.did, !store.mayWrite(did) { throw IntentFailure.deleting }
        guard let did = store.did else { throw IntentFailure.signedOut }
        let store = store
        await wait(patience.load) { store.trackersReady || store.did != did }
        guard store.did == did, store.trackersReady else { throw IntentFailure.notLoaded }
        return did
    }

    /// Whether there is an account to list anything of.
    private func hasAccount() async throws -> Bool {
        await parts.start()
        guard store.did != nil else { return false }
        _ = try await signedIn()
        return true
    }

    private func tracker(_ id: String) async throws -> RepoRecord {
        let did = try await signedIn()
        if IntentLogging.isAnothers(id, than: did) { throw IntentFailure.otherAccount }
        if let held = store.tracker(byUri: id) { return held }
        // What was here at the last launch is on the page before the load has
        // read anything: one it doesn't have may be new, or gone.
        let store = store
        await wait(patience.load) {
            store.tracker(byUri: id) != nil || store.isTrackerGone(id) || !store.isOnline || store.did != did
        }
        if let tracker = store.tracker(byUri: id) { return tracker }
        throw store.isTrackerGone(id) ? IntentFailure.gone : IntentFailure.notLoaded
    }

    /// One that is logged by hand.
    private func loggable(_ id: String, _ substrate: Substrate, called kind: String) async throws -> RepoRecord {
        let tracker = try await tracker(id), name = tracker.tracker.name
        guard tracker.substrate == substrate else { throw IntentFailure.refused(.wrongKind(name: name, expected: kind)) }
        if tracker.tracker.isArchived { throw Self.failure(.archived) }
        // Past the free limit (D-43).
        if let limit = tracker.overLimit { throw Self.failure(.readOnly(limit)) }
        if store.isFilledByApp(tracker) { throw IntentFailure.connected(name) }
        if store.trackerSnapshot(tracker).isConnected { throw Self.failure(.logsItself(name)) }
        return tracker
    }

    private static func failure(_ refusal: StoreRefusal) -> any Error { IntentFailure.refused(refusal.message) }

    /// Has the store do it, and throws what it says no to. A no with no words
    /// is the account having left in the meantime.
    private func log(_ work: () -> OkResult) throws {
        let result = parts.donations.withoutDonating(work)
        guard !result.ok else { return parts.logged() }
        throw result.refusal.map(Self.failure) ?? (store.did == nil ? IntentFailure.signedOut : IntentFailure.openApp)
    }

    private func value<T>(_ result: Result<T, IntentLogRefusal>) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let why): throw IntentFailure.refused(why)
        }
    }

    private func day(_ day: Date) throws -> String { try value(IntentLogging.day(day, now: clock.now(), cal: clock.cal)) }

    /// Until `isTrue`, or `limit` has gone by.
    private func wait(_ limit: Duration, until isTrue: @escaping @MainActor @Sendable () -> Bool) async {
        guard !isTrue() else { return }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { for await done in Observations({ @MainActor in isTrue() }) where done { return } }
            group.addTask { try? await Task.sleep(for: limit) }
            await group.next()
            group.cancelAll()
        }
    }

    // MARK: Reading

    func accountDID() async -> String? {
        await parts.start()
        return store.did
    }

    func trackers() async throws -> [TrackerSnapshot] {
        guard try await hasAccount() else { return [] }
        return store.trackers.filter { !$0.isReadOnly }.map(store.trackerSnapshot)
    }

    func trackers(ids: [String]) async throws -> [TrackerSnapshot] {
        guard try await hasAccount() else { return [] }
        return ids.compactMap(store.tracker(byUri:)).map(store.trackerSnapshot)
    }

    func folders() async throws -> [FolderSnapshot] { try await hasAccount() ? store.widgetSnapshot(now: clock.now()).folders : [] }
    func checkins() async throws -> [CheckinSnapshot] { try await hasAccount() ? store.widgetSnapshot(now: clock.now()).checkins : [] }

    func nextCheckin(now: Date) async throws -> CheckinSnapshot? {
        _ = try await signedIn()
        let snapshot = store.widgetSnapshot(now: now)
        return snapshot.nextCheckin.flatMap { next in snapshot.checkins.first { $0.id == next.id } }
    }

    func todayProgress(now: Date) async throws -> DayProgressSnapshot {
        _ = try await signedIn()
        return store.widgetSnapshot(now: now).today
    }

    func streak(trackerID: String, now: Date) async throws -> StreakReading {
        let tracker = try await tracker(trackerID)
        try mayBeSaid(tracker)
        return store.streakReading(of: tracker, now: now)
    }

    /// One that shows its Apple Health figures only in the app is never read
    /// out.
    private func mayBeSaid(_ tracker: RepoRecord) throws {
        if store.trackerSnapshot(tracker).figuresInApp { throw IntentFailure.figuresInApp(tracker.tracker.name) }
    }

    // MARK: Logging

    func logNumber(trackerID: String, value: Double, unit: String?, day: Date) async throws -> LoggedNumber {
        let tracker = try await loggable(trackerID, .number, called: "number"), date = try self.day(day)
        let logged = try self.value(IntentLogging.resolveNumber(store.trackerSnapshot(tracker), value: value, unit: unit, locale: clock.locale))
        try log { store.logNumber(tracker, value: logged.stored, date: date) }
        return logged
    }

    func logWorkout(trackerID: String, distance: Double?, distanceUnit: String?, moving: String?, elevation: Double?,
                    elevationUnit: String?, day: Date) async throws -> LoggedRow {
        let tracker = try await loggable(trackerID, .dataset, called: "workout"), date = try self.day(day)
        let logged = try value(IntentLogging.resolveWorkout(
            FigureHolder(tracker), distance: distance, distanceUnit: distanceUnit, moving: moving, elevation: elevation,
            elevationUnit: elevationUnit, locks: store.privateInputLocks(for: tracker), viewer: store.unitsViewer))
        try log { store.addRow(tracker, fields: logged.fields, date: date) }
        return logged.row
    }

    func logRow(trackerID: String, values: String, note: String?, day: Date) async throws -> LoggedRow {
        let tracker = try await loggable(trackerID, .dataset, called: "form"), date = try self.day(day)
        let schema = DatasetSchema(cal: clock.cal, locale: clock.locale, words: words, viewer: store.unitsViewer)
        let logged = try value(IntentLogging.resolveRow(tracker, values: values, locks: store.privateInputLocks(for: tracker), schema: schema))
        let note = try value(IntentLogging.rowNote(note))
        try log { store.addRow(tracker, fields: logged.fields, date: date, note: note) }
        return logged.row
    }

    @discardableResult func setDone(trackerID: String, done: Bool, day: Date) async throws -> DayBefore? {
        let tracker = try await loggable(trackerID, .number, called: "number"), date = try self.day(day)
        guard tracker.tracker.inputMethod == .toggle else {
            throw IntentFailure.refused(.wrongKind(name: tracker.tracker.name, expected: "yes or no"))
        }
        let shown = shown(tracker, on: date)
        // Said twice, it is still done, and keeps the note it has.
        guard Self.isDone(shown) != done else { return nil }
        // A figure of Apple Health's is never one to put in the repo.
        let held = store.entries(for: tracker.uri).last { $0.value["date"]?.stringValue == date }
        if done { try log { store.logNumber(tracker, value: 1, date: date) } } else { clear(tracker, date) }
        return DayBefore(trackerID: tracker.uri, day: day, isDone: !done, entry: held == shown ? held : nil)
    }

    func putBack(_ before: DayBefore) async throws {
        guard let entry = before.entry else {
            try await setDone(trackerID: before.trackerID, done: before.isDone, day: before.day)
            return
        }
        let tracker = try await loggable(before.trackerID, .number, called: "number"), date = try day(before.day)
        guard Self.isDone(shown(tracker, on: date)) != before.isDone else { return }
        store.clearDay(tracker, date: date)
        store.restoreEntry(tracker, entry: entry)
        parts.logged()
    }

    /// The day as its row shows it, Apple Health's figures included.
    private func shown(_ tracker: RepoRecord, on date: String) -> RepoRecord? {
        store.readEntries(for: tracker.uri).last { $0.value["date"]?.stringValue == date }
    }

    private static func isDone(_ day: RepoRecord?) -> Bool { day?.dayValue.value ?? 0 >= 1 }

    func clearDay(trackerID: String, day: Date) async throws {
        let tracker = try await loggable(trackerID, .number, called: "number")
        clear(tracker, try self.day(day))
    }

    private func clear(_ tracker: RepoRecord, _ date: String) {
        store.clearDay(tracker, date: date)
        parts.logged()
    }

    func addListEntry(trackerID: String, text: String, title: String?, choice: String?) async throws {
        let tracker = try await loggable(trackerID, .list, called: "list")
        let entry = try value(IntentLogging.listEntry(store.trackerSnapshot(tracker), text: text, title: title, choice: choice))
        try log { store.addListEntry(tracker, text: entry.text, title: entry.title, choice: entry.choice) }
    }

    // MARK: The clock

    func runningClock() async throws -> RunningClockSnapshot? {
        _ = try await signedIn()
        return store.clockSnapshot
    }

    func usualTimer() async throws -> TrackerSnapshot? {
        let did = try await signedIn()
        return Clocks.armedClockTracker(store.trackers, running: store.runningTimer, lastUri: parts.memory.readLastClock(did: did))
            .map(store.trackerSnapshot)
    }

    func startClock(trackerID: String, category: String?) async throws -> ClockChange {
        let tracker = try await loggable(trackerID, .time, called: "time"), before = store.clockSnapshot
        let category = try value(IntentLogging.pick(category, of: store.trackerSnapshot(tracker).categories, name: tracker.tracker.name))
        if let before, before.trackerID == tracker.uri, category == nil || category == before.category {
            // It runs already, and its time so far is one session.
            return ClockChange(started: before, stoppedPrevious: nil, accountDID: store.did ?? "")
        }
        let stopped = store.startClock(tracker, category: category)
        guard let did = store.did, let started = store.clockSnapshot, started.trackerID == tracker.uri else {
            // The one running goes on: its tracker is archived, or isn't here yet.
            throw Self.failure(stopped?.refusal ?? (before == nil ? .clockNotLoaded : .clockArchived))
        }
        parts.memory.writeLastClock(did: did, uri: tracker.uri)
        parts.logged()
        return ClockChange(started: started, stoppedPrevious: stopped?.ok == true ? before.map { session($0, endedAt: started.startedAt) } : nil,
                           accountDID: did)
    }

    func stopClock() async throws -> SessionSnapshot? {
        _ = try await signedIn()
        guard let running = store.runningTimer else { return nil }
        let before = store.clockSnapshot, at = clock.now(), result = store.stopClock(at: at)
        if store.runningTimer == running { throw Self.failure(result?.refusal ?? (before == nil ? .clockNotLoaded : .clockArchived)) }
        parts.logged()
        return result?.ok == true ? before.map { session($0, endedAt: at) } : nil
    }

    private func session(_ clock: RunningClockSnapshot, endedAt: Date) -> SessionSnapshot {
        SessionSnapshot(trackerName: clock.trackerName, seconds: Int(endedAt.timeIntervalSince(clock.startedAt).rounded()), category: clock.category)
    }

    // MARK: Challenges and links

    func challenges() async throws -> [ChallengeSnapshot] {
        guard try await hasAccount() else { return [] }
        return await joined().compactMap(\.challenge).map { ChallengeSnapshot($0, words: words, viewer: store.unitsViewer) }
    }

    func challengeStanding(id: String, now: Date) async throws -> ChallengeStandingSnapshot? {
        _ = try await signedIn()
        guard let item = await joined().first(where: { $0.uri == id }), let challenge = item.challenge else { return nil }
        if let tracker = item.tracker { try mayBeSaid(tracker) }
        let model = ChallengeBoardModel(parts.social, challenge: challenge, atAGlance: true)
        model.start()
        defer { model.stop() }
        await wait(patience.challenge) { !model.board.loading }
        return ChallengeStandingSnapshot(challenge, board: model.board, now: now, words: words, viewer: store.unitsViewer)
    }

    /// The ones made or joined, the others' read first.
    private func joined() async -> [ChallengeListItem] {
        let list = ChallengeListModel(parts.social)
        list.start()
        defer { list.stop() }
        await wait(patience.challenge) { !list.isLoading }
        return list.items
    }

    private var words: DateWords { DateWords(locale: clock.locale, cal: clock.cal) }

    func inviteLink(challengeID: String?) async throws -> URL? {
        _ = try await signedIn()
        guard let challengeID else { return parts.invite() }
        guard !parts.links.origin.isEmpty else { return nil }
        guard let challenge = await joined().first(where: { $0.uri == challengeID })?.challenge else { throw IntentFailure.gone }
        // One in a group's space has no link: only its members can open it.
        return ShareText.challengeInvitePayload(challenge: challenge, session: parts.session(), links: parts.links, viewer: store.unitsViewer)
            .flatMap { URL(string: $0.link) }
    }

    func newNotifications() async throws -> Int? {
        _ = try await signedIn()
        await parts.notifications.refresh()
        return parts.notifications.failed ? nil : parts.notifications.unread
    }

    // MARK: The file

    func exportAll(now: Date) async throws -> AccountExport {
        let did = try await signedIn(), store = store
        func hold() -> AccountPartsHold? { ExportData.accountPartsHold(store.snapshot, partsState: store.partsState) }
        await wait(patience.privateParts) { store.did != did || hold()?.hold != .loading }
        try Task.checkCancellation()
        guard store.did == did else { throw IntentFailure.signedOut }
        let held = hold()
        // Never without them unless they can't be read here.
        if held?.hold == .loading { throw IntentFailure.refused(ExportData.accountExportNote(held)) }
        return AccountExport(file: ExportData.exportAllFile(store.snapshot, now: now), note: held.map(ExportData.accountExportNote))
    }
}

// Said here, so that every answer above stays on the main actor with the
// store: written with the class, the seam's own isolation would be theirs.
extension IntentServiceAdapter: TrackerIntentService {}
