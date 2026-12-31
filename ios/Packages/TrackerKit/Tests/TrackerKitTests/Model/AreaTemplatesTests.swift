// The area templates (docs/ios/port/08-utils-privacy-areas.md §2.5, §3.6,
// vectors §5.5; `src/constants/areaTemplates.js`), with the rules
// `scripts/check-areas.mjs` holds every one to.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AreaTemplatesTests {
    /// §2.5's table: id, name, blurb, persona, presets.
    private static let table: [(String, String, String, String?, String)] = [
        ("athlete", "Training", "Workouts, runs and recovery", "athlete",
         "athlete-workout athlete-timer athlete-run athlete-strength athlete-rhr gen-sleep athlete-race"),
        ("writer", "Writing", "Daily words and drafts", "writer", "writer-daily writer-log writer-wpd writer-words writer-draft"),
        ("artist", "Art", "Practice and finished work", "artist",
         "artist-sketch artist-hours artist-sketchbook artist-series gen-mood"),
        ("engineer", "Engineering", "Shipping and deep work", "engineer",
         "engineer-ship engineer-log engineer-focus-timer engineer-problems engineer-side"),
        ("parent", "Family", "Bedtime stories, dinners and outings", "parent",
         "parent-read parent-dinner parent-outings gen-sleep parent-party"),
        ("student", "Study", "Sessions, books and a term paper", "student",
         "student-study student-hours student-books student-paper gen-sleep"),
        ("gardener", "Garden", "Beds, seedlings and harvest", "gardener",
         "gardener-log gardener-water gardener-seedlings gardener-harvest gardener-beds"),
        ("farmer", "Farm", "Land, animals and seasons", "farmer",
         "farmer-chores farmer-harvest farmer-rain farmer-planting gen-water"),
        ("cook", "Kitchen", "Home cooking and putting food up", "cook",
         "cook-home cook-recipes cook-grocery cook-preserve gen-water"),
        ("musician", "Music", "Practice and recording", "musician",
         "musician-practice musician-timer musician-songs musician-ep"),
        ("reader", "Reading", "Books, pages and progress", "reader",
         "reader-daily reader-shelf reader-progress reader-books reader-timer reader-pages"),
        ("cinephile", "Film and TV", "Watch logs, ratings and a yearly goal", "cinephile", "film-log film-count tv-log gen-mood"),
        ("musiclover", "Listening", "Songs, new artists and albums", "musiclover",
         "music-scrobbles music-artists music-albums gen-mood"),
        ("taster", "Tasting", "Wine and coffee notes", "taster", "wine-journal coffee-cups coffee-log"),
        ("gamer", "Games", "Play, scores and backlog", "gamer", "games-backlog games-score games-playtime"),
        ("running", "Running", "Distance, recovery and race day", nil, "workout-run athlete-rhr gen-sleep athlete-race"),
        ("cycling", "Cycling", "Rides, recovery and bike upkeep", nil, "workout-ride athlete-rhr gen-sleep cycling-maintenance"),
    ]

    @Test func theSeventeen() {
        let table = Self.table.map { id, name, blurb, persona, presets in
            AreaTemplate(id: id, name: name, blurb: blurb, presetIds: presets.split(separator: " ").map(String.init), persona: persona)
        }
        #expect(AreaTemplates.all.count == 17)
        #expect(AreaTemplates.all == table)
    }

    @Test func onePerPersona() {
        let personas = AreaTemplates.all.prefix(OnboardingPresets.personas.count)
        #expect(personas.map(\.id) == OnboardingPresets.personas.map(\.id) && personas.count == 15)
        #expect(personas.allSatisfy { $0.persona == $0.id })
        #expect(personas.map(\.presetIds) == OnboardingPresets.personas.map(\.presetIds))
        #expect(AreaTemplates.areas.count == 15)
        let own = AreaTemplates.all.dropFirst(15)
        #expect(own.map(\.id) == ["running", "cycling"] && own.allSatisfy { $0.persona == nil })
        #expect(!OnboardingPresets.personas.contains { $0.id == "running" || $0.id == "cycling" })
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
        #expect(Set(AreaTemplates.all.map(\.name)).count == 17)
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
