// The Apple Health screen, reached from Settings and You (25 §3.4, §6,
// §9.6 Q1, Q2 and W10): every tracker of this account that uses Apple
// Health, those this device syncs first, then those another device does;
// and the row's value that opens it.
//
// The web has no such feature, so nothing here follows a JS file.

public enum HealthReview {
    /// One tracker's row (25 §6).
    public struct Row: Sendable, Hashable, Identifiable {
        /// The tracker's URI.
        public var id: String
        /// Its name as written (`HealthWords.reviewRowLabel` reads one with
        /// none as `This tracker`).
        public var name: String
        /// The label its `RowIcon` wears, nil for none (grey).
        public var label: TrackerLabel?
        /// The subtitle: `HealthWords.reviewLine`.
        public var line: String
        /// This device syncs it: the `On this iPhone` section. Else `On
        /// other devices`, with `Use here`.
        public var here: Bool

        public init(id: String, name: String, label: TrackerLabel?, line: String, here: Bool) {
            self.id = id
            self.name = name
            self.label = label
            self.line = line
            self.here = here
        }
    }

    /// The screen's two sections, each sorted by name. 25 §9.4's sketch
    /// returns a tuple; a tuple is not `Hashable` (00 §6.4 pitfall 6).
    public struct Sections: Sendable, Hashable {
        public var here: [Row]
        public var elsewhere: [Row]

        public init(here: [Row], elsewhere: [Row]) {
            self.here = here
            self.elsewhere = elsewhere
        }

        /// No tracker uses Apple Health: the empty state.
        public var isEmpty: Bool { here.isEmpty && elsewhere.isEmpty }
    }

    /// The rows for this account's trackers: each with a link this device
    /// knows (the record's `health`, or this device's own link for a
    /// sensitive type, `HealthGate.effectiveLink`). One this device syncs
    /// is `here`; a record link this device does not sync (no entry, or one
    /// that does not sync it) is `elsewhere` (Q2).
    ///
    /// Each section is sorted by name with `jsLocaleCompare` (Q1), two of
    /// one name in the order given. `facts` are this device's answers for
    /// each tracker by URI; a tracker with none reads as Apple Health being
    /// there with nothing to say, so its line names no status.
    public static func rows(trackers: [TrackerRef], device: HealthDeviceState, facts: [String: HealthDeviceFacts],
                            flags: HealthFlags, words: HealthWords.Context) -> Sections {
        var here: [Row] = []
        var elsewhere: [Row] = []
        for tracker in trackers {
            let entry = device.trackers[tracker.uri]
            guard let effective = HealthGate.effectiveLink(record: tracker.tracker.health, device: entry) else { continue }
            let archived = jsTruthy(tracker.value["archivedAt"])
            let trackerFacts = HealthTrackerFacts(uri: tracker.uri, exists: true, archived: archived, repo: HealthRepo(space: tracker.spaceURI),
                                                  hasManualEntries: false, copiedCount: 0)
            let deviceFacts = facts[tracker.uri]
                ?? HealthDeviceFacts(available: true, request: .unknown, save: .notApplicable, hasFigures: true, device: words.device)
            let state = HealthGate.state(link: effective.link, source: effective.source, entry: entry, tracker: trackerFacts,
                                         facts: deviceFacts, offer: .noOffer, flags: flags)
            let syncsHere = entry?.syncHere == true
            guard let (summary, status) = line(of: state, archived: archived) else { continue }
            let row = Row(id: tracker.uri, name: tracker.tracker.name, label: TrackerLabels.labelOf(tracker),
                          line: HealthWords.reviewLine(summary, status: status, here: syncsHere, words), here: syncsHere)
            if syncsHere { here.append(row) } else { elsewhere.append(row) }
        }
        return Sections(here: sorted(here), elsewhere: sorted(elsewhere))
    }

    /// The `appleHealth` row's value (25 §3.4, W10): `Not used`, `1
    /// tracker`, `3 trackers`, and nil while the store is not ready.
    public static func settingsValue(linkedCount: Int?) -> String? {
        HealthWords.settingsValue(linkedCount: linkedCount)
    }

    /// The count behind it (25 §3.4): every tracker of this account with a
    /// link this device knows, the record links (from any device) and this
    /// device's own links.
    public static func linkedCount(trackers: [TrackerRef], device: HealthDeviceState) -> Int {
        trackers.count { HealthGate.effectiveLink(record: $0.tracker.health, device: device.trackers[$0.uri]) != nil }
    }

    /// A state's summary and the status its line adds: Apple Health would
    /// ask again, saving is not allowed, or the tracker is archived. nil
    /// for a tracker with no link.
    private static func line(of state: HealthLinkState, archived: Bool) -> (HealthLinkSummary, HoldReason?)? {
        switch state {
        case .notLinked: return nil
        case .needsAccess(let s): return (s, .needsAccess)
        case .paused(let s): return (s, .archived)
        case .active(let link): return (link.summary, link.saving == .notAllowed ? .notAllowed : nil)
        // Another device syncs it: an archived tracker is paused there too.
        case .elsewhere(let s), .unavailableHere(let s): return (s, archived ? .archived : nil)
        }
    }

    private static func sorted(_ rows: [Row]) -> [Row] {
        rows.stableSorted { jsLocaleCompare($0.name, $1.name) < 0 }
    }
}
