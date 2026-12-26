// The account's entries with Apple Health's figures among them (docs/ios/port/
// 00-conventions.md §3.17, C-81, C-85, C-209; 25-health-opt-in.md §9.5 step 3).
// The one place the two are put together.
//
// Who reads which: the app's own screens and every goal read
// `effectiveEntriesByTracker`; what can be read without unlocking (widgets,
// intents, Spotlight, the Live Activity) reads `glanceEntriesByTracker`; XP,
// what is saved, sent or exported, and every edit of a row read the stored
// `entriesByTracker`.

import Foundation

public extension TrackerStore {
    /// Which trackers use Apple Health on this device.
    var healthDevice: HealthDeviceStore { health.device }
    var healthOverlay: HealthOverlay { health.overlay }

    /// By tracker URI, each list in entry-time order.
    var effectiveEntriesByTracker: [String: [RepoRecord]] { healthView?.effective ?? entriesByTracker }

    /// The same without a figure of a type that stays on this device: those
    /// trackers' stored entries alone. A workout row has no heart rate or route
    /// of Apple Health's.
    var glanceEntriesByTracker: [String: [RepoRecord]] { healthView?.glance ?? entriesByTracker }

    /// What the log sheet starts from. A day's one figure is typed over the one
    /// shown, so those are the effective ones; a row is edited as it is stored,
    /// without a heart rate that is Apple Health's (C-231).
    var typedEntriesByTracker: [String: [RepoRecord]] {
        guard let view = healthView else { return entriesByTracker }
        var out = entriesByTracker
        for tracker in trackers where tracker.substrate == .number { out[tracker.uri] = view.effective[tracker.uri] }
        return out
    }

    /// `entries(for:)`, with Apple Health's figures.
    func readEntries(for trackerURI: String) -> [RepoRecord] {
        effectiveEntriesByTracker[trackerURI] ?? []
    }
}

extension TrackerStore {
    /// nil when Apple Health shows nothing here: the stored entries are all
    /// there is. Every read touches what it is worked out from, so a view that
    /// drew the last answer is drawn again.
    private var healthView: HealthView? {
        let stored = entriesByTracker, overlay = health.overlay.entriesByTracker, heartRate = health.overlay.heartRate
        guard !overlay.isEmpty || !heartRate.isEmpty else { return nil }
        let trackers = trackers, device = health.device.state, ledger = health.ledger.state
        if let last = lastHealthView, last.revision == entriesRevision, last.overlayRevision == health.overlay.revision,
           last.trackers == trackers, last.device == device, last.ledger == ledger { return last }

        var view = HealthView(revision: entriesRevision, overlayRevision: health.overlay.revision, trackers: trackers, device: device,
                              ledger: ledger, effective: stored, glance: stored)
        for tracker in trackers where overlay[tracker.uri] != nil || heartRate[tracker.uri] != nil {
            let uri = tracker.uri
            guard let linked = healthLinked(tracker), readsHealth(linked) else { continue }
            let from = HealthView.Source(linked: linked, stored: stored[uri] ?? [], overlay: overlay[uri] ?? [],
                                         heartRate: heartRate[uri] ?? [:], ledger: ledger.trackers[uri] ?? .init())
            let rows = lastHealthView?.rows[uri].flatMap { $0.source.isSame(as: from) ? $0 : nil } ?? Self.healthRows(from)
            view.rows[uri] = rows
            view.effective[uri] = rows.effective
            if let glance = rows.glance { view.glance[uri] = glance }
        }
        lastHealthView = view
        return view
    }

    /// One tracker's rows. Ten years of them are worked out again only for what
    /// they came from, never for another tracker's figure (26-health-history.md
    /// §5.1).
    private static func healthRows(_ from: HealthView.Source) -> HealthView.Rows {
        let linked = from.linked
        guard !linked.isWorkout else {
            return .init(source: from,
                         effective: HealthWorkouts.view(stored: from.stored, overlay: from.overlay, heartRate: from.heartRate, ledger: from.ledger),
                         glance: HealthWorkouts.glance(stored: from.stored, overlay: from.overlay, ledger: from.ledger))
        }
        let rows = HealthDerivation.view(stored: from.stored, overlay: from.overlay, of: linked.tracker)
        return .init(source: from, effective: rows,
                     glance: HealthGate.onGlanceSurfaces(link: linked.link, source: linked.source) ? rows : nil)
    }

    // MARK: A tracker's link

    /// The tracker with the link in force for it here; nil when it has none.
    func healthLinked(_ tracker: RepoRecord) -> HealthLinked? {
        let entry = health.device.entry(tracker.uri)
        return HealthGate.effectiveLink(record: tracker.tracker.health, device: entry).map {
            HealthLinked(tracker: tracker, link: $0.link, source: $0.source, entry: entry)
        }
    }

    /// An entry about to be changed, as the tracker holds it rather than as
    /// Apple Health's figures draw it (C-231). nil for one only shown here:
    /// writing it back would put Apple Health's figure in the account.
    func heldEntry(_ entry: RepoRecord, of uri: String) -> RepoRecord? {
        let shown = health.overlay.entriesByTracker[uri]
        guard shown != nil || health.overlay.heartRate[uri] != nil else { return entry }
        if let held = self.entry(entry.rkey, of: uri) { return held }
        return shown?.contains { $0.rkey == entry.rkey } == true ? nil : entry
    }

    /// The same of the store's own copy.
    func healthLinked(_ uri: String) -> HealthLinked? {
        currentTracker(uri).flatMap(healthLinked)
    }

    /// What `HealthGate` asks about a tracker when it reads, saves or copies.
    /// Its counts are only for words.
    func healthFacts(_ tracker: RepoRecord) -> HealthTrackerFacts {
        let reader = Workout.storedSportOf(tracker).flatMap(SportID.init(rawValue:)).flatMap(healthReader)
        return HealthTrackerFacts(tracker: tracker, hasManualEntries: false, copiedCount: 0, reader: reader)
    }

    /// The workout tracker that reads a sport on this device.
    func healthReader(_ sport: SportID) -> RepoRecord? {
        var links: [String: HealthLink] = [:]
        let live = trackers.filter { t in
            guard Workout.storedSportOf(t) == sport.rawValue, !t.tracker.isArchived, let linked = healthLinked(t),
                  linked.entry?.syncHere == true else { return false }
            links[t.uri] = linked.link
            return true
        }
        return HealthWorkouts.reader(sport: sport, trackers: live, links: links).flatMap { uri in live.first { $0.uri == uri } }
    }

    // MARK: What it may do here

    /// `HealthGate.read`: may this device ask Apple Health for its figures?
    func readsHealth(_ linked: HealthLinked) -> Bool {
        let decision = HealthGate.read(link: linked.link, source: linked.source, entry: linked.entry,
                                       tracker: healthFacts(linked.tracker), available: health.isAvailable,
                                       today: clock.cal.dayKey(clock.now()), flags: health.flags)
        if case .read = decision { return true }
        return false
    }

    /// `HealthGate.save`: may an entry of it be saved to Apple Health?
    func savesToHealth(_ linked: HealthLinked, isAuto: Bool) -> Bool {
        guard linked.saves, health.isAvailable, let metric = linked.link.metric else { return false }
        return HealthGate.save(link: linked.link, source: linked.source, entry: linked.entry, tracker: healthFacts(linked.tracker),
                               isAuto: isAuto, status: health.access?.saveStatus([metric]) ?? .notApplicable) == .save
    }

    /// `HealthDeviceEntry.savesHere`, as Apple Health's settings are now.
    func isSaveTaken(_ link: HealthLink) -> Bool {
        guard link.direction == .write || link.direction == .both, health.isAvailable, let metric = link.metric else { return false }
        return switch health.access?.saveStatus([metric]) ?? .notApplicable {
        case .allowed, .notApplicable: true
        case .notDetermined, .denied: false
        }
    }

    /// `HealthGate.publish`, for one day of a tracker, or one workout's: nil when
    /// it isn't to be copied, else whether it is from before the copying began.
    func publishesHealth(_ linked: HealthLinked, _ facts: HealthTrackerFacts, day: String, rkey: String? = nil, _ mode: PublishMode) -> Bool? {
        let decision = HealthGate.publish(link: linked.link, source: linked.source, entry: linked.entry, tracker: facts, day: day,
                                          mode: mode, rkey: rkey, flags: health.flags)
        if case .publish(let backfill) = decision { return backfill }
        return nil
    }
}
