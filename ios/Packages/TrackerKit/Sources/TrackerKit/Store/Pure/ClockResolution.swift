// The running clock after a load (docs/ios/port/02-store.md §2.8, vectors
// §5.6; `src/state/trackerStore.js#clockFrom`, `#sameClock`, `#isLocalClock`,
// `#resolveClock`), as a function of what the store held, what the host said
// and this device's own unsent write.
//
// The host's `…timer/self` is the truth across devices, but a load can land
// while a start or stop made here is still on its way: that write wins while
// it is queued, and after it was sent unless the host shows a clock started
// later. A clock on a tracker in a space never goes to the host, so it lives
// on this device alone; when the host shows another, the account has two, the
// later start runs and the earlier one ends where that began.

import Foundation

public struct ClockResolution: Sendable, Hashable {
    /// The clock another one replaced, to be saved as a session ending at
    /// `endedAt`.
    public struct Handoff: Sendable, Hashable {
        public var running: RunningClock
        /// ISO 8601.
        public var endedAt: String

        public init(running: RunningClock, endedAt: String) {
            self.running = running
            self.endedAt = endedAt
        }
    }

    /// What the load read of `…timer/self`.
    public enum Read: Sendable, Hashable {
        /// The read failed: whatever clock is here stands.
        case failed
        /// The host has no clock.
        case absent
        /// The record's value.
        case value(JSONObject)
    }

    /// The clock that runs now.
    public var running: RunningClock?
    public var handoff: Handoff?
    /// Delete the public record: it names a space tracker, or a clock here
    /// started after it.
    public var dropSingleton: Bool

    public init(running: RunningClock?, handoff: Handoff? = nil, dropSingleton: Bool = false) {
        self.running = running
        self.handoff = handoff
        self.dropSingleton = dropSingleton
    }

    /// `clockFrom`: a timer record's clock; nil when it names no tracker.
    public static func clock(from value: JSONObject?) -> RunningClock? {
        guard let value, let tracker = value["tracker"]?.stringValue, !tracker.isEmpty else { return nil }
        func text(_ key: String) -> String? {
            value[key]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
        }
        return RunningClock(trackerUri: tracker, startedAt: value["startedAt"]?.stringValue ?? "",
                            category: text("category"), note: text("note"))
    }

    /// `isLocalClock`: a clock on a tracker in a space, which stays on this
    /// device.
    public static func isLocal(_ clock: RunningClock?) -> Bool {
        SpaceURI.isSpace(clock?.trackerUri)
    }

    /// `sameClock`: the same tracker, started at the same moment.
    public static func same(_ a: RunningClock?, _ b: RunningClock?) -> Bool {
        a?.trackerUri == b?.trackerUri && a?.startedAt == b?.startedAt
    }

    /// - Parameters:
    ///   - held: the clock the store has now.
    ///   - read: what the load read.
    ///   - local: this device's write of `…timer/self` the load must keep
    ///     (`LocalWrites`), if any.
    ///   - changedHere: the clock was started, stopped or edited here since
    ///     the load began (the JS compares its `timerEpoch`).
    public static func resolve(held: RunningClock?, read: Read, local: LocalWrite?, changedHere: Bool,
                               cal: JSCalendar) -> ClockResolution {
        if changedHere { return ClockResolution(running: held) }
        let record: JSONObject?
        switch read {
        case .failed: return ClockResolution(running: held)
        case .absent: record = nil
        case .value(let value): record = value
        }
        // A start no calendar can read compares as false with everything, as
        // the JS's `NaN` does.
        func started(_ clock: RunningClock?) -> Double { JSDate.parseMs(clock?.startedAt, cal: cal) ?? .nan }

        let host = clock(from: record)
        let ours = local.flatMap { $0.op.type == .put ? clock(from: $0.op.record) : nil }
        let oursAt = ours != nil ? started(ours) : Double(local?.op.ts ?? 0)
        let isOurs = local.map { $0.queued || host == nil || same(host, ours) || !(started(host) > oursAt) } ?? false
        let remote = isOurs ? ours : host
        // Written before clocks on space trackers stayed on the device, and it
        // publishes the space's URI.
        let leaked = !isOurs && isLocal(remote)
        guard let mine = isLocal(held) ? held : nil else {
            return ClockResolution(running: remote, dropSingleton: leaked)
        }
        guard let remote, !same(remote, mine) else { return ClockResolution(running: mine, dropSingleton: leaked) }
        if started(remote) >= started(mine) {
            return ClockResolution(running: remote, handoff: Handoff(running: mine, endedAt: remote.startedAt),
                                   dropSingleton: leaked)
        }
        return ClockResolution(running: mine, handoff: Handoff(running: remote, endedAt: mine.startedAt),
                               dropSingleton: true)
    }
}
