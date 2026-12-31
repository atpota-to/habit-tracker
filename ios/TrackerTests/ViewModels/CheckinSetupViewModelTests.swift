// A check-in's setup at work over the sample account
// (docs/ios/port/11-screens-home-checkin.md §7): what a save writes and where,
// what stops one, the reminder switch, and a delete.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct CheckinSetupViewModelTests {
    private struct App {
        let container: AppContainer
        let system: PreviewNotifications

        func setup(_ id: String) -> CheckinSetupViewModel {
            let c = container
            let model = CheckinSetupViewModel(id: id, store: c.store, device: c.device, sync: c.sync, toasts: c.toasts,
                                              reminders: c.reminders, clock: c.clock)
            model.read()
            return model
        }

        @MainActor var said: [String] { container.toasts.toasts.map(\.message) }
        func kept(_ id: String) -> CheckinDef? {
            container.store.checkins.map { CheckinsValue(raw: $0.value) }?.checkins?.first { $0.id == id }
        }
    }

    private func launch(_ words: String) async throws -> App {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let system = PreviewNotifications(arguments.push)
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone), notifications: system)
        await container.start()
        try await wait { container.store.loadedAt != nil }
        await container.reminderSync.sync()
        return App(container: container, system: system)
    }

    private func wait(_ isDone: () -> Bool) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone())
    }

    @Test func savesEachPartWhereItGoes() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening")
        #expect(model.title == "Evening check-in" && model.state.status == .ready && !model.state.dirty)
        let first = try #require(model.state.draft?.trackers.first)
        model.edit { draft in
            draft.name = " Night "
            draft.times = ["21:15"]
            draft.days = [1, 2, 3, 4, 5]
            draft.prompts[first] = "How far today?"
        }
        #expect(model.state.dirty)
        #expect(await model.save())
        let kept = try #require(app.kept("evening"))
        #expect(kept.name == "Night" && kept.schedule?.days == [1, 2, 3, 4, 5] && kept.schedule?.count == 1)
        // The time stays on this device.
        #expect(kept.raw.description.contains("21:15") == false)
        #expect(app.container.device.settings(for: "evening").times == ["21:15"])
        #expect(app.container.device.settings(for: "evening").remind == true)
        #expect(app.container.store.tracker(byUri: first)?.value["prompt"] == "How far today?")
        #expect(app.said == ["Saved the Night check-in."])
        #expect(!model.state.dirty && !model.state.saving)
        // And the reminders move with it.
        try await wait { app.container.reminders.waiting.contains("checkin.evening.2026-10-19.1") }
        await app.container.reminderSync.sync()
        let titles = await app.system.waiting().filter { $0.checkinId == "evening" }.map(\.title)
        #expect(!titles.isEmpty && Set(titles) == [Reminders.notificationTitle("Night")])
    }

    @Test func aNewOneSaysWhatIsMissing() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("new")
        #expect(model.title == "New check-in" && model.state.status == .ready)
        #expect(await !model.save())
        #expect(model.stop == CheckinSetupViewModel.Stop(field: "name", turn: 1))
        #expect(model.state.errors == ["name": "Give it a name, like Midday.", "trackers": "Pick at least one tracker to ask about."])
        model.edit { $0.name = "Lunch" }
        #expect(await !model.save())
        #expect(model.stop == CheckinSetupViewModel.Stop(field: "trackers", turn: 2))

        let run = try #require(app.container.store.trackers.first { $0.value["name"] == "Run" })
        model.edit { $0.trackers = [run.uri] }
        #expect(model.state.errors.isEmpty)
        let before = app.container.store.checkins.map { CheckinsValue(raw: $0.value) }?.checkins?.count ?? 0
        #expect(await model.save())
        let list = app.container.store.checkins.map { CheckinsValue(raw: $0.value) }?.checkins ?? []
        #expect(list.count == before + 1 && list.last?.name == "Lunch" && list.last?.trackers == [run.uri])
        #expect(app.said.last == "Created the Lunch check-in.")
    }

    @Test func itsTrackersAndTheirOrder() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening"), alsoIn = model.alsoIn
        func note(_ name: String) -> String? {
            model.choices.first { $0.name == name }.flatMap { CheckinSetupViewModel.note($0, alsoIn: alsoIn[$0.uri]) }
        }
        #expect(model.choices.map(\.name).prefix(3) == ["Garden log", "Kitchen reno", "Meditate"])
        #expect(note("Meditate") == "Also in the Morning check-in" && note("Run") == nil)
        let mood = try #require(model.choices.first { $0.name == "Mood" })
        #expect(CheckinSetupViewModel.note(mood, alsoIn: ["Morning", "Mood"]) == "Also in the Morning and Mood check-ins")
        #expect(CheckinSetupViewModel.note(mood, alsoIn: []) == nil)

        #expect(model.order.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(model.move(model.order[0], by: -1) == nil && !model.state.dirty)
        #expect(model.move(model.order[3], by: -1) == "Run moved up, 3 of 6.")
        #expect(model.move(model.order[0], by: 1) == "Water moved down, 2 of 6.")
        #expect(model.order.map(\.name) == ["Stretch", "Water", "Run", "Mood", "Strength", "Garden log"])
        let stretch = model.order[0].uri, water0 = model.order[1].uri
        #expect(model.drop(stretch, before: water0) == nil)
        #expect(model.drop(water0, before: nil) == "Water moved down, 6 of 6.")
        #expect(model.drop(water0, before: model.order[1].uri) == "Water moved up, 2 of 6.")
        let reading = try #require(model.choices.first { $0.name == "Reading" })
        model.include(reading.uri, true)
        #expect(model.order.last?.name == "Reading" && model.choices.first { $0.name == "Reading" }?.included == true)
        model.include(reading.uri, false)
        #expect(model.order.count == 6)

        // Its own question, over the one it would be asked without it.
        let water = try #require(model.order.first { $0.name == "Water" })
        #expect(model.question(water) == "How many glasses of water today?" && model.defaultQuestion(water) == "How many glasses today?")
        model.edit { $0.prompts[water.uri] = "" }
        #expect(model.question(water).isEmpty)
    }

    @Test func itsTimes() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening")
        #expect(model.state.draft?.times == ["20:30"])
        model.addTime()
        model.addTime()
        #expect(model.state.draft?.times == ["20:30", "07:00", "12:00"] && model.state.draft?.timesCount == 3)
        model.removeTime(at: 0)
        model.removeTime(at: 7)
        #expect(model.state.draft?.times == ["07:00", "12:00"] && model.state.draft?.timesCount == 2)
        #expect(await model.save())
        #expect(app.kept("evening")?.schedule?.count == 2 && app.container.device.settings(for: "evening").times == ["07:00", "12:00"])
    }

    /// Turned on before it is made: the choice waits for the save.
    @Test func aNewOnesReminder() async throws {
        let app = try await launch("-fixture default -push default")
        let model = app.setup("new")
        #expect(model.reminder.row.state == "permission")
        model.remind(true)
        try await wait { model.reminder.row.state == "pending" }
        #expect(app.container.reminders.permission == .granted)
        let run = try #require(app.container.store.trackers.first { $0.value["name"] == "Run" })
        model.edit { draft in
            draft.trackers = [run.uri]
            draft.name = "Lunch"
            draft.times = ["12:30"]
        }
        #expect(await model.save())
        let id = try #require(app.container.store.checkins.map { CheckinsValue(raw: $0.value) }?.checkins?.last?.id)
        #expect(app.container.device.settings(for: id).remind == true)
        try await wait { app.container.reminders.waiting.contains { $0.hasPrefix("checkin.\(id).") } }
    }

    @Test func theSwitchIsAtOnceForTheOneSaved() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening")
        #expect(model.reminder.row.state == "on")
        model.remind(false)
        #expect(model.reminder.row.state == "off" && app.container.device.settings(for: "evening").remind != true)
        #expect(!model.state.dirty)
        try await wait { app.container.reminders.waiting.allSatisfy { !$0.hasPrefix("checkin.evening.") } }
        // With the time moved, it waits; undone, it doesn't.
        model.edit { $0.times = ["22:00"] }
        model.remind(true)
        #expect(model.reminder.row.state == "pending" && app.container.device.settings(for: "evening").remind != true)
        model.discard()
        #expect(model.reminder.row.state == "off" && !model.state.dirty)
        model.edit { $0.times = ["22:00"] }
        model.remind(true)
        model.edit { $0.times = ["20:30"] }
        #expect(model.reminder.row.state == "on" && app.container.device.settings(for: "evening").remind == true)
    }

    @Test func blocked() async throws {
        let app = try await launch("-fixture default -push denied")
        let model = app.setup("evening")
        #expect(model.reminder.row.state == "blocked" && model.reminder.row.disabled)
        #expect(model.reminder.row.description == "Notifications are off for this app. Allow them in Settings, then turn this on.")
        model.remind(true)
        #expect(app.container.device.settings(for: "evening").remind != true)
    }

    @Test func deletingTakesItsRemindersToo() async throws {
        let app = try await launch("-fixture default")
        try await wait { app.container.reminders.waiting.contains { $0.hasPrefix("checkin.evening.") } }
        await app.setup("evening").delete()
        #expect(app.kept("evening") == nil && app.said == ["Deleted the Evening check-in."])
        #expect(app.container.device.checkins["evening"] == nil)
        #expect(app.container.reminders.waiting.allSatisfy { $0.hasPrefix("checkin.morning.") })
    }

    /// Deleted on another device while it is being edited: the page says so,
    /// and there is nothing to save it to.
    @Test func goneMeanwhile() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening")
        model.edit { $0.name = "Night" }
        await app.container.store.deleteCheckin("evening")
        #expect(await !model.save())
        #expect(model.state.formError == CheckinSetupState.deleted || model.state.status == .missing)
        #expect(model.stop == nil)
        #expect(app.setup("nowhere").state.status == .missing && app.setup("nowhere").title == "Check-in")
    }

    @Test func followsTheStore() async throws {
        let app = try await launch("-fixture default")
        let model = app.setup("evening")
        let following = Task { await model.keepUp() }
        defer { following.cancel() }
        await app.container.store.updateCheckin("evening", ["name": .set("Dusk")])
        try await wait { model.state.draft?.name == "Dusk" }
        #expect(model.title == "Dusk check-in")
        // An edit of ours holds.
        model.edit { $0.name = "Ours" }
        await app.container.store.updateCheckin("evening", ["name": .set("Theirs")])
        try await wait { model.title == "Theirs check-in" }
        #expect(model.state.draft?.name == "Ours")
    }
}
