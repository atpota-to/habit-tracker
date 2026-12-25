// Hearing from Apple Health that something changed (docs/ios/port/
// 20-healthkit.md §5.4; 25-health-opt-in.md §4.7, §9.5; 00-conventions.md
// C-41, C-47, C-216).
//
// THEY START BEFORE LAUNCH ENDS, from this device's own files and nothing else:
// the system may have started the app to say one thing, and says it to
// whoever is listening by then. With no tracker linked, HealthKit is never
// touched.
//
// NOTHING IS MISSED AND NOTHING WAITS FOR EVER. Where a type was read up to is
// written down only once what came of it is in the outbox; until then the same
// changes come again. And HealthKit is answered each time, in time, whatever
// became of it: it stops calling an app that three times doesn't.
//
// They follow the file: a tracker linked is watched at once, and the last one
// unlinked, or an account signed out, ends it.

import Foundation
import HealthKit
import Observation
import TrackerKit

@MainActor final class HealthObservers {
    /// How long HealthKit waits for its answer: the system gives a wake about
    /// thirty seconds. The work goes on after it.
    static let patience: Duration = .seconds(20)

    private let kit: any HealthKitStore
    private let device: HealthDeviceStore
    private let overlay: HealthOverlay
    private let anchors: AnchorStore
    private let clock: any StoreClock
    private let log: LogSink
    private let patience: Duration

    /// Brings the store up to date with a change. True once what came of it is
    /// where it belongs, so that it needn't come again.
    var handle: (HealthChange) async -> Bool = { _ in false }
    /// A tracker uses Apple Health here, at launch or from now on.
    var linked: () -> Void = {}
    /// None does any more, of any account.
    var unlinked: () -> Void = {}

    /// The types watched, each with its metrics.
    private(set) var types: [HKSampleType: Set<String>] = [:]
    private var stops: [HKSampleType: @Sendable () -> Void] = [:]
    /// To ask again about when the app is in front: Apple Health was locked,
    /// or the account not read yet.
    private var unread: Set<HKSampleType> = []
    private var changed: Set<HKSampleType> = []
    private var unanswered: [ObserverReply] = []
    private var work: Task<Void, Never>?
    private var watch: Task<Void, Never>?

    init(kit: any HealthKitStore, device: HealthDeviceStore, overlay: HealthOverlay, anchors: AnchorStore, clock: any StoreClock, log: LogSink,
         patience: Duration = HealthObservers.patience) {
        self.kit = kit
        self.device = device
        self.overlay = overlay
        self.anchors = anchors
        self.clock = clock
        self.log = log
        self.patience = patience
    }

    // MARK: What is watched

    /// For `didFinishLaunching`, every time.
    func start() {
        guard watch == nil else { return }
        follow()
        let device = device, overlay = overlay
        watch = Task { [weak self] in
            for await _ in Observations({ Self.linked(device, overlay) }) { self?.follow() }
        }
    }

    /// The app is in front, and the phone unlocked: what couldn't be read, and
    /// what stopped being watched.
    func resume() {
        guard watch != nil else { return }
        follow()
        guard !unread.isEmpty else { return }
        changed.formUnion(unread)
        unread = []
        drain()
    }

    /// Routes are watched from the first time a workout tracker's were read on
    /// this device, which is once they are on and Apple's sheet has asked for
    /// them, until they are turned off.
    private static func linked(_ device: HealthDeviceStore, _ overlay: HealthOverlay) -> HealthLinkRegistry.Linked {
        .init(metrics: device.state.linkedMetrics(), routes: overlay.trackersWithRoutes.contains { device.entry($0)?.syncHere == true })
    }

    /// Watches the types linked now, and no other.
    private func follow() {
        let wanted = HealthLinkRegistry.types(Self.linked(device, overlay)), wasIdle = types.isEmpty
        types = wanted
        guard kit.isAvailable else { return }
        for (type, stop) in stops where wanted[type] == nil {
            stop()
            stops[type] = nil
            unread.remove(type)
            changed.remove(type)
        }
        for type in wanted.keys where stops[type] == nil { observe(type) }
        if wasIdle, !wanted.isEmpty { linked() }
        // A file not read yet says nothing of who is linked.
        guard !device.isHeld else { return }
        letGo(but: Set(wanted.keys))
        if wanted.isEmpty { unlinked() }
    }

    private func observe(_ type: HKSampleType) {
        stops[type] = kit.observe([type]) { [weak self] types, error, ack in
            Task { @MainActor in
                guard let self else { return ack() }
                self.heard(types, error, ack)
            }
        }
        do {
            try anchors.watch(type)
        } catch {
            log(.info, "health: anchors not read yet")
        }
        deliver(type, HealthLinkRegistry.frequency(type))
    }

    /// Types watched before, in this launch or an earlier one.
    private func letGo(but wanted: Set<HKSampleType>) {
        do {
            let gone = try anchors.types().subtracting(wanted.map(\.identifier))
            for type in HealthLinkRegistry.all where gone.contains(type.identifier) { deliver(type, nil) }
            if wanted.isEmpty { try anchors.forget() } else { try anchors.keep(only: Set(wanted.map(\.identifier))) }
        } catch {
            log(.info, "health: anchors not read yet")
        }
    }

    private func deliver(_ type: HKSampleType, _ often: HKUpdateFrequency?) {
        let kit = kit, log = log
        Task {
            do {
                try await kit.setDelivery(of: type, often)
            } catch {
                log(.info, "health: background delivery not set: \(error.localizedDescription)")
            }
        }
    }

    // MARK: What is heard

    private func heard(_ types: Set<HKSampleType>, _ error: (any Error)?, _ ack: ObserverAck) {
        guard error == nil else {
            // It is over with its first error: asked again when the app is in front.
            for type in types { stops.removeValue(forKey: type)?() }
            log(.info, "health: not watching: \(error?.localizedDescription ?? "")")
            return ack()
        }
        let known = types.filter { self.types[$0] != nil }
        guard !known.isEmpty else { return ack() }
        changed.formUnion(known)
        unanswered.append(ObserverReply(ack, within: patience))
        drain()
    }

    /// Reads what changed, one type after another, what comes in meanwhile
    /// included.
    private func drain() {
        guard work == nil else { return }
        work = Task {
            while !changed.isEmpty {
                let types = changed, answers = unanswered
                changed = []
                unanswered = []
                for type in types.sorted(by: { $0.identifier < $1.identifier }) { await read(type) }
                answers.forEach { $0.give() }
            }
            work = nil
        }
    }

    private func read(_ type: HKSampleType) async {
        do {
            let now = clock.now(), cal = clock.cal, change: HealthChange, next: HKQueryAnchor?
            if let anchor = try anchors.anchor(of: type) {
                let changes = try await kit.changes(type, since: anchor)
                next = changes.anchor
                change = HealthChange(changes, of: type, metrics: types[type] ?? [], now: now, cal: cal)
            } else {
                // The first time, only where to go on from: a link reads its
                // tracker's past itself. With nothing lately, the next change
                // is a first time again.
                next = try await kit.anchor(type, from: cal.addingDays(-TrackerStore.healthWindow, to: cal.startOfDay(now)))
                change = HealthChange(metrics: types[type] ?? [], days: nil, isOfRoutes: type == HealthLinkRegistry.routes)
            }
            guard types[type] != nil else { return }
            if !change.isEmpty {
                guard await handle(change) else {
                    if types[type] != nil { unread.insert(type) }
                    return
                }
            }
            guard types[type] != nil, let next else { return }
            try anchors.set(next, of: type)
        } catch {
            if types[type] != nil { unread.insert(type) }
            log(.info, "health: changes not read, tried again later")
        }
    }
}

/// The word HealthKit waits for, given once: when the work is done, or when it
/// has waited long enough.
@MainActor private final class ObserverReply {
    private var ack: ObserverAck?
    private var late: Task<Void, any Error>?

    init(_ ack: ObserverAck, within patience: Duration) {
        self.ack = ack
        late = Task {
            try await Task.sleep(for: patience)
            give()
        }
    }

    func give() {
        late?.cancel()
        late = nil
        ack?()
        ack = nil
    }
}
