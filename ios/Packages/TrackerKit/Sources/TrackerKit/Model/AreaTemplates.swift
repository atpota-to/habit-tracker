// Area templates (D-27, P8.4, P8.7; docs/ios/port/08-utils-privacy-areas.md
// §2.5, §3.6, vectors §5.5; `src/constants/areaTemplates.js`): a whole area at
// once, its trackers and their order. Each is named for what it holds
// (Training, Writing), never for a person: the catalogue's groups become
// templates one for one, in their order, each keeping its group's presets in
// the group's order (the area's member order). Essentials is a starter set,
// not a what, so it makes no template.

import Foundation

/// A ready area: its name, what it holds and the presets that make it.
public struct AreaTemplate: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    /// What a picker prints under the name: what the area holds, in none of
    /// the name's own words. A persona's blurb is never drawn here.
    public let blurb: String
    /// The catalogue's ids, in the area's member order.
    public let presetIds: [String]
    /// How many of `presetIds`, from the first, New area ticks to begin with
    /// (D-60): a group holds up to ten ideas, which is every tracker an account
    /// may have without supporting the app (D-43), so a template starts with a
    /// few and offers the rest unticked.
    public let starter: Int
    /// The group it came from (its id), so first run can keep to those; nil
    /// for a template of its own (Running, Cycling), all of it ticked.
    public let persona: String?

    public init(id: String, name: String, blurb: String, presetIds: [String], starter: Int? = nil, persona: String?) {
        self.id = id
        self.name = name
        self.blurb = blurb
        self.presetIds = presetIds
        self.starter = Swift.min(starter.flatMap { $0 > 0 ? $0 : nil } ?? presetIds.count, presetIds.count)
        self.persona = persona
    }
}

public enum AreaTemplates {
    /// `AREA_TEMPLATES`: 25, the groups' in their order, then `extra`.
    public static let all: [AreaTemplate] = OnboardingPresets.personas.compactMap { p in
        areas[p.id].map {
            AreaTemplate(id: p.id, name: $0.name, blurb: $0.blurb, presetIds: p.presetIds, starter: p.starter, persona: p.id)
        }
    } + extra

    /// `getAreaTemplate(id)`: the template with this id, or nil.
    public static func template(_ id: String?) -> AreaTemplate? {
        guard let id else { return nil }
        return all.first { JSText.utf8Equal($0.id, id) }
    }

    /// `AREAS`: each group's area, by the group's id.
    static let areas: [String: (name: String, blurb: String)] = [
        "athlete": ("Training", "Runs, rides and strength work"),
        "health": ("Health", "Sleep, water, weight and how you feel"),
        "mind": ("Mind", "Mood, meditation and a journal"),
        "reader": ("Reading", "Books, pages and time spent"),
        "cinephile": ("Film and TV", "What you watch, and trips to the cinema"),
        "musiclover": ("Listening", "Songs, new artists and albums"),
        "writer": ("Writing", "Daily words, hours and drafts"),
        "artist": ("Art", "Practice and finished work"),
        "musician": ("Music", "Practice, songs and shows"),
        "student": ("Study", "Sessions, languages and courses"),
        "engineer": ("Work", "Focus time and what shipped"),
        "money": ("Money", "Spending, saving and what renews"),
        "home": ("Home", "Chores, plants and upkeep"),
        "parent": ("Family", "Bedtime stories, dinners and keeping in touch"),
        "gardener": ("Garden", "Beds, seedlings and harvest"),
        "farmer": ("Farm", "Land, animals and seasons"),
        "cook": ("Kitchen", "Home cooking and the food bill"),
        "taster": ("Tasting", "Coffee, wine and eating out"),
        "outdoors": ("Outdoors", "Hikes, nights under canvas and trips"),
        "pets": ("Pets", "Walks, meals and the vet"),
        "gamer": ("Games", "Scorecards, play time and a backlog"),
        "online": ("Online", "Posts, likes and plays that count themselves"),
        "less": ("Cutting back", "Limits, and days without"),
    ]

    /// `EXTRA`: the templates from no persona, which first run never makes: a
    /// workout with what goes beside it (D-28).
    static let extra: [AreaTemplate] = [
        AreaTemplate(id: "running", name: "Running", blurb: "Distance, recovery and race day",
                     presetIds: ["workout-run", "athlete-rhr", "gen-sleep", "athlete-race"], persona: nil),
        AreaTemplate(id: "cycling", name: "Cycling", blurb: "Rides, recovery and bike upkeep",
                     presetIds: ["workout-ride", "athlete-rhr", "gen-sleep", "cycling-maintenance"], persona: nil),
    ]
}
