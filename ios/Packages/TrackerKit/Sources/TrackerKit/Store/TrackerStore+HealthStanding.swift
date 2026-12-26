// How a tracker stands with Apple Health on this device, for the screens that
// say it and change it (docs/ios/port/25-health-opt-in.md §3.3, §4, §5.2, §6):
// the link in force, what its words and its gate are asked with, and what
// Apple Health itself answers.
//
// WHAT NEEDS APPLE HEALTH IS ASKED FOR APART. A standing is read from what is
// in memory, so a view can take one as it draws; whether Apple Health would
// ask again, and what it lets the app save, come after (`healthDeviceFacts`).

import Foundation

/// One tracker and Apple Health, as this device knows them.
public struct HealthStanding: Sendable, Hashable {
    /// The figures this device shows from before today, which a copy may take
    /// too (§4.4).
    public struct Earlier: Sendable, Hashable {
        /// Days, or sessions or workouts where each is an entry of its own.
        public var count: Int
        public var firstDay: String
        /// They go back further than a copy reaches in the background.
        public var isFar: Bool
        /// The first of those days, but for the picked workouts': what
        /// `HealthLinkFlow.firstDayHere` agrees from. nil: there is none.
        public var agreesFrom: String?
        /// The picked workouts among them, by rkey (`HealthLinkFlow.pickedHere`).
        public var picked: Set<String>

        init(count: Int, firstDay: String, isFar: Bool, agreesFrom: String?, picked: Set<String>) {
            self.count = count
            self.firstDay = firstDay
            self.isFar = isFar
            self.agreesFrom = agreesFrom
            self.picked = picked
        }

        /// With no picked workout among them.
        init(count: Int, firstDay: String, isFar: Bool) {
            self.init(count: count, firstDay: firstDay, isFar: isFar, agreesFrom: firstDay, picked: [])
        }
    }

    public var tracker: TrackerRef
    /// The link in force here; nil when it has none.
    public var link: HealthLink?
    public var source: HealthLinkSource?
    /// What this device keeps about it.
    public var entry: HealthDeviceEntry?
    /// With its entries counted, for the words.
    public var facts: HealthTrackerFacts
    /// What it could use while it has no link; `.noOffer` where there is no
    /// Apple Health.
    public var offer: HealthOffer
    /// This device shows a figure of Apple Health's on it, or it holds one
    /// that was copied in.
    public var hasFigures: Bool
    /// A workout tracker's rows from a file or another device, which a stop
    /// leaves where they are.
    public var otherCopies: Int
    public var earlier: Earlier?
    /// How far back it goes here; nil when it reads nothing here.
    public var past: HealthPastStanding?
    /// Its copies from before the day the link copies from; nil when there is
    /// no such day, or none.
    public var pastCopies: HealthPastCopies?
    public var flags: HealthFlags
    public var device: DeviceWord

    /// What the link says it uses, whichever device made it; nil without one.
    public var choice: HealthChoice? {
        link.map { HealthChoice(link: $0, preset: HealthPresets.preset(of: $0, trackerURI: tracker.uri, sport: facts.sport).id) }
    }

    public var isUsedHere: Bool { link != nil && entry?.syncHere == true }

    /// Should its settings have an Apple Health section (§5.1)? Yes with a
    /// link, and where one could be made here.
    public var hasSection: Bool { link != nil || offer != .noOffer }

    /// Figures of Apple Health's show here that may not leave the device.
    public var staysHere: Bool {
        isUsedHere && !HealthGate.mayLeaveDevice(link: link, source: source, flags: flags)
    }

    /// What its page says it counts; nil for one that is logged by hand here,
    /// whether or not that is saved to Apple Health.
    public var counts: String? {
        guard choice?.read == true, let preset else { return nil }
        return HealthWords.countsValue(preset)
    }

    /// Where its figures are, for its page; nil for the same ones.
    public var figures: String? {
        guard let link else { return nil }
        let place = HealthGate.summary(link: link, source: source, entry: entry, tracker: facts, flags: flags).figures
        // Its own figures are on the device that reads them.
        if case .device = place, !isUsedHere { return HealthWords.pageFigures(.copiedElsewhere, device) }
        return HealthWords.pageFigures(place, device)
    }

    /// Under the page's head once Apple Health has been read and there is
    /// nothing in it (§4.7): it won't say whether that is so, or it isn't
    /// shared. nil once a figure shows, and where only some days are shared.
    public var nothingYet: String? {
        guard isUsedHere, choice?.read == true, !hasFigures, entry?.limitedFrom == nil, let preset else { return nil }
        return HealthWords.nothingYet(preset)
    }

    private var preset: HealthPreset? { (choice?.preset).flatMap(HealthPresets.preset) }

    /// In place of posting to Bluesky: why there is nothing to post as it is
    /// logged (§7). nil for one that is logged by hand, a workout tracker with
    /// a link too.
    public var noPosts: String? {
        guard !Connections.hasConnection(tracker), Connections.logsItself(tracker, link: link) else { return nil }
        return HealthWords.noPosts(copies: !staysHere, device)
    }

    /// The note under Export, which says what the file leaves out.
    public func exportNote(_ export: SettingsWords.Export) -> String {
        guard staysHere else { return export.note }
        let left = HealthWords.notInExport(device)
        return facts.hasManualEntries || facts.copiedCount > 0 || export.csv || export.json ? "\(export.note) \(left)" : left
    }

    public func state(_ facts: HealthDeviceFacts) -> HealthLinkState {
        let state = HealthGate.state(link: link, source: source, entry: entry, tracker: self.facts, facts: facts, offer: offer, flags: flags)
        guard case .active(var active) = state else { return state }
        active.past = past
        active.pastCopies = pastCopies
        return .active(active)
    }
}

/// What Apple Health says of some types (§4.6).
public struct HealthAnswer: Sendable, Hashable {
    /// Would it show its own sheet for them?
    public var request: HealthRequestStatus
    public var save: HealthSaveStatus
    /// The first whole day of history it shares, when that is limited.
    public var limitedFrom: String?

    public init(request: HealthRequestStatus = .unknown, save: HealthSaveStatus = .notApplicable, limitedFrom: String? = nil) {
        self.request = request
        self.save = save
        self.limitedFrom = limitedFrom
    }
}

/// What a tracker saved to Apple Health (§4.3).
public struct HealthSaved: Sendable, Hashable {
    /// nil when it couldn't be read.
    public var count: Int?
    public var canRemove: Bool

    public init(count: Int?, canRemove: Bool) {
        self.count = count
        self.canRemove = canRemove
    }
}

public extension TrackerStore {
    /// Is there Apple Health here at all?
    var healthIsAvailable: Bool { health.isAvailable }
    var healthFlags: HealthFlags { health.flags }
    /// What this device is called in a sentence.
    var healthDeviceWord: DeviceWord { health.word }

    /// Every tracker of this account with a link this device knows, its
    /// record's or its own.
    var healthTrackers: [RepoRecord] { trackers.filter { healthLinked($0) != nil } }

    /// The name of the workout tracker that already reads a sport on this
    /// device, which another one then can't.
    func healthReaderName(_ sport: SportID) -> String? { healthReader(sport)?.tracker.name }

    /// A tracker about to be made, as its link's words and its consent have to
    /// know it: what it is and where it goes. It is in nothing yet.
    func healthDraft(_ substrate: Substrate, fields: JSONObject, in destination: CreateTrackerState.Plan.Destination) -> TrackerRef {
        let space: String? = switch destination {
        case .repo: nil
        case .space(let uri): uri
        case .newPersonalSpace: SpaceURI.build(authority: did, type: SpaceType.personal.nsid, skey: "self")
        }
        return record(substrate.collection, "new", fields, space: space)
    }

    func healthStanding(_ tracker: TrackerRef) -> HealthStanding {
        let linked = healthLinked(tracker), stored = entries(for: tracker.uri), copies = copiedFromHealth(tracker), copied = copies.count
        let since = linked?.link.publishFrom ?? linked?.entry?.receipt?.copy?.from
        var facts = healthFacts(tracker)
        facts.copiedCount = copied
        facts.hasManualEntries = stored.contains { !jsTruthy($0.value["auto"]) }
        let reader = facts.hasOtherReader ? facts.readerName : nil
        return HealthStanding(
            tracker: tracker, link: linked?.link, source: linked?.source, entry: linked?.entry ?? health.device.entry(tracker.uri), facts: facts,
            offer: health.isAvailable ? HealthPresets.offer(for: tracker, readerName: reader) : .noOffer,
            hasFigures: linked?.reads == true && (copied > 0 || health.overlay.entriesByTracker[tracker.uri]?.isEmpty == false),
            otherCopies: Workout.isWorkout(tracker) ? stored.count { jsTruthy($0.value["auto"]) } - copied : 0,
            earlier: linked.flatMap { earlier($0, stored: stored) }, past: linked.flatMap(pastStanding),
            pastCopies: since.flatMap { pastCopies(copies, of: tracker.uri, before: $0) },
            flags: health.flags, device: health.word)
    }

    /// One still waiting to be sent isn't made: it is among those left to copy.
    private func pastCopies(_ copies: [RepoRecord], of uri: String, before since: String) -> HealthPastCopies? {
        func day(_ row: RepoRecord) -> String? { row.value["date"]?.stringValue }
        let earlier = copies.filter { day($0).map { Analytics.precedes($0, since) } ?? false }
        guard !earlier.isEmpty else { return nil }
        let waiting = Set(queuedPast(of: uri).map(\.rkey))
        return HealthPastCopies(earlier.lazy.filter { !waiting.contains($0.rkey) }.compactMap(day), before: since)
    }

    /// What this device shows of it from before today that is no entry of the
    /// tracker's yet.
    private func earlier(_ linked: HealthLinked, stored: [RepoRecord]) -> HealthStanding.Earlier? {
        guard linked.reads, linked.entry?.syncHere == true else { return nil }
        let cal = clock.cal, today = cal.dayKey(clock.now()), limit = linked.entry?.limitedFrom ?? "", held = Set(stored.map(\.rkey))
        // Workouts from before its window are here by their keys, and are agreed
        // to by them.
        let start = linked.isWorkout ? healthFirstDay(linked) : ""
        var days: [String] = [], ofWindow: [String] = [], picked: Set<String> = []
        for row in readEntries(for: linked.tracker.uri) {
            guard !held.contains(row.rkey), let day = row.value["date"]?.stringValue, Analytics.precedes(day, today),
                  HealthGate.isOnOrAfter(day, limit) else { continue }
            days.append(day)
            if Analytics.precedes(day, start) { picked.insert(row.rkey) } else { ofWindow.append(day) }
        }
        guard let first = days.min(by: Analytics.precedes) else { return nil }
        let far = CheckinModel(cal: cal).addDays(today, -30).map { Analytics.precedes(first, $0) } ?? false
        return HealthStanding.Earlier(count: days.count, firstDay: first, isFar: linked.isWorkout && far,
                                      agreesFrom: ofWindow.min(by: Analytics.precedes), picked: picked)
    }

    // MARK: What Apple Health says

    /// - Parameters:
    ///   - read: `HealthMetric` ids, as in `save`.
    ///   - workouts: what a workout tracker reads beyond the workout itself.
    func askHealth(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads] = []) async -> HealthAnswer {
        guard health.isAvailable, let access = health.access else { return HealthAnswer() }
        async let request = access.requestStatus(read: read, save: save, workouts: workouts)
        async let limits = access.limitedFrom(read, cal: clock.cal)
        // The latest of them: every type is whole from there.
        let first = await limits.values.max(by: Analytics.precedes)
        return await HealthAnswer(request: request, save: save.isEmpty ? .notApplicable : access.saveStatus(save), limitedFrom: first)
    }

    /// What `HealthStanding.state` needs of Apple Health for a tracker's link.
    func healthDeviceFacts(for tracker: TrackerRef) async -> HealthDeviceFacts {
        let standing = healthStanding(tracker), choice = standing.choice
        guard standing.isUsedHere, let choice, let metric = standing.link?.metric, health.isAvailable else {
            return HealthDeviceFacts(available: health.isAvailable, request: .unknown, save: .notApplicable, hasFigures: standing.hasFigures,
                                     device: health.word)
        }
        let answer = await askHealth(read: choice.read ? [metric] : [], save: choice.save ? [metric] : [],
                                     workouts: standing.facts.reads.map { [$0] } ?? [])
        return HealthDeviceFacts(available: true, request: answer.request, save: answer.save,
                                 hasFigures: healthStanding(tracker).hasFigures, device: health.word)
    }

    /// Of what a workout tracker reads beyond the workout itself, what Apple
    /// Health would still ask for: the explainer names those alone when a
    /// change added them (§4.5).
    func healthReadsUnasked(_ reads: HealthWorkoutReads) async -> HealthWorkoutReads {
        let workout: Set = [HealthMetric.workout.rawValue]
        func isUnasked(_ one: HealthWorkoutReads) async -> Bool { await askHealth(read: workout, save: [], workouts: [one]).request == .shouldRequest }
        var out = HealthWorkoutReads(sport: reads.sport, columns: [], route: false)
        for column in reads.columns where await isUnasked(HealthWorkoutReads(sport: reads.sport, columns: [column], route: false)) {
            out.columns.append(column)
        }
        if reads.route { out.route = await isUnasked(HealthWorkoutReads(sport: reads.sport, columns: [], route: true)) }
        return out
    }

    /// How many entries of a tracker this app saved to Apple Health; nil when
    /// that can't be read.
    func savedToHealth(_ trackerURI: String) async -> Int? {
        guard let source = health.source, let linked = healthLinked(trackerURI), linked.saves else { return 0 }
        return try? await source.saved(for: linked.tracker, link: linked.link).count
    }

    /// The same, and whether it could still take them out.
    func healthSaved(_ trackerURI: String) async -> HealthSaved {
        guard let metric = healthLinked(trackerURI)?.link.metric else { return HealthSaved(count: 0, canRemove: false) }
        async let count = savedToHealth(trackerURI)
        async let status = askHealth(read: [], save: [metric]).save
        return await HealthSaved(count: count, canRemove: status == .allowed)
    }

    /// Does this device show Apple Health's heart rate on a workout that is
    /// logged without one (C-231)? An edit leaves it out, and says so.
    func showsHealthHeartRate(on entry: EntryRef, of trackerURI: String) -> Bool {
        health.overlay.heartRate[trackerURI]?[entry.rkey]?.isEmpty == false
    }

    /// Reads today again for one tracker, and returns once whatever was being
    /// read of it is read: what "nothing yet" is said after (§4.7).
    func readHealth(_ trackerURI: String) async {
        guard healthLinked(trackerURI).map(readsHealth) == true else { return }
        await syncHealth(trackerURI, HealthDue(days: healthDays(1)))
    }
}
