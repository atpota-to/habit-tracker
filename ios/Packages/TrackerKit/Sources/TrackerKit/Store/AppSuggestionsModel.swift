// The trackers the account's other apps suggest (D-45), for first run's ideas
// and New tracker's From another app (docs/ios/port/11-screens-home-checkin.md
// §9.1, 12-screens-trackers.md §10.4; `src/hooks/useAppSuggestions.js`).
//
// What was read is the store's, in memory, for five minutes: the two screens
// ask the same thing, and a Back shouldn't read six collections again. A read
// that failed suggests nothing, is never read as "no other apps" (rule 9), and
// is asked again once the device is back online.

import Foundation
import Observation

@MainActor @Observable public final class AppSuggestionsModel {
    public enum Status: Sendable, Hashable { case idle, loading, ready, failed, offline }

    public private(set) var status = Status.idle
    private var found: [FirstRunIdea] = []
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private var reading: Task<Void, Never>?

    public init(_ store: TrackerStore) { self.store = store }

    /// What to offer: what has something recent, less what a live tracker
    /// already counts.
    public var suggestions: [FirstRunIdea] { found.filter { AppSuggestions.tracked($0, store.trackers) == nil } }

    /// Reads them, unless they are known or being read: when the screen opens,
    /// and when the connection is back.
    public func read(online: Bool) {
        guard status != .ready, status != .loading, let did = store.did else { return }
        if let reads = store.otherApps.reads(did, now: store.timers.now) { return show(reads) }
        guard online else {
            status = .offline
            return
        }
        status = .loading
        reading = Task {
            let reads = await store.readOtherApps()
            guard !Task.isCancelled else { return }
            guard store.did == did, let reads else {
                status = .failed
                return
            }
            store.otherApps.keep(reads, did, now: store.timers.now)
            show(reads)
        }
    }

    /// The screen went.
    public func stop() {
        reading?.cancel()
        if status == .loading { status = .idle }
    }

    private func show(_ reads: [String: OtherAppRead]) {
        found = AppSuggestions.suggestions(reads, now: store.clock.now(), cal: store.clock.cal, locale: store.clock.locale)
        status = .ready
    }
}

/// What was last read of an account's other apps, and for how long it is good.
struct OtherAppsKept {
    private var kept: (did: String, at: Duration, reads: [String: OtherAppRead])?

    func reads(_ did: String, now: Duration) -> [String: OtherAppRead]? {
        guard let kept, kept.did == did, now - kept.at < .seconds(300) else { return nil }
        return kept.reads
    }

    mutating func keep(_ reads: [String: OtherAppRead], _ did: String, now: Duration) { kept = (did, now, reads) }
}
