// The log sheet (docs/ios/port/05-utils-trackers.md §2.6, §5.5 to §5.5.3;
// check-trackers.mjs, check-checkin-flow.mjs, check-goal-pace.mjs): the day,
// the amount picker's plan, the write a save makes, the words, and who sees
// it. Sunday 18 October 2026, 20:20, unless a test says so.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageLogTests {
    typealias B = PageBench
    typealias G = GoalPaceTests
    typealias Log = TrackerPageLog
    private let bench = PageBench.metric
    private static let ride = TrackerPageWordsTests.ride

    // MARK: What it asks for

    @Test func whatASheetAsksFor() throws {
        let a = try PageAccount.load("default")
        func kind(_ name: String) throws -> LogKind? { try Log.logKind(of: a.t(name)) }
        #expect(try kind("Mood") == .rating && kind("Garden log") == .note && kind("Strength") == .form && kind("Reading") == .session)
        #expect(try kind("Run") == .amount && kind("Water") == .count && kind("Stretch") == .yesno && kind("Kitchen reno") == .steps)
        #expect(Log.logKind(of: B.workout()) == .form && Log.logKind(of: B.record("game", "g", [:])) == .match)
        func list(_ input: String) -> LogKind? { Log.logKind(of: B.record("list", "l", ["inputMethod": .string(input)])) }
        #expect(list("choice") == .choice && list("composer") == .composer && list("") == .note)
        #expect(try Log.logKind(of: B.library("books", "Books")) == .amount)
        #expect(Log.logKind(of: B.record("folder", "f", [:])) == nil)
    }

    @Test func whyATrackerTakesNothing() throws {
        let a = try PageAccount.load("default")
        #expect(try Log.refusal(for: a.t("Run"), device: nil) == "")
        #expect(try Log.refusal(for: a.t("Kitchen reno"), device: nil) == "Kitchen reno is a project. Tick its steps on its page.")
        #expect(Log.refusal(for: nil, device: nil) == "This tracker is gone.")
        func connected(_ source: String) throws -> String {
            var weight = try a.t("Weight")
            weight.value["connection"] = ["collection": .string(source)]
            return Log.refusal(for: weight, device: nil)
        }
        #expect(try connected("app.bsky.feed.post") == "Weight logs itself from your Bluesky posts, so there’s nothing to log by hand.")
        #expect(try connected("com.example.scale.reading") == "Weight logs itself from another app, so there’s nothing to log by hand.",
                "never an NSID")
        let steps = TrackerPageWordsTests.healthTracker
        #expect(Log.refusal(for: steps.tracker, device: steps.device)
            == "Steps logs itself from Apple Health, so there’s nothing to log by hand.")
        #expect(Log.refusal(for: steps.tracker, device: nil) == "", "another device logs it by hand")
        // A connection only a number tracker can have refuses nothing elsewhere.
        #expect(Log.refusal(for: B.record("list", "l", ["name": "L", "connection": ["collection": "a.b.c"]]), device: nil) == "")
    }

    @Test func aLibraryTakesNothing() throws {
        let books = "Books is kept in Bookhive. Add a book on its page."
        func why(_ t: TrackerRef) -> String { Log.refusal(for: t, device: nil) }
        #expect(try why(B.library("books", "Books")) == books)
        #expect(try why(B.library("films", "Films")) == "Films is kept in Popfeed. Log a film on its page.")
        #expect(try why(B.library("books", "")) == "This tracker is kept in Bookhive. Add a book on its page.")
        #expect(try why(B.library("books", "Books", ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 24]])) == books)
        #expect(try why(B.library("books", "Books", ["archivedAt": "2026-12-01T00:00:00Z"]))
            == "Books is archived. Unarchive it to log again.")
        #expect(try Log.loggableTrackers([B.library("books", "Books"), B.library("films", "Films")]) { _ in nil }.isEmpty)
    }

    @Test func whatThePickerOffers() throws {
        let a = try PageAccount.load("default")
        #expect(Log.loggableTrackers(a.trackers) { _ in nil }.count == 9, "the project left out")
        let steps = TrackerPageWordsTests.healthTracker
        let offered = try Log.loggableTrackers([a.t("Run"), steps.tracker]) { $0 == steps.tracker.uri ? steps.device : nil }
        #expect(try offered == [a.t("Run")])
    }

    // MARK: The day

    @Test func theDay() {
        func day(_ choice: DayChoice, _ picked: String? = nil) -> String? {
            Log.logDate(for: choice, picked: picked, now: bench.now, cal: B.utc)
        }
        #expect(day(.today) == "2026-10-18" && day(.yesterday) == "2026-10-17" && day(.pick, "2026-10-14") == "2026-10-14")
        #expect(day(.pick, "2026-10-19") == nil && day(.pick) == nil && day(.pick, "") == nil && day(.pick, "18/10") == nil)
        #expect(day(.pick, "2026-10-18") == "2026-10-18")
        func choice(_ date: String?) -> DayChoice { Log.dayChoice(for: date, now: bench.now, cal: B.utc) }
        #expect(choice("2026-10-17") == .yesterday && choice("2026-10-18") == .today && choice("2026-10-14") == .pick)
        #expect(choice(nil) == .today && choice("") == .today)
        #expect(Log.longDay("2026-10-17", cal: B.utc, locale: Locale(identifier: "en_GB")) == "Saturday 17 October")
        #expect(Log.longDay("2026-10-17", cal: B.utc, locale: B.en) == "Saturday, October 17")
        #expect(Log.longDay(nil, cal: B.utc, locale: B.en) == "" && Log.longDay("soon", cal: B.utc, locale: B.en) == "")
    }

    // MARK: A free-text amount

    @Test func anAmountThatAdds() throws {
        let a = try PageAccount.load("default")
        let run = try a.t("Run"), runs = try a.e("Run")
        let p = bench.plan(run, runs)
        #expect(p.mode == .add && p.initial == 5.9 && p.unit == "km" && p.target == 20 && p.left == 5.9 && p.hint.isEmpty)
        #expect(B.said(p.picks) == "5 km, 5.9 km (reaches 20), 10 km")
        #expect(bench.label(.amount, LogLabelArgs(value: 5.9, unit: "km", scale: 1, plan: p)) == "Log 5.9 km")
        #expect(bench.write(run, p, 5.9) == Log.Write(call: .logNumber, value: 59, optsDate: "2026-10-18", op: .add))
        let past = bench.plan(run, runs, "2026-10-17")
        #expect(past.hint == "Yesterday has 6.1 km already. This adds to it." && past.picks.allSatisfy { $0.sub == nil })
        #expect(past.target == nil && past.left == nil)
        let edit = bench.plan(run, runs, "2026-10-17", edit: true)
        #expect(edit.mode == .set && edit.initial == 6.1 && edit.hint.isEmpty)
        // Free text plans the same on imperial, with none of a measure's keys.
        #expect(PageBench.imperial.plan(run, runs) == p)
        #expect(p.decimals == nil && p.initialStored == nil && p.existingStored == nil && p.picks.allSatisfy { $0.stored == nil })
    }

    @Test func anAmountThatSetsTheDay() throws {
        let a = try PageAccount.load("default")
        let weight = try a.t("Weight"), weights = try a.e("Weight")
        let p = bench.plan(weight, weights)
        #expect(p.mode == .set && p.initial == 71.4 && p.hint == "Today has 71.4 kg already. Saving changes it.")
        #expect(bench.label(.amount, LogLabelArgs(value: 71.2, unit: "kg", scale: 1, plan: p)) == "Set to 71.2 kg")
        #expect(bench.write(weight, p, 71.2) == Log.Write(call: .editDay, value: 712, date: "2026-10-18"))
        let count = try bench.plan(a.t("Water"), a.e("Water"))
        #expect(count.initial == 6 && count.step == 1, "a count starts one past today")
        #expect(try bench.plan(a.t("Water"), a.e("Water"), nil) == count, "no date is today")
    }

    @Test func aNote() throws {
        let run = try PageAccount.load("default").t("Run")
        let set = AmountPlan(mode: .set, existing: 8)
        #expect(bench.write(run, set, 8, "2026-10-15", seededNote: true)?.note == .some(.some("")), "an emptied note clears")
        #expect(bench.write(run, set, 8, "2026-10-15") == Log.Write(call: .editDay, value: 80, date: "2026-10-15"),
                "an unseen one is kept")
        #expect(bench.write(run, set, 8, "2026-10-15", note: " Wet \n")?.note == .some(.some("Wet")))
        // An added amount carries the day's over, unless a new one is typed.
        let add = AmountPlan(mode: .add, existingNote: "Early")
        #expect(bench.write(run, add, 2)?.note == .some(.some("Early")))
        #expect(bench.write(run, add, 2, note: "Late")?.note == .some(.some("Late")))
        #expect(bench.write(run, AmountPlan(mode: .set), 2)
            == Log.Write(call: .logNumber, value: 20, optsDate: "2026-10-18", op: .set))
        #expect(bench.write(run, set, .nan) == nil, "no record can hold it")
    }

    @Test func aQuickPicksWrite() {
        #expect(Log.presetWrite(B.mRun(), Preset(raw: ["value": 50, "op": "set", "note": "Loop"]), viewer: bench.viewer) == (50, .add, "Loop"))
        let open = B.record("number", "n", ["inputMethod": "value"])
        #expect(Log.presetWrite(open, Preset(raw: ["value": 5, "op": "add"]), viewer: bench.viewer) == (5, .add, nil))
        #expect(Log.presetWrite(open, Preset(raw: ["value": 5]), viewer: bench.viewer) == (5, .set, nil))
    }

    // MARK: A measured amount

    /// The fixture's Run in metres, its picks unlabelled, and one with none.
    private func measured() throws -> (run: TrackerRef, runs: [EntryRef], open: TrackerRef, days: [EntryRef], plain: PageAccount) {
        let a = try PageAccount.load("default")
        var run = try a.t("Run")
        run.uri = "at://\(B.me)/to.atpota.tracker.number/run"
        for (key, value) in ["dimension": "distance", "unit": "m", "scale": 3] as JSONObject { run.value[key] = value }
        run.value["presets"] = .array((run.value["presets"]?.arrayValue ?? []).map { p in
            var p = p.objectValue ?? [:]
            p["value"] = .int((p["value"]?.intValue ?? 0) * 100_000)
            p["label"] = nil
            return .object(p)
        })
        var open = run
        for key in ["presets", "goal"] { open.value[key] = nil }
        var goal = run.value["goal"]?.objectValue ?? [:]
        goal["targetValue"] = .int((goal["targetValue"]?.intValue ?? 0) * 100_000)
        run.value["goal"] = .object(goal)
        return try (run, B.scaled(a.e("Run"), by: 100_000), open, [B.day("2026-10-16", 5_230_000)], a)
    }

    @Test func aMeasuredPlanInKilometres() throws {
        let (run, runs, open, days, _) = try measured()
        let p = bench.plan(run, runs)
        #expect(p.mode == .add && p.initial == 5.9 && p.step == 0.1 && p.decimals == 2 && p.scale == 2 && p.unit == "km")
        #expect(p.target == 20 && p.left == 5.9 && p.initialStored == 5_900_000)
        #expect(B.said(p.picks) == "5 km, 5.9 km (reaches 20), 10 km")
        #expect(bench.label(.amount, LogLabelArgs(value: p.initial, unit: p.unit, scale: p.scale, plan: p, tracker: run)) == "Log 5.90 km")
        #expect(bench.label(.amount, LogLabelArgs(value: 5.9, unit: "km", scale: 1, plan: p)) == "Log 5.9 km")
        let past = bench.plan(run, runs, "2026-10-17")
        #expect(past.hint == "Yesterday has 6.10 km already. This adds to it." && past.picks.allSatisfy { $0.sub == nil })
        let o = bench.plan(open, days)
        #expect(o.mode == .set && o.initial == 5.23 && o.initialStored == 5_230_000, "5.23, not 5.2")
        #expect(bench.write(run, p, 5.9) == Log.Write(call: .logNumber, value: 5_900_000, optsDate: "2026-10-18", op: .add))
    }

    @Test func aMeasuredPlanInMiles() throws {
        let (run, runs, open, days, plain) = try measured()
        let miles = PageBench.imperial
        let p = miles.plan(run, runs)
        #expect(p.mode == .add && p.initial == 3.67 && p.step == 0.1 && p.decimals == 2 && p.unit == "mi" && p.left == 3.67)
        #expect(p.initialStored == 5_900_000)
        #expect(B.said(p.picks) == "3.11 mi, 3.67 mi (reaches 12.43), 6.21 mi")
        #expect(p.picks.map(\.stored) == [5_000_000, 5_900_000, 10_000_000])
        #expect(miles.label(.amount, LogLabelArgs(value: 3.67, unit: p.unit, scale: p.scale, plan: p, tracker: run)) == "Log 3.67 mi")
        #expect(miles.write(run, p, 3.67)?.value == 5_900_000, "exactly what is left, so the week meets 20 km")
        #expect(miles.write(run, p, 3.11)?.value == 5_000_000 && miles.write(run, p, 1)?.value == 1_609_344)
        let o = miles.plan(open, days)
        #expect(o.initial == 3.25 && o.initialStored == 5_230_000)
        #expect(miles.write(open, o, 3.25)?.value == 5_230_000, "saved as shown, 5230 m stays 5230 m")
        #expect(miles.write(open, o, 3.3)?.value == 5_310_835)
        let edit = miles.plan(open, days + [B.day("2026-10-18", 5_230_000)], edit: true)
        #expect(edit.mode == .set && edit.initial == 3.25 && edit.existingStored == 5_230_000)
        #expect(miles.write(open, edit, 3.25, seededNote: true)
            == Log.Write(call: .editDay, value: 5_230_000, date: "2026-10-18", note: .some("")))
        let free = try miles.plan(plain.t("Run"), plain.e("Run"))
        #expect(free.initial == 5.9 && free.unit == "km" && free.decimals == nil && free.initialStored == nil)
        #expect(try miles.write(plain.t("Run"), free, 5.9)?.value == 59)
    }

    /// "+1 °F" (0.56 °C more) adds a degree, "68 °F" sets one.
    @Test func aDegreesPicks() throws {
        let page = PageBench.imperial
        func bath(_ goal: JSONObject? = nil) -> TrackerRef {
            B.record("number", "bath", [
                "name": "Bath", "inputMethod": "value", "dimension": "temperature", "unit": "°C", "scale": 2,
                "goal": goal.map(JSONValue.object) ?? .null,
                "presets": [["id": "a", "value": 56, "op": "add"], ["id": "b", "value": 2000, "op": "set"]],
            ])
        }
        func foot(_ t: TrackerRef, _ i: Int) throws -> (value: Int, op: AmountMode, presetNote: String?) {
            let pick = try #require(t.value["presets"]?.arrayValue?[i].objectValue)
            return Log.presetWrite(t, Preset(raw: pick), viewer: page.viewer)
        }
        #expect(try foot(bath(), 0) == (56, .add, nil) && foot(bath(), 1) == (2000, .set, nil), "the foot writes each as it is kept")
        #expect(page.plan(bath(), []).picks == [
            AmountPick(value: 1, label: "1 °F", stored: -1722), AmountPick(value: 68, label: "68 °F", stored: 2000),
        ], "the sheet that sets the day sets 1 °F or 68 °F")

        let sum = bath(["type": "reach", "aggregation": "sum", "targetValue": 100_000, "period": "week"])
        let adding = page.plan(sum, [])
        #expect(Array(adding.picks.prefix(2)) == [
            AmountPick(value: 1, label: "1 °F", stored: 56), AmountPick(value: 68, label: "68 °F", stored: 3778),
        ], "the sheet that adds to the day adds a difference for both")
        #expect(try foot(sum, 0).value == 56 && foot(sum, 1).value == 3778, "and the foot does as the sheet")
        #expect(page.write(sum, adding, 1)?.value == 56, "a degree picked is a degree added")
        #expect(page.plan(sum, [B.day("2026-10-16", 2000)], "2026-10-17").initialStored == 3778, "so is the last figure it starts on")

        // Miles start at 0 as kilometres do.
        var far = try measured().run
        far.value["presets"] = [["id": "a", "value": 1_609_344, "op": "add"], ["id": "b", "value": 8_046_720, "op": "set"]]
        #expect(try foot(far, 0).value == 1_609_344 && foot(far, 1).value == 8_046_720)
        #expect(page.plan(far, []).picks.prefix(2).map(\.stored) == [1_609_344, 8_046_720])
    }

    // MARK: What is left counts from the goal's own start (London, 17 December 2026)

    @Test func whatIsLeftSinceTheStart() {
        let page = PageBench(now: G.london.make(2026, 11, 17, 12, 0), cal: G.london)
        func plan(_ goal: JSONObject, _ over: JSONObject = [:], _ entries: [EntryRef] = G.BOOK_DAYS) -> AmountPlan {
            page.plan(G.books(goal, over), entries, "2026-12-17")
        }
        func reaches(_ n: Double) -> [AmountPick] { [AmountPick(value: n, label: "\(Int(n)) books", sub: "reaches 24")] }
        let since = plan(G.booksGoal(["countFrom": "start"], drop: ["deadline", "checkpoints"]))
        #expect(since.mode == .add && since.initial == 4 && since.target == 24 && since.left == 4 && since.picks == reaches(4))
        let all = plan(G.booksGoal(drop: ["deadline", "checkpoints"]))
        #expect(all.mode == .add && all.initial == 1 && all.target == 24 && all.left == 1 && all.picks == reaches(1))
        let created = plan(["type": "reach", "aggregation": "sum", "targetValue": 24, "countFrom": "start"],
                           ["createdAt": "2026-03-01T10:00:00Z"])
        #expect(created.initial == 8 && created.left == 8, "from the day it was made")
        let weekly = plan(["type": "reach", "aggregation": "sum", "targetValue": 3, "period": "week", "scope": "current",
                           "countFrom": "start", "startDate": G.stamp("2026-12-16")], [:],
                          G.BOOK_DAYS + [G.day("2026-12-14", 1), G.day("2026-12-16", 1)])
        #expect(weekly.initial == 1 && weekly.target == 3 && weekly.left == 1, "the week wins")
        let run: JSONObject = ["name": "Run", "unit": "m", "scale": 3, "dimension": "distance"]
        let runs = [G.day("2026-11-20", 10_000_000), G.day("2026-12-05", 20_000_000), G.day("2026-12-12", 30_000_000)]
        var goal: JSONObject = ["type": "reach", "aggregation": "sum", "targetValue": 100_000_000, "countFrom": "start",
                                "startDate": G.stamp("2026-12-01")]
        let km = plan(goal, run, runs)
        #expect(km.mode == .add && km.initial == 50 && km.target == 100 && km.left == 50)
        #expect(km.picks == [AmountPick(value: 50, label: "50 km", sub: "reaches 100", stored: 50_000_000)])
        goal["countFrom"] = nil
        #expect(plan(goal, run, runs).initial == 40 && plan(goal, run, runs).left == 40)
    }

    // MARK: Words

    @Test func theButton() throws {
        let a = try PageAccount.load("default")
        let run = B.workout(), strength = try a.t("Strength")
        func form(_ t: TrackerRef?, edit: Bool = false) -> String { bench.label(.form, LogLabelArgs(edit: edit, tracker: t)) }
        #expect(form(run) == "Log the run" && form(run, edit: true) == "Save the run")
        #expect(form(strength) == "Log the row" && form(strength, edit: true) == "Save the row" && form(nil) == "Log the row")
        #expect(form(B.workout("ride", "Cycling")) == "Log the ride")
        #expect(bench.label(.rating, LogLabelArgs(word: "Good")) == "Log Good" && bench.label(.rating, LogLabelArgs()) == "Log")
        #expect(bench.label(.yesno, LogLabelArgs(yes: true)) == "Log done")
        #expect(bench.label(.yesno, LogLabelArgs(yes: false, edit: true)) == "Save not done")
        #expect(bench.label(.yesno, LogLabelArgs()) == "Log")
        #expect(bench.label(.session, LogLabelArgs(seconds: 2700)) == "Log 45m" && bench.label(.session, LogLabelArgs(seconds: 0)) == "Log")
        #expect(bench.label(.match, LogLabelArgs()) == "Log the match" && bench.label(.match, LogLabelArgs(edit: true)) == "Save")
        for kind in [LogKind.note, .composer, .choice, .steps] {
            #expect(bench.label(kind, LogLabelArgs()) == "Log it" && bench.label(kind, LogLabelArgs(edit: true)) == "Save")
        }
        #expect(bench.label(.count, LogLabelArgs(value: 6, unit: "glasses", plan: AmountPlan(mode: .set, existing: 5))) == "Set to 6 glasses")
        #expect(bench.label(.count, LogLabelArgs(value: 1200, unit: "steps")) == "Log 1,200 steps")
        #expect(bench.label(.amount, LogLabelArgs()) == "Log" && bench.label(.amount, LogLabelArgs(value: .infinity)) == "Log")
    }

    @Test func theSheetsHeading() throws {
        let a = try PageAccount.load("default")
        func heading(_ name: String) throws -> (title: String, description: String) { try bench.sheet(a.t(name), a.e(name), a.context) }
        #expect(try heading("Run") == ("Log Run", "This week: 14.1 of 20 km"))
        #expect(try heading("Garden log").title == "Add a note to Garden log" && heading("Mood").title == "Rate Mood")
        #expect(try heading("Strength").title == "Log Strength" && heading("Reading").title == "Add a session to Reading")
        let run = B.workout()
        #expect(bench.sheet(run, B.runs) == ("Log a run", "This week: 27.5 km"))
        #expect(bench.sheet(run, B.runs, edit: true).title == "Edit Running")
        #expect(bench.sheet(B.reach, B.half).description == "This week: 17.3 of 40 km")
        #expect(bench.sheet(B.three, Array(B.runs.dropLast())).description == "This week: 2 of 3 runs")
        #expect(bench.sheet(B.timed, B.undistanced).description == "This week: 3 runs")
        #expect(bench.sheet(B.workout("swim", "Pool swims"), B.swims) == ("Log a swim", "This week: 2,500 m"))
        #expect(bench.sheet(run, []).description == "", "no figure, no line")
        #expect(bench.sheet(B.record("list", "l", ["inputMethod": "choice"]), []).title == "Pick one for Tracker")
        #expect(bench.sheet(B.record("list", "l", ["name": "Diary", "inputMethod": "composer"]), []).title == "Write in Diary")
    }

    // MARK: Who sees it

    @Test func whoSeesAnEntry() throws {
        let a = try PageAccount.load("default")
        #expect(try Log.privacy(for: a.t("Run"))
            == PrivacySentence(kind: "public", text: "Run is public, so this entry and its note will be too."))
        #expect(try Log.privacy(for: a.t("Mood"))
            == PrivacySentence(kind: "off-profile", text: "Mood is off your profile, so this entry is too. It can still be looked up."))
        #expect(try Log.privacy(for: a.t("Run"), what: "answer").text == "Run is public, so this answer will be too.")
        let inSpace = Log.privacy(for: TrackerPageWordsTests.inSpace)
        #expect(inSpace == PrivacySentence(kind: "space",
                                           text: "Ride is in a private space, so only its members can ask for this entry."))
    }

    @Test func whoSeesAFormsColumns() throws {
        let both = "Calories is off your profile but can still be looked up, and Heart rate is kept in your private space."
        let pub = Log.privacy(for: Self.ride("public", ["hr": "private", "kcal": "unlisted"]))
        #expect(pub == PrivacySentence(kind: "public",
                                       text: "\(both) The rest of this entry and its note will be public. \(SpaceCopy.notEncrypted)"))
        let unlisted = Log.privacy(for: Self.ride("unlisted", ["hr": "private", "kcal": "unlisted"]))
        #expect(unlisted == PrivacySentence(kind: "off-profile", text: "Heart rate is kept in your private space. "
            + "The rest of this entry is off your profile and can still be looked up. \(SpaceCopy.notEncrypted)"))
        #expect(Log.privacy(for: Self.ride("unlisted", ["kcal": "unlisted"])).text
            == "Ride is off your profile, so this entry is too. It can still be looked up.")
        #expect(Log.privacy(for: Self.ride("public", ["kcal": "unlisted"])).text
            == "Calories is off your profile but can still be looked up. The rest of this entry and its note will be public.")
        #expect(Log.privacy(for: Self.ride("public", [:]))
            == PrivacySentence(kind: "public", text: "Ride is public, so this entry and its note will be too."))
        var four = Self.ride("public", [:])
        four.value["fields"] = .array(["A", "B", "C", "D"].map {
            ["key": .string($0), "label": .string($0), "type": "number", "visibility": "private"]
        })
        #expect(Log.privacy(for: four).text.hasPrefix("Four columns are kept in your private space."))
        #expect(Log.privacy(for: Self.game).text == "Darts is public, so this entry and its note will be too.")

        #expect(Log.columnPrivacyNote(Self.ride("public", ["hr": "private", "kcal": "unlisted"]))
            == ColumnPrivacyNote(kind: .space, text: both))
        #expect(Log.columnPrivacyNote(Self.ride("public", ["kcal": "unlisted"]))
            == ColumnPrivacyNote(kind: .offProfile, text: "Calories is off your profile but can still be looked up."))
        #expect(Log.columnPrivacyNote(Self.ride("unlisted", ["kcal": "unlisted"])) == nil)
        #expect(Log.columnPrivacyNote(Self.ride("public", [:])) == nil && Log.columnPrivacyNote(Self.game) == nil)
        #expect(Log.columnPrivacyNote(TrackerPageWordsTests.inSpace) == nil)
        #expect(try PageAccount.load("default").trackers.allSatisfy { Log.columnPrivacyNote($0) == nil })
    }

    /// A game's round columns never read a visibility.
    private static let game = B.record("game", "g", [
        "name": "Darts", "visibility": "public",
        "roundFields": [["key": "s", "label": "Score", "type": "number", "visibility": "private"]],
    ])
}
