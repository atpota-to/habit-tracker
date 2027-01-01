// The area templates (docs/ios/port/08-utils-privacy-areas.md §2.5, §3.6,
// vectors §5.5; `src/constants/areaTemplates.js`), with the rules
// `scripts/check-areas.mjs` holds every one to.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AreaTemplatesTests {
    /// The names and what each holds, in the groups' order, then the two of
    /// their own (`src/constants/areaTemplates.js`; the members, the starter
    /// ticks and the rest are `ideas.json`'s, in `IdeasCatalogueTests`).
    private static let table: [(String, String, String)] = [
        ("athlete", "Training", "Runs, rides and strength work"),
        ("health", "Health", "Sleep, water, weight and how you feel"),
        ("mind", "Mind", "Mood, meditation and a journal"),
        ("reader", "Reading", "Books, pages and time spent"),
        ("cinephile", "Film and TV", "What you watch, and trips to the cinema"),
        ("musiclover", "Listening", "Songs, new artists and albums"),
        ("writer", "Writing", "Daily words, hours and drafts"),
        ("artist", "Art", "Practice and finished work"),
        ("musician", "Music", "Practice, songs and shows"),
        ("student", "Study", "Sessions, languages and courses"),
        ("engineer", "Work", "Focus time and what shipped"),
        ("money", "Money", "Spending, saving and what renews"),
        ("home", "Home", "Chores, plants and upkeep"),
        ("parent", "Family", "Bedtime stories, dinners and keeping in touch"),
        ("gardener", "Garden", "Beds, seedlings and harvest"),
        ("farmer", "Farm", "Land, animals and seasons"),
        ("cook", "Kitchen", "Home cooking and the food bill"),
        ("taster", "Tasting", "Coffee, wine and eating out"),
        ("outdoors", "Outdoors", "Hikes, nights under canvas and trips"),
        ("pets", "Pets", "Walks, meals and the vet"),
        ("gamer", "Games", "Scorecards, play time and a backlog"),
        ("online", "Online", "Posts, likes and plays that count themselves"),
        ("less", "Cutting back", "Limits, and days without"),
        ("running", "Running", "Distance, recovery and race day"),
        ("cycling", "Cycling", "Rides, recovery and bike upkeep"),
    ]

    @Test func theTwentyFive() {
        #expect(AreaTemplates.all.count == 25)
        #expect(AreaTemplates.all.map { [$0.id, $0.name, $0.blurb] } == Self.table.map { [$0.0, $0.1, $0.2] })
    }

    @Test func onePerGroup() {
        let groups = AreaTemplates.all.prefix(OnboardingPresets.personas.count)
        #expect(groups.map(\.id) == OnboardingPresets.personas.map(\.id) && groups.count == 23)
        #expect(groups.allSatisfy { $0.persona == $0.id })
        #expect(groups.map(\.presetIds) == OnboardingPresets.personas.map(\.presetIds))
        // A few ticked to begin with, the group's own count.
        #expect(groups.map(\.starter) == OnboardingPresets.personas.map { $0.starter ?? 0 })
        #expect(groups.allSatisfy { (2 ... 4).contains($0.starter) && $0.starter < $0.presetIds.count })
        #expect(AreaTemplates.areas.count == 23)
        let own = AreaTemplates.all.dropFirst(23)
        #expect(own.map(\.id) == ["running", "cycling"] && own.allSatisfy { $0.persona == nil && $0.starter == $0.presetIds.count })
        #expect(!OnboardingPresets.personas.contains { $0.id == "running" || $0.id == "cycling" })
    }

    @Test func aStarterIsHeldToItsPresets() {
        func starter(_ n: Int?) -> Int { AreaTemplate(id: "t", name: "T", blurb: "", presetIds: ["a", "b", "c"], starter: n, persona: nil).starter }
        #expect([nil, 0, -1, 2, 3, 9].map(starter) == [3, 3, 3, 2, 3, 3])
    }

    @Test func byId() {
        #expect(AreaTemplates.template("running")?.presetIds == ["workout-run", "athlete-rhr", "gen-sleep", "athlete-race"])
        #expect(AreaTemplates.template("cycling")?.presetIds == ["workout-ride", "athlete-rhr", "gen-sleep", "cycling-maintenance"])
        #expect(AreaTemplates.template("reader")?.name == "Reading")
        for id in [OnboardingPresets.essentials.id, "essentials", "nope", nil, "Reader", ""] { #expect(AreaTemplates.template(id) == nil) }
    }

    /// Named for what it holds, over a blurb that never repeats the name
    /// (spec §7: a row is never restated), with presets that all exist and no
    /// two alike.
    @Test func eachIsPlain() throws {
        func words(_ s: String) -> [Substring] { s.lowercased().split { !($0 >= "a" && $0 <= "z") } }
        #expect(Set(AreaTemplates.all.map(\.name)).count == 25)
        for t in AreaTemplates.all {
            #expect(!t.blurb.isEmpty && !t.blurb.contains("&") && !t.blurb.contains("\u{2014}"), "\(t.id)")
            let blurb = Set(words(t.blurb))
            #expect(!words(t.name).contains { $0.count > 2 && $0 != "and" && blurb.contains($0) }, "\(t.id)")
            let presets = try t.presetIds.map { try #require(OnboardingPresets.preset($0), "\(t.id): \($0)") }
            #expect(Set(presets.map { "\($0.substrate.rawValue):\($0.name.lowercased())" }).count == presets.count, "\(t.id)")
        }
    }

    @Test func whatTheWorkoutsStartFrom() throws {
        let run = try #require(OnboardingPresets.preset("workout-run")), ride = try #require(OnboardingPresets.preset("workout-ride"))
        #expect(run.raw["entryMode"] == "workout" && run.raw["sport"] == "run" && ride.raw["sport"] == "ride")
        let upkeep = try #require(OnboardingPresets.preset("cycling-maintenance"))
        #expect(upkeep.substrate == .list && upkeep.inputMethod == .composer && upkeep.name == "Bike maintenance")
    }
}
