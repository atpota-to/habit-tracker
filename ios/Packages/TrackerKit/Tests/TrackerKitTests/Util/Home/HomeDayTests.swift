// Home as one screen (docs/ios/port/11-screens-home-checkin.md §3.1 to §3.5):
// which state it is in, what each of its parts is given, and the words Home
// itself says. The parts' own vectors are `HomeModelTests`'.

import Foundation
import Testing
@testable import TrackerKit

struct HomeDayTests {
    typealias B = HomeBench

    private func day(_ b: HomeBench, _ layout: HomeDay.Layout = .phone, reminding: Set<String> = [],
                     health: [String: HealthDeviceEntry] = [:], running: RunningClock? = nil, shown: Set<String>? = nil) -> HomeDay {
        HomeDay(HomeFacts(config: b.config, records: b.records, trackers: b.trackers, entriesByTracker: b.entriesByTracker,
                          devices: b.devices, later: b.later, letGo: b.letGo, reminding: reminding, health: health, running: running,
                          partsState: PartsState(read: true), now: b.now, cal: B.cal, locale: B.en, viewer: b.viewer, shown: shown), layout: layout)
    }

    // MARK: Which state

    @Test func theFirstStateThatHoldsWins() {
        let none = HomeCounts(), some = HomeCounts(live: 2), away = HomeCounts(archived: 3)
        func stage(_ status: LoadStatus, _ counts: HomeCounts, before: Bool = true, online: Bool = true) -> HomeStage {
            HomeStage(status: status, counts: counts, loadedBefore: before, online: online)
        }
        #expect(stage(.error, some) == .failed(offline: false))
        #expect(stage(.error, some, online: false) == .failed(offline: true))
        #expect(stage(.loading, some) == .loading)
        #expect(stage(.idle, none, before: false, online: false) == .loading)
        #expect(stage(.ready, none, before: false, online: false) == .notReadYet)
        // Read before, or online: there is really nothing.
        #expect(stage(.ready, none, before: true, online: false) == .firstDay)
        #expect(stage(.ready, none, before: false, online: true) == .firstDay)
        #expect(stage(.ready, away) == .archived(3))
        #expect(stage(.ready, away, before: false, online: false) == .archived(3))
        #expect(stage(.ready, some, before: false, online: false) == .day)
        #expect(stage(.ready, HomeCounts(live: 1, archived: 4)) == .day)
    }

    @Test func friendsWaitForTheAccount() {
        #expect([HomeStage.failed(offline: false), .loading, .notReadYet].allSatisfy { !$0.isSettled })
        #expect([HomeStage.archived(1), .firstDay, .day].allSatisfy { $0.isSettled })
    }

    @Test func countsNameTheLiveProjects() throws {
        let b = try HomeBench()
        let all = HomeCounts(b.trackers)
        #expect(all.live == b.trackers.count && all.archived == 0 && !all.projectsOnly)
        var project = try #require(b.trackers.first)
        project = try RepoRecord(persisted: ["uri": "at://did:plc:me/to.atpota.tracker.project/a", "rkey": "a", "substrate": "project",
                                             "value": ["name": "Garden"]], defaultCollection: "to.atpota.tracker.project", did: "did:plc:me")
        var unnamed = project, away = project
        unnamed.value["name"] = ""
        away.value["archivedAt"] = "2026-10-01T09:00:00.000Z"
        let counts = HomeCounts([project, unnamed, away])
        #expect(counts == HomeCounts(live: 2, archived: 1, projects: ["Garden", "Untitled"]))
        #expect(counts.projectsOnly)
        #expect(!HomeCounts([away]).projectsOnly && !HomeCounts([project, b.trackers[0]]).projectsOnly)
    }

    // MARK: What each layout is given

    @Test func theEveningPhone() throws {
        let b = try HomeBench(), home = day(b)
        #expect(home.checkins == b.change { $0.remindersLive = false }.checkins())
        #expect(home.checkins.lead?.id == home.checkins.hero?.id && home.checkins.later == nil)
        #expect(home.soFar == b.soFar(home.checkins.pending))
        #expect(home.today.all.isEmpty && home.rows.isEmpty && home.ledger == nil)
        #expect(home.newWeek.isEmpty)
    }

    @Test func theEveningPad() throws {
        let b = try HomeBench(), home = day(b, .wide)
        #expect(home.ledger == b.ledger(home.checkins))
        #expect(home.soFar.isEmpty && home.newWeek.isEmpty && home.today.all.isEmpty)
    }

    /// Under a Focus the week's table is the area's, and says so.
    @Test func aFocusesWeek() throws {
        let b = try HomeBench("no-checkins"), run = try b.t("Run").uri, weight = try b.t("Weight")
        let area = try #require(day(b, .wide, shown: [run, weight.uri]).ledger)
        #expect(area.groups.flatMap(\.rows).map(\.id).sorted() == [run, weight.uri].sorted())
        #expect(area.caption == "This area’s trackers, Monday to Sunday")
        #expect(day(b, .wide).ledger?.caption == "Every tracker, Monday to Sunday")
        #expect(day(try HomeBench(), .wide, shown: [run]).ledger?.caption == "This area’s trackers, Monday to Sunday, grouped by check-in")
        // One kept in a space isn't in the table.
        let space = "at://did:plc:x/space/to.atpota.tracker.personal/self", kept = "\(space)/did:plc:x/to.atpota.tracker.number/w"
        let spaced = b.change { $0.trackers.append(TrackerRef(uri: kept, rkey: "w", collection: weight.collection, space: space, value: weight.value)) }
        #expect(day(spaced, .wide, shown: [run, kept]).ledger?.caption == "This area’s trackers outside spaces, Monday to Sunday")
    }

    @Test func aMondayReadsTheWeekOnThePhoneAlone() throws {
        let b = try HomeBench(at: "2026-10-19T07:20")
        #expect(day(b).newWeek == b.newWeek() && !b.newWeek().isEmpty)
        #expect(day(b, .wide).newWeek.isEmpty)
    }

    @Test func withNoCheckinTodaysTrackersTakeOneTap() throws {
        let b = try HomeBench("no-checkins"), home = day(b)
        #expect(home.checkins.lead == nil && home.soFar.isEmpty)
        #expect(home.today == b.today() && !home.today.all.isEmpty)
        let lists = home.lists(pins: [:])
        #expect(lists.todo.map(\.id) == home.today.todo.map(\.uri) && lists.done.map(\.id) == home.today.done.map(\.uri))
        for t in home.today.all {
            let row = try #require(home.rows[t.uri])
            #expect(row.subtitle == b.subtitle(t, b.entriesByTracker[t.uri] ?? []))
            #expect(row.action == OneTap.action(for: t, entries: b.entriesByTracker[t.uri] ?? [], running: nil, device: nil, now: b.now, cal: B.cal, locale: B.en))
        }
        // The week ledger's footnote says who sees what, so the rows don't.
        let wide = day(b, .wide)
        let hidden = try #require(b.trackers.first { $0.value["visibility"] == "unlisted" && home.rows[$0.uri] != nil })
        #expect(home.rows[hidden.uri]?.subtitle.hasSuffix("off your profile") == true)
        #expect(wide.rows[hidden.uri]?.subtitle.contains("off your profile") == false)
    }

    @Test func aPressedRowStaysWhereItWas() throws {
        let home = day(try HomeBench("no-checkins"))
        let first = try #require(home.today.done.first)
        #expect(home.lists(pins: [first.uri: .todo]).todo.contains { $0.id == first.uri })
        #expect(!home.lists(pins: [first.uri: .todo]).done.contains { $0.id == first.uri })
    }

    @Test func aReminderIsPromisedPerCheckin() throws {
        // Past the evening's own time, the next one is tomorrow's.
        var b = try HomeBench(at: "2026-10-18T12:00").only("evening")
        b.devices["evening"]?.remind = true
        let line = { (reminding: Set<String>) in self.day(b, reminding: reminding).checkins.lead?.line ?? self.day(b, reminding: reminding).checkins.upcoming?.line }
        #expect(line(["evening"])?.contains("This device will remind you") == true)
        #expect(line([])?.contains("remind") == false)
        #expect(line(["another"])?.contains("remind") == false)
    }

    // MARK: Its words

    @Test func theQuietCardSaysWhenAndHowMany() throws {
        var c = try #require(HomeBench().checkins().hero)
        c.headline = "Tomorrow at 07:00"
        c.toGo = 2
        #expect(c.laterLine == "Tomorrow at 07:00 · 2 trackers")
        c.toGo = 1
        #expect(c.laterLine == "Tomorrow at 07:00 · 1 tracker")
        #expect(c.startRkey == nil)
        c.catchUp = true
        c.rkey = "evening-2026-10-17-0"
        #expect(c.startRkey == "evening-2026-10-17-0")
    }

    @Test func theNextOneLeadsWhenItCanStartEarlyToday() throws {
        var home = HomeCheckins()
        var c = try #require(HomeBench().checkins().hero)
        (c.today, c.startable) = (false, true)
        home.upcoming = c
        #expect(home.lead == nil && home.later == c && !home.saysPaused)
        (c.today, c.startable) = (true, false)
        home.upcoming = c
        #expect(home.lead == nil && home.later == c)
        c.startable = true
        home.upcoming = c
        #expect(home.lead == c && home.later == nil)
        home.upcoming = nil
        #expect(!home.saysPaused)
        home.allPaused = true
        #expect(home.lead == nil && home.later == nil && home.saysPaused)
    }

    @Test func lettingGoNamesUpToThree() {
        func words(_ names: [String], _ name: String = "Evening check-in") -> String {
            HomeModel.letGoWords(CatchUpCardModel(key: "k", checkinId: "evening", name: name, date: "2026-10-17", reason: .unfinished,
                                                  title: "", text: "", color: .grey, uris: names, names: names))
        }
        #expect(words(["Water"]) == "Let Water go")
        #expect(words(["Water", "Run"]) == "Let Water and Run go")
        #expect(words(["Water", "Run", "Mood"]) == "Let Water, Run and Mood go")
        #expect(words(["Water", "Run", "Mood", "Stretch"]) == "Let last night’s evening check-\u{2060}in go")
        #expect(words([], "") == "Let last night’s check-\u{2060}in go")
        #expect(words([], "ΟΔΟΣ") == "Let last night’s οδος go")
        #expect(JSText.utf8Equal(words([], "A-\u{301}B"), "Let last night’s a-\u{2060}\u{301}b go"))
    }

    @Test func projectsAreNamedUpToThree() {
        #expect(HomeModel.projectsLine(["Garden"]) == "Garden · on Trackers")
        #expect(HomeModel.projectsLine(["Garden", "Book", "Shed"]) == "Garden, Book and Shed · on Trackers")
        #expect(HomeModel.projectsLine(["a", "b", "c", "d"]) == "4 projects · on Trackers")
    }
}
