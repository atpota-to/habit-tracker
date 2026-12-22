// WorkoutImportState: `src/hooks/useWorkoutImport.js`'s rules
// (docs/ios/port/09-utils-workouts-routes.md §2.7, §3.8, cases §5.7; C-186).
// The hook needs React, so the cases follow its rules, not a run of it.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct WorkoutImportStateTests {
    typealias State = WorkoutImportState

    /// Begins a read of `count` files.
    func begin(_ s: inout State, _ count: Int, replace: Bool = false) throws -> State.ReadTicket {
        let ticket = s.beginRead(count: count, replace: replace)
        return try #require(ticket)
    }

    /// Answers a read, which the state takes, or drops as stale.
    func finish(_ s: inout State, _ ticket: State.ReadTicket, _ results: [WorkoutFileResult], stale: Bool = false,
                at location: SourceLocation = #_sourceLocation) {
        let took = s.finishRead(ticket, results)
        #expect(took == !stale, sourceLocation: location)
    }

    /// n answers, named `<name>0`, `<name>1`…
    func r(_ n: Int, _ name: String = "f") -> [WorkoutFileResult] {
        (0..<n).map { WorkoutFileResult(name: "\(name)\($0)", outcome: .problem(.empty)) }
    }

    func names(_ s: State) -> [String] { s.reads.map(\.name) }

    func candidate(_ id: String, checked: Bool, disabled: Bool = false) -> ImportCandidate {
        ImportCandidate(id: id, fileName: "a.gpx", date: "2026-10-17", day: "Today", time: "08:00", label: "Today",
                        figure: "", checked: checked, disabled: disabled, summary: WorkoutSummary(),
                        startedAt: "2026-10-17T07:00:00.000Z")
    }

    @Test func atFirst() {
        let s = State(routes: .public)
        #expect(s.reads.isEmpty && s.picks.isEmpty && s.outstanding.isEmpty && s.error.isEmpty)
        #expect(s.pending == 0 && !s.reading && !s.hasFiles && !s.importing && s.generation == 0 && s.readFor == .public)
    }

    @Test func noFilesReadNothing() {
        var s = State(routes: nil)
        let before = s
        for replace in [false, true] {
            let ticket = s.beginRead(count: 0, replace: replace)
            #expect(ticket == nil && s == before)
        }
    }

    @Test func appending() throws {
        var s = State(routes: .public)
        let t1 = try begin(&s, 2)
        #expect(s.pending == 2 && s.reading && s.hasFiles && s.outstanding == [t1])
        finish(&s, t1, r(2))
        #expect(names(s) == ["f0", "f1"] && s.pending == 0 && !s.reading && s.hasFiles && s.outstanding.isEmpty)
        // Answered once.
        finish(&s, t1, r(2), stale: true)
        #expect(s.reads.count == 2)
    }

    @Test func twoAppends() throws {
        var s = State(routes: .public)
        let t1 = try begin(&s, 2)
        let t2 = try begin(&s, 1)
        #expect(s.pending == 3)
        finish(&s, t2, r(1, "b"))
        #expect(names(s) == ["b0"] && s.pending == 2)
        finish(&s, t1, r(2, "a"))
        #expect(names(s) == ["b0", "a0", "a1"] && s.pending == 0)
    }

    @Test func replacing() throws {
        var s = State(routes: .public)
        let t = try begin(&s, 3)
        finish(&s, t, r(3, "old"))
        let t3 = try begin(&s, 3, replace: true)
        #expect(s.generation == 1 && s.pending == 3)
        #expect(names(s) == ["old0", "old1", "old2"])
        finish(&s, t3, r(3, "new"))
        #expect(names(s) == ["new0", "new1", "new2"] && s.pending == 0)
    }

    @Test func aStaleAnswerIsDropped() throws {
        var s = State(routes: .public)
        let t1 = try begin(&s, 2)
        let t2 = try begin(&s, 5, replace: true)
        #expect(s.pending == 5)
        finish(&s, t1, r(2), stale: true)
        #expect(s.reads.isEmpty && s.pending == 5 && s.outstanding == [t2])
        finish(&s, t2, r(5))
        #expect(s.reads.count == 5)
    }

    /// The web drops `pending` to 0 when the replace answers, and shows the
    /// sheet as done while a file is still being read (C-186).
    @Test func aReplaceNeverHidesAnAppend() throws {
        var s = State(routes: .public)
        let t2 = try begin(&s, 3, replace: true)
        let t3 = try begin(&s, 1)
        #expect(s.pending == 4 && t3.generation == t2.generation)
        finish(&s, t2, r(3, "held"))
        #expect(s.pending == 1 && s.reading && !s.canCommit(trackerPresent: true, writeState: .public))
        finish(&s, t3, r(1, "more"))
        #expect(names(s) == ["held0", "held1", "held2", "more0"] && s.pending == 0)
        #expect(s.canCommit(trackerPresent: true, writeState: .public))
    }

    /// And the other way round: an append that answers first is still there
    /// once the replace does (the web writes over it).
    @Test func aReplaceNeverDropsAnAppend() throws {
        var s = State(routes: .public)
        let t1 = try begin(&s, 2)
        finish(&s, t1, r(2, "old"))
        let t2 = try begin(&s, 2, replace: true)
        let t3 = try begin(&s, 1)
        finish(&s, t3, r(1, "more"))
        #expect(names(s) == ["old0", "old1", "more0"] && s.pending == 2)
        finish(&s, t2, r(2, "held"))
        #expect(names(s) == ["held0", "held1", "more0"] && s.pending == 0)
        // The next one reads that file too.
        let t4 = try begin(&s, 3, replace: true)
        finish(&s, t4, r(3, "all"))
        #expect(names(s) == ["all0", "all1", "all2"])
    }

    @Test func theRoutesChanged() {
        var s = State(routes: .public)
        let changed = s.routesChanged(to: .private, holdingFiles: true)
        #expect(changed && s.readFor == .private)
        let same = s.routesChanged(to: .private, holdingFiles: true)
        #expect(!same)
        let nothingHeld = s.routesChanged(to: nil, holdingFiles: false)
        #expect(!nothingHeld && s.readFor == nil)
    }

    @Test func ticks() throws {
        var s = State(routes: .public)
        let a = candidate("a", checked: true)
        let b = candidate("b", checked: false)
        let c = candidate("c", checked: false, disabled: true)
        #expect(s.isChecked(a) && !s.isChecked(b) && s.checkedCount([a, b, c]) == 1)
        s.toggle("a", false)
        #expect(!s.isChecked(a) && !s.isChecked(b) && s.checkedCount([a, b, c]) == 0)
        s.toggle("b", true)
        s.toggle("c", true)
        #expect(s.isChecked(b) && !s.isChecked(c) && s.checkedCount([a, b, c]) == 1)
        // They outlive a re-read.
        let t = try begin(&s, 1, replace: true)
        finish(&s, t, r(1))
        #expect(!s.isChecked(a) && s.isChecked(b))
    }

    @Test func whenItCanImport() throws {
        var s = State(routes: .public)
        #expect(!s.canCommit(trackerPresent: false, writeState: .public))
        #expect(!s.canCommit(trackerPresent: true, writeState: .loading))
        for state in [RouteWriteState.unavailable, .public, .private, nil] {
            #expect(s.canCommit(trackerPresent: true, writeState: state))
        }
        let t = try begin(&s, 1)
        #expect(!s.canCommit(trackerPresent: true, writeState: .public))
        finish(&s, t, r(1))
        s.beginCommit()
        #expect(!s.canCommit(trackerPresent: true, writeState: .public))
    }

    @Test func importing() throws {
        var s = State(routes: .public)
        func commit(_ result: ImportResult) -> State.CommitOutcome {
            s.beginCommit()
            #expect(s.importing && s.error.isEmpty)
            let outcome = s.finishCommit(result)
            #expect(!s.importing)
            return outcome
        }
        #expect(commit(ImportResult(ok: true, written: ["x", "y"], routes: .kept)) == .imported(2) && s.error.isEmpty)
        for none in [ImportResult(ok: true), ImportResult(ok: false), ImportResult(ok: false, written: ["x"])] {
            #expect(commit(none) == .nothing && s.error == WorkoutImport.nothingWords)
        }
        // Waiting for the private space says nothing of its own.
        #expect(commit(ImportResult(ok: false, routes: .loading)) == .waiting && s.error.isEmpty)
        // Reading more files takes the line away.
        #expect(commit(ImportResult(ok: false)) == .nothing && !s.error.isEmpty)
        _ = try begin(&s, 1)
        #expect(s.error.isEmpty)
    }

    @Test func closing() throws {
        var s = State(routes: .public)
        let t1 = try begin(&s, 2)
        finish(&s, t1, r(2))
        s.toggle("a", true)
        let t2 = try begin(&s, 1)
        s.beginCommit()
        let outcome = s.finishCommit(ImportResult(ok: false))
        #expect(outcome == .nothing && !s.error.isEmpty)
        s.close()
        #expect(s.generation == 1 && s.reads.isEmpty && s.picks.isEmpty && s.outstanding.isEmpty && s.error.isEmpty)
        #expect(s.pending == 0 && !s.hasFiles)
        finish(&s, t2, r(1), stale: true)
        #expect(s.reads.isEmpty)
        // Reading again starts over.
        let t3 = try begin(&s, 1)
        finish(&s, t3, r(1))
        #expect(s.reads.count == 1)
    }
}
