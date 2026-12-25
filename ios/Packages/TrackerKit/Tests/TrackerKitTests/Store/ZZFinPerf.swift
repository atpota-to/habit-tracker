// SCRATCH (fin-data), never committed.
import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ZZFinPerf {
    @Test(arguments: [100, 1000, 8000]) func importing(_ n: Int) async {
        let world = await ImportWorld.signedIn()
        world.parts.offline()
        let runs = (1 ... n).map { i in
            let started = ISOTime.string(ms: ImportWorld.ms("1995-01-01T07:00:00.000Z") + Double(i) * 86_400_00) ?? ""
            return ImportWorkout(rkey: WorkoutRoute.importRkey("gpx:\(i)", startedAtMs: ImportWorld.ms(started)), startedAt: started, endedAt: nil,
                                 fields: [["key": "distance", "value": .int(i * 1000)], ["key": "hr", "value": 140]])
        }
        let clock = ContinuousClock()
        let imported = clock.measure { _ = world.store.importWorkouts(world.tracker(ImportWorld.cycling), runs, now: ImportWorld.date("2026-10-20T09:00:00Z")) }
        let row = world.store.entries(for: ImportWorld.cycling)[1]
        let edit = clock.measure { world.store.editRow(world.tracker(ImportWorld.cycling), entry: row, fields: PartsWorld.cells([("distance", 1), ("hr", 99)])) }
        let persist = clock.measure { world.store.persistNow() }
        print("FINPERF \(n): import \(imported) editPrivate \(edit) persistNow \(persist) queue \(world.app.queued.count)")
    }
}
