// What the Trackers tab says of the web's own preview fixtures (docs/ios/port/
// 12-screens-trackers.md §2.4, §2.5, §3.2, §4.4: the vectors the spec worked out
// with `--variant pace`, `library`, `workouts`, `routes`, `private-fields` and
// `areas` at 20:20 on 18 October 2026, in American dates and metric units).

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct TrackersVectorsTests {
    typealias Desk = TrackersViewModelTests.Desk

    /// The tab over a fixture, its dates written "Oct 8".
    @MainActor struct Spoken {
        let desk: Desk
        let tab: TrackersViewModel

        init(_ variant: String, _ more: String...) async throws {
            desk = try await Desk(variant, more)
            tab = TrackersViewModel(
                store: desk.container.store, sync: desk.container.sync, device: desk.container.device, router: desk.container.router,
                clock: FixedStoreClock(
                    now: desk.now, timeZone: try #require(TimeZone(identifier: "Europe/London")), locale: Locale(identifier: "en_US")))
        }

        func facts(_ name: String, _ change: [String: JSONValue] = [:]) throws -> TrackersViewModel.Facts {
            var tracker = try desk.tracker(name)
            for (key, value) in change { tracker.value[key] = value }
            return tab.facts(tracker, now: desk.now)
        }

        func reading(_ name: String, _ change: [String: JSONValue] = [:]) throws -> String {
            tab.words(try facts(name, change), now: desk.now).reading
        }
        func details(_ name: String) throws -> TrackerRowDetails? { tab.words(try facts(name), now: desk.now).details }
        func lines(_ name: String) throws -> [String] {
            (try details(name)?.lines ?? []).map { "\($0.label) \($0.text)" + ($0.target.map { " · \($0)" } ?? "") }
        }
        func tile(_ name: String, week: TrackersViewState.Week = .this) throws -> TileModel {
            tab.tile(tab.facts(try desk.tracker(name), now: desk.now, week: week), now: desk.now)
        }
    }

    // MARK: A pace (§2.5, §4.4)

    @Test func paces() async throws {
        let on = try await Spoken("pace")
        #expect(try on.reading("Books") == "15 of 24 books · on pace")
        #expect(try on.reading("Sketchbook") == "Last note today · 4 notes behind the pace · off your profile")
        #expect(try on.reading("Films") == "9 of 12 films · past Oct 8")

        let books = try on.tile("Books"), sketchbook = try on.tile("Sketchbook"), films = try on.tile("Films")
        #expect(books.kind == .bars && [books.value, books.unit, books.note] == ["15", "of 24 books", "9 books to go, on pace"])
        #expect(sketchbook.kind == .quote && sketchbook.caption == "4 notes behind the pace")
        #expect(films.kind == .bars && [films.value, films.unit, films.note] == ["9", "of 12 films", "3 films to go, past Oct 8"])
        #expect(films.summary == "Films, 9 of 12 films since Jul 10, 3 films to go, past Oct 8")
    }

    // MARK: Books and Films (§2.5, §4.4)

    @Test func libraries() async throws {
        let on = try await Spoken("library")
        #expect(try on.reading("Books") == "5 books this year" && on.reading("Films") == "9 films this year")
        #expect(try on.reading("Books", ["visibility": "unlisted"]) == "5 books this year · off your profile")
        #expect(try on.reading("Books", ["archivedAt": "2026-10-10T12:00:00.000Z"]) == "Archived Oct 10")

        let books = TileModel(kind: .text, value: "5", unit: "books this year", note: "1 this month",
                              summary: "Books, 5 books this year. 1 this month.")
        #expect(try on.tile("Books") == books && on.tile("Books", week: .last) == books, "the year, whichever week is shown")
        let films = try on.tile("Films")
        #expect([films.value, films.unit, films.note, films.summary]
            == ["9", "films this year", "3 this month", "Films, 9 films this year. 3 this month."])
    }

    // MARK: Workouts (§2.5, §4.4)

    @Test func workouts() async throws {
        let on = try await Spoken("workouts")
        #expect(try on.lines("Running") == ["Pace this month 5:30 /km", "Longest run 21.1 km", "Runs this week 4"])
        func figure(_ name: String) throws -> [String] {
            let tile = try on.tile(name)
            return [tile.value, tile.unit, tile.meta, tile.compact?.value ?? "", tile.compact?.unit ?? "", tile.compact?.caption ?? ""]
        }
        #expect(try figure("Running") == ["27.5", "km", "4 runs this week", "27.5", "km this week", "Last run yesterday"])
        #expect(try figure("Cycling") == ["83.6", "km", "2 rides this week", "83.6", "km this week", "Last ride Friday"])
        #expect(try figure("Pool swims") == ["2,200", "m", "1 swim this week", "2,200", "m this week", "Last swim Wednesday"])
        guard case .session(_, let rows, nil)? = try on.tile("Running").chart else { return #expect(Bool(false), "its last run") }
        #expect(rows.first == "6.1 km · 31:47 · 5:13 /km")
    }

    /// The newest route stands in for the rows; a private one comes from its
    /// part, and where the parts can't be read there is none.
    @Test func routes() async throws {
        func route(_ on: Spoken, _ name: String) throws -> String? {
            if case .session(_, _, let route)? = try on.tile(name).chart { route?.label } else { nil }
        }
        let on = try await Spoken("routes", "-spaces")
        try await on.desk.until { on.desk.store.partsState.read }
        #expect(try route(on, "Running") == "Route of the run yesterday, 6.1 km")
        #expect(try route(on, "Cycling") == "Route of the ride on Friday, 55.6 km")
        let off = try await Spoken("routes", "-spaces", "off")
        #expect(try route(off, "Running") == "Route of the run yesterday, 6.1 km" && route(off, "Cycling") == nil)
    }

    /// The line that reads the private heart rate is left out, and isn't counted
    /// among the ones folded.
    @Test func aPrivateColumnsLine() async throws {
        let off = try await Spoken("private-fields", "-spaces", "off")
        #expect(try off.details("Ride")?.lines.count == 3 && off.details("Ride")?.more == "and 2 more")
    }

    // MARK: Areas (§2.4, §3.2)

    @Test func areasWithAPrivatePart() async throws {
        let on = try await Spoken("areas", "-spaces", "off")
        on.desk.container.router.trackersView.grouping = .folder
        let areas = on.tab.list(now: on.desk.now).sections
        #expect(areas.first { $0.title == "Body" }?.trackers.map(\.tracker.name)
            == ["Run", "Strength", "Stretch", "Water", "Meditate", "Weight", "Mood"])
        #expect(areas.first { $0.title == "Home" }?.trackers.map(\.tracker.name) == ["Garden log", "Kitchen reno", "Reading"])
        #expect(areas.first { $0.title == "Body" }?.meta == "7 trackers" && areas.first { $0.title == "Home" }?.meta == "3 trackers")
    }

    @Test func aTemplateTakesInWhatIsThere() async throws {
        func joins(_ on: Spoken, _ name: String) -> [String] {
            let template = AreaTemplates.all.first { $0.name == name }
            return Areas.templateDraft(template, trackers: on.desk.store.trackers).compactMap(\.description)
        }
        let on = try await Spoken("default")
        for name in ["Farm", "Kitchen"] { #expect(joins(on, name) == ["You have Water: it joins the area."], "\(name)") }
        #expect(joins(on, "Garden") == ["You have Garden log: it joins the area."])
        for name in ["Art", "Film and TV", "Listening"] { #expect(joins(on, name) == ["You have Mood: it joins the area."], "\(name)") }
        let sports = try await Spoken("workouts")
        #expect(joins(sports, "Running").contains("You have Running: it joins the area."))
        #expect(joins(sports, "Cycling").contains("You have Cycling: it joins the area."))
    }
}
