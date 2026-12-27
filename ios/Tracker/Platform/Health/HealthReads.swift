// What Apple Health says of a tracker's days (docs/ios/port/20-healthkit.md
// §5.1 to §5.3, §7.2, §9). A day is the person's own, midnight to midnight
// where the phone is, however many hours that is; a night is the day woken up
// on.
//
// A DAY WITH NOTHING IS LEFT OUT, never a zero, except where a day's samples
// counted as they are asked for come to one.

import Foundation
import HealthKit
import TrackerKit

extension HealthSync {
    /// Days asked for one at a time: on iOS 27 the query for many has come
    /// back with empty days while the one for a single day was right (20 §1).
    private static let recentDays = 14

    // MARK: One figure a day

    func dailyValues(_ link: HealthLink, of tracker: TrackerRef, days: [String], cal: JSCalendar) async throws -> [HealthDayValue] {
        let metric = try metric(link, of: tracker)
        guard tracker.substrate == .number, let how = HealthDerivation.aggregation(link) else { throw HealthSyncError.doesNotFit }
        let spans = days.compactMap { HealthDay($0, cal) }
        guard !spans.isEmpty else { return [] }
        let values: [String: Double] = switch metric {
        case .sleep: try await nights(spans, how, tracker, cal)
        case .standHours: try await standHours(spans, how, tracker, cal)
        case .toothbrushing: try await counts(metric, spans, how, cal)
        case .mindfulSession, .workout: try await sessions(metric, spans, how, tracker, cal)
        case .stateOfMind: try await moods(spans, how, cal)
        case .bloodPressure, .menstrualFlow, .menopausalState: throw HealthSyncError.doesNotFit
        default: try await figures(metric, spans, how, tracker, cal)
        }
        return spans.compactMap { day in values[day.key].map { HealthDayValue(day: day.key, value: $0) } }
    }

    private func figures(_ metric: HealthMetric, _ days: [HealthDay], _ how: HealthAggregation, _ tracker: TrackerRef,
                         _ cal: JSCalendar) async throws -> [String: Double] {
        guard let type = metric.quantityType, how.suits(type) else { throw HealthSyncError.notQuantity }
        let unit = try HealthFigureUnit.of(metric, for: tracker)
        let since = cal.addingDays(1 - Self.recentDays, to: cal.startOfDay(now()))
        var values: [String: Double] = [:]
        for day in days where day.time.start >= since {
            values[day.key] = try await kit.figure(type, how, in: unit.unit, day.time).map(unit.read)
        }
        let older = days.filter { $0.time.start < since }
        if let first = older.map(\.time.start).min(), let end = older.map(\.time.end).max() {
            let read = try await kit.figures(type, how, in: unit.unit, from: first, until: end)
            let byDay = Dictionary(read.map { (cal.dayKey($0.key), $0.value) }, uniquingKeysWith: { _, last in last })
            for day in older { values[day.key] = byDay[day.key].map(unit.read) }
        }
        return values
    }

    /// Hours stood in: two watches may each say so of one.
    private func standHours(_ days: [HealthDay], _ how: HealthAggregation, _ tracker: TrackerRef, _ cal: JSCalendar) async throws -> [String: Double] {
        guard how == .count || how == .sum else { throw HealthSyncError.notQuantity }
        let unit = try HealthFigureUnit.seconds(tracker)
        return try await started(HealthMetric.standHours, days, cal).compactMapValues { samples in
            let hours = Set(samples.filter(HealthPart.stood.contains).map(\.startDate))
            return hours.isEmpty ? nil : Double(hours.count) * 3600 / unit
        }
    }

    private func counts(_ metric: HealthMetric, _ days: [HealthDay], _ how: HealthAggregation, _ cal: JSCalendar) async throws -> [String: Double] {
        guard how == .count || how == .any else { throw HealthSyncError.notQuantity }
        return try await started(metric, days, cal).mapValues { how == .any ? 1 : Double($0.count) }
    }

    /// A session is wholly the day's it started on, as one timed here is.
    private func sessions(_ metric: HealthMetric, _ days: [HealthDay], _ how: HealthAggregation, _ tracker: TrackerRef,
                          _ cal: JSCalendar) async throws -> [String: Double] {
        guard how == .sum else { return try await counts(metric, days, how, cal) }
        let unit = try HealthFigureUnit.seconds(tracker)
        return try await started(metric, days, cal).mapValues { samples in
            samples.reduce(0) { $0 + (($1 as? HKWorkout)?.duration ?? $1.endDate.timeIntervalSince($1.startDate)) } / unit
        }
    }

    /// Time asleep, whichever device or app says so, counted once.
    private func nights(_ days: [HealthDay], _ how: HealthAggregation, _ tracker: TrackerRef, _ cal: JSCalendar) async throws -> [String: Double] {
        guard how == .sum else { throw HealthSyncError.notQuantity }
        let unit = try HealthFigureUnit.seconds(tracker)
        let nights = days.compactMap { day in HealthDay.night(day.key, cal).map { (day.key, $0) } }
        let samples = try await kit.samples(HealthQuery(type: HKCategoryType(.sleepAnalysis), from: nights.map(\.1.start).min(),
                                                        until: nights.map(\.1.end).max()))
            .filter(HealthPart.asleep.contains)
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
        return nights.reduce(into: [:]) { values, night in
            let slept = Intervals.unionDuration(samples.compactMap { $0.intersection(with: night.1) })
            if slept > 0 { values[night.0] = slept / unit }
        }
    }

    /// The day's mood as last logged, or the mean of its passing emotions: a
    /// person logs either, and the two are not one scale.
    private func moods(_ days: [HealthDay], _ how: HealthAggregation, _ cal: JSCalendar) async throws -> [String: Double] {
        guard how == .latest || how == .mean else { throw HealthSyncError.notQuantity }
        let kind: HKStateOfMind.Kind = how == .latest ? .dailyMood : .momentaryEmotion
        return try await started(.stateOfMind, days, cal).compactMapValues { samples in
            let felt = samples.compactMap { $0 as? HKStateOfMind }.filter { $0.kind == kind }.map(\.valence)
            return how == .latest ? felt.last : felt.isEmpty ? nil : felt.reduce(0, +) / Double(felt.count)
        }
    }

    /// The samples of a type that started on each of some days; a day with
    /// none isn't there.
    private func started(_ metric: HealthMetric, _ days: [HealthDay], _ cal: JSCalendar) async throws -> [String: [HKSample]] {
        let wanted = Set(days.map(\.key))
        let query = HealthQuery(type: metric.sampleTypes[0], from: days.map(\.time.start).min(), until: days.map(\.time.end).max(), isByStart: true)
        return Dictionary(grouping: try await kit.samples(query)) { cal.dayKey($0.startDate) }.filter { wanted.contains($0.key) }
    }

    // MARK: How far back

    /// One question, answered with one sample: how much there is isn't asked.
    func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String? {
        guard kit.isAvailable else { throw HealthSyncError.unavailable }
        guard let metric = HealthMetric(rawValue: metric) else { return nil }
        var query = HealthQuery(type: metric == .bloodPressure ? HKCorrelationType(.bloodPressure) : metric.sampleTypes[0], isOthers: true,
                                activity: sport?.activity)
        query.part = switch metric {
        case .sleep: .asleep
        case .standHours: .stood
        case .stateOfMind: .dailyMood
        default: nil
        }
        guard let first = try await kit.first(query) else { return nil }
        return metric == .sleep ? HealthDay.night(of: first.startDate, cal) : cal.dayKey(first.startDate)
    }

    // MARK: An entry each

    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        try await events(link, of: tracker, since: since, until: nil, cal: cal)
    }

    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        let metric = try metric(link, of: tracker)
        let query = HealthQuery(type: metric == .bloodPressure ? HKCorrelationType(.bloodPressure) : metric.sampleTypes[0], from: since, until: until,
                                isByStart: true)
        switch metric {
        case .mindfulSession, .workout: return try await sessions(metric, link, tracker, query, cal)
        case .bloodPressure: return try await readings(tracker, query, cal)
        case .menstrualFlow, .menopausalState: return try await lines(metric, tracker, query, cal)
        default: throw HealthSyncError.doesNotFit
        }
    }

    private func derived(_ sample: HKSample, _ tracker: TrackerRef, _ cal: JSCalendar, _ fields: JSONObject) -> AutoEntryDiff.Derived {
        AutoEntryDiff.Derived(rkey: HealthDerivation.eventRkey(trackerURI: tracker.uri, uuid: sample.uuid.uuidString),
                              date: cal.dayKey(sample.startDate), fields: fields)
    }

    /// A time tracker's: under the category the person said is this, or none.
    private func sessions(_ metric: HealthMetric, _ link: HealthLink, _ tracker: TrackerRef, _ query: HealthQuery,
                          _ cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        guard tracker.substrate == .time else { throw HealthSyncError.doesNotFit }
        let map = link.categoryMap ?? []
        return try await kit.samples(query).compactMap { sample in
            // Its own entry is already here (20 §7.2, invariant 4).
            guard sample.trackerURI != tracker.uri else { return nil }
            let seconds = Int(sample.endDate.timeIntervalSince(sample.startDate))
            guard seconds > 0 else { return nil }
            var fields: JSONObject = ["value": .int(seconds), "startedAt": .string(ISOTime.string(sample.startDate)),
                                      "endedAt": .string(ISOTime.string(sample.endDate))]
            let sport = (sample as? HKWorkout).flatMap { SportID($0.workoutActivityType) }
            let category = map.first { metric == .workout ? sport != nil && $0.sport == sport : $0.isMindful }?.category
            if let category { fields["choice"] = .string(category) }
            return derived(sample, tracker, cal, fields)
        }
    }

    /// Blood pressure: a row for each reading, in the form's own columns.
    private func readings(_ tracker: TrackerRef, _ query: HealthQuery, _ cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        let columns = Dictionary((tracker.tracker.fields ?? []).map { ($0.key ?? "", $0.scale) }, uniquingKeysWith: { first, _ in first })
        return try await kit.samples(query).compactMap { sample in
            guard let reading = sample as? HKCorrelation else { return nil }
            let cells: [JSONValue] = [("systolic", HKQuantityType(.bloodPressureSystolic)), ("diastolic", HKQuantityType(.bloodPressureDiastolic))]
                .compactMap { key, type in
                    guard let part = reading.objects(for: type).first as? HKQuantitySample,
                          let value = toStored(part.quantity.doubleValue(for: .millimeterOfMercury()), scale: columns[key] ?? 0) else { return nil }
                    return ["key": .string(key), "value": .int(value)]
                }
            guard cells.count == 2 else { return nil }
            return derived(reading, tracker, cal, ["fields": .array(cells), "createdAt": .string(ISOTime.string(reading.startDate))])
        }
    }

    /// A day's flow or stage: one line, the last one logged, in the tracker's
    /// own word for it.
    private func lines(_ metric: HealthMetric, _ tracker: TrackerRef, _ query: HealthQuery, _ cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        let words = Dictionary((tracker.tracker.vocabulary ?? []).map { (JSText.trim($0).lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        let samples = try await kit.samples(query)
        let last = Dictionary(samples.map { (cal.dayKey($0.startDate), $0) }, uniquingKeysWith: { _, later in later })
        return last.values.compactMap { sample in
            guard let word = (sample as? HKCategorySample).flatMap({ Self.word(metric, $0.value) }) else { return nil }
            return derived(sample, tracker, cal, ["value": 1, "choice": .string(words[word] ?? word),
                                                  "createdAt": .string(ISOTime.string(sample.startDate))])
        }.sorted { $0.date < $1.date }
    }

    /// `HealthMapping.vocabulary`'s word; nil for a value newer than this build.
    private static func word(_ metric: HealthMetric, _ value: Int) -> String? {
        if metric == .menopausalState {
            return switch HKCategoryValueMenopausalState(rawValue: value) {
            case .menopause: "menopause"
            case .perimenopause: "perimenopause"
            case HKCategoryValueMenopausalState.none?: "none"
            default: nil
            }
        }
        return switch HKCategoryValueVaginalBleeding(rawValue: value) {
        case .unspecified: "unspecified"
        case .light: "light"
        case .medium: "medium"
        case .heavy: "heavy"
        case HKCategoryValueVaginalBleeding.none?: "none"
        default: nil
        }
    }
}

/// A local day and the stretch of time it is: 23 hours or 25 when the clocks
/// change.
nonisolated struct HealthDay: Sendable, Hashable {
    /// `YYYY-MM-DD`.
    var key: String
    var time: DateInterval

    /// nil for text that is no day.
    init?(_ key: String, _ cal: JSCalendar) {
        guard let start = cal.parseLocal(day: key), cal.dayKey(start) == key else { return nil }
        // Midday is on the day whatever a midnight does.
        let end = cal.startOfDay(cal.addingDays(1, to: start.addingTimeInterval(12 * 3600)))
        guard end > start else { return nil }
        self.key = key
        time = DateInterval(start: start, end: end)
    }

    /// The night that ends on a day: from six the evening before until six.
    static func night(_ key: String, _ cal: JSCalendar) -> DateInterval? {
        guard let end = cal.parseLocal(day: key, hour: 18) else { return nil }
        let start = cal.addingDays(-1, to: end)
        return start < end ? DateInterval(start: start, end: end) : nil
    }

    /// The day whose night a moment is in.
    static func night(of moment: Date, _ cal: JSCalendar) -> String {
        let day = cal.dayKey(moment)
        guard let evening = cal.parseLocal(day: day, hour: 18), moment >= evening else { return day }
        return cal.dayKey(cal.addingDays(1, to: evening))
    }
}
