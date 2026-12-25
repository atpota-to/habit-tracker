// The log sheet open as the day turns (docs/ios/port/11-screens-home-checkin.md
// §8.2). A phone put down with a half-filled sheet at night is picked up the
// next morning: what was typed stays, and stays that day's. The web fills its
// sheet anew then, and what was typed is gone.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LogSheetMidnightTests {
    typealias B = PageBench
    typealias T = LogSheetStateTests
    typealias Sheet = LogSheetState

    /// Sunday 18 October 2026, 23:59.
    private func night(_ tracker: TrackerRef, _ entries: [EntryRef] = []) -> T.World {
        var world = T.World(tracker, entries: entries)
        world.now = B.utc.make(2026, 9, 18, 23, 59)
        return world
    }

    /// The next morning at 8:00, in the same world.
    private func morning(_ world: T.World, _ s: inout Sheet) -> T.World {
        var world = world
        world.now = B.utc.make(2026, 9, 19, 0, 0)
        s.update(world.reading)
        world.now = B.utc.make(2026, 9, 19, 8, 0)
        s.update(world.reading)
        return world
    }

    @Test func anAmountStaysThatDays() {
        let world = night(T.run, T.ran)
        var s = world.open()
        s.amount = 5.9
        s.note = "Along the canal"
        _ = morning(world, &s)
        #expect(s.amount == 5.9 && s.note == "Along the canal" && s.date == "2026-10-18" && s.day == .yesterday)
        let write = T.number(s.save())
        #expect(write?.optsDate ?? write?.date == "2026-10-18")
    }

    /// Log pressed as the day turns, before the sheet has heard: the press
    /// hands it the clock first.
    @Test func loggedOnTheStroke() {
        var world = night(T.water)
        var s = world.open()
        s.amount = 7
        world.now = B.utc.make(2026, 9, 19, 0, 0)
        s.update(world.reading)
        #expect(T.number(s.save())?.value == 7)
        #expect(s.date == "2026-10-18")
    }

    @Test func aRowASessionAndAnEntry() {
        var world = night(T.lifts)
        var s = world.open()
        s.draft["reps"] = .text("8")
        s.draft["weight"] = .text("60")
        _ = morning(world, &s)
        #expect(s.draft["reps"] == .text("8") && s.date == "2026-10-18" && s.canSave)

        world = night(T.reading)
        s = world.open()
        s.setStart(21 * 60)
        s.setEnd(22 * 60)
        s.note = "Two chapters"
        _ = morning(world, &s)
        #expect(s.session.start == 21 * 60 && s.session.end == 22 * 60 && s.note == "Two chapters" && s.date == "2026-10-18")

        world = night(T.garden)
        s = world.open()
        s.text = "First frost"
        _ = morning(world, &s)
        #expect(s.text == "First frost" && s.date == "2026-10-18")
    }

    /// Yesterday and a day picked keep their dates too, and a rating its pick.
    @Test func theOtherDays() {
        let world = night(T.mood)
        var s = world.open()
        s.choose(.yesterday)
        s.rating = 4
        _ = morning(world, &s)
        #expect(s.rating == 4 && s.date == "2026-10-17" && s.day == .pick && s.picked == "2026-10-17")
        s = world.open(date: "2026-10-13")
        s.rating = 2
        _ = morning(world, &s)
        #expect(s.rating == 2 && s.date == "2026-10-13" && s.day == .pick)
    }

    /// History's Edit of today is that day's for good, touched or not.
    @Test func anEditKeepsItsDay() {
        let world = night(T.run, T.ran + [B.day("2026-10-18", 5_000_000)])
        var s = world.open(date: "2026-10-18", edit: true)
        #expect(s.amount == 5)
        _ = morning(world, &s)
        #expect(s.date == "2026-10-18" && s.amount == 5)
        let write = T.number(s.save())
        #expect(write?.date ?? write?.optsDate == "2026-10-18")
    }

    /// Nothing typed: it is about the day it is now, as the web's.
    @Test func untouchedItMovesOn() {
        let world = night(T.water)
        var s = world.open()
        _ = morning(world, &s)
        #expect(s.day == .today && s.date == "2026-10-19")
    }

    /// West over the date line, or a clock put back: today is an earlier day,
    /// and no entry is for a day to come.
    @Test func aDayTakenBack() {
        var world = night(T.water)
        var s = world.open()
        s.amount = 7
        world.now = B.utc.make(2026, 9, 17, 20, 0)
        s.update(world.reading)
        #expect(s.amount == 7 && s.day == .today && s.date == "2026-10-17" && s.canSave)
    }
}
