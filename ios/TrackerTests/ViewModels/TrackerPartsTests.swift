// What a tracker's own parts put together and write (docs/ios/port/
// 12-screens-trackers.md §8.1 to §8.4): a timer's clock, a journal, a project's
// steps and a match, over the web's own fixture. The figures and words are
// TrackerKit's, tested there.

import Foundation
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct TrackerPartsTests {
    typealias Desk = TrackerPageViewModelTests.Desk

    /// Presses the last toast's Undo, which takes it down; what it said.
    private func undo(_ desk: Desk) throws -> String {
        let toast = try #require(desk.toasts.last), action = try #require(toast.action)
        #expect(action.label == "Undo")
        desk.container.toasts.dismiss(toast.id)
        action.perform()
        return toast.message
    }

    // MARK: - Time (§8.1)

    private func reading(_ desk: Desk) -> ClockReading { ClockReading(running: desk.store.runningTimer, liveSeconds: 2520) }

    @Test func theClockHere() async throws {
        let desk = try await Desk("legacy-extra"), t = try desk.tracker("Reading")
        let clock = try #require(desk.page.clockModel(reading(desk), on: t))
        #expect(clock.mine && clock.known && clock.name == "Reading" && clock.seconds == 2520)
        let foot = desk.page.timeFoot(t, picked: "Work")
        #expect(foot.isRunning && foot.category == clock.category && foot.pressLabel == "Stop Reading")
        #expect(foot.categoryLabel == "Category of the running Reading session" && foot.addPastLabel == "Add past session for Reading")
        #expect(foot.choices.last == CategoryChoice(value: "", label: TimeTracking.noCategory))
    }

    /// Its section goes with it, so Start is where VoiceOver goes.
    @Test func aClockDiscardedAndPutBack() async throws {
        let desk = try await Desk("legacy-extra"), running = try #require(desk.store.runningTimer)
        let sessions = try desk.entries("Reading").count, foot = desk.container.router.focus.toFoot
        desk.page.discardClock(running, seconds: 2520)
        #expect(desk.store.runningTimer == nil && desk.container.router.focus.toFoot == foot + 1)
        #expect(try undo(desk) == "Discarded the 42m session")
        #expect(desk.store.runningTimer?.trackerUri == running.trackerUri && desk.store.runningTimer?.startedAt == running.startedAt)
        #expect(try desk.entries("Reading").count == sessions, "nothing was logged")
    }

    /// The next session takes the category picked here, and this timer is the
    /// one the device started last.
    @Test func startAndStopFromTheFoot() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Reading")
        #expect(desk.store.runningTimer == nil)
        let category = try #require(t.tracker.categories?.first), foot = desk.page.timeFoot(t, picked: category)
        #expect(!foot.isRunning && foot.pressLabel == "Start Reading, \(category)")
        desk.page.press(foot, on: t)
        #expect(desk.store.runningTimer?.trackerUri == t.uri && desk.store.runningTimer?.category == category)
        #expect(desk.page.timeFoot(t, picked: nil).isRunning)
        #expect(desk.page.timeFoot(t, picked: "").category == category, "the running one's, not the pick for the next")
        desk.page.press(desk.page.timeFoot(t, picked: nil), on: t)
        #expect(desk.store.runningTimer == nil)
    }

    @Test func aStopKeptOfTwo() async throws {
        let desk = try await Desk("double-stop"), t = try desk.tracker("Reading")
        let conflict = try #require(desk.page.conflicts(of: t).first)
        #expect(desk.page.conflicts(of: t).count == 1 && conflict.options.count == 2)
        let gone = ConflictOption(value: "nosuch", title: "Stopped at 21:00", description: "")
        let before = try desk.entries("Reading").count
        #expect(!desk.page.keep(gone, of: conflict, on: t) && desk.toasts.isEmpty)
        #expect(try desk.entries("Reading").count == before)
        #expect(desk.page.keep(conflict.options[1], of: conflict, on: t))
        #expect(desk.toasts.last?.message == ClockWords.kept(conflict.options[1]))
        #expect(try desk.entries("Reading").count == before - 1 && desk.page.conflicts(of: t).isEmpty)
        #expect(try desk.entries("Reading").contains { $0.rkey == conflict.options[1].value })
    }

    /// "Resolve" on the toast lands on the card once.
    @Test func resolveLandsOnce() async throws {
        let desk = try await Desk("double-stop"), t = try desk.tracker("Reading"), hints = desk.container.router.hints
        #expect(!hints.takeReconcile(t.uri))
        desk.container.router.openReconcile(t.uri)
        #expect(hints.takeReconcile(t.uri) && !hints.takeReconcile(t.uri))
    }

    // MARK: - The journal (§8.2)

    @Test func aJournalByDay() async throws {
        let desk = try await Desk("journal"), t = try desk.tracker("Garden log"), entries = try desk.entries("Garden log")
        let all = desk.page.journal(entries, now: desk.now, limit: Journal.page)
        #expect(all.total == entries.count && all.shown == min(entries.count, Journal.page))
        #expect(all.days.flatMap(\.items).map(\.id).count == all.shown)
        let first = desk.page.journal(entries, now: desk.now, limit: 1)
        #expect(first.more == (entries.count > 1) && first.days.count == 1)
        #expect(desk.page.canEdit(t))
    }

    /// Three across, and one by itself two thirds of the row.
    @Test(arguments: [(350.0, 3, 334.0 / 3), (350, 1, 228), (900, 4, 404.0 / 3), (900, 1, 412.0 * 2 / 3)] as [(Double, Int, Double)])
    func squares(_ width: Double, _ count: Int, _ side: Double) {
        #expect(abs(ThumbLayout.side(in: width, count: count) - side) < 0.001)
    }

    // MARK: - A project's steps (§8.3)

    private func steps(_ desk: Desk) throws -> StepsModel {
        desk.page.steps(of: try desk.tracker("Kitchen reno"), desk.page.context(now: desk.now), now: desk.now)
    }

    private func titles(_ desk: Desk) throws -> [String] { try steps(desk).rows.map { $0.resolved.milestone.title ?? "" } }

    @Test func aStepAddedRenamedMovedAndRemoved() async throws {
        let desk = try await Desk("depth"), start = try titles(desk)
        // It writes over the project as the store has it, so one is enough.
        let actions = desk.page.stepActions(on: try desk.tracker("Kitchen reno"))
        #expect(!actions.add("   "))
        #expect(try titles(desk) == start)
        #expect(actions.add(" Order tiles "))
        #expect(try titles(desk) == start + ["Order tiles"])
        let last = try steps(desk).rows.last, id = try #require(last?.resolved.milestone.id)
        #expect(!actions.rename(id, " "))
        #expect(try titles(desk) == start + ["Order tiles"])
        #expect(actions.rename(id, "Pick tiles"))
        #expect(try titles(desk) == start + ["Pick tiles"])
        actions.move(id, to: start.count - 1)
        let moved = try titles(desk)
        #expect(moved == start.dropLast() + ["Pick tiles", start[start.count - 1]])
        #expect(actions.remove(id) == start.count - 1)
        #expect(try titles(desk) == start)
        #expect(try undo(desk) == "Removed Pick tiles")
        #expect(try titles(desk) == moved)
        #expect(actions.remove("nosuch") == nil)
    }

    /// A linked step ticks itself: pressing it writes nothing.
    @Test func stepsTickedByHandAndByAGoal() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Kitchen reno"), actions = desk.page.stepActions(on: t)
        let context = desk.page.context(now: desk.now), rows = try steps(desk).rows
        let own = try #require(rows.first { !$0.resolved.linked }), linked = try #require(rows.first { $0.resolved.linked && !$0.resolved.broken })
        let ownID = try #require(own.resolved.milestone.id), linkedID = try #require(linked.resolved.milestone.id)
        #expect(actions.toggle(ownID))
        #expect(try steps(desk).rows.first { $0.resolved.milestone.id == ownID }?.resolved.done == !own.resolved.done)
        #expect(!actions.toggle(linkedID))
        #expect(try steps(desk).rows.first { $0.resolved.milestone.id == linkedID } == linked)
        #expect(desk.page.whyLinked(linked.resolved, context).hasPrefix("Ticks itself when "))
        let broken = try #require(rows.first { $0.resolved.broken })
        #expect(desk.page.whyLinked(broken.resolved, context) == "Ticks itself when that tracker's goal is met.")
    }

    @Test func aStepLinkedAndUnlinked() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Kitchen reno"), actions = desk.page.stepActions(on: t)
        let candidates = desk.page.linkCandidates(for: t, desk.page.context(now: desk.now), now: desk.now)
        #expect(!candidates.isEmpty && !candidates.contains { $0.uri == t.uri })
        let isBroken = try steps(desk).rows.first { $0.resolved.broken }, broken = try #require(isBroken?.resolved.milestone.id)
        func step(_ id: String) throws -> ResolvedMilestone? { try steps(desk).rows.first { $0.resolved.milestone.id == id }?.resolved }
        actions.link(broken, to: candidates[0].uri)
        #expect(try step(broken)?.broken == false && step(broken)?.milestone.trackerUri == candidates[0].uri)
        actions.link(broken, to: "")
        #expect(try step(broken)?.linked == false && step(broken)?.done == false)
        let count = try steps(desk).total
        #expect(actions.add(linkedTo: candidates[0]))
        let last = try steps(desk).rows.last, added = try #require(last?.resolved)
        #expect(try steps(desk).total == count + 1 && added.linked && added.milestone.title == ProjectSteps.linkedTitle(candidates[0]))
    }

    // MARK: - A match (§8.4)

    @Test func aMatchInPlay() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Game night"), matches = desk.container.matches
        let live = try #require(matches.live(t))
        #expect(desk.page.matchMeta(t, live).hasPrefix("vs Sam · since ") && desk.page.matchLine(t, live).hasPrefix("vs Sam · 73 to 73 · since "))
        #expect(desk.page.matchTotals(t, live) == [
            .init(who: "You", figure: "73", note: nil, isMine: true), .init(who: "Sam", figure: "73", note: nil, isMine: false),
        ])
        #expect(desk.page.endWords(t, live) == "73 to 73 against Sam")
        let darts = try desk.tracker("Darts"), cricket = try #require(matches.live(darts))
        #expect(desk.page.matchTotals(darts, cricket).allSatisfy { $0.note?.hasSuffix(" of 7 closed") == true })
    }

    @Test func roundsAddedChangedAndDeleted() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Game night"), matches = desk.container.matches
        let live = try #require(matches.live(t)), start = desk.page.rounds(t, live)
        func rounds() throws -> [RoundRow] {
            let live = try #require(matches.live(t))
            return desk.page.rounds(t, live)
        }
        func round(_ mine: String, _ opp: String) throws -> GameRound {
            var form = RoundFormState(t)
            let field = Scorecard.roundFields(t).first, key = try #require(field?.key)
            form.set(.init(side: .mine, key: key), .text(mine))
            form.set(.init(side: .opp, key: key), .text(opp))
            let round = form.submit(t, locale: Locale(identifier: "en_US"))
            return try #require(round)
        }
        #expect(matches.addRound(t, live, try round("5", "6")).ok)
        #expect(try rounds().count == start.count + 1 && rounds().last?.mine.contains("5") == true)
        #expect(matches.editRound(t, live, at: 0, try round("1", "2")).ok)
        #expect(try rounds()[0].mine != start[0].mine)
        let before = try rounds()
        #expect(matches.deleteRound(t, live, at: 1).ok)
        #expect(try rounds().count == before.count - 1)
        #expect(try undo(desk) == "Round 2 deleted")
        #expect(try rounds().map(\.mine) == before.map(\.mine) && rounds().map(\.opp) == before.map(\.opp))
    }

    /// A match started moves on from one discarded: that Undo would bring a
    /// second match into play.
    @Test func aMatchDiscardedThenAnotherStarted() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Game night"), matches = desk.container.matches
        let live = try #require(matches.live(t))
        #expect(matches.discard(t, live).ok && matches.live(t) == nil)
        #expect(try undo(desk) == "Match discarded" && matches.live(t)?.rkey == live.rkey)
        #expect(matches.discard(t, live).ok && desk.toasts.contains { $0.message == "Match discarded" })
        #expect(matches.start(t, against: "Ada").ok)
        #expect(!desk.toasts.contains { $0.message == "Match discarded" })
        let next = try #require(matches.live(t))
        #expect(next.rkey != live.rkey && next.entry.opponent == "Ada")
        #expect(!matches.takeStarted(live.rkey) && matches.takeStarted(next.rkey) && !matches.takeStarted(next.rkey))
    }

    @Test func aMatchEndedThenCorrected() async throws {
        let desk = try await Desk("depth"), t = try desk.tracker("Game night"), matches = desk.container.matches
        let live = try #require(matches.live(t)), played = desk.page.record(t, try desk.entries("Game night"))
        #expect(matches.end(t, live).ok && matches.live(t) == nil)
        #expect(desk.toasts.last?.message == "Drew 73 to 73 against Sam")
        #expect(desk.page.record(t, try desk.entries("Game night")) != played)
        let ended = try #require(matches.match(live.rkey, of: t)), day = ended.entry.date
        #expect(matches.setOpponent(t, ended, "Rowan").ok && matches.setResult(t, ended, .win).ok)
        let corrected = try #require(matches.match(live.rkey, of: t))
        #expect(corrected.entry.opponent == "Rowan" && corrected.entry.result == .win && corrected.entry.date == day)
        #expect(corrected.entry.endedAt == ended.entry.endedAt)
        #expect(desk.page.matchTitle(t, corrected).hasPrefix("vs Rowan, "))
    }
}
