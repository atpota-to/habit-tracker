// The Apple Health screen's rows (docs/ios/port/25-health-opt-in.md §6, §9.4):
// every tracker of this account that uses Apple Health, the ones this device
// syncs and the ones another does, each with a line saying what it reads,
// saves and copies.

import Foundation

public enum HealthReview {
    public struct Row: Sendable, Hashable, Identifiable {
        /// The tracker's AT-URI.
        public var id: String
        public var name: String
        public var label: TrackerLabel?
        /// `HealthWords.reviewLine`.
        public var line: String
        public var here: Bool

        public init(id: String, name: String, label: TrackerLabel?, line: String, here: Bool) {
            self.id = id
            self.name = name
            self.label = label
            self.line = line
            self.here = here
        }
    }

    /// `trackers` are the active account's, `device` the whole file (another
    /// account's entries match none of them), and `facts` what this device
    /// says of each tracker by URI: one not read yet has a line with no status.
    public static func rows(trackers: [TrackerRef], device: HealthDeviceState, facts: [String: HealthDeviceFacts],
                            flags: HealthFlags, words: HealthWords.Context) -> (here: [Row], elsewhere: [Row]) {
        // What reads on this device, once, for the one-reader rule.
        var reading: [String: HealthLink] = [:]
        var names: [String: String] = [:]
        for t in trackers where Workout.storedSportOf(t) != nil {
            guard !t.tracker.isArchived, let entry = device.trackers[t.uri], entry.syncHere,
                  let link = HealthGate.effectiveLink(record: t.tracker.health, device: entry)?.link else { continue }
            reading[t.uri] = link
            names[t.uri] = t.tracker.name
        }
        let live = trackers.filter { reading[$0.uri] != nil }
        let readers = Dictionary(uniqueKeysWithValues: SportID.allCases.map { sport in
            (sport.rawValue, HealthWorkouts.reader(sport: sport, trackers: live, links: reading))
        })

        var here: [Row] = [], elsewhere: [Row] = []
        for t in trackers {
            let entry = device.trackers[t.uri]
            guard let (link, source) = HealthGate.effectiveLink(record: t.tracker.health, device: entry) else { continue }
            var tracker = HealthTrackerFacts(tracker: t, hasManualEntries: false, copiedCount: 0, reader: nil)
            // None for a sport this build doesn't know, which nothing reads.
            tracker.reader = tracker.sport.flatMap { readers[$0] ?? nil }
            tracker.readerName = tracker.hasOtherReader ? tracker.reader.flatMap { names[$0] } : nil
            let isHere = entry?.syncHere == true
            let summary = HealthGate.summary(link: link, source: source, entry: entry, tracker: tracker, flags: flags)
            let state = facts[t.uri].map {
                HealthGate.state(link: link, source: source, entry: entry, tracker: tracker, facts: $0, offer: .noOffer,
                                 flags: flags)
            }
            let status = status(state, summary, tracker, fillsIn: HealthGate.fillsIn(link, tracker), here: isHere)
            let line = HealthWords.reviewLine(summary, status: status, here: isHere, reader: tracker.readerName, words)
            let row = Row(id: t.uri, name: t.tracker.name, label: TrackerLabels.labelOf(t.tracker.color), line: line,
                          here: isHere)
            if isHere { here.append(row) } else { elsewhere.append(row) }
        }
        return (sorted(here), sorted(elsewhere))
    }

    /// The one thing in the way. What the device says needs its facts; the
    /// rest doesn't.
    private static func status(_ state: HealthLinkState?, _ summary: HealthLinkSummary, _ tracker: HealthTrackerFacts,
                               fillsIn: Bool, here: Bool) -> HoldReason? {
        if tracker.archived { return .archived }
        guard here else { return nil }
        if summary.read, !fillsIn { return .notReader }
        switch state {
        case .needsAccess: return .needsAccess
        case .active(let link) where link.saving == .notAllowed: return .notAllowed
        default: break
        }
        if case .waiting = summary.figures { return .widened }
        return nil
    }

    /// By name, then by URI so equal names keep one order.
    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.sorted {
            let order = jsLocaleCompare($0.name, $1.name)
            return order == 0 ? $0.id.utf8.lexicographicallyPrecedes($1.id.utf8) : order < 0
        }
    }

    /// The Apple Health row's value in Settings and on You: every linked
    /// tracker this device knows; nil until the store is ready.
    public static func settingsValue(linkedCount: Int?) -> String? {
        guard let n = linkedCount else { return nil }
        return n == 0 ? "Not used" : HealthWords.count(n, "tracker", "trackers")
    }
}
