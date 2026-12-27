// Pause check-ins over the sample account (docs/ios/port/
// 11-screens-home-checkin.md §6; `Checkins.jsx#PauseAll`).

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct PauseCheckinsViewModelTests {
    /// The sample account is Sunday 18 October 2026, 19:10 in London.
    private func launch() async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let zone = try #require(TimeZone(identifier: "Europe/London"))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: zone), notifications: PreviewNotifications(arguments.push))
        await container.start()
        for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        return container
    }

    private func pausedUntil(_ c: AppContainer) -> String? { c.store.checkins.map { CheckinsValue(raw: $0.value) }?.pausedUntil }

    @Test func pausesAWeekUnlessToldOtherwise() async throws {
        let c = try await launch()
        let model = PauseCheckinsViewModel(store: c.store, toasts: c.toasts, clock: c.clock), now = c.clock.now()
        #expect(c.clock.cal.dayKey(model.day) == "2026-10-25" && c.clock.cal.dayKey(model.firstDay(at: now)) == "2026-10-19")
        #expect(model.pausedLine(at: now) == nil)
        await model.pause()
        // The clocks go back that morning: midnight there is still 23:00 the day before.
        #expect(pausedUntil(c) == "2026-10-24T23:00:00.000Z")
        #expect(model.pausedLine(at: now) == "All of them are paused until Sunday 25 October.")
        #expect(c.toasts.toasts.map(\.message) == ["Check-ins are paused until Sunday 25 October."])

        await model.resume()
        #expect(pausedUntil(c) == nil && model.pausedLine(at: now) == nil && !model.isBusy)
        #expect(c.toasts.toasts.map(\.message).last == "Check-ins are back on.")
    }

    @Test func todayIsTooSoon() async throws {
        let c = try await launch()
        let model = PauseCheckinsViewModel(store: c.store, toasts: c.toasts, clock: c.clock)
        model.day = c.clock.now()
        await model.pause()
        #expect(model.error == "Pick a day after today." && pausedUntil(c) == nil && c.toasts.toasts.isEmpty)
        model.day = model.firstDay(at: c.clock.now())
        #expect(model.error == nil)
        await model.pause()
        #expect(pausedUntil(c) == "2026-10-18T23:00:00.000Z")
    }
}
