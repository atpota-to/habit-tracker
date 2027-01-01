// Onboarding: when first run opens, and the suggestions it groups and seeds
// (docs/ios/port/05-utils-trackers.md §2.30, §5.13.4;
// scripts/check-social-models.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OnboardingTests {
    @Test func firstRunOpensOnlyForAConfirmedEmptyAccount() {
        let at = Date(timeIntervalSince1970: 1)
        func facts(_ status: LoadStatus? = .ready, loaded: Bool = true, onboardedAt: String? = nil, trackers: Bool = false,
                   folders: Bool = false) -> OnboardingFacts {
            OnboardingFacts(load: LoadFacts(status: status, loadedAt: loaded ? at : nil, settledAt: loaded ? at : nil),
                            onboardedAt: onboardedAt, hasTrackers: trackers, hasFolders: folders)
        }
        #expect(Onboarding.needsOnboarding(facts(), online: true))
        #expect(!Onboarding.needsOnboarding(facts(trackers: true), online: true))
        #expect(!Onboarding.needsOnboarding(facts(folders: true), online: true))
        #expect(!Onboarding.needsOnboarding(facts(onboardedAt: "2026-10-01T08:00:00Z"), online: true))
        #expect(!Onboarding.needsOnboarding(facts(), online: false))
        #expect(!Onboarding.needsOnboarding(facts(loaded: false), online: true))
        for status in [LoadStatus.idle, .loading, .error, nil] {
            #expect(!Onboarding.needsOnboarding(facts(status), online: true))
        }
        // Whether or not a load has confirmed it.
        #expect(Onboarding.looksFirstRun(facts(.idle, loaded: false)))
        #expect(!Onboarding.looksFirstRun(facts(trackers: true)))
    }

    // MARK: Suggestions

    @Test func eachPresetUnderTheFirstThatSuggestsIt() {
        func groups(_ selected: Set<String>, _ essentials: Bool) -> [String] {
            Onboarding.buildGroups(selected, essentials: essentials).map { "\($0.id):\($0.presets.count)" }
        }
        #expect(groups([], false).isEmpty)
        #expect(groups([], true) == ["essentials:5"])
        #expect(groups(["athlete"], false) == ["athlete:10"])
        // The catalogue's order, never the order picked.
        #expect(groups(["athlete", "reader"], true) == ["essentials:5", "athlete:9", "reader:7"])
        #expect(groups(["musiclover", "cinephile", "gamer"], false) == ["cinephile:4", "musiclover:5", "gamer:8"])
        #expect(groups(Set(OnboardingPresets.personas.map(\.id)), true) == [
            "essentials:5", "athlete:9", "health:8", "mind:5", "reader:7", "cinephile:4", "musiclover:5", "writer:6", "artist:7",
            "musician:5", "student:7", "engineer:6", "money:5", "home:6", "parent:7", "gardener:6", "farmer:6", "cook:7", "taster:5",
            "outdoors:5", "pets:4", "gamer:8", "online:6", "less:6",
        ])
        #expect(groups(["nobody"], false).isEmpty)
    }

    @Test func whatIsKeptAndWhichAreasItMakes() {
        let g = Onboarding.buildGroups(["reader", "athlete"], essentials: true)
        let ids = Onboarding.groupPresetIds(g)
        #expect(Set(ids).count == ids.count && ids.count == 21)
        #expect(g[0].presets.contains { $0.id == "gen-sleep" } && !g[1].presets.contains { $0.id == "gen-sleep" })
        #expect(Onboarding.defaultFolderIds(g) == ["essentials", "athlete", "reader"])
        #expect(Onboarding.defaultFolderIds([SuggestionGroup(persona: g[1].persona, presets: [g[1].presets[0]])]).isEmpty)

        let all = Onboarding.folderDefsFor(g, folders: Onboarding.defaultFolderIds(g), enabled: Set(ids))
        #expect(all.map(\.name) == ["Essentials", "Fitness", "Reading"])
        #expect(all.map(\.ids) == g.map { $0.presets.map(\.id) })
        #expect(Onboarding.folderDefsFor(g, folders: ["athlete"], enabled: Set(ids)).map(\.name) == ["Fitness"])
        // One tracker left is no area.
        #expect(Onboarding.folderDefsFor(g, folders: ["athlete"], enabled: [g[1].presets[0].id]).isEmpty)
        #expect(Onboarding.folderDefsFor(g, folders: [], enabled: Set(ids)).isEmpty)
    }

    @Test func whatIsKeptIsMadeOnce() {
        let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!), now = cal.make(2026, 9, 18, 20, 20)
        let g = Onboarding.buildGroups(["reader", "athlete"], essentials: true)
        // One in two groups is made in the first.
        let twice = g + [SuggestionGroup(persona: g[1].persona, presets: g[0].presets)]
        let ids = Onboarding.groupPresetIds(g), enabled = Set(ids).subtracting([ids[1], ids[8]])
        for system in UnitSystem.allCases {
            for groups in [g, twice] {
                let (items, picked) = Onboarding.seedItems(groups, enabled: enabled, now: now, system: system, cal: cal)
                #expect(items.map(\.id) == ids.filter(enabled.contains) && picked.map(\.id) == items.map(\.id))
                for (item, preset) in zip(items, picked) {
                    #expect(item.substrate == preset.substrate)
                    let fields = Drafts.presetFields(preset, now: now, system: system, cal: cal) ?? [:]
                    #expect(item.fields.withoutRowIDs == fields.withoutRowIDs, "\(preset.id)")
                }
            }
        }
        let none = Onboarding.seedItems(g, enabled: [], now: now, system: .metric, cal: cal)
        #expect(none.items.isEmpty && none.picked.isEmpty)
    }
}
