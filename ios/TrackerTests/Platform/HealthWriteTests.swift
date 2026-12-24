// What the engine saves to Apple Health, and takes out again
// (docs/ios/port/20-healthkit.md §6, §7.2, §11; 25-health-opt-in.md §2.3).

import Foundation
import HealthKit
import Testing
import TrackerKit

@testable import Tracker

nonisolated struct HealthWriteTests {
    typealias B = HealthBench
    let b = HealthBench()
    let water = HealthBench.tracker("water", measuredWater)

    private func save(_ day: String, _ value: Int, logged: String = "2026-10-18T10:00:00.000Z", _ link: HealthLink = B.link("water", .write)) async throws {
        try await b.sync.save(B.day(day, value, of: water, logged: logged), of: water, link: link, editedAt: b.now)
    }

    // MARK: A day

    /// When it was logged, or midday of a day gone by.
    @Test func aDay() async throws {
        try await save("2026-10-18", 2500)
        try await save("2026-10-16", 5000)
        #expect(b.saved == ["DietaryWater 500 mL 2026-10-16 12:00", "DietaryWater 250 mL 2026-10-18 11:00"])
        let sample = try #require(b.kit.ours.last), entry = B.day("2026-10-18", 2500, of: water)
        #expect(sample.syncID == HealthSyncID.day(trackerURI: water.uri, day: "2026-10-18") && sample.trackerURI == water.uri && sample.entryURI == entry.uri)
        #expect(sample.metadata?[HKMetadataKeyTimeZone] as? String == "Europe/London" && sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool == true)
    }

    /// A clock ahead of this one's: never a sample yet to come.
    @Test func neverYetToCome() async throws {
        try await save("2026-10-18", 2500, logged: "2026-10-18T21:00:00.000Z")
        #expect(b.saved == ["DietaryWater 250 mL 2026-10-18 20:20"])
    }

    /// The same twice is one save, an edit replaces, none takes it out.
    @Test func oneSampleADay() async throws {
        try await save("2026-10-18", 2500)
        try await save("2026-10-18", 2500)
        #expect(b.kit.takeAsked() == ["save 1"])
        try await save("2026-10-18", 7500)
        #expect(b.saved == ["DietaryWater 750 mL 2026-10-18 11:00"])
        try await save("2026-10-18", 0)
        #expect(b.saved.isEmpty)
        // And the first again is new.
        try await save("2026-10-18", 2500)
        #expect(b.saved.count == 1)
    }

    /// A phone whose clock went back still replaces what it saved.
    @Test func aClockSetBack() async throws {
        try await save("2026-10-18", 2500)
        b.setNow("2026-10-18T12:00:00.000Z")
        try await save("2026-10-18", 5000)
        #expect(b.saved == ["DietaryWater 500 mL 2026-10-18 11:00"])
        // Another run of the app, from the file.
        let next = HealthBench("Europe/London", now: "2026-10-18T11:00:00.000Z", b)
        try await next.sync.save(B.day("2026-10-18", 5000, of: water), of: water, link: B.link("water", .write), editedAt: next.now)
        #expect(!b.kit.takeAsked().isEmpty && b.saved.count == 1)
        _ = b.kit.takeAsked()
        try await next.sync.save(B.day("2026-10-18", 9000, of: water), of: water, link: B.link("water", .write), editedAt: next.now)
        #expect(b.saved == ["DietaryWater 900 mL 2026-10-18 11:00"])
    }

    /// Deleted in Apple Health, it isn't put back for being the same.
    @Test func deletedThereStaysDeleted() async throws {
        try await save("2026-10-18", 2500)
        b.kit.remove { _ in true }
        try await save("2026-10-18", 2500)
        #expect(b.saved.isEmpty)
        try await save("2026-10-18", 2600)
        #expect(b.saved.count == 1)
    }

    /// Its own figure never comes round again.
    @Test func neverAnAutomaticEntry() async throws {
        var entry = B.day("2026-10-18", 2500, of: water)
        entry.value["auto"] = true
        try await b.sync.save(entry, of: water, link: B.link("water", .both), editedAt: b.now)
        #expect(b.kit.takeAsked().isEmpty && b.file.writes == 0)
    }

    /// The gate's answer is the last thing before the save.
    @Test func theGateHasTheLastWord() async throws {
        b.setAllowed(false)
        await #expect(throws: HealthSyncError.notAllowed) { try await save("2026-10-18", 2500) }
        #expect(b.saved.isEmpty && b.file.writes == 0)
        let sit = B.tracker("sit", ["inputMethod": "clock"], .time)
        await #expect(throws: HealthSyncError.notAllowed) {
            try await b.sync.save(B.entry("a", of: sit, ["startedAt": "2026-10-18T07:00:00.000Z", "endedAt": "2026-10-18T07:05:00.000Z"]), of: sit,
                                  link: B.link("mindfulSession", .write), editedAt: b.now)
        }
        b.setAllowed(true)
        try await save("2026-10-18", 2500)
        #expect(b.saved.count == 1)
    }

    /// Never a sensitive type, whatever a link says, nor one Apple Health
    /// works out itself.
    @Test func whatIsNeverSaved() async throws {
        let flow = B.tracker("flow", ["inputMethod": "choice", "vocabulary": ["none", "light", "medium", "heavy", "unspecified"]], .list)
        await #expect(throws: HealthSyncError.notWritable) {
            try await b.sync.save(B.entry("a", of: flow, ["choice": "light", "value": 1]), of: flow, link: B.link("menstrualFlow", .both), editedAt: b.now)
        }
        for (metric, unit) in [("standHours", "hours"), ("exerciseMinutes", "min"), ("stateOfMind", ""), ("sleep", "hours")] {
            let tracker = B.tracker(metric, ["unit": .string(unit), "inputMethod": metric == "stateOfMind" ? "rating" : "value"])
            await #expect(throws: HealthSyncError.self, "\(metric)") {
                try await b.sync.save(B.day("2026-10-18", 1, of: tracker), of: tracker, link: B.link(metric, .both), editedAt: b.now)
            }
        }
        #expect(b.saved.isEmpty)
    }

    /// Locked: nothing is remembered as saved, so it is tried again.
    @Test func locked() async throws {
        b.kit.setError(FakeHealthKit.locked)
        await #expect(throws: HKError.self) { try await save("2026-10-18", 2500) }
        b.kit.setError(nil)
        try await save("2026-10-18", 2500)
        #expect(b.saved.count == 1)
    }

    /// In the unit the tracker had, and what a scale said later that day stays
    /// before it.
    @Test func aWeightOfADayGoneBy() async throws {
        let weight = B.tracker("weight", ["unit": "kg", "scale": 1]), link = B.link("bodyMass", .write)
        b.kit.add(b.quantity(.bodyMass, 72, .gramUnit(with: .kilo), b.at("2026-10-17", 21, 30)))
        try await b.sync.save(B.day("2026-10-17", 714, of: weight), of: weight, link: link, editedAt: b.now)
        #expect(b.kit.ours.first?.startDate == b.at("2026-10-17", 21, 30) + 1)
        #expect(try await b.values(B.link("bodyMass"), of: weight, "2026-10-17") == ["2026-10-17 = 71.4"])
        // An edit goes to the same place, not after itself.
        try await b.sync.save(B.day("2026-10-17", 715, of: weight), of: weight, link: link, editedAt: b.now)
        #expect(b.kit.ours.map(\.startDate) == [b.at("2026-10-17", 21, 30) + 1])
    }

    @Test func aPercentage() async throws {
        let fat = B.tracker("fat", ["unit": "%", "scale": 1])
        try await b.sync.save(B.day("2026-10-18", 234, of: fat), of: fat, link: B.link("bodyFat", .write), editedAt: b.now)
        let part = try #require(b.kit.ours.first as? HKQuantitySample).quantity.doubleValue(for: .percent())
        #expect(abs(part - 0.234) < 1e-12)
    }

    // MARK: Brushing

    @Test func aSampleABrushing() async throws {
        let teeth = B.tracker("teeth", ["inputMethod": "counter"]), link = B.link("toothbrushing", .write)
        func save(_ count: Int) async throws { try await b.sync.save(B.day("2026-10-18", count, of: teeth), of: teeth, link: link, editedAt: b.now) }
        try await save(3)
        #expect(b.kit.ours.count == 3 && Set(b.kit.ours.map(\.syncID)).count == 3)
        #expect(try await b.sync.contribution(link, of: teeth, day: "2026-10-18", cal: b.cal) == 3)
        try await save(1)
        #expect(b.kit.ours.count == 1)
        try await save(2)
        #expect(b.kit.ours.count == 2)
        await #expect(throws: HealthSyncError.tooMany) { try await save(51) }
        try await save(0)
        #expect(b.kit.ours.isEmpty)

        let brushed = B.tracker("brushed", ["inputMethod": "toggle"]), once = B.link("toothbrushing", .write, ["aggregation": "any"])
        try await b.sync.save(B.day("2026-10-18", 1, of: brushed), of: brushed, link: once, editedAt: b.now)
        #expect(b.kit.ours.count == 1)
        #expect(try await b.sync.contribution(once, of: brushed, day: "2026-10-18", cal: b.cal) == 1)
    }

    // MARK: Sessions

    private func session(_ rkey: String, _ tracker: TrackerRef, _ minutes: Int, _ choice: String?) -> EntryRef {
        var value: JSONObject = ["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00.000Z",
                                 "endedAt": .string(ISOTime.string(B.at("2026-10-18T07:00:00.000Z") + Double(minutes * 60)))]
        if let choice { value["choice"] = .string(choice) }
        return B.entry(rkey, of: tracker, value)
    }

    @Test func aSession() async throws {
        let sit = B.tracker("sit", ["inputMethod": "clock"], .time), link = B.link("mindfulSession", .write)
        try await b.sync.save(session("a", sit, 10, nil), of: sit, link: link, editedAt: b.now)
        #expect(b.saved == ["MindfulSession 2026-10-18 8:00 for 600"])
        // Longer after all; and never one of no length.
        try await b.sync.save(session("a", sit, 12, nil), of: sit, link: link, editedAt: b.now)
        try await b.sync.save(session("b", sit, 0, nil), of: sit, link: link, editedAt: b.now)
        #expect(b.saved == ["MindfulSession 2026-10-18 8:00 for 720"])
        #expect(b.kit.ours.first?.entryURI == session("a", sit, 1, nil).uri)
        try await b.sync.delete(session("a", sit, 12, nil), of: sit, link: link)
        #expect(b.saved.isEmpty)
    }

    /// Only the categories that are said to be: a workout counts towards rings.
    @Test func onlyWhatIsMapped() async throws {
        let time = B.tracker("time", ["inputMethod": "clock"], .time)
        let training = B.link("workout", .write, ["categoryMap": [["category": "Runs", "activity": "run"], ["category": "Chess", "activity": "chess"]]])
        for (rkey, choice) in [("a", "Runs"), ("b", "Chess"), ("c", "Rides"), ("d", nil)] as [(String, String?)] {
            try await b.sync.save(session(rkey, time, 30, choice), of: time, link: training, editedAt: b.now)
        }
        #expect(b.kit.ours.compactMap { ($0 as? HKWorkout)?.workoutActivityType } == [.running])
        // Filed under another since: it isn't one any more.
        try await b.sync.save(session("a", time, 30, "Rides"), of: time, link: training, editedAt: b.now)
        #expect(b.kit.ours.isEmpty)

        let sitting = B.link("mindfulSession", .write, ["categoryMap": [["category": "Sitting", "activity": "mindful"]]])
        try await b.sync.save(session("e", time, 30, "Sitting"), of: time, link: sitting, editedAt: b.now)
        try await b.sync.save(session("f", time, 30, "Reading"), of: time, link: sitting, editedAt: b.now)
        #expect(b.kit.ours.map(\.entryURI) == [session("e", time, 30, nil).uri])
    }

    // MARK: Taking out

    /// Only this tracker's own, and none of anyone else's.
    @Test func everythingOfOneTracker() async throws {
        let other = B.tracker("other", measuredWater), link = B.link("water", .write)
        b.kit.add(b.water(330, b.at("2026-10-18", 9)))
        try await save("2026-10-17", 1000)
        try await save("2026-10-18", 2500)
        try await b.sync.save(B.day("2026-10-18", 10, of: other), of: other, link: link, editedAt: b.now)
        #expect(try await b.sync.saved(for: water, link: link).map { $0.value["date"] }.sorted { "\($0!)" < "\($1!)" } == ["2026-10-17", "2026-10-18"])
        #expect(try await b.sync.contribution(link, of: water, day: "2026-10-18", cal: b.cal) == 250)
        #expect(try await b.sync.deleteAll(savedFor: water, link: link) == 2)
        #expect(b.kit.ours.map(\.trackerURI) == [other.uri])
        #expect(try await b.values(B.link("water"), of: water, "2026-10-18") == ["2026-10-18 = 331"])
        #expect(try await b.sync.saved(for: water, link: link).isEmpty)
        // It can be saved again.
        try await save("2026-10-18", 2500)
        #expect(b.kit.ours.count == 2)
    }

    /// A link that only saves never asked to read: it saves, and takes out,
    /// all the same.
    @Test func neverAskedToRead() async throws {
        b.kit.setNeverAsked(HKQuantityType(.dietaryWater), HKQuantityType(.bodyMass), HKCategoryType(.toothbrushingEvent), HKCategoryType(.mindfulSession))
        let weight = B.tracker("weight", ["unit": "kg", "scale": 1]), scale = B.link("bodyMass", .write)
        try await b.sync.save(B.day("2026-10-17", 714, of: weight), of: weight, link: scale, editedAt: b.now)
        #expect(b.kit.ours.map(\.startDate) == [b.at("2026-10-17", 12)])

        let teeth = B.tracker("teeth", ["inputMethod": "counter"]), brush = B.link("toothbrushing", .write)
        for count in [3, 1] { try await b.sync.save(B.day("2026-10-18", count, of: teeth), of: teeth, link: brush, editedAt: b.now) }
        #expect(b.kit.ours.count == 2)
        #expect(try await b.sync.saved(for: teeth, link: brush).map { $0.value["date"] } == ["2026-10-18"])

        // What is saved is what this device remembers, by its own URI and day.
        let calm = B.tracker("calm", ["inputMethod": "clock"], .time), mindful = B.link("mindfulSession", .write)
        try await b.sync.save(session("s1", calm, 10, nil), of: calm, link: mindful, editedAt: b.now)
        let sat = try #require(try await b.sync.saved(for: calm, link: mindful).first)
        #expect(sat.rkey == "s1" && sat.uri == session("s1", calm, 10, nil).uri)
        try await b.sync.delete(sat, of: calm, link: mindful)
        let day = try #require(try await b.sync.saved(for: weight, link: scale).first)
        #expect(day.rkey == deterministicEntryRkey(trackerUri: weight.uri, date: "2026-10-17"))
        try await b.sync.delete(day, of: weight, link: scale)
        #expect(b.kit.ours.map(\.trackerURI) == [teeth.uri])
        #expect(try await b.sync.saved(for: weight, link: scale).isEmpty)
        #expect(try await b.sync.deleteAll(savedFor: teeth, link: brush) == 1)
    }

    /// A sample of a figure added to what others say names no entry (20 §7.2),
    /// and is found by its day all the same.
    @Test func typedThrough() async throws {
        try await save("2026-10-18", 2500, B.link("water", .both))
        #expect(b.kit.ours.first?.entryURI == nil)
        #expect(try await b.sync.saved(for: water, link: B.link("water", .both)).map(\.rkey) == [deterministicEntryRkey(trackerUri: water.uri, date: "2026-10-18")])
    }
}

private extension HealthWriteTests {
    func save(_ day: String, _ value: Int, _ link: HealthLink) async throws { try await save(day, value, logged: "2026-10-18T10:00:00.000Z", link) }
}
