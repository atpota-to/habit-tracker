// How far back (docs/ios/port/26-health-history.md §2.1, §3): the range and its
// window, the step's cards, what is read and copied next, and what becomes of a
// consent. The workouts are `HealthPastWorkoutTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthPastTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    @Test func aRangeIsItsFirstDay() {
        #expect(HealthHistory.standard(today: "2026-12-26", cal: Self.cal) == .from("2025-12-27"))
        #expect(HealthHistory.standard(today: "2024-12-31", cal: Self.cal) == .from("2024-01-02"), "a leap year")
        #expect(HealthHistory.all.firstDay == "1970-01-01")
        #expect(HealthHistory.from("2024-02-29").firstDay == "2024-02-29")
    }

    @Test func aRangeIsKeptAsOneWord() throws {
        for (history, text) in [(HealthHistory.all, "all"), (.from("2025-12-27"), "2025-12-27")] {
            #expect(String(decoding: try JSONEncoder().encode([history]), as: UTF8.self) == "[\"\(text)\"]")
            #expect(try JSONDecoder().decode([HealthHistory].self, from: Data("[\"\(text)\"]".utf8)) == [history])
            #expect(HealthHistory(text: text) == history)
        }
        for bad in ["", "All", "2025-12", "12 months", "2025-13-01", "2025-02-30"] { #expect(HealthHistory(text: bad) == nil, "\(bad)") }
        #expect(throws: (any Error).self) { try JSONDecoder().decode([HealthHistory].self, from: Data("[\"a year\"]".utf8)) }
    }

    @Test func onlyANewWorkoutCanBeTicked() {
        let standings: [HealthPastWorkout.Standing] = [.offered, .deletedHere, .here, .elsewhere("Cycling")]
        let can = standings.map { HealthPastWorkout(rkey: "a", date: "2019-02-03", label: "", figure: "", standing: $0).canTick }
        #expect(can == [true, false, false, false])
    }

    /// The labels of the section's two actions, by what the tracker reads (§1.4).
    @Test func theActionsNameWhatTheyChange() {
        func labels(_ preset: String) -> [String] {
            [HealthSectionAction.history, .stopPast].map { HealthWords.actionLabel($0, .iPhone, HealthPresets.known(preset)) }
        }
        #expect(labels("steps") == ["Change how far back", "Stop copying earlier days"])
        #expect(labels("mindfulSessions") == ["Change how far back", "Stop copying earlier sessions"])
        #expect(labels("workout-run") == ["Choose earlier runs", "Stop copying earlier runs"])
    }
}

/// The step, asked on 26 December 2026.
enum HealthPastCase {
    static let cal = HealthPastTests.cal
    static let today = "2026-12-26"
    typealias Step = HealthPastStep
    typealias Was = HealthPastStep.Was

    static func step(start: String = today, first: String? = "2019-02-03", limited: Bool = false, sport: String? = nil, was: Was? = nil) -> Step {
        Step(start: start, first: first, limitedFrom: limited ? first : nil, sport: sport, was: was, today: today, cal: cal)
    }
    static func days(_ firstDay: String, copied: [String] = [], shown: [String] = []) -> Was {
        Was(firstDay: firstDay, copiedDays: copied, shownDays: shown)
    }
    static func workout(_ rkey: String, _ date: String, _ standing: HealthPastWorkout.Standing = .offered) -> HealthPastWorkout {
        HealthPastWorkout(rkey: rkey, date: date, label: date, figure: "", standing: standing)
    }
    static func consent(from: String = today, past: String? = nil, picked: Set<String>? = nil, done: String? = nil, copiedAt: String? = nil,
                        sport: String? = nil) -> CopyConsent {
        CopyConsent(metric: sport == nil ? "steps" : "workout", sport: sport, confirmedAt: "2026-03-01T10:00:00.000Z", wordsVersion: 1, from: from,
                    copyPast: past != nil, pastFrom: past, repo: .publicRepo, origin: .settings, pastCopiedAt: copiedAt, picked: picked, pastDone: done)
    }
}

extension HealthPastStep {
    /// "start, year 2025-12-27, day 2019-05-04".
    fileprivate var row: String {
        cards(today: HealthPastCase.today, cal: HealthPastCase.cal).map { $0.range == .start ? "start" : "\($0.range.rawValue) \($0.firstDay)" }
            .joined(separator: ", ")
    }
    func at(_ range: HealthPastRange, _ day: String? = nil) -> HealthPastStep {
        var step = self
        step.range = range
        if let day { step.day = day }
        return step
    }
    fileprivate var picks: HealthPastChoice? { choice(today: HealthPastCase.today, cal: HealthPastCase.cal) }
    fileprivate var goes: Int { leaving(today: HealthPastCase.today, cal: HealthPastCase.cal) }
    fileprivate var stays: Int { staying(today: HealthPastCase.today, cal: HealthPastCase.cal) }
    fileprivate var counts: [Int] { [goes, stays] }
    fileprivate func box(_ consent: CopyConsent) -> String? {
        uncovered(by: consent, today: HealthPastCase.today, cal: HealthPastCase.cal).map { ([$0.from] + $0.picked.sorted()).joined(separator: " ") }
    }
}

@Suite struct HealthPastStepTests {
    typealias K = HealthPastCase

    /// Table C.
    @Test func theCards() {
        let rows: [(String, HealthPastStep, String, HealthPastRange)] = [
            ("C1", K.step(), "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .year),
            ("C2", K.step(first: "2026-10-01"), "start, year 2026-10-01, day 2026-10-01", .year),
            ("C3", K.step(first: "2026-12-25"), "start, year 2026-12-25", .year),
            ("C4", K.step(first: nil), "start", .start),
            ("C5", K.step(was: K.days("2025-12-26")), "now 2025-12-26, start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .now),
            ("C6", K.step(was: K.days("1970-01-01")), "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .all),
            ("C7", K.step(first: "2026-09-21", limited: true, was: K.days("1970-01-01")), "start, year 2026-09-21, day 2026-09-21", .year),
            ("C8", K.step(start: "2026-12-05", sport: "run"), "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .start),
            ("C9", K.step(start: "2025-06-01", sport: "run", was: .init(firstDay: "2019-05-01", picked: ["a"])),
             "start, all 2019-02-03, day 2025-05-31", .all),
            ("C10", K.step(start: "2026-12-05", sport: "run", was: .init(firstDay: "2026-12-05")),
             "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .start),
            // What is so now is one of the cards.
            ("from today", K.step(was: K.days(K.today)), "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .start),
            ("the year", K.step(was: K.days("2025-12-27")), "start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .year),
            ("a day", K.step(was: K.days("2024-05-06")), "now 2024-05-06, start, year 2025-12-27, all 2019-02-03, day 2025-12-27", .now),
            ("nothing earlier is shared any more", K.step(first: nil, was: K.days("2025-12-26")), "start", .start),
            // The two edges of the year.
            ("a day before it", K.step(first: "2025-12-26"), "start, year 2025-12-27, all 2025-12-26, day 2025-12-27", .year),
            ("the year itself", K.step(first: "2025-12-27"), "start, year 2025-12-27, day 2025-12-27", .year),
            // Brought in before what is shared now.
            ("a run from before", K.step(first: "2026-09-21", limited: true, sport: "run", was: .init(firstDay: "2019-05-01", picked: ["a"])),
             "start, year 2026-09-21, day 2026-09-21", .year),
        ]
        for (name, step, cards, selected) in rows {
            #expect(step.row == cards, "\(name)")
            #expect(step.range == selected, "\(name)")
            #expect(step.isReading == (step.sport != nil && selected != .start), "\(name)")
        }
        func isDefault(_ step: HealthPastStep) -> [HealthPastRange] { step.cards(today: K.today, cal: K.cal).filter(\.isDefault).map(\.range) }
        #expect(isDefault(K.step()) == [.year] && isDefault(K.step(sport: "run")) == [.start])
        #expect(isDefault(K.step(was: K.days(K.today))).isEmpty)
        // Every first day there is.
        #expect(K.step().at(.start).firstDay(today: K.today, cal: K.cal) == K.today)
        #expect(K.step().at(.day, "2021-05-06").firstDay(today: K.today, cal: K.cal) == "2021-05-06")
    }

    @Test func theDatesThereAreToPick() {
        let step = K.step(start: "2026-12-05")
        #expect(step.clamped("2026-12-05", cal: K.cal) == "2026-12-04" && step.clamped("2030-01-01", cal: K.cal) == "2026-12-04")
        #expect(step.clamped("1999-01-01", cal: K.cal) == "2019-02-03" && step.clamped("2020-02-29", cal: K.cal) == "2020-02-29")
    }

    @Test func whatIsChosenOfDays() {
        let new = K.step()
        #expect(new.picks == .days(.from("2025-12-27")), "the default says itself too")
        #expect(new.at(.start).picks == .days(.from(K.today)) && new.at(.all).picks == .days(.all))
        #expect(new.at(.day, "2021-05-06").picks == .days(.from("2021-05-06")))
        #expect(K.step(first: "2026-10-01").picks == .days(.from("2025-12-27")), "twelve months, though less is shared")
        #expect(new.goes == 0 && new.stays == 0 && new.at(.start).goes == 0)

        // Linked yesterday.
        let later = K.step(was: K.days("2025-12-26"))
        #expect(later.picks == nil && later.at(.all).picks == .days(.all) && later.at(.year).picks == .days(.from("2025-12-27")))
        #expect(later.at(.day, "2025-12-26").picks == nil, "the same day by another card")
        // C7: everything was asked for, and it is the same day now.
        let limited = K.step(first: "2026-09-21", limited: true, was: K.days("1970-01-01"))
        #expect(limited.picks == nil && limited.at(.start).picks == .days(.from(K.today)))
        #expect(K.step(was: K.days("1970-01-01")).at(.day, "2019-02-03").picks == nil)
        #expect(K.step(first: nil, was: K.days("1970-01-01")).picks == nil)
    }

    @Test func whatGoesAndWhatStays() {
        let copied = ["2025-12-26", "2026-01-01", "2026-12-25"], shown = ["2025-12-26", "2026-03-04"]
        let step = K.step(was: K.days("2025-12-26", copied: copied, shown: shown))
        #expect(step.counts == [0, 0])
        #expect(step.at(.year).counts == [1, 1])
        #expect(step.at(.start).counts == [2, 3])
        #expect(step.at(.day, "2026-02-01").counts == [1, 2])
        #expect(step.at(.all).counts == [0, 0])
        // Copies from before a range that was made less already.
        #expect(K.step(was: K.days("2026-06-01", copied: copied)).at(.year).stays == 0)
    }

    @Test func whatTheBoxIsAbout() {
        let new = K.step(), none = K.consent()
        #expect(new.box(none) == "2025-12-27" && new.at(.all).box(none) == "2019-02-03" && new.at(.start).box(none) == nil)
        #expect(new.at(.day, "2021-05-06").box(none) == "2021-05-06")
        #expect(new.box(K.consent(past: "2025-12-27")) == nil && new.at(.all).box(K.consent(past: "2025-12-27")) == "2019-02-03")
        #expect(new.box(K.consent(past: "2025-12-28")) == "2025-12-27")
        #expect(new.box(K.consent(from: "2025-12-01")) == nil, "copied as they come")
        // A range as it is can be copied too, once its copying was agreed without it.
        #expect(K.step(was: K.days("2025-12-26")).box(none) == "2025-12-26")
        #expect(K.step(first: nil, was: K.days("2025-12-26")).box(none) == nil)
        // Its past was stopped: `pastFrom` says nothing.
        var stopped = K.consent(past: "2019-02-03")
        stopped.copyPast = false
        #expect(new.box(stopped) == "2025-12-27")
    }

    // MARK: Workouts

    private static let five = [K.workout("e", "2026-11-02"), K.workout("d", "2026-03-04"), K.workout("c", "2024-05-06"), K.workout("b", "2020-01-02"),
                               K.workout("a", "2019-02-03")]

    private func runs(_ range: HealthPastRange, _ found: [HealthPastWorkout]? = five, was: HealthPastStep.Was? = nil) -> HealthPastStep {
        var step = K.step(sport: "run", was: was).at(range)
        step.found = found
        return step
    }

    private func listed(_ step: HealthPastStep) -> String {
        step.listed(today: K.today, cal: K.cal).map { step.isTicked($0) ? $0.rkey.uppercased() : $0.rkey }.joined()
    }
    private func added(_ step: HealthPastStep) -> String { step.added(today: K.today, cal: K.cal).map(\.rkey).joined() }

    /// Table T. An upper-case letter is a ticked run.
    @Test func theTicks() {
        #expect(listed(runs(.all)) == "EDCBA" && listed(runs(.year)) == "ED" && listed(runs(.start)) == "", "T1")
        #expect(added(runs(.all)) == "edcba" && runs(.start).picks == .workouts([]) && runs(.year).picks == .workouts(["e", "d"]))
        #expect(listed(runs(.all, nil)) == "")

        var one = runs(.all)
        one.ticks["d"] = false
        #expect(listed(one) == "EdCBA" && listed(one.at(.year)) == "Ed" && listed(one.at(.year).at(.all)) == "EdCBA", "T2")
        #expect(one.picks == .workouts(["e", "c", "b", "a"]))

        let three = HealthPastStep.Was(firstDay: "2020-01-02", picked: ["b", "c", "d"], stored: [])
        #expect(listed(runs(.all, was: three)) == "eDCBa" && runs(.all, was: three).picks == nil, "T3, T4")
        #expect(added(runs(.all, was: three)) == "")

        let shut = [K.workout("w", "2026-11-02", .here), K.workout("x", "2026-10-02", .elsewhere("Cycling")), K.workout("y", "2026-09-02", .deletedHere)]
        var closed = runs(.year, shut)
        #expect(listed(closed) == "wxy" && closed.picks == .workouts([]), "T5")
        closed.ticks = ["w": true, "x": true, "y": true]
        #expect(listed(closed) == "wxy" && closed.picks == .workouts([]))
        #expect(listed(runs(.year, shut, was: .init(firstDay: "2026-11-02", picked: ["w"], stored: ["w"]))) == "wxy")

        var all = runs(.year, was: three)
        all.ticks = ["e": true, "d": true]
        #expect(listed(all.at(.all)) == "EDCBa" && added(all) == "e" && all.picks == .workouts(["b", "c", "d", "e"]), "T6")

        #expect(runs(.year, was: three).picks == nil && runs(.year, was: three).goes == 0, "T7")
    }

    @Test func theRunsThatWereCopied() {
        // T8: one of the three copied.
        let was = HealthPastStep.Was(firstDay: "2020-01-02", picked: ["b", "c", "d"], stored: ["c"])
        let found = Self.five.map { $0.rkey == "c" ? K.workout("c", $0.date, .here) : $0 }
        let start = runs(.start, found, was: was)
        #expect(start.picks == .workouts(["c"]) && start.goes == 2 && start.stays == 1)
        #expect(runs(.start, nil, was: was).picks == .workouts(["c"]), "without the list")
        // T9.
        var all = runs(.all, found, was: was)
        #expect(all.picks == nil && all.goes == 0 && all.stays == 0)
        all.ticks["b"] = false
        #expect(all.picks == .workouts(["c", "d"]) && all.goes == 1 && all.stays == 0)
        // One copied and then deleted in the app isn't here to leave.
        let gone = found.map { $0.rkey == "b" ? K.workout("b", $0.date, .deletedHere) : $0 }
        #expect(runs(.start, gone, was: was).goes == 1)
    }

    @Test func whatTheBoxIsAboutOfWorkouts() {
        func consent(_ picked: Set<String>? = nil, past: String? = nil) -> CopyConsent { K.consent(past: past, picked: picked, sport: "run") }
        #expect(runs(.all).box(consent()) == "2019-02-03 a b c d e" && runs(.year).box(consent()) == "2026-03-04 d e")
        #expect(runs(.start).box(consent()) == nil && runs(.all, nil).box(consent()) == nil)
        #expect(runs(.all).box(consent(["a", "b"])) == "2024-05-06 c d e")
        #expect(runs(.all).box(consent(["a"], past: "2024-01-01")) == "2020-01-02 b", "the days it covers count")
        #expect(runs(.all).box(consent(["a", "b", "c", "d", "e"])) == nil)
        // Brought in before and only shown: offered without a new tick, one that isn't listed too.
        let was = HealthPastStep.Was(firstDay: "2020-01-02", picked: ["b", "d"], stored: ["d"])
        let found = Self.five.map { $0.rkey == "d" ? K.workout("d", $0.date, .here) : $0 }
        #expect(runs(.year, found, was: was).box(consent()) == "2020-01-02 b" && runs(.year, found, was: was).picks == nil)
        #expect(runs(.start, found, was: was).box(consent()) == nil)
    }
}

@Suite struct HealthPastRuleTests {
    typealias K = HealthPastCase

    private func entry(_ history: HealthHistory? = nil, asked: String? = nil) -> HealthDeviceEntry {
        HealthDeviceEntry(syncHere: true, metric: "steps", receipt: asked.map { HealthReceipt(wordsVersion: 1, requestedAt: $0) }, history: history)
    }

    /// Table R.
    @Test func theWindow() {
        func first(_ entry: HealthDeviceEntry, linkedAt: String? = nil, _ consent: CopyConsent? = nil, limit: String? = nil) -> String {
            HealthPast.windowFirst(HealthPast.history(of: entry, linkedAt: linkedAt, today: K.today, cal: K.cal), consent: consent, limitedFrom: limit)
        }
        let asked = "2026-03-01T09:00:00.000Z", from = entry(.from(K.today), asked: asked)
        #expect(first(entry(asked: asked)) == "2025-03-02", "R1")
        #expect(first(entry(asked: asked), linkedAt: "2026-12-20T09:00:00.000Z") == "2025-03-02")
        #expect(first(entry(), linkedAt: "2026-12-20T09:00:00.000Z") == "2025-12-21", "R2")
        #expect(first(entry()) == "2025-12-27" && first(entry(asked: "soon"), linkedAt: "later") == "2025-12-27")
        #expect(first(entry(asked: "2026-06-30T23:30:00.000Z")) == "2025-07-02", "the local day it was asked on")
        #expect(first(from) == K.today, "R3")
        #expect(first(entry(.all)) == "1970-01-01", "R4")
        #expect(first(entry(.all), limit: "2026-09-21") == "2026-09-21", "R5")
        #expect(first(from, K.consent(past: "2026-12-01")) == "2026-12-01", "R6")
        #expect(first(from, K.consent(past: "2026-12-01"), limit: "2026-12-10") == "2026-12-10")
        #expect(first(from, K.consent(past: "2026-12-01", copiedAt: asked)) == K.today, "R7")
        #expect(first(entry(.all), K.consent(past: "2026-12-01")) == "1970-01-01")
    }

    /// Table S.
    @Test func theSlices() {
        func slice(_ first: String, _ readFrom: String?) -> [String]? {
            HealthPast.slice(first: first, readFrom: readFrom, today: K.today, cal: K.cal).map { [$0[0], $0[$0.count - 1], "\($0.count)"] }
        }
        #expect(slice("2025-12-27", nil) == ["2025-12-27", K.today, "365"], "S1")
        #expect(slice("1970-01-01", "2025-12-27") == ["2024-12-27", "2025-12-26", "365"], "S2")
        #expect(slice("2025-12-01", "2025-12-27") == ["2025-12-01", "2025-12-26", "26"], "S3")
        #expect(slice("2026-09-21", "2025-12-27") == nil, "S4")
        #expect(slice(K.today, nil) == [K.today, K.today, "1"], "S5")
        #expect(slice("2025-12-27", "2026-09-21") == ["2025-12-27", "2026-09-20", "268"], "S6")
        #expect(slice("2026-12-27", nil) == nil && slice("2025-12-27", "2025-12-27") == nil)
        #expect(slice("2025-12-27", "2027-03-01") == ["2025-12-27", K.today, "365"], "a clock put back")
        let days = HealthPast.slice(first: "2024-02-28", readFrom: "2024-03-02", today: K.today, cal: K.cal)
        #expect(days == ["2024-02-28", "2024-02-29", "2024-03-01"])
    }

    @Test func howFarItHasRead() {
        func reached(_ days: Set<String>, _ readFrom: String?) -> String? { HealthPast.reached(days, readFrom: readFrom, today: K.today, cal: K.cal) }
        #expect(reached(["2026-12-24", "2026-12-25", K.today], nil) == "2026-12-24")
        #expect(reached(["2026-12-23", "2026-12-25", K.today], nil) == "2026-12-25", "a day was left out")
        #expect(reached(["2026-12-24", "2026-12-25"], nil) == nil, "today wasn’t read")
        #expect(reached(["2025-12-25", "2025-12-26"], "2025-12-27") == "2025-12-25")
        #expect(reached([K.today], "2025-12-27") == nil && reached([], nil) == nil)
        // A slice at a time, down to the first day and no further.
        var at: String?, slices = 0
        while let days = HealthPast.slice(first: "2016-06-01", readFrom: at, today: K.today, cal: K.cal) {
            at = reached(Set(days), at)
            slices += 1
        }
        #expect(at == "2016-06-01" && slices == 11)
    }

    @Test func whatAChangeNames() {
        func named(_ days: Set<String>, _ readFrom: String?) -> [String] {
            let out = HealthPast.named(days, readFrom: readFrom, today: K.today, cal: K.cal)
            return out.now.sorted() + [out.readFrom ?? "nil"]
        }
        #expect(named(["2021-05-05", "2026-12-20"], "1970-01-01") == ["2026-12-20", "2021-05-06"], "S7")
        let next = HealthPast.slice(first: "1970-01-01", readFrom: "2021-05-06", today: K.today, cal: K.cal)
        #expect(next?.first == "2020-05-06" && next?.last == "2021-05-05")
        #expect(named(["2021-05-05", "2019-01-01"], "2020-01-01") == ["2021-05-06"])
        #expect(named(["2019-01-01"], "2020-01-01") == ["2020-01-01"], "not come to yet")
        #expect(named(["2025-12-27"], "1970-01-01") == ["2025-12-27", "1970-01-01"] && named(["2025-12-26"], "1970-01-01") == ["2025-12-27"])
        #expect(named(["2021-05-05"], nil) == ["nil"] && named([], "2020-01-01") == ["2020-01-01"])
    }

    /// Table N, and what a cut leaves.
    @Test func whatBecomesOfAConsent() {
        let at = "2026-03-02T10:00:00.000Z", now = "2026-12-26T12:00:00.000Z"
        func renewed(_ consent: CopyConsent, _ from: String, _ picked: Set<String> = []) -> CopyConsent {
            HealthPast.renewed(consent, from: from, picked: picked, confirmedAt: now)
        }
        func with(_ consent: CopyConsent, _ change: (inout CopyConsent) -> Void) -> CopyConsent {
            var out = consent
            change(&out)
            return out
        }
        let today = K.consent(past: "2025-12-27", copiedAt: at)
        #expect(renewed(today, "2019-02-03") == with(today) {
            $0.confirmedAt = now
            $0.pastFrom = "2019-02-03"
            $0.pastDone = "2025-12-27"
            $0.pastCopiedAt = nil
        }, "N1")
        #expect(renewed(K.consent(from: "2026-11-01"), "2025-12-27") == with(K.consent(from: "2026-11-01")) {
            $0.confirmedAt = now
            $0.copyPast = true
            $0.pastFrom = "2025-12-27"
        }, "from which day new ones are copied isn’t asked again")
        #expect(renewed(K.consent(past: "2025-12-27"), "2019-02-03").pastDone == nil, "none of them made yet")

        let n2 = K.consent(past: "2019-02-03", done: "2023-05-01")
        #expect(HealthPast.cut(n2, to: .days(.from("2025-12-27"))) == K.consent(past: "2025-12-27", done: "2023-05-01"), "N2")
        let cut = HealthPast.cut(n2, to: .days(.from("2020-01-01")))
        #expect(HealthPast.unsent(cut, ["2023-05-01", "2023-06-19", "2023-05-30"], cal: K.cal).pastDone == "2023-06-20", "N3")
        #expect(HealthPast.unsent(cut, [], cal: K.cal) == cut && HealthPast.unsent(cut, ["2022-01-01"], cal: K.cal) == cut)
        #expect(HealthPast.unsent(today, ["2026-01-01"], cal: K.cal) == today)

        let picked = K.consent(picked: ["a", "b"], sport: "run")
        #expect(HealthPast.stopped(picked, stored: ["a", "z"]) == K.consent(picked: ["a"], sport: "run"), "N4")
        #expect(HealthPast.stopped(picked, stored: []) == K.consent(sport: "run"), "none is nil, not an empty set")
        #expect(HealthPast.stopped(n2, stored: []) == K.consent(done: "2023-05-01"))
        #expect(HealthPast.stopped(today, stored: []) == K.consent(done: "2025-12-27", copiedAt: at))

        // G6, G7, and a range that is wider: word for word.
        let wide = K.consent(past: "2019-02-03")
        #expect(HealthPast.cut(wide, to: .days(.from("2024-01-01"))) == K.consent(past: "2024-01-01"))
        #expect(HealthPast.cut(wide, to: .days(.from(K.today))) == K.consent())
        for same in [today, wide, K.consent()] { #expect(HealthPast.cut(same, to: .days(.all)) == same) }
        #expect(HealthPast.cut(today, to: .days(.from("2025-12-27"))) == today)
        #expect(HealthPast.cut(today, to: .days(.from("2026-06-01"))) == K.consent(past: "2026-06-01", done: "2025-12-27", copiedAt: at))

        // Workouts, by key. The days of their window are no business of the step's.
        let run = K.consent(past: "2026-12-05", picked: ["a", "b"], copiedAt: at, sport: "run")
        #expect(HealthPast.cut(run, to: .workouts(["b", "c"])) == with(run) { $0.picked = ["b"] })
        #expect(HealthPast.cut(run, to: .workouts([])) == with(run) { $0.picked = nil })
        #expect(HealthPast.cut(run, to: .workouts(["a", "b", "c"])) == run && HealthPast.cut(K.consent(sport: "run"), to: .workouts(["c"])).picked == nil)
        #expect(renewed(run, "2019-02-03", ["c"]) == with(run) {
            $0.confirmedAt = now
            $0.picked = ["a", "b", "c"]
            $0.pastCopiedAt = nil
        })
    }

    @Test func whatIsCopiedNext() {
        func row(_ rkey: String, _ date: String, _ at: String = "12:00:00") -> EntryRef {
            EntryRef(uri: "at://did:plc:abc/to.atpota.tracker.entry/\(rkey)", rkey: rkey, cid: nil, collection: "to.atpota.tracker.entry", space: nil,
                     value: ["date": .string(date), "createdAt": .string("\(date)T\(at).000Z")])
        }
        // Three naps on 3 May.
        let shown = [row("a", "2026-05-01"), row("b", "2026-05-02"), row("c", "2026-05-03", "08:00:00"), row("d", "2026-05-03", "12:00:00"),
                     row("e", "2026-05-03", "16:00:00"), row("f", "2026-05-04"), row("g", "2026-05-05")]
        func next(_ limit: Int, held: Set<String> = [], before: String = "2026-05-05", _ agrees: (String, String) -> Bool = { _, _ in true }) -> String {
            HealthPast.toCopy(shown.shuffled(), held: held, before: before, limit: limit, agrees: agrees).map(\.rkey).joined()
        }
        #expect(next(50) == "fedcba" && next(1) == "f" && next(5) == "fedcb")
        #expect(next(2) == "fedc" && next(3) == "fedc", "the day is never left half done")
        #expect(next(2, held: ["d"]) == "fec" && next(1, held: ["f", "e", "d", "c"]) == "b")
        #expect(next(50, before: "2026-05-03") == "ba" && next(50, before: "2026-05-01") == "" && next(0) == "")
        #expect(next(50) { day, _ in day >= "2026-05-02" } == "fedcb" && next(50) { _, rkey in "bd".contains(rkey) } == "db")
        #expect(HealthPast.toCopy([], held: [], before: K.today, limit: 50) { _, _ in true }.isEmpty)
    }
}
