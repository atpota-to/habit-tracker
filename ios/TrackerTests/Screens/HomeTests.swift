// Home over a sample account (docs/ios/port/11-screens-home-checkin.md §3):
// what the screen holds between drawings, how its column is spaced, and what a
// row's button does. What it says is TrackerKit's `HomeDayTests`.

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct HomeTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt

    /// The app as the launch arguments start it, loaded.
    private func launch(_ words: String) async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: Self.london))
        await container.start()
        try await wait { container.store.loadedAt != nil }
        return container
    }

    /// Waits for `isDone`, at most ten seconds: the machine is shared.
    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    private func facts(_ container: AppContainer) -> HomeFacts {
        HomeFacts(store: container.store, device: container.device, now: container.clock.now(), clock: container.clock)
    }

    private func day(_ container: AppContainer, _ layout: HomeDay.Layout = .phone) -> HomeDay { HomeDay(facts(container), layout: layout) }

    private func model(_ container: AppContainer) -> HomeViewModel { HomeViewModel(container.social, loadErrors: container.loadErrors) }

    // MARK: The day

    /// D1's evening, from the store and this device's own settings.
    @Test func theDayIsReadFromTheStore() async throws {
        let container = try await launch("-fixture default")
        let hero = try #require(day(container).checkins.lead)
        #expect(hero.name == "Evening check-in" && hero.state == .due && hero.toGo == 6)
        #expect(hero.queue.count == 6 && !day(container).soFar.isEmpty)
        let ledger = try #require(day(container, .wide).ledger)
        #expect(!ledger.isEmpty && day(container).ledger == nil, "the week is a table on iPad only")
    }

    /// Behind another place Home reads nothing, and is right the moment it is
    /// back.
    @Test func theDayWaitsBehindAnotherPlace() async throws {
        let container = try await launch("-fixture default"), kept = KeptDay()
        var reads = 0
        func read(_ layout: HomeDay.Layout = .phone, inFront: Bool) -> HomeDay {
            kept.day(layout, inFront: inFront) {
                reads += 1
                return facts(container)
            }
        }
        let first = read(inFront: false)
        #expect(first == day(container) && reads == 1, "there is nothing to stand in for it yet")
        let logged = try #require(container.store.trackers.first { t in t.substrate == .number && first.soFar.contains { $0.uri == t.uri } })
        container.store.clearDay(logged, date: container.clock.cal.dayKey(container.clock.now()))
        #expect(day(container) != first)
        #expect(read(inFront: false) == first && reads == 1)
        #expect(read(.wide, inFront: false) == day(container, .wide) && reads == 2, "a window that changed its layout")
        #expect(read(inFront: true) == day(container) && reads == 3)
        #expect(read(inFront: true) == day(container) && reads == 4, "in front it always looks")
    }

    /// What the day is worked out from is told apart whatever part of it
    /// changed, so a day that is kept is the day.
    @Test func whatMakesAnotherDay() async throws {
        let container = try await launch("-fixture default"), first = facts(container)
        #expect(first == facts(container))
        var others: [HomeFacts] = []
        func other(_ change: (inout HomeFacts) -> Void) {
            var facts = first
            change(&facts)
            others.append(facts)
        }
        let uri = try #require(first.trackers.first?.uri), id = try #require(first.config?.checkins?.first?.id)
        other { $0.config = nil }
        other { $0.records.removeLast() }
        other { $0.trackers.removeLast() }
        other { $0.entriesByTracker[uri] = [] }
        other { $0.devices[id] = CheckinDevice() }
        other { $0.later["\(id)|2026-10-18"] = [uri] }
        other { $0.letGo.insert("\(id)|2026-10-18|1") }
        other { $0.reminding.formSymmetricDifference([id]) }
        other { $0.partsState = PartsState(read: !$0.partsState.read) }
        other { $0.now += 60 }
        other { $0.locale = Locale(identifier: "fr_FR") }
        other { $0.viewer = UnitsViewer(system: $0.viewer.system == .metric ? .imperial : .metric, did: $0.viewer.did) }
        other { $0.shown = [uri] }
        for (n, facts) in others.enumerated() { #expect(facts != first, "\(n)") }
        #expect(first.running == nil)
    }

    /// C-12: a check-in reminds you here while one of its own reminders is
    /// waiting, and notifications are allowed.
    @Test func whichCheckinsRemindYou() async {
        func reminder(_ id: String, _ date: String) -> PlannedReminder {
            PlannedReminder(identifier: "checkin.\(id).\(date).1", fireAt: 1_792_438_200_000, title: "", body: "", threadId: "",
                            userInfo: [:], checkinId: id, date: date, n: 1)
        }
        let allowed = ReminderCenter(system: PreviewNotifications()) { _ in }
        #expect(allowed.reminding.isEmpty)
        await allowed.apply([reminder("evening", "2026-10-19"), reminder("evening", "2026-10-20"), reminder("a.b", "2026-10-19")])
        #expect(allowed.reminding.isEmpty, "the system hasn't said it may")
        await allowed.readPermission()
        #expect(allowed.reminding == ["evening", "a.b"])
    }

    // MARK: Rows

    /// A row pressed stays where it was until Home is opened again, or the day
    /// turns over.
    @Test func aPressedRowStaysInItsList() async throws {
        let container = try await launch("-fixture no-checkins"), model = model(container)
        let today = container.clock.cal.dayKey(container.clock.now())
        let first = try #require(day(container).lists(pins: [:]).todo.first { $0.action?.kind == .toggle || $0.action?.kind == .step })
        model.pin(first.id, in: .todo, on: today)
        model.pin(first.id, in: .done, on: today)
        #expect(model.pins(on: today) == [first.id: .todo], "the first press holds it")
        #expect(day(container).lists(pins: model.pins(on: today)).todo.contains { $0.id == first.id })
        #expect(model.pins(on: "2026-10-19").isEmpty)
        model.beginVisit()
        #expect(model.pins(on: today).isEmpty)
    }

    /// Each tap as the button a row draws.
    @Test func aRowsButton() {
        func button(_ kind: OneTapKind, _ label: String, pressed: Bool? = nil, word: (text: String, ariaLabel: String)? = nil) -> TrackerRowAction {
            TrackerRowAction(OneTapAction(kind: kind, label: label, ariaLabel: "\(label) it", pressed: pressed), word: word) {}
        }
        let toggle = button(.toggle, "Done", pressed: true)
        #expect(toggle.kind == .toggle && toggle.pressed == true && toggle.icon == .check && toggle.text == nil)
        #expect(button(.step, "+1").icon == .plus && button(.step, "+1").text == nil)
        #expect(button(.step, "+5").icon == nil && button(.step, "+5").text == "+5")
        let stop = button(.stop, "Stop")
        #expect(stop.wide && stop.kind == .solid && stop.icon == .stop && stop.text == "Stop")
        #expect(button(.start, "Start").wide && button(.start, "Start").icon == .play)
        #expect(button(.open, "Open").sameAsRow && !button(.sheet, "Log").sameAsRow)
        // A sheet's button says and is named what Trackers' row says (`OneTap.sheetWord`).
        let note = button(.sheet, "Log", word: (text: "Note", ariaLabel: "Add a note to Diary"))
        #expect(note.text == "Note" && note.label == "Add a note to Diary")
        #expect(button(.sheet, "Log").text == "Log" && button(.sheet, "Log").label == "Log it")
    }

    // MARK: Friends

    /// No AppView yet: it says so, and never that nobody logged.
    @Test func friendsAreComingOnline() async throws {
        let container = try await launch("-fixture default"), model = model(container)
        model.appear()
        guard case .quiet(let words) = model.friendsShown(now: container.clock.now()) else {
            Issue.record("\(model.friendsShown(now: container.clock.now()))")
            return
        }
        #expect(!words.isEmpty)
        model.disappear()
    }

    @Test func friendsWhoCheckedInToday() async throws {
        let container = try await launch("-fixture default -social"), model = model(container), now = container.clock.now()
        model.appear()
        try await wait { if case .people = model.friendsShown(now: now) { true } else { false } }
        guard case .people(let people) = model.friendsShown(now: now) else { return }
        #expect(people.contains { $0.name == "Mira Okafor" } && people.allSatisfy { $0.did != container.store.did })
        model.disappear()
    }

    /// Where the AppView fails it is said, and Try again asks it again.
    @Test func friendsThatDidntLoad() async throws {
        let container = try await launch("-fixture default -social error"), model = model(container), now = container.clock.now()
        model.appear()
        try await wait { model.friendsShown(now: now) == .failed }
        #expect(model.friendsShown(now: now, retrying: true) == .failed, "the line stays while the read runs")
        await model.friends.retry()
        #expect(model.friendsShown(now: now) == .failed)
        model.disappear()
    }

    /// The hub's last place: an account's friends are never the next one's.
    @Test func anAccountsFriendsLeaveWithIt() async throws {
        let container = try await launch("-fixture default -social")
        let before = container.social.caches.generation, did = try #require(container.store.did)
        let handler = SocialAccountHandler(container.social)
        await handler.leaving("did:plc:other", .forgotten)
        #expect(container.social.caches.generation == before)
        await handler.leaving(did, .switched)
        #expect(container.social.caches.generation == before + 1)
        #expect(container.hub[.social] is SocialAccountHandler)
    }

    // MARK: Try again

    /// Focus is put somewhere once a press, and never without one.
    @Test func focusAfterTryAgain() async throws {
        let retry = LoadRetry(center: LoadErrorCenter()) {}
        #expect(!retry.takeFocus())
        retry.press()
        try await wait { retry.attempt == 1 }
        #expect(retry.takeFocus())
        #expect(!retry.takeFocus())
    }

    // MARK: The column

    @Test func theSpaceOverEachBlock() {
        let column = HomeColumn()
        #expect(column.gap(before: .hero, after: nil) == 6 && column.gap(before: .section, after: nil) == 0)
        #expect(column.gap(before: .section, after: .section) == 4 && column.gap(before: .section, after: .hero) == 12)
        #expect(column.gap(before: .newWeek, after: .section) == 4 && column.gap(before: .lastNight, after: .section) == 6)
        #expect(column.gap(before: .note, after: .section) == 8 && column.gap(before: .hero, after: .plain) == 12)
    }
}
