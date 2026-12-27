// Apple Health's parts, put together (docs/ios/port/00-conventions.md §3.15,
// §3.17, C-41; 25-health-opt-in.md §9.7): the one `HKHealthStore`, the source
// and the probe the store asks, the files, and the observers that tell it.

import Foundation
import HealthKit
import TrackerKit
import UIKit

@MainActor final class HealthEngine {
    let kit: any HealthKitStore
    let sync: HealthSync
    let observers: HealthObservers
    /// What the store is built with.
    let health: StoreHealth
    private let store: StoreBox

    /// The store is made after its Apple Health, which asks it one thing.
    private final class StoreBox {
        weak var store: TrackerStore?
    }

    /// - Parameter folder: where this device's files are kept: Application
    ///   Support, never the App Group's, which a widget reads (25 §9.2).
    init(kit: any HealthKitStore, folder: URL, word: DeviceWord, clock: any StoreClock, log: LogSink) {
        HealthDeviceFileStore.clearHalfWritten(in: folder)
        func file(_ name: String) -> HealthDeviceFileStore { HealthDeviceFileStore(name, in: folder) }
        let box = StoreBox()
        let sync = HealthSync(kit: kit, saved: file("health-hashes.plist"), now: { clock.now() }, calendar: { clock.cal }) { uri in
            await box.store?.maySaveToHealth(uri) ?? false
        }
        let device = HealthDeviceStore(file: file("health-device.json"), log: log)
        self.kit = kit
        self.sync = sync
        store = box
        let overlay = HealthOverlay(cacheURL: file("health-overlay.json").url)
        var health = StoreHealth(source: sync, access: HealthAccessProbe(kit: kit), device: device, overlay: overlay,
                             ledger: HealthWorkoutLedgerStore(file: file("health-workouts.json"), log: log), word: word, log: log)
        health.isInFront = { UIApplication.shared.applicationState != .background }
        self.health = health
        observers = HealthObservers(kit: kit, device: device, overlay: overlay, anchors: AnchorStore(file("health-anchors.plist")), clock: clock, log: log)
        observers.unlinked = {
            Task {
                do {
                    try await sync.forgetAllSaved()
                } catch {
                    log(.info, "health: what was saved not forgotten yet")
                }
            }
        }
    }

    static func live(clock: any StoreClock) -> HealthEngine {
        HealthEngine(kit: SystemHealthKitStore(), folder: .applicationSupportDirectory, word: DeviceTraits.word,
                     clock: clock, log: .system("health"))
    }

    /// The system's store, for the modifier that shows Apple's sheet; nil in a
    /// test.
    var system: HKHealthStore? { (kit as? SystemHealthKitStore)?.store }

    /// Whom to ask, and whom to tell.
    func attach(to container: AppContainer) {
        store.store = container.store
        observers.handle = { [weak container] change in
            guard let container else { return false }
            return await BackgroundTasks.healthChanged(change, container)
        }
        observers.linked = { Task { await BackgroundTasks.scheduleHealthRefresh() } }
    }
}
