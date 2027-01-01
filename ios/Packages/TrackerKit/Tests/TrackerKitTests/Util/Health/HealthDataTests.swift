// Which trackers are about health, and what a new one starts as (D-35):
// scripts/check-health-data.mjs' cases. Change one, change both.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthDataTests {
    typealias H = HealthData

    @Test(arguments: [
        "Weight", "Sleep", "Mood", "Resting heart rate", "Blood pressure", "Cycle", "Period", "Migraines", "Back pain", "Medication",
        "Alcohol", "No drinking", "Dry January", "Hours slept", "State of mind", "Birth control", "Body fat", "HRV", "Weigh-in",
        "SLEEP", "Sléep", "Heart-rate", "heart  rate", "Sleep 2", "Weight (kg)", "My mood today", "Cycle to work",
        "Therapy notes", "Cigarettes", "Quit smoking", "Vitamins",
    ])
    func aboutHealth(_ name: String) { #expect(H.namesHealth(name)) }

    @Test(arguments: [
        "Water", "Steps", "Run", "Running", "Cycling", "Swim", "Reading", "Coffee", "Meditation", "Stretching", "Journal", "Strength log",
        "Drinking water", "Weightlifting", "Lift weights", "Paint", "Painting", "Spring planting", "Moodboard", "Bicycle", "Wine journal",
        "Beer log", "Rate a film", "Heart of the Sea", "Fibro", "Schlaf", "体重", "", nil,
        "Energy", "Floss", "Screen time", "Sweets", "Gratitude", "Time outside",
    ] as [String?])
    func ordinary(_ name: String?) { #expect(!H.namesHealth(name)) }

    @Test func theLists() {
        let one = H.words + H.phrases.flatMap { $0.split(separator: " ").map(String.init) } + H.units
        #expect(one.allSatisfy { !$0.isEmpty && $0.unicodeScalars.allSatisfy(("a" ... "z").contains) })
        #expect(Set(H.words).count == H.words.count && H.words.count == 96)
        #expect(H.phrases.count == 13 && H.units.count == 2)
    }

    @Test func aRecord() {
        #expect(H.isHealth(["name": "Drummer", "unit": "BPM"]) && H.isHealth(["name": "BP", "unit": "mm Hg"]))
        #expect(H.isHealth(["name": "Steps", "health": ["metric": "steps"]]))
        #expect(!H.isHealth(["name": "Steps", "health": true]) && !H.isHealth(["name": "Water", "unit": "glasses"]) && !H.isHealth([:]))
        #expect(!H.isHealth(["name": "Strength log", "fields": [["key": "weight", "label": "Weight", "type": "number"]]]), "a form’s columns aren’t read")
        let known = OnboardingPresets.all.values.filter { H.isHealth($0.raw) }.map(\.id).sorted()
        #expect(known == [
            "athlete-rhr", "gen-mood", "gen-sleep", "health-medication", "health-pressure", "health-symptoms", "health-vitamins",
            "health-weight", "less-alcohol", "less-smoking", "mind-therapy",
        ])
    }

    @Test func aDraft() {
        func draft(_ name: String, unit: String? = nil) -> TrackerDraft {
            var d = FormsFixture.pick(.amount)
            d.name = name
            d.config.unit = unit
            return d
        }
        #expect(H.isHealth(draft("Sleep")) && H.isHealth(draft("Rest", unit: "bpm")) && !H.isHealth(draft("Water")) && !H.isHealth(.empty))
        #expect(H.isHealth(FormsFixture.pick(.health)), "whatever is linked to Apple Health")
    }

    // MARK: The account's default

    @Test func whatNewOnesStartAs() {
        #expect(H.startsAs(nil) == .public && H.startsAs([:]) == .public && H.startsAs(["defaultVisibility": "public"]) == .public)
        #expect(H.startsAs(["defaultVisibility": "unlisted"]) == .unlisted && H.startsAs(["defaultVisibility": "later"]) == .unlisted)
        #expect(H.startsAs(["inPrivateSpace": true]) == .unlisted && H.startsAs(["inPrivateSpace": true, "defaultVisibility": "public"]) == .public, "one kept where it can't be read is never taken for Public")
        #expect(H.startsAs(nil, known: false) == .unlisted && H.startsAs([:], known: false) == .public, "one not read is never taken for Public")
    }

    // MARK: A workout's heart rate

    static let run: JSONObject = ["name": "Running", "entryMode": "workout", "sport": "run",
                                  "fields": .array(Workout.workoutColumns(Workout.sportEntry("run")).map(JSONValue.object))]

    private func columns(_ record: JSONObject) -> [JSONObject] { (record["fields"]?.arrayValue ?? []).compactMap(\.objectValue) }

    @Test func whatIsAsked() {
        var plain = Self.run, cycle = Self.run
        plain["entryMode"] = nil
        cycle["name"] = "Cycle to work"
        #expect(H.hasOpenHeart(Self.run) && !H.hasOpenHeart(plain) && !H.hasOpenHeart([:]))
        #expect(H.asks(Self.run) == .init(heart: true) && H.asks(Self.run, starts: .unlisted) == .init())
        #expect(H.asks(cycle, starts: .unlisted) == .init(tracker: true, heart: true), "one asked about itself may turn out Public")
        #expect(H.asks(["name": "Water"]) == .init() && !H.asks(["name": "Water"]).isAsking)
        #expect(H.asks(["name": "Water"], linked: true) == .init(tracker: true), "Apple Health fills it in here")
        #expect(H.withHeartVisibility(Self.run, .public) == Self.run && H.withHeartVisibility(plain, nil) == plain)
    }

    @Test func answered() {
        let off = H.withHeartVisibility(Self.run, nil)
        #expect(columns(off).filter { $0["visibility"] != nil }.map { [$0["key"], $0["visibility"]] } == [["hr", "unlisted"]])
        #expect(!H.hasOpenHeart(off) && H.withHeartVisibility(off, nil) == off)
        var kept = Self.run
        kept["fields"] = .array(columns(Self.run).map { f in
            var f = f
            if f["key"] == "hr" { f["visibility"] = "private" }
            return .object(f)
        })
        #expect(H.withHeartVisibility(kept, nil) == kept, "a private one stays private")
    }

    // MARK: Before a copy

    @Test func aCopyAsks() throws {
        #expect(WhoCanSeeAsk(["name": "Water"], name: "Water", starts: .public, action: "Duplicate") == nil)
        var ask = try #require(WhoCanSeeAsk(["name": "Sleep"], name: "Sleep copy", starts: .public, action: "Duplicate"))
        #expect(ask.title == "Who can see Sleep copy?" && ask.answer == nil && !ask.asksHeart && ask.action == "Duplicate")
        ask.visibility = .public
        #expect(ask.answer == .init(visibility: .public))

        var run = try #require(WhoCanSeeAsk(Self.run, name: "Running", starts: .public, action: "Track this too"))
        #expect(run.title == "Who can see Running’s heart rate?" && run.asksHeart && run.answer == nil)
        run.heart = .unlisted
        #expect(run.answer == .init(visibility: .public, heart: .unlisted))
        #expect(WhoCanSeeAsk(Self.run, name: "Running", starts: .unlisted, action: "Track this too") == nil)

        // Both: heart rate only while the copy is Public.
        var both = try #require(WhoCanSeeAsk(Self.run, name: "", starts: .unlisted, linked: true, action: "Duplicate"))
        #expect(both.title == "Who can see this tracker?" && !both.asksHeart)
        both.visibility = .public
        #expect(both.asksHeart && both.answer == nil)
        both.heart = .public
        #expect(both.answer == .init(visibility: .public, heart: .public))
        both.visibility = .unlisted
        #expect(!both.asksHeart && both.answer == .init(visibility: .unlisted))
    }

    // MARK: The words

    @Test func whatIsStillToBePicked() {
        #expect(H.pickEachWords([]) == "" && H.pickEachWords(["Sleep"]) == "Pick who can see Sleep to go on.")
        #expect(H.pickEachWords(["Sleep", "Mood"]) == "Pick who can see Sleep and Mood to go on.")
        #expect(H.pickEachWords(["Sleep", "Mood", "Weight"]) == "Pick who can see each one to go on.")
        #expect(H.pickHeartWords("Average heart rate") == "Pick who can see average heart rate to continue")
    }
}
