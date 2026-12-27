// What the engine reads of a day, a night and a sample
// (docs/ios/port/20-healthkit.md §5.1 to §5.3, §9, §11).

import Foundation
import HealthKit
import Testing
import TrackerKit

@testable import Tracker

nonisolated struct HealthReadTests {
    typealias B = HealthBench
    let b = HealthBench()

    // MARK: A day's figure

    /// Everyone's samples together, this app's among them; a day with none
    /// isn't there.
    @Test func aDaysTotal() async throws {
        let water = B.tracker("water", measuredWater)
        b.kit.add(b.water(250, b.at("2026-10-18", 8)), b.water(500.5, b.at("2026-10-18", 12)), b.water(330, b.at("2026-10-16", 23, 59)))
        try await b.sync.save(B.day("2026-10-18", 1000, of: water), of: water, link: B.link("water", .write), editedAt: b.now)
        #expect(try await b.values(B.link("water"), of: water, "2026-10-16", "2026-10-17", "2026-10-18") == ["2026-10-16 = 330", "2026-10-18 = 850.5"])
        #expect(try await b.values(B.link("water"), of: water, "2026-10-17", "someday").isEmpty)
    }

    /// In the tracker's own unit: its dimension's base, or the one it named
    /// before units.
    @Test(arguments: [(measuredWeight, 71430.0), (["unit": "kg"], 71.43), (["unit": "g"], 71430), (["unit": "Pounds "], 157.476194)] as [(JSONObject, Double)])
    func aWeight(_ value: JSONObject, _ figure: Double) async throws {
        b.kit.add(b.quantity(.bodyMass, 71.43, .gramUnit(with: .kilo), b.at("2026-10-18", 7)))
        #expect(try await b.values(B.link("bodyMass"), of: B.tracker("weight", value), "2026-10-18") == ["2026-10-18 = \(B.short(figure))"])
    }

    @Test(arguments: [
        ("steps", HKQuantityTypeIdentifier.stepCount, 5321.0, HKUnit.count(), "steps", 5321.0),
        ("activeEnergy", .activeEnergyBurned, 412, .kilocalorie(), "calories", 412),
        ("exerciseMinutes", .appleExerciseTime, 1800, .second(), "min", 30),
        ("flightsClimbed", .flightsClimbed, 12, .count(), "floors", 12),
        ("bodyFat", .bodyFatPercentage, 0.234, .percent(), "%", 23.4),
        ("restingHeartRate", .restingHeartRate, 52, .count().unitDivided(by: .minute()), "bpm", 52),
        ("hrvSDNN", .heartRateVariabilitySDNN, 0.0485, .second(), "ms", 48.5),
        ("caffeine", .dietaryCaffeine, 0.095, .gram(), "mg", 95),
        ("alcoholicDrinks", .numberOfAlcoholicBeverages, 2, .count(), "drinks", 2),
    ])
    func eachType(_ metric: String, _ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit, _ word: String, _ figure: Double) async throws {
        b.kit.add(b.quantity(id, value, unit, b.at("2026-10-18", 9)))
        #expect(try await b.values(B.link(metric), of: B.tracker("t", ["unit": .string(word)]), "2026-10-18") == ["2026-10-18 = \(B.short(figure))"])
    }

    @Test func howADayIsMade() async throws {
        let weight = B.tracker("weight", measuredWeight)
        for (hour, kilos) in [(6, 71.0), (9, 73), (21, 72)] { b.kit.add(b.quantity(.bodyMass, kilos, .gramUnit(with: .kilo), b.at("2026-10-18", hour))) }
        for (how, figure) in [("latest", 72000), ("mean", 72000), ("min", 71000), ("max", 73000)] {
            #expect(try await b.values(B.link("bodyMass", .read, ["aggregation": .string(how)]), of: weight, "2026-10-18") == ["2026-10-18 = \(figure)"], "\(how)")
        }
        // HealthKit would raise: refused before it is asked.
        _ = b.kit.takeAsked()
        for link in [B.link("bodyMass", .read, ["aggregation": "sum"]), B.link("bodyMass", .read, ["aggregation": "count"])] {
            await #expect(throws: HealthSyncError.notQuantity) { try await b.values(link, of: weight, "2026-10-18") }
        }
        await #expect(throws: HealthSyncError.notQuantity) {
            try await b.values(B.link("steps", .read, ["aggregation": "mean"]), of: B.tracker("steps", ["unit": "steps"]), "2026-10-18")
        }
        #expect(b.kit.takeAsked().isEmpty)
    }

    /// The last fortnight a day at a time, what is older in one question.
    @Test func aYearInAFewQuestions() async throws {
        let water = B.tracker("water", measuredWater)
        for day in ["2025-11-02", "2026-03-29", "2026-10-04", "2026-10-05", "2026-10-18"] { b.kit.add(b.water(100, b.at(day, 1, 30))) }
        let days = (0 ..< 365).map { b.cal.dayKey(b.cal.addingDays(-$0, to: b.now)) }.sorted()
        let values = try await b.sync.dailyValues(B.link("water"), of: water, days: days, cal: b.cal)
        #expect(values.map(\.day) == ["2025-11-02", "2026-03-29", "2026-10-04", "2026-10-05", "2026-10-18"] && values.allSatisfy { $0.value == 100 })
        let asked = b.kit.takeAsked()
        #expect(asked.count == 15 && asked.last == "figures 2025-10-19 2026-10-05" && asked.first == "figure 2026-10-05")
    }

    /// A unit or an input changed since it was linked, and a type this build
    /// doesn't know: no figure rather than a wrong one.
    @Test func whatDoesNotFit() async {
        let cases = [(B.link("bodyMass"), B.tracker("a", ["unit": "stone"])), (B.link("water"), B.tracker("b", measuredWeight)),
                     (B.link("steps"), B.tracker("c", ["unit": "kg"])), (B.link("bloodGlucose"), B.tracker("d")), (B.link("sleep"), B.tracker("e", [:], .list)),
                     (B.link("bloodPressure"), B.tracker("f"))]
        for (link, tracker) in cases {
            await #expect(throws: HealthSyncError.doesNotFit, "\(tracker.rkey)") { try await b.values(link, of: tracker, "2026-10-18") }
        }
        #expect(b.kit.takeAsked().isEmpty)
        b.kit.setAvailable(false)
        await #expect(throws: HealthSyncError.unavailable) { try await b.values(B.link("water"), of: B.tracker("w", measuredWater), "2026-10-18") }
    }

    /// The phone is locked: no answer, not an empty one.
    @Test func locked() async {
        b.kit.setError(FakeHealthKit.locked)
        await #expect(throws: HKError.self) { try await b.values(B.link("water"), of: B.tracker("w", measuredWater), "2026-10-18") }
        await #expect(throws: HKError.self) { try await b.values(B.link("sleep"), of: B.tracker("s", ["unit": "hours"]), "2026-10-18") }
    }

    // MARK: The clocks change

    @Test func daysOf23And25Hours() async throws {
        let long = try #require(HealthDay("2026-10-25", b.cal)), short = try #require(HealthDay("2026-03-29", b.cal))
        #expect(long.time.duration == 25 * 3600 && short.time.duration == 23 * 3600)
        #expect(HealthDay("2026-02-30", b.cal) == nil && HealthDay("", b.cal) == nil)
        // Midnight itself is skipped in Santiago, and the day starts at one.
        let santiago = JSCalendar(timeZone: TimeZone(identifier: "America/Santiago")!)
        let late = try #require(HealthDay("2026-09-06", santiago))
        #expect(late.time.duration == 23 * 3600 && santiago.parts(of: late.time.start).hour == 1)
        #expect(HealthDay("2026-09-05", santiago)?.time.end == late.time.start)

        let water = B.tracker("water", measuredWater)
        b.setNow("2026-10-26T12:00:00.000Z")
        // Both one o'clocks are Sunday's, and its last minute.
        b.kit.add(b.water(1, B.at("2026-10-25T00:30:00.000Z")), b.water(2, B.at("2026-10-25T01:30:00.000Z")), b.water(4, B.at("2026-10-25T23:59:00.000Z")),
                  b.water(8, B.at("2026-10-26T00:00:00.000Z")))
        #expect(try await b.values(B.link("water"), of: water, "2026-10-24", "2026-10-25", "2026-10-26") == ["2026-10-25 = 7", "2026-10-26 = 8"])
    }

    // MARK: A night

    @Test func aNight() async throws {
        typealias Stage = HKCategoryValueSleepAnalysis
        let sleep = B.tracker("sleep", ["unit": "hours", "scale": 1])
        func add(_ stage: Stage, _ day: String, _ hour: Int, _ hours: Double) { b.kit.add(b.category(.sleepAnalysis, stage.rawValue, b.at(day, hour), for: hours * 3600)) }
        // The watch and the phone say the same night, and an hour awake is not slept.
        add(.asleepCore, "2026-10-16", 23, 3)
        add(.awake, "2026-10-17", 2, 1)
        add(.asleepREM, "2026-10-17", 3, 4)
        add(.asleepUnspecified, "2026-10-17", 1, 5)
        add(.inBed, "2026-10-16", 20, 12)
        // A nap at three is that day's; asleep by seven in the evening is the next's.
        add(.asleepDeep, "2026-10-17", 15, 1)
        add(.asleepCore, "2026-10-17", 19, 2)
        #expect(try await b.values(B.link("sleep"), of: sleep, "2026-10-16", "2026-10-17", "2026-10-18") == ["2026-10-17 = 9", "2026-10-18 = 2"])
        #expect(HealthDay.night(of: b.at("2026-10-17", 17, 59), b.cal) == "2026-10-17" && HealthDay.night(of: b.at("2026-10-17", 18), b.cal) == "2026-10-18")
        let long = try #require(HealthDay.night("2026-10-25", b.cal))
        #expect(long.start == b.at("2026-10-24", 18) && long.end == b.at("2026-10-25", 18) && long.duration == 25 * 3600)
    }

    // MARK: Samples counted

    @Test func standHours() async throws {
        let stood = HKCategoryValueAppleStandHour.stood.rawValue, idle = HKCategoryValueAppleStandHour.idle.rawValue
        // Two watches in one hour.
        for (hour, value) in [(8, stood), (8, stood), (9, idle), (10, stood)] { b.kit.add(b.category(.appleStandHour, value, b.at("2026-10-18", hour), for: 3600)) }
        b.kit.add(b.category(.appleStandHour, idle, b.at("2026-10-17", 9), for: 3600))
        #expect(try await b.values(B.link("standHours"), of: B.tracker("stand", ["inputMethod": "counter", "unit": "hours"]), "2026-10-17", "2026-10-18") == ["2026-10-18 = 2"])
    }

    @Test func brushedAndMeditated() async throws {
        for hour in [7, 22] { b.kit.add(b.category(.toothbrushingEvent, 0, b.at("2026-10-18", hour))) }
        b.kit.add(b.category(.mindfulSession, 0, b.at("2026-10-17", 23, 55), for: 600), b.category(.mindfulSession, 0, b.at("2026-10-17", 8), for: 300))
        let toggle: JSONObject = ["inputMethod": "toggle"], days = ("2026-10-17", "2026-10-18")
        #expect(try await b.values(B.link("toothbrushing"), of: B.tracker("t", ["inputMethod": "counter"]), days.0, days.1) == ["2026-10-18 = 2"])
        #expect(try await b.values(B.link("toothbrushing", .read, ["aggregation": "any"]), of: B.tracker("t", toggle), days.0, days.1) == ["2026-10-18 = 1"])
        #expect(try await b.values(B.link("mindfulSession", .read, ["aggregation": "any"]), of: B.tracker("t", toggle), days.0, days.1) == ["2026-10-17 = 1"])
        // Wholly the day it started.
        #expect(try await b.values(B.link("mindfulSession"), of: B.tracker("t", ["unit": "minutes"]), days.0, days.1) == ["2026-10-17 = 15"])
    }

    @Test func aMood() async throws {
        func mood(_ hour: Int, _ kind: HKStateOfMind.Kind, _ valence: Double) -> HKSample {
            HKStateOfMind(date: b.at("2026-10-18", hour), kind: kind, valence: valence, labels: [], associations: [])
        }
        b.kit.add(mood(21, .dailyMood, 0.5), mood(9, .dailyMood, -1), mood(10, .momentaryEmotion, 1), mood(23, .momentaryEmotion, 0.5))
        let rating = B.tracker("mood", ["inputMethod": "rating"])
        #expect(try await b.values(B.link("stateOfMind"), of: rating, "2026-10-17", "2026-10-18") == ["2026-10-18 = 0.5"])
        #expect(try await b.values(B.link("stateOfMind", .read, ["aggregation": "mean"]), of: rating, "2026-10-18") == ["2026-10-18 = 0.75"])
    }

    // MARK: How far back

    private func firstDay(_ metric: String, _ sport: SportID? = nil) async throws -> String? {
        try await b.sync.firstDay(metric: metric, sport: sport, cal: b.cal)
    }

    /// The local day another app's first sample of it is on, asked for once.
    /// What this app saved says nothing of how far back Apple Health goes.
    @Test func theFirstDay() async throws {
        #expect(try await firstDay("water") == nil)
        let water = B.tracker("water", measuredWater)
        try await b.sync.save(B.day("2026-10-02", 1000, of: water), of: water, link: B.link("water", .write), editedAt: b.now)
        #expect(try await firstDay("water") == nil)
        // Half past eleven in the evening in London is the next day in UTC.
        b.kit.add(b.water(100, b.at("2026-10-05", 8)), b.water(100, b.at("2019-07-14", 0, 30)), b.quantity(.stepCount, 1, .count(), b.at("2015-01-01", 9)))
        _ = b.kit.takeAsked()
        #expect(try await firstDay("water") == "2019-07-14")
        #expect(b.kit.takeAsked() == ["first \(HKQuantityType(.dietaryWater).identifier)"])
        #expect(try await firstDay("bloodGlucose") == nil)
        #expect(b.kit.takeAsked().isEmpty)
    }

    /// What no figure is made of is no first day: hours only in bed, an hour
    /// sat through, a passing emotion, one half of a blood pressure.
    @Test func theFirstThatCounts() async throws {
        let bed = HKCategoryValueSleepAnalysis.inBed.rawValue, asleep = HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
        b.kit.add(b.category(.sleepAnalysis, bed, b.at("2020-01-01", 23), for: 3600), b.category(.appleStandHour, HKCategoryValueAppleStandHour.idle.rawValue, b.at("2020-01-01", 9), for: 3600),
                  HKStateOfMind(date: b.at("2020-01-01", 9), kind: .momentaryEmotion, valence: 0.4, labels: [], associations: []),
                  b.quantity(.bloodPressureSystolic, 120, .millimeterOfMercury(), b.at("2020-01-01", 9)))
        for metric in ["sleep", "standHours", "stateOfMind", "bloodPressure"] { #expect(try await firstDay(metric) == nil, "\(metric)") }
        let pressure = [HKQuantityType(.bloodPressureSystolic), HKQuantityType(.bloodPressureDiastolic)]
            .map { HKQuantitySample(type: $0, quantity: HKQuantity(unit: .millimeterOfMercury(), doubleValue: 80), start: b.at("2020-05-01", 9), end: b.at("2020-05-01", 9)) }
        b.kit.add(b.category(.sleepAnalysis, asleep, b.at("2020-05-01", 23), for: 3600), b.category(.appleStandHour, HKCategoryValueAppleStandHour.stood.rawValue, b.at("2020-05-01", 9), for: 3600),
                  HKStateOfMind(date: b.at("2020-05-01", 9), kind: .dailyMood, valence: 0.4, labels: [], associations: []),
                  HKCorrelation(type: HKCorrelationType(.bloodPressure), start: b.at("2020-05-01", 9), end: b.at("2020-05-01", 9), objects: Set(pressure)))
        // A night is the day woken up on.
        #expect(try await firstDay("sleep") == "2020-05-02")
        for metric in ["standHours", "stateOfMind", "bloodPressure"] { #expect(try await firstDay(metric) == "2020-05-01", "\(metric)") }
    }

    /// A workout tracker's is its own sport's, a time tracker's any workout's.
    @Test func theFirstOfASport() async throws {
        b.kit.add(Workouts.other(.cycling, DateInterval(start: b.at("2018-03-01", 9), duration: 3600)), Workouts.other(.running, DateInterval(start: b.at("2021-06-06", 7), duration: 1800)))
        #expect(try await firstDay("workout") == "2018-03-01")
        #expect(try await firstDay("workout", .run) == "2021-06-06")
        #expect(try await firstDay("workout", .ride) == "2018-03-01")
        #expect(try await firstDay("workout", .swim) == nil)
    }

    /// A locked phone says nothing, which isn't that there is nothing.
    @Test func noFirstDayWhileLocked() async {
        b.kit.setError(FakeHealthKit.locked)
        await #expect(throws: HKError.self) { try await firstDay("water") }
        b.kit.setError(nil)
        b.kit.setAvailable(false)
        await #expect(throws: HealthSyncError.unavailable) { try await firstDay("water") }
    }

    /// Those that started before the end asked for, whenever they ended.
    @Test func eventsUntil() async throws {
        let sit = B.tracker("sit", ["inputMethod": "clock"], .time)
        for (day, hour) in [("2026-10-15", 9), ("2026-10-16", 0), ("2026-10-17", 23), ("2026-10-18", 0)] {
            b.kit.add(b.category(.mindfulSession, 0, b.at(day, hour), for: 5400))
        }
        let read = try await b.sync.events(B.link("mindfulSession"), of: sit, since: b.at("2026-10-16"), until: b.at("2026-10-18"), cal: b.cal)
        #expect(read.map(\.date) == ["2026-10-16", "2026-10-17"])
        #expect(try await b.sync.events(B.link("mindfulSession"), of: sit, since: b.at("2026-10-16"), until: nil, cal: b.cal).count == 3)
    }

    /// The sample accounts' years, as the step says them (26 §6.4).
    @Test(arguments: [(PreviewArguments.Health.history, "2019-02-03", 214), (.historyLimited, "2026-09-21", 11), (.samples, "2026-09-21", 9)])
    func theSampleYears(_ mode: PreviewArguments.Health, _ first: String, _ runs: Int) async throws {
        let sync = HealthSync(kit: PreviewHealthKit(mode, now: b.now, cal: b.cal), saved: FakeHealthFile(), now: { [b] in b.now }, calendar: { [b] in b.cal }, maySave: { _ in false })
        #expect(try await sync.firstDay(metric: "water", sport: nil, cal: b.cal) == first)
        #expect(try await sync.workouts(sport: .run, since: .distantPast, until: b.at("2026-10-18"), cal: b.cal).count == runs)
        let days = (0 ..< 365).map { b.cal.dayKey(b.cal.addingDays(-$0, to: b.at("2021-01-01"))) }
        #expect(try await sync.dailyValues(B.link("steps"), of: B.tracker("steps", ["unit": "steps"]), days: days, cal: b.cal).count == (mode == .history ? 365 : 0))
    }

    // MARK: An entry each

    private func events(_ link: HealthLink, _ tracker: TrackerRef, since day: String = "2026-10-16") async throws -> [AutoEntryDiff.Derived] {
        try await b.sync.events(link, of: tracker, since: b.at(day), cal: b.cal)
    }

    @Test func sessions() async throws {
        let sit = B.tracker("sit", ["inputMethod": "clock"], .time), map: JSONValue = [["category": "Sitting", "activity": "mindful"]]
        let other = b.category(.mindfulSession, 0, b.at("2026-10-17", 23, 55), for: 600.9)
        b.kit.add(other, b.category(.mindfulSession, 0, b.at("2026-10-17", 9), for: 0.4), b.category(.mindfulSession, 0, b.at("2026-10-15", 9), for: 60))
        // Its own is already an entry.
        try await b.sync.save(B.entry("mine", of: sit, ["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00.000Z", "endedAt": "2026-10-18T07:05:00.000Z"]),
                              of: sit, link: B.link("mindfulSession", .both), editedAt: b.now)
        let link = B.link("mindfulSession", .both, ["categoryMap": map])
        let read = try await events(link, sit)
        #expect(read == [AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: sit.uri, uuid: other.uuid.uuidString), date: "2026-10-17", fields: [
            "value": 600, "startedAt": "2026-10-17T22:55:00.000Z", "endedAt": "2026-10-17T23:05:00.900Z", "choice": "Sitting",
        ])])
        // To another tracker it is one like any other.
        #expect(try await events(B.link("mindfulSession"), B.tracker("other", ["inputMethod": "clock"], .time)).map(\.date) == ["2026-10-17", "2026-10-18"])
    }

    @Test func workoutsAsSessions() async throws {
        let training = B.tracker("training", ["inputMethod": "clock"], .time)
        b.kit.add(Workouts.other(.running, DateInterval(start: b.at("2026-10-17", 7), duration: 1800)),
                  Workouts.other(.yoga, DateInterval(start: b.at("2026-10-18", 7), duration: 3600)))
        let link = B.link("workout", .read, ["categoryMap": [["category": "Runs", "activity": "run"], ["category": "Rides", "activity": "ride"]]])
        let read = try await events(link, training)
        #expect(read.map { $0.fields["choice"] } == ["Runs", nil] && read.map { $0.fields["value"] } == [1800, 3600])
    }

    @Test func aReadingIsARow() async throws {
        let mmHg = HKUnit.millimeterOfMercury(), at = b.at("2026-10-18", 7, 40)
        func part(_ id: HKQuantityTypeIdentifier, _ value: Double) -> HKSample { b.quantity(id, value, mmHg, at) }
        let reading = HKCorrelation(type: HKCorrelationType(.bloodPressure), start: at, end: at, objects: [part(.bloodPressureSystolic, 121), part(.bloodPressureDiastolic, 78.6)])
        b.kit.add(reading)
        let form = B.tracker("bp", ["inputMethod": "form", "fields": [["key": "systolic", "type": "number", "scale": 0], ["key": "diastolic", "type": "number", "scale": 1]]], .dataset)
        #expect(try await events(B.link("bloodPressure"), form) == [
            AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: form.uri, uuid: reading.uuid.uuidString), date: "2026-10-18", fields: [
                "fields": [["key": "systolic", "value": 121], ["key": "diastolic", "value": 786]], "createdAt": "2026-10-18T06:40:00.000Z",
            ]),
        ])
    }

    /// The day's last word, spelled as the tracker does.
    @Test func aLineADay() async throws {
        typealias Flow = HKCategoryValueVaginalBleeding
        for (day, hour, value) in [("2026-10-17", 8, Flow.light), ("2026-10-17", 20, .heavy), ("2026-10-18", 9, .none)] {
            b.kit.add(b.category(.menstrualFlow, value.rawValue, b.at(day, hour)))
        }
        let flow = B.tracker("flow", ["inputMethod": "choice", "vocabulary": ["None", "Light ", "medium", "HEAVY", "unspecified"]], .list)
        let read = try await events(B.link("menstrualFlow"), flow)
        #expect(read.map(\.date) == ["2026-10-17", "2026-10-18"] && read.map { $0.fields["choice"] } == ["HEAVY", "None"] && read.allSatisfy { $0.fields["value"] == 1 })

        b.kit.add(b.category(.menopausalState, HKCategoryValueMenopausalState.perimenopause.rawValue, b.at("2026-10-18", 9)))
        let stage = B.tracker("stage", ["inputMethod": "choice", "vocabulary": ["perimenopause", "menopause", "none"]], .list)
        #expect(try await events(B.link("menopausalState"), stage).map { $0.fields["choice"] } == ["perimenopause"])
    }

    // MARK: A workout tracker

    @Test func workoutsOfASport() async throws {
        let long = Workouts.other(.running, DateInterval(start: b.at("2026-10-17", 7), duration: 1800.5))
        b.kit.add(Workouts.other(.running, DateInterval(start: b.at("2026-10-18", 7), duration: 600)), long,
                  Workouts.other(.cycling, DateInterval(start: b.at("2026-10-17", 9), duration: 600)),
                  Workouts.other(.running, DateInterval(start: b.at("2026-10-10", 9), duration: 600)))
        // One a time tracker saved, whichever way it came back.
        try await b.kit.saveWorkout(.running, DateInterval(start: b.at("2026-10-18", 12), duration: 60),
                                    HealthMetadata(syncID: HealthSyncID.entry("at://x/y/z"), version: 1, trackerURI: "t", timeZone: "UTC"))
        let runs = try await b.sync.workouts(sport: .run, since: b.at("2026-10-16"), until: b.at("2026-10-19"), cal: b.cal)
        #expect(runs.map(\.startedAt) == ["2026-10-17T06:00:00.000Z", "2026-10-18T06:00:00.000Z", "2026-10-18T11:00:00.000Z"])
        #expect(runs.last?.fromThisApp == true && runs[0].uuid == long.uuid.uuidString)
        #expect(runs[0].summary.moving == 1800.5 && runs[0].summary.sportNamed && runs[0].summary.distance == nil && runs[0].summary.hr == nil && runs[0].route == nil)
    }

    /// Its distance under the type of its sport, its time without the pauses,
    /// and what a tracker of that sport keeps of it.
    @Test(arguments: SportID.allCases) func aSportsFigures(_ sport: SportID) async throws {
        let time = DateInterval(start: b.at("2026-10-17", 7), duration: 3600)
        b.kit.add(Workouts.other(sport.activity, time, moving: 3130.4, metres: 10_200.4, kcal: 712.3, up: 84.25))
        let found = try await b.sync.workouts(sport: sport, since: time.start, until: time.end, cal: b.cal), one = try #require(found.first)
        #expect(found.count == 1 && one.sport == sport && SportID(sport.activity) == sport && !one.fromThisApp)
        #expect(one.summary == WorkoutSummary(sport: sport, sportNamed: true, startedAt: "2026-10-17T06:00:00.000Z", endedAt: "2026-10-17T07:00:00.000Z",
                                              distance: 10_200.4, moving: 3130.4, elevation: 84.25, calories: 712.3))
        for other in SportID.allCases where other != sport {
            #expect(try await b.sync.workouts(sport: other, since: time.start, until: time.end, cal: b.cal).isEmpty)
        }
        #expect(SportID(.yoga) == nil)
    }

    /// A public route comes back with its ends off, a private one whole, and
    /// never a point more.
    @Test func aRoute() async throws {
        let uuid = UUID(), points = (0 ... 300).map { GeoPoint(lat: 51.5 + Double($0) * 0.0001, lon: -0.1, t: 1_792_000_000_000 + Double($0) * 10_000) }
        b.kit.setTrack(points, of: uuid)
        let shown = try #require(try await b.sync.route(of: uuid.uuidString, visibility: .public)), kept = try #require(try await b.sync.route(of: uuid.uuidString, visibility: .private))
        #expect(shown["trimmed"] == 500 && kept["trimmed"] == nil && kept["polyline"] != shown["polyline"])
        #expect(shown == WorkoutRoute.storedRoute(points, visibility: .public)?.raw)
        for other in [UUID().uuidString, ""] { #expect(try await b.sync.route(of: other, visibility: .public) == nil) }
        // Not shared is no route; a locked phone is asked again.
        for error in [HKError(.errorNoData), HKError(.errorInvalidArgument)] {
            b.kit.setError(error)
            #expect(try await b.sync.route(of: uuid.uuidString, visibility: .public) == nil)
        }
        b.kit.setError(FakeHealthKit.locked)
        await #expect(throws: HKError.self) { try await b.sync.route(of: uuid.uuidString, visibility: .public) }
        // Turned on where Apple's sheet never asked for them.
        b.kit.setError(nil)
        b.kit.setNeverAsked(HKSeriesType.workoutRoute())
        await #expect(throws: HealthSourceError.notAsked) { try await b.sync.route(of: uuid.uuidString, visibility: .public) }
    }
}
