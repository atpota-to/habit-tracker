import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthPastProbeTests {
    @Test func probeCost() async throws {
        let t = HealthPastPassTests()
        let steps = t.link("steps", "steps", .read, .all, copiesFrom: HealthWorld.today, pastFrom: HealthHistory.dawn)
        var days: [String: Double] = [:]
        for i in 0 ..< 3650 { days[HealthPastPassTests.day(-i)] = Double(i + 1) }
        t.w.health.set("steps", days)
        await t.world.signInThenOffline()
        await t.pass()
        let store = t.store, clock = ContinuousClock()
        print("PROBE shown \(store.readEntries(for: steps.uri).count) past \(String(describing: store.healthStanding(steps).past))")
        print("PROBE queued \(t.queued(steps).count) stored \(t.stored(steps).count) landed \(t.landed.count) done \(String(describing: t.copy(steps)?.pastDone)) online \(t.world.network.isOnline)")
        let linkedNow = try #require(store.healthLinked(steps)), agreed = try #require(t.copy(steps))
        print("PROBE counts", store.countPastToCopy(linkedNow, agreed), store.pastToCopy(linkedNow, agreed, limit: .max).count, store.queuedPast(of: steps.uri).count)
        for _ in 0 ..< 3 { print("PROBE standing", clock.measure { _ = store.healthStanding(steps) }) }
        print("PROBE read", clock.measure { _ = store.readEntries(for: steps.uri) })
        let linked = try #require(store.healthLinked(steps))
        print("PROBE pastStanding", clock.measure { _ = store.pastStanding(linked) })
    }
}
