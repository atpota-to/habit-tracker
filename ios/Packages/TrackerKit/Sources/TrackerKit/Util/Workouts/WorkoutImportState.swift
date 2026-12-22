// The import sheet's state: `src/hooks/useWorkoutImport.js`'s rules without
// React, the store, the clock or the files
// (docs/ios/port/09-utils-workouts-routes.md §2.7, §3.8; C-186). The app's
// `WorkoutImportViewModel` holds the picked bytes, runs the reader and calls
// the store.
//
// The previews live here only while the sheet is open: never on disk, in the
// snapshot, `UserDefaults`, the outbox, a URL, a toast or a log line.
//
// One ticket per read in flight, where the web keeps one count: a read of
// every file again (the routes setting changed) never hides a read of more
// files still running, nor drops one that answered before it.

import Foundation

public struct WorkoutImportState: Sendable, Equatable {
    /// One read in flight.
    public struct ReadTicket: Sendable, Hashable {
        public let id: Int
        /// The generation it was begun in: answers of an older one are dropped.
        public let generation: Int
        /// The files it reads.
        public let count: Int
        /// It reads every file held again, in place of what was read.
        public let replace: Bool
    }

    /// What the sheet does once the store has answered.
    public enum CommitOutcome: Sendable, Equatable {
        /// Say `WorkoutImport.importedWords` in a toast (success, 2.5 s) and close.
        case imported(Int)
        /// The private space hasn't answered: stay, the sheet's line says it waits.
        case waiting
        /// Stay; `error` says so.
        case nothing
    }

    /// The files' answers, in the order read.
    public private(set) var reads: [WorkoutFileResult] = []
    /// The person's own ticks, by candidate id (the rkey), so they outlive a re-read.
    public private(set) var picks: [String: Bool] = [:]
    public private(set) var importing = false
    /// "" for none.
    public private(set) var error = ""
    public private(set) var generation = 0
    /// The routes the files held were read for.
    public private(set) var readFor: RouteVisibility?
    /// The reads in flight, those of an older generation until they answer.
    public private(set) var outstanding: [ReadTicket] = []

    private var lastTicket = 0
    /// How many of `reads`, at its end, were read in this generation.
    private var fresh = 0

    public init(routes: RouteVisibility?) {
        readFor = routes
    }

    /// How many files are being read.
    public var pending: Int {
        outstanding.reduce(0) { $1.generation == generation ? $0 + $1.count : $0 }
    }

    public var reading: Bool { pending > 0 }
    public var hasFiles: Bool { !reads.isEmpty || reading }

    // MARK: Reading

    /// Begins a read of `count` files: more files, or with `replace` every
    /// file held again, which drops the answers still to come to the reads
    /// before it. nil for no files.
    public mutating func beginRead(count: Int, replace: Bool) -> ReadTicket? {
        guard count > 0 else { return nil }
        if replace {
            generation += 1
            fresh = 0
        }
        error = ""
        lastTicket += 1
        let ticket = ReadTicket(id: lastTicket, generation: generation, count: count, replace: replace)
        outstanding.append(ticket)
        return ticket
    }

    /// Takes a read's answers. false when it is stale (every file was read
    /// again since, or the sheet closed): they are dropped.
    @discardableResult
    public mutating func finishRead(_ ticket: ReadTicket, _ results: [WorkoutFileResult]) -> Bool {
        guard let i = outstanding.firstIndex(of: ticket) else { return false }
        outstanding.remove(at: i)
        guard ticket.generation == generation else { return false }
        if ticket.replace {
            // Files chosen since it began may have answered first: they stay, after these.
            reads.replaceSubrange(..<(reads.count - fresh), with: results)
        } else {
            reads.append(contentsOf: results)
        }
        fresh += results.count
        return true
    }

    /// The routes the reader is asked for now. true when they changed and
    /// files are held: read them all again with `replace`, so no preview
    /// carries a route for the old setting.
    public mutating func routesChanged(to routes: RouteVisibility?, holdingFiles: Bool) -> Bool {
        guard readFor != routes else { return false }
        readFor = routes
        return holdingFiles
    }

    // MARK: Picking

    public mutating func toggle(_ id: String, _ on: Bool) {
        picks[id] = on
    }

    /// The person's tick, else where it starts; never one another tracker holds.
    public func isChecked(_ c: ImportCandidate) -> Bool {
        !c.disabled && (picks[c.id] ?? c.checked)
    }

    public func checkedCount(_ found: [ImportCandidate]) -> Int {
        found.count(where: isChecked)
    }

    // MARK: Importing

    /// Not without a tracker, while importing or reading, or while the
    /// private space hasn't answered.
    public func canCommit(trackerPresent: Bool, writeState: RouteWriteState?) -> Bool {
        trackerPresent && !importing && !reading && writeState != .loading
    }

    public mutating func beginCommit() {
        importing = true
        error = ""
    }

    public mutating func finishCommit(_ result: ImportResult) -> CommitOutcome {
        importing = false
        if result.routes == .loading { return .waiting }
        if result.ok, !result.written.isEmpty { return .imported(result.written.count) }
        error = WorkoutImport.nothingWords
        return .nothing
    }

    // MARK: Closing

    /// The sheet closed: everything read and picked is dropped, and answers
    /// still to come are stale.
    public mutating func close() {
        generation += 1
        reads = []
        picks = [:]
        outstanding = []
        error = ""
        fresh = 0
    }
}
