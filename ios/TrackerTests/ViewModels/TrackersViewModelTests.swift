// The Trackers tab over the store (docs/ios/port/12-screens-trackers.md §2, §4;
// `Trackers.jsx`, `TrackerListRow.jsx`, `Board.jsx`, `BoardTile.jsx`,
// `useOneTap.js`): what it puts together, how a tile is laid out, and what each
// one-tap action writes. The figures and words are TrackerKit's, tested there;
// the ones here are the spec's and the web's own fixture's at 20:20 on 18
// October 2026.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct TrackersViewModelTests {
    /// The fixture's account and the tab over it.
    @MainActor final class Desk {
        let container: AppContainer
        let tab: TrackersViewModel
        let oneTap: OneTapViewModel

        var store: TrackerStore { container.store }
        var now: Date { container.clock.now() }
        var toasts: [String] { container.toasts.toasts.filter { !$0.leaving }.map(\.message) }
        var sheet: OverlayPayload? { container.router.overlays.presented?.payload }

        convenience init(_ variant: String = "default", _ more: String...) async throws { try await self.init(variant, more) }

        init(_ variant: String, _ more: [String]) async throws {
            let words = ["Tracker", "-fixture", variant, "-now", "2026-10-18T20:20"] + more
            let arguments = try #require(try PreviewArguments(launch: words))
            container = AppContainer.preview(
                try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            tab = TrackersViewModel(
                store: container.store, sync: container.sync, device: container.device, router: container.router,
                clock: container.clock)
            oneTap = OneTapViewModel(
                store: container.store, clocks: container.clocks, router: container.router, clock: container.clock)
            await container.start()
            try await until { self.store.loadedAt != nil }
            // The root view's, which isn't up here.
            container.router.gate(.ready)
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(store.trackers.first { $0.tracker.name == name }) }
        func tap(_ name: String) throws -> OneTapAction { try #require(oneTap.action(for: try tracker(name), now: now)) }
        func press(_ name: String) throws { oneTap.press(try tap(name), on: try tracker(name)) }

        func reading(_ name: String) throws -> String { tab.words(tab.facts(try tracker(name), now: now), now: now).reading }
        func lines(_ name: String) throws -> [String] {
            (tab.words(tab.facts(try tracker(name), now: now), now: now).details?.lines ?? []).map {
                "\($0.label) \($0.text)" + ($0.target.map { " · \($0)" } ?? "")
            }
        }

        func until(_ done: () -> Bool) async throws {
            for _ in 0..<1000 where !done() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(done())
        }
    }

    private func names(_ group: BoardGroup) -> [String] { group.trackers.map(\.tracker.name) }

    // MARK: The list

    /// It opens grouped by area (web D-53, C-320): the fixture's two areas,
    /// nothing folded, and no check-in named.
    @Test func byAreaUntilYouChoose() async throws {
        let desk = try await Desk()
        #expect(desk.container.router.trackersView.grouping == .folder)
        let list = desk.tab.list(now: desk.now)
        #expect(list.count == "10 trackers" && list.state == nil && list.folded.isEmpty)
        #expect(list.sections.allSatisfy { $0.kind != .checkin })
        #expect(list.sections.first { $0.title == "Body" }.map(names) == ["Run", "Strength", "Stretch", "Water", "Meditate", "Weight", "Mood"])
        #expect(list.sections.first { $0.title == "Home" }.map(names) == ["Garden log", "Kitchen reno", "Reading"])
    }

    /// D4.
    @Test func byCheckin() async throws {
        let desk = try await Desk()
        desk.container.router.trackersView.grouping = .checkin
        let list = desk.tab.list(now: desk.now)
        #expect(list.count == "10 trackers" && list.state == nil && list.notice == nil)
        #expect(list.folded.map(\.title) == ["Morning check-in"] && list.folded.first?.meta == "Done 07:12 · 2")
        #expect(list.folded.first.map(names) == ["Meditate", "Weight"])
        #expect(list.sections.map(\.title) == ["Evening check-in", "Not in a check-in"])
        #expect(list.sections.map(\.meta) == ["20:30 · 6 to go", ""])
        #expect(try desk.reading("Water") == "5 of 8 glasses" && desk.reading("Run") == "14.1 of 20 km this week")
    }

    /// The router holds how it is grouped, the search and the board, so both
    /// views share them.
    @Test func theRoutersStateIsRead() async throws {
        let desk = try await Desk("areas", "-spaces")
        desk.container.router.trackersView.grouping = .folder
        let areas = desk.tab.list(now: desk.now).sections
        #expect(areas.first?.kind == .folder && areas.allSatisfy { $0.state != .done })
        // The private one draws under its area through the area's part.
        #expect(areas.first { $0.title == "Body" }.map(names)?.contains("Resting pulse") == true)
        desk.container.router.trackersView.query = "water"
        #expect(desk.tab.list(now: desk.now).count == "1 match")
        #expect(desk.tab.board(now: desk.now).tiles == [try desk.tracker("Water").uri])
        desk.container.router.trackersView.query = "tuba"
        #expect(desk.tab.board(now: desk.now).content == .noMatch(.noMatch("tuba")))
    }

    /// A search filters the groups that stand; what moves them makes them again.
    @Test func groupsAreKept() async throws {
        let desk = try await Desk()
        let kept = KeptGroups(), router = desk.container.router
        // By check-in, whose groups the minute and this device's Later move.
        router.trackersView.grouping = .checkin
        #expect(desk.tab.list(now: desk.now, in: kept) == desk.tab.list(now: desk.now) && kept.made == 1)
        router.trackersView.query = "wat"
        #expect(desk.tab.list(now: desk.now, in: kept).count == "1 match" && kept.made == 1)
        router.trackersView.query = ""
        #expect(desk.tab.list(now: desk.now.addingTimeInterval(20), in: kept).count == "10 trackers" && kept.made == 1)
        try desk.press("Stretch")
        #expect(desk.tab.list(now: desk.now, in: kept) == desk.tab.list(now: desk.now) && kept.made == 2)
        desk.container.device.setLater("evening", date: "2026-10-18", trackerUri: try desk.tracker("Mood").uri)
        #expect(desk.tab.list(now: desk.now, in: kept) == desk.tab.list(now: desk.now) && kept.made == 3)
        #expect(desk.tab.list(now: desk.now.addingTimeInterval(600), in: kept).sections.first?.title == "Evening check-in" && kept.made == 4)
        router.trackersView.grouping = .folder
        #expect(desk.tab.list(now: desk.now, in: kept) == desk.tab.list(now: desk.now) && kept.made == 5)
    }

    /// Lines reading a private column are left out where it can't be read.
    @Test func metricLines() async throws {
        let desk = try await Desk("private-fields", "-spaces", "off")
        let store = desk.store
        let waiting = try #require(store.trackers.first { store.privatePartsHold(for: $0, entries: store.entries(for: $0.uri)) != nil })
        let reads = TrackerMetrics.metricsOf(waiting).filter { FieldPrivacy.metricReadsPrivate(waiting, $0) }.compactMap(\.label)
        #expect(!reads.isEmpty)
        let shown = try desk.lines(waiting.tracker.name)
        #expect(!shown.contains { line in reads.contains { line.hasPrefix($0) } })
    }

    /// Kept words are the ones a fresh reading gives, and are made again only
    /// when something they read has changed.
    @Test func wordsAreKept() async throws {
        let desk = try await Desk()
        let kept = KeptWords<TrackersViewModel.RowWords>()
        var made = 0
        func words(_ name: String, at now: Date) throws -> String {
            kept.words(for: desk.tab.facts(try desk.tracker(name), now: now)) { facts in
                made += 1
                return desk.tab.words(facts, now: now)
            }.reading
        }
        let now = desk.now
        #expect(try words("Water", at: now) == "5 of 8 glasses")
        #expect(try words("Water", at: now) == "5 of 8 glasses" && made == 1)
        try desk.press("Stretch")
        #expect(try words("Water", at: now) == "5 of 8 glasses" && made == 1, "another tracker's log")
        try desk.press("Water")
        #expect(try words("Water", at: now) == "6 of 8 glasses" && made == 2)
        _ = try words("Water", at: now + 60)
        #expect(made == 3, "a new minute")
        // A project reads the trackers its steps link to.
        _ = try words("Kitchen reno", at: now)
        try desk.press("Water")
        _ = try words("Kitchen reno", at: now)
        #expect(made == 5)
    }

    /// The phone's region changed and nothing else: its units are the account's.
    @Test func keptWordsAreInTheRegionsFigures() async throws {
        let desk = try await Desk("default", "-units", "metric"), clock = Abroad(desk.container.clock), now = desk.now
        let tab = TrackersViewModel(store: desk.store, sync: desk.container.sync, device: desk.container.device, router: desk.container.router, clock: clock)
        let kept = KeptWords<TileModel>()
        func mood() throws -> String { kept.words(for: tab.facts(try desk.tracker("Mood"), now: now)) { tab.tile($0, now: now) }.meta }
        let before = try mood()
        #expect(before.hasPrefix("Average 3.3"))
        try clock.go(to: "Europe/London", locale: "de_DE")
        #expect(try mood() == before.replacing("3.3", with: "3,3"))
    }

    // MARK: One tap (§2.5)

    @Test func tapsThatWriteAtOnce() async throws {
        let desk = try await Desk()
        #expect(try desk.tap("Stretch").pressed == false)
        try desk.press("Stretch")
        #expect(try desk.tap("Stretch").pressed == true)
        try desk.press("Stretch")
        #expect(try desk.tap("Stretch").pressed == false, "undone")
        try desk.press("Water")
        #expect(try desk.reading("Water") == "6 of 8 glasses")
    }

    @Test func theClock() async throws {
        let desk = try await Desk()
        #expect(try desk.tap("Reading").kind == .start)
        try desk.press("Reading")
        #expect(desk.store.runningTimer?.trackerUri == (try desk.tracker("Reading").uri))
        #expect(try desk.tap("Reading").kind == .stop)
        try desk.press("Reading")
        #expect(desk.store.runningTimer == nil)
    }

    @Test func tapsThatOpenSomething() async throws {
        let desk = try await Desk("library")
        try desk.press("Mood")
        guard case .log(let mood, nil, nil, false)? = desk.sheet else { Issue.record("the log sheet"); return }
        #expect(mood == (try desk.tracker("Mood").uri))
        desk.container.router.overlays.closeAll()
        #expect(try desk.tap("Books").ariaLabel == "Add a book to Books")
        try desk.press("Books")
        guard case .library(let books, nil, nil)? = desk.sheet else { Issue.record("the library's sheet"); return }
        #expect(books == (try desk.tracker("Books").uri))
        desk.container.router.overlays.closeAll()
        try desk.press("Kitchen reno")
        let router = desk.container.router
        #expect(desk.sheet == nil && router.path(of: router.selectedTab).last == .tracker(uri: try desk.tracker("Kitchen reno").uri, suffix: nil))
    }

    // MARK: A tile (§4.4, `BoardTile.jsx`)

    private func look(_ model: TileModel, _ phone: Bool) -> BoardTileLook { BoardTileLook(model, phone: phone) }

    @Test func aWeeksAmountTakesThePhonesWidth() {
        let model = TileModel(kind: .bars, value: "14.1", unit: "of 20 km", meta: "This week", metaShort: "Week", note: "5.9 km to go",
                              deskNote: "", caption: "", chart: .quote(text: "a", when: "b"))
        let phone = look(model, true), pad = look(model, false)
        #expect(phone.span == 2 && phone.layout == .row && phone.valueSize == .xl && phone.size == .md && phone.barsHeight == 72)
        #expect(phone.meta == "This week" && phone.note == "5.9 km to go" && phone.caption == nil)
        #expect(pad.span == 1 && pad.layout == .column && pad.valueSize == .md && pad.size == .lg && pad.barsHeight == 52)
        #expect(pad.meta == "Week" && pad.note == nil, "its figure and its bars say it")
    }

    @Test func aRatingIsWideAndAsTallAsItsLine() {
        let model = TileModel(kind: .line, meta: "Average 3.3 · not rated today", metaShort: "Average 3.3")
        #expect(look(model, true).span == 2 && look(model, true).size == .auto && look(model, true).layout == .column)
        #expect(look(model, true).meta == "Average 3.3 · not rated today" && look(model, false).meta == "Average 3.3")
    }

    @Test func aHalfTileHasAFigureOrAChart() {
        let compact = TileCompact(value: "2", unit: "of 3 this week", caption: "Last session yesterday")
        let model = TileModel(kind: .session, meta: "2 of 3 this week", chart: .session(when: "Yesterday", rows: ["Squat"]), compact: compact)
        let phone = look(model, true), pad = look(model, false)
        #expect(phone.meta == nil && phone.value == "2" && phone.unit == "of 3 this week" && phone.caption == "Last session yesterday")
        #expect(phone.chart == nil && phone.span == 1 && phone.size == .md)
        #expect(pad.meta == "2 of 3 this week" && pad.value == nil && pad.caption == nil && pad.chart != nil)
    }

    @Test func howLargeTheFigureIs() {
        #expect(look(TileModel(kind: .boxes, value: "13"), true).valueSize == .lg)
        #expect(look(TileModel(kind: .text, value: "1,234.5"), true).valueSize == .sm)
        #expect(look(TileModel(kind: .text, value: "12h 30"), false).valueSize == .md)
        #expect(look(TileModel(kind: .bars, value: "1,234.5"), false).valueSize == .sm)
    }
}
