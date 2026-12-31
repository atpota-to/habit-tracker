// The import sheet's work (docs/ios/port/09-utils-workouts-routes.md §3.8;
// `src/hooks/useWorkoutImport.js`; C-186): it keeps TrackerKit's
// `WorkoutImportState`, which holds what was read and ticked, reads the files
// picked, and writes the ticked workouts through the store.
//
// What was picked, and all that came of it, is in this object and nowhere else:
// never on disk, in a log or in a URL. The parsed track isn't even here: only a
// summary and the route a record may hold come back from the reader. `close()`
// lets go of all of it.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class WorkoutImportViewModel {
    let trackerUri: String
    private(set) var state: WorkoutImportState

    /// The files picked, kept while the sheet is up, so they can be read again
    /// if the tracker's routes setting changes under it.
    @ObservationIgnored private var files: [WorkoutFileBytes] = []
    /// By ticket: files being taken in, and files being read.
    @ObservationIgnored private var opening: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var reading: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var listed: (from: Listing, as: ImportCandidates)?

    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let clock: any StoreClock
    /// What a count is written in.
    var locale: Locale { clock.locale }

    init(trackerUri: String, store: TrackerStore, toasts: ToastCenter, clock: any StoreClock) {
        self.trackerUri = trackerUri
        self.store = store
        self.toasts = toasts
        self.clock = clock
        let tracker = store.tracker(byUri: trackerUri)
        state = WorkoutImportState(routes: WorkoutImport.readerRoutes(tracker, writeState: store.routeWriteState(tracker)))
    }

    // MARK: - What the store says

    /// nil once it is gone.
    var tracker: TrackerRef? { store.tracker(byUri: trackerUri) }

    /// Where a route would be written now.
    var writeState: RouteWriteState? { store.routeWriteState(tracker) }

    /// The routes the files are read for: none where a private one can't be
    /// kept on this device.
    var readerRoutes: RouteVisibility? { WorkoutImport.readerRoutes(tracker, writeState: writeState) }

    /// Why it can't take files, or can't any more.
    var refusal: String? {
        guard let tracker else { return "This tracker is gone." }
        if tracker.tracker.isArchived { return "This tracker is archived." }
        if let limit = tracker.overLimit { return LimitsWords.readOnly(limit) }
        return Workout.isWorkout(tracker) ? nil : "Only a workout takes files."
    }

    /// The one privacy sentence.
    var privacy: ImportPrivacyNote? { WorkoutImport.importPrivacyNote(writeState, viewer: store.unitsViewer) }

    /// The same with a space's own sentence, for the button's hint.
    var privacyLine: String { WorkoutImport.importPrivacyLine(writeState, viewer: store.unitsViewer) ?? "" }

    // MARK: - The list

    /// All a list is worked out from, so a tick doesn't work out a thousand
    /// rows again.
    private struct Listing: Equatable {
        var tracker: TrackerRef?
        var reads: [WorkoutFileResult]
        var rows: [EntryRef]
        var held: [String: String]
        var names: [String: String]
        /// All of the clock that a list says, and what says it.
        var today: String
        var cal: JSCalendar
        var locale: Locale
        var viewer: UnitsViewer
    }

    /// The workouts found, newest first, and a line for each file that couldn't
    /// be read. "Already here." goes by what this device holds.
    func candidates(now: Date) -> ImportCandidates {
        let from = Listing(
            tracker: tracker, reads: state.reads, rows: store.entries(for: trackerUri), held: store.heldEntryRkeys,
            names: Dictionary(store.trackers.map { ($0.uri, $0.tracker.name) }, uniquingKeysWith: { first, _ in first }),
            today: clock.cal.dayKey(now), cal: clock.cal, locale: locale, viewer: store.unitsViewer)
        if let listed, listed.from == from { return listed.as }
        let found = WorkoutImport.importCandidates(
            from.tracker, from.reads, held: from.held, rows: from.rows, trackerNames: from.names, now: now,
            dates: Dates(cal: from.cal, words: DateWords(locale: from.locale, cal: from.cal)), viewer: from.viewer)
        listed = (from, found)
        return found
    }

    /// What is being done, then what came of it: "Reading 2 files", "2 runs
    /// found", "1 run found. Couldn’t read broken.gpx: …".
    func status(_ list: ImportCandidates) -> String {
        if state.reading { return WorkoutImport.readingWords(state.pending) }
        let found = list.found.isEmpty ? "" : WorkoutImport.foundWords(list.found, tracker, locale: locale)
        guard !list.problems.isEmpty else { return found }
        return ((found.isEmpty ? [] : ["\(found)."]) + list.problems).joined(separator: " ")
    }

    func isChecked(_ item: ImportCandidate) -> Bool { state.isChecked(item) }

    func toggle(_ id: String, _ isOn: Bool) { state.toggle(id, isOn) }

    /// How many the button writes.
    func ticked(_ list: ImportCandidates) -> Int { state.checkedCount(list.found) }

    /// Whether Import can be pressed: something ticked, everything read, and
    /// the private space there if the routes go to it.
    func canImport(_ list: ImportCandidates) -> Bool {
        ticked(list) > 0 && !state.reading && writeState != .loading
    }

    // MARK: - Reading

    /// Takes in the files picked, and reads them after those already read.
    func choose(_ urls: [URL]) {
        guard let ticket = state.beginRead(count: urls.count, replace: false) else { return }
        opening[ticket.id] = Task { [weak self] in
            let bytes = await PickedFiles.read(urls)
            guard !Task.isCancelled, let self else { return }
            opening[ticket.id] = nil
            files += bytes
            // The rest was read again meanwhile, without these: they get a
            // read of their own.
            if ticket.generation == state.generation {
                read(bytes, for: ticket)
            } else if let next = state.beginRead(count: bytes.count, replace: false) {
                read(bytes, for: next)
            }
        }
    }

    /// The routes setting may have changed under the sheet (saved on another
    /// device, or the private space turned out not to be here): every file is
    /// read again for the new one, so no preview carries a route for the old.
    func routesMayHaveChanged() {
        guard state.routesChanged(to: readerRoutes, holdingFiles: !files.isEmpty),
              let ticket = state.beginRead(count: files.count, replace: true) else { return }
        for task in reading.values { task.cancel() }
        reading = [:]
        read(files, for: ticket)
    }

    private func read(_ bytes: [WorkoutFileBytes], for ticket: WorkoutImportState.ReadTicket) {
        // nil for a sport the app doesn't know.
        let sport = Workout.sportOf(tracker)?.id, routes = readerRoutes, cal = clock.cal
        reading[ticket.id] = Task { [weak self] in
            let results = await WorkoutFileReader.read(bytes, sport: sport, routes: routes, cal: cal)
            guard !Task.isCancelled, let self else { return }
            reading[ticket.id] = nil
            state.finishRead(ticket, results)
        }
    }

    /// Until what was picked has been read: for a test.
    func settle() async {
        while let task = opening.values.first ?? reading.values.first { await task.value }
    }

    // MARK: - Writing

    /// Writes the ticked workouts, says how many, and closes; or stays, and
    /// says why not.
    func commit(_ list: ImportCandidates, close: () -> Void) {
        guard let tracker, state.canCommit(trackerPresent: true, writeState: writeState) else { return }
        let rows = WorkoutImport.importRows(tracker, list.found.filter(state.isChecked), cal: clock.cal)
        guard !rows.isEmpty else { return }
        state.beginCommit()
        switch state.finishCommit(store.importWorkouts(tracker, rows, now: clock.now())) {
        case .imported(let count):
            toasts.push(WorkoutImport.importedWords(count, tracker, locale: locale), .success, ttl: .milliseconds(2500))
            close()
        case .waiting, .nothing: break
        }
    }

    /// The sheet went: what is being read is dropped, with everything held.
    func close() {
        for task in Array(opening.values) + Array(reading.values) { task.cancel() }
        opening = [:]
        reading = [:]
        files = []
        listed = nil
        state.close()
    }
}
