// What someone logged here, saved to Apple Health (docs/ios/port/
// 20-healthkit.md §6, §7.2 invariants 1 to 5; 25-health-opt-in.md §2.3, I-45).
//
// ONE SAMPLE FOR ONE THING LOGGED. Each has an identifier made of what it is
// of, a tracker's day or an entry, so a later save replaces it and never adds
// a second.
//
// ONLY WHAT SOMEONE LOGGED. An `auto` entry is Apple Health's own figure or
// another app's record: saved back, it would come round again as input.
//
// A TIME IS NEVER MADE UP WHERE IT MEANS SOMETHING. A session is saved from
// when it started until it ended. A day's figure, which has no time of its
// own, is saved at the moment it was logged, or at midday of a day gone by.

import Foundation
import HealthKit
import TrackerKit

extension HealthSync {
    /// One sample each is saved for a day's brushings, and nobody brushes more.
    private static let mostCounted = 50

    /// Sessions shorter than this never were one.
    private static let shortest: TimeInterval = 1

    // MARK: Saving

    func save(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink, editedAt: Date) async throws {
        guard !jsTruthy(entry.value["auto"]) else { return }
        let metric = try writable(link, of: tracker)
        switch tracker.substrate {
        case .number: try await saveDay(entry, metric, tracker, link, editedAt)
        case .time: try await saveSession(entry, metric, tracker, link, editedAt)
        default: throw HealthSyncError.notWritable
        }
    }

    /// The metric, if the app ever saves it: never a sensitive one, whatever a
    /// link says.
    private func writable(_ link: HealthLink, of tracker: TrackerRef) throws -> HealthMetric {
        let metric = try metric(link, of: tracker)
        guard HealthPolicy.maySave(metric.rawValue) else { throw HealthSyncError.notWritable }
        return metric
    }

    /// The last question before a save, with no wait between the two.
    private func gated(_ tracker: TrackerRef) async throws {
        guard await maySave(tracker.uri) else { throw HealthSyncError.notAllowed }
    }

    private func metadata(_ syncID: String, _ version: Int, _ tracker: TrackerRef, _ entry: EntryRef?) -> HealthMetadata {
        HealthMetadata(syncID: syncID, version: version, trackerURI: tracker.uri, entryURI: entry?.uri,
                       timeZone: calendar().timeZone.identifier)
    }

    // MARK: A day's figure

    private func saveDay(_ entry: EntryRef, _ metric: HealthMetric, _ tracker: TrackerRef, _ link: HealthLink, _ editedAt: Date) async throws {
        let cal = calendar()
        guard let day = entry.value["date"]?.stringValue.flatMap({ HealthDay($0, cal) }), let stored = entry.entry.value else { return }
        guard stored > 0 else { return try await deleteDay(day.key, metric, tracker) }
        let id = HealthSyncID.day(trackerURI: tracker.uri, day: day.key)
        let hash = Self.hash([metric.rawValue, String(stored), entry.value["createdAt"]?.stringValue ?? ""])
        guard try !wasSaved(id, hash) else { return }
        // A day typed through is in no entry (20 §7.2): the sample is all there is.
        let of = link.direction == .both ? nil : entry

        if metric == .toothbrushing {
            let count = tracker.tracker.inputMethod == .toggle ? 1 : stored
            guard count <= Self.mostCounted else { throw HealthSyncError.tooMany }
            let at = logged(on: day, entry, editedAt, cal) ?? day.midday, type = HKCategoryType(.toothbrushingEvent)
            let version = try version(id, editedAt), ids = Self.dayIDs(id).prefix(count)
            try await gated(tracker)
            try await kit.save(ids.map {
                HKCategorySample(type: type, value: HKCategoryValue.notApplicable.rawValue, start: at, end: at,
                                 metadata: metadata($0, version, tracker, of).dictionary)
            })
            let gone = Array(Self.dayIDs(id).dropFirst(count))
            if !gone.isEmpty { _ = try await kit.delete(HealthQuery(type: type, savedFor: tracker.uri, syncIDs: gone)) }
            return try noteSaved(id, hash, version: version, tracker: tracker.uri)
        }

        guard let type = metric.quantityType else { throw HealthSyncError.notQuantity }
        let unit = try HealthFigureUnit.of(metric, for: tracker)
        let figure = fromStored(stored, scale: Units.measureOf(FigureHolder(tracker))?.scale ?? tracker.tracker.effectiveScale)
        let logged = logged(on: day, entry, editedAt, cal)
        var at = logged ?? day.midday
        if logged == nil, HealthDerivation.aggregation(link) == .latest {
            // A day gone by, whose figure is its last one: what is typed is
            // that, so it goes after what the scale said that evening.
            let that = try await shared(HealthQuery(type: type, from: day.time.start, until: day.time.end, isByStart: true)) ?? []
            if let last = that.last(where: { $0.syncID != id })?.startDate, last >= at { at = min(last + 1, day.time.end - 1) }
        }
        let version = try version(id, editedAt)
        let sample = HKQuantitySample(type: type, quantity: HKQuantity(unit: unit.unit, doubleValue: unit.write(figure)), start: at, end: at,
                                      metadata: metadata(id, version, tracker, of).dictionary)
        try await gated(tracker)
        try await kit.save([sample])
        try noteSaved(id, hash, version: version, tracker: tracker.uri)
    }

    /// When a day's figure was logged, if that was on the day.
    private func logged(on day: HealthDay, _ entry: EntryRef, _ editedAt: Date, _ cal: JSCalendar) -> Date? {
        let created = JSDate.parse(entry.value["createdAt"]?.stringValue, cal: cal)
        // Another device's clock may be ahead, and Apple Health takes nothing yet to come.
        return [created, editedAt].compactMap(\.self).first { $0 >= day.time.start && $0 < day.time.end && $0 <= editedAt }
    }

    /// A day's identifiers: its one figure's, then its second brushing's and on.
    private static func dayIDs(_ id: String) -> [String] {
        [id] + (2 ... mostCounted).map { "\(id)|\($0)" }
    }

    private func deleteDay(_ day: String, _ metric: HealthMetric, _ tracker: TrackerRef) async throws {
        let id = HealthSyncID.day(trackerURI: tracker.uri, day: day)
        _ = try await kit.delete(HealthQuery(type: metric.sampleTypes[0], savedFor: tracker.uri, syncIDs: metric == .toothbrushing ? Self.dayIDs(id) : [id]))
        try forgetSaved(id)
    }

    // MARK: A session

    private func saveSession(_ entry: EntryRef, _ metric: HealthMetric, _ tracker: TrackerRef, _ link: HealthLink, _ editedAt: Date) async throws {
        let cal = calendar(), id = HealthSyncID.entry(entry.uri)
        let choice = entry.value["choice"]?.stringValue
        guard let start = JSDate.parse(entry.value["startedAt"]?.stringValue, cal: cal), let end = JSDate.parse(entry.value["endedAt"]?.stringValue, cal: cal),
              end.timeIntervalSince(start) >= Self.shortest else { return }
        let map = link.categoryMap ?? [], mapped = choice.map { choice in map.filter { $0.category == choice } } ?? []
        // Which of Apple Health's this category is. A workout only where the
        // person said so of it: it counts towards their rings (20 §6.5).
        let sport = metric == .workout ? mapped.compactMap(\.sport).first : nil
        let isSaved = metric == .workout ? sport != nil : mapped.contains(where: \.isMindful) || !map.contains(where: \.isMindful)
        guard isSaved else { return try await deleteEntry(id, metric, tracker) }
        let time = DateInterval(start: start, end: end)
        let hash = Self.hash([metric.rawValue, sport?.rawValue ?? "", ISOTime.string(start), ISOTime.string(end)])
        guard try !wasSaved(id, hash) else { return }
        let version = try version(id, editedAt), said = metadata(id, version, tracker, entry)
        try await gated(tracker)
        if let sport {
            try await kit.saveWorkout(sport.activity, time, said)
        } else {
            try await kit.save([HKCategorySample(type: HKCategoryType(.mindfulSession), value: HKCategoryValue.notApplicable.rawValue,
                                                 start: start, end: end, metadata: said.dictionary)])
        }
        try noteSaved(id, hash, version: version, tracker: tracker.uri)
    }

    private func deleteEntry(_ id: String, _ metric: HealthMetric, _ tracker: TrackerRef) async throws {
        _ = try await kit.delete(HealthQuery(type: metric.sampleTypes[0], savedFor: tracker.uri, syncIDs: [id]))
        try forgetSaved(id)
    }

    // MARK: Taking out

    func delete(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink) async throws {
        guard let metric = try saves(link) else { return }
        if tracker.substrate == .number {
            guard let day = entry.value["date"]?.stringValue else { return }
            try await deleteDay(day, metric, tracker)
        } else {
            try await deleteEntry(HealthSyncID.entry(entry.uri), metric, tracker)
        }
    }

    func deleteAll(savedFor tracker: TrackerRef, link: HealthLink) async throws -> Int {
        guard let metric = try saves(link) else { return 0 }
        var count = 0
        for type in metric.shareTypes { count += try await kit.delete(HealthQuery(type: type, savedFor: tracker.uri)) }
        try forgetSaved(of: tracker.uri)
        return count
    }

    /// The type of a link the app may have saved for; nil when it never does.
    /// What is saved already is found whatever the tracker counts in now.
    private func saves(_ link: HealthLink) throws -> HealthMetric? {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        return link.metric.flatMap(HealthMetric.init(rawValue:)).flatMap { HealthPolicy.maySave($0.rawValue) ? $0 : nil }
    }

    // MARK: What was saved

    /// Samples, or nil for a type the person was never asked to share: of a
    /// link that only saves, Apple Health may not say even what this app saved.
    private func shared(_ query: HealthQuery) async throws -> [HKSample]? {
        do {
            return try await kit.samples(query)
        } catch HKError.errorAuthorizationNotDetermined {
            return nil
        }
    }

    func contribution(_ link: HealthLink, of tracker: TrackerRef, day: String, cal: JSCalendar) async throws -> Double {
        let metric = try metric(link, of: tracker)
        guard HealthPolicy.maySave(metric.rawValue), tracker.substrate == .number else { return 0 }
        let id = HealthSyncID.day(trackerURI: tracker.uri, day: day)
        if metric == .toothbrushing {
            let ours = try await kit.samples(HealthQuery(type: metric.sampleTypes[0], savedFor: tracker.uri, syncIDs: Self.dayIDs(id)))
            return Double(HealthDerivation.aggregation(link) == .any ? min(1, ours.count) : ours.count)
        }
        let unit = try HealthFigureUnit.of(metric, for: tracker)
        return try await kit.samples(HealthQuery(type: metric.sampleTypes[0], savedFor: tracker.uri, syncIDs: [id]))
            .reduce(0) { $0 + (($1 as? HKQuantitySample).map { unit.read($0.quantity.doubleValue(for: unit.unit)) } ?? 0) }
    }

    func saved(for tracker: TrackerRef, link: HealthLink) async throws -> [EntryRef] {
        guard let metric = try saves(link) else { return [] }
        let cal = calendar()
        var entries: [String: EntryRef] = [:]
        func add(_ syncID: String?, _ entryURI: String?, _ start: Date?) {
            let day = syncID.flatMap(HealthSyncID.day(in:))
            guard let rkey = entryURI?.split(separator: "/").last.map(String.init)
                ?? day.map({ deterministicEntryRkey(trackerUri: tracker.uri, date: $0) }) else { return }
            var value: JSONObject = ["tracker": .string(tracker.uri)]
            if let day = day ?? start.map(cal.dayKey) { value["date"] = .string(day) }
            entries[rkey] = EntryRef(uri: entryURI ?? Self.entryURI(rkey, of: tracker), rkey: rkey, collection: TrackerCollection.entry.nsid,
                                     space: tracker.spaceURI, value: value)
        }
        for type in metric.shareTypes {
            if let samples = try await shared(HealthQuery(type: type, savedFor: tracker.uri)) {
                for sample in samples { add(sample.syncID, sample.entryURI, sample.startDate) }
            } else {
                // Then what this device remembers saving.
                for id in try savedIDs(of: tracker.uri) { add(id, HealthSyncID.entryURI(in: id), nil) }
            }
        }
        return entries.values.sorted { $0.rkey < $1.rkey }
    }

    /// An entry is in its tracker's repo.
    private static func entryURI(_ rkey: String, of tracker: TrackerRef) -> String {
        tracker.uri.split(separator: "/", omittingEmptySubsequences: false).dropLast(2).joined(separator: "/") + "/\(TrackerCollection.entry.nsid)/\(rkey)"
    }
}

nonisolated extension HealthDay {
    var midday: Date { time.start + time.duration / 2 }
}
