// Apple Health in memory, for the store's tests: what other apps have in it,
// what this app saved, and every question it was asked.

import Foundation
import Synchronization
@testable import TrackerKit

final class FakeHealth: HealthSource, HealthAccess {
    struct Locked: Error {}

    private struct State {
        /// Other apps' figures, by metric and day.
        var days: [String: [String: Double]] = [:]
        /// This app's samples, by tracker URI and entry rkey: the day, the figure.
        var saved: [String: [String: (date: String, value: Double, entry: EntryRef)]] = [:]
        var events: [String: [AutoEntryDiff.Derived]] = [:]
        var workouts: [HealthWorkout] = []
        var routes: [String: JSONObject] = [:]
        var asked: [String] = []
        /// Asked apart: `takeAsked` is of figures.
        var askedFirst: [String] = []
        /// Types it gives no first day of, as one that is refused.
        var untold: Set<String> = []
        var isLocked = false
        /// The questions it can't answer, by how they begin.
        var refused: String?
        var routesNotAsked = false
        var isAvailable = true
        var saveStatus = HealthSaveStatus.allowed
        var requestStatus = HealthRequestStatus.unnecessary
        /// Columns, and "route", that Apple Health was never asked for.
        var unasked: Set<String> = []
        var limits: [String: String] = [:]
        var gate: FakeStoreServices.Gate?
        /// Holds only the questions that begin with this.
        var only: (question: String, gate: FakeStoreServices.Gate)?
    }

    private let state = Mutex(State())

    // MARK: What a test says

    /// Another app's figure for a day; nil takes it out.
    func set(_ metric: String, _ day: String, _ value: Double?) { state.withLock { $0.days[metric, default: [:]][day] = value } }
    func set(_ metric: String, _ days: [String: Double]) { state.withLock { $0.days[metric] = days } }
    func setEvents(_ metric: String, _ events: [AutoEntryDiff.Derived]) { state.withLock { $0.events[metric] = events } }
    func setWorkouts(_ workouts: [HealthWorkout], routes: [String: JSONObject] = [:]) {
        state.withLock {
            $0.workouts = workouts
            $0.routes = routes
        }
    }
    func setLocked(_ isLocked: Bool) { state.withLock { $0.isLocked = isLocked } }
    func setRefused(_ question: String?) { state.withLock { $0.refused = question } }
    /// Apple's sheet never asked for routes.
    func setRoutesNotAsked(_ isNotAsked: Bool) { state.withLock { $0.routesNotAsked = isNotAsked } }
    func setAvailable(_ isAvailable: Bool) { state.withLock { $0.isAvailable = isAvailable } }
    func setSaveStatus(_ status: HealthSaveStatus) { state.withLock { $0.saveStatus = status } }
    func setRequestStatus(_ status: HealthRequestStatus) { state.withLock { $0.requestStatus = status } }
    func setUnasked(_ reads: Set<String>) { state.withLock { $0.unasked = reads } }
    func setLimit(_ metric: String, _ day: String?) { state.withLock { $0.limits[metric] = day } }
    /// Holds every question from now on until it is opened.
    func hold() -> FakeStoreServices.Gate {
        let gate = FakeStoreServices.Gate()
        state.withLock { $0.gate = gate }
        return gate
    }
    func letGo() { state.withLock { $0.gate = nil } }
    /// The same for the questions that begin with `question` alone.
    func hold(_ question: String) -> FakeStoreServices.Gate {
        let gate = FakeStoreServices.Gate()
        state.withLock { $0.only = (question, gate) }
        return gate
    }

    /// Every question since it was last read, in order.
    func takeAsked() -> [String] {
        state.withLock {
            defer { $0.asked = [] }
            return $0.asked
        }
    }
    /// Every question about the first day a type is shared from.
    func takeAskedFirst() -> [String] {
        state.withLock {
            defer { $0.askedFirst = [] }
            return $0.askedFirst
        }
    }
    /// Apple Health gives none, whatever it has: it doesn't say it was refused.
    func setUntold(_ metrics: Set<String>) { state.withLock { $0.untold = metrics } }
    /// What this app has saved for a tracker: "2026-10-18 = 250".
    func saved(for uri: String) -> [String] {
        state.withLock { ($0.saved[uri] ?? [:]).values.map { "\($0.date) = \(jsString(.double($0.value)))" }.sorted() }
    }

    private func ask(_ question: String, first: Bool = false) async throws {
        let (gate, refuses) = state.withLock { state -> (FakeStoreServices.Gate?, Bool) in
            if first { state.askedFirst.append(question) } else { state.asked.append(question) }
            let refuses = state.isLocked || state.refused.map(question.hasPrefix) == true
            if let only = state.only, question.hasPrefix(only.question) { return (only.gate, refuses) }
            return (state.gate, refuses)
        }
        try await gate?.wait()
        if refuses { throw Locked() }
    }

    // MARK: HealthSource

    func dailyValues(_ link: HealthLink, of tracker: TrackerRef, days: [String], cal: JSCalendar) async throws -> [HealthDayValue] {
        let metric = link.metric ?? ""
        try await ask("days \(metric) \(days.first ?? "") \(days.count)")
        return state.withLock { state in
            let ours = Dictionary((state.saved[tracker.uri] ?? [:]).values.map { ($0.date, $0.value) }, uniquingKeysWith: +)
            return days.compactMap { day in
                let others = state.days[metric]?[day], mine = ours[day]
                guard others != nil || mine != nil else { return nil }
                let total = HealthDerivation.addsUp(link) ? (others ?? 0) + (mine ?? 0) : mine ?? others ?? 0
                return HealthDayValue(day: day, value: total)
            }
        }
    }

    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        try await events(link, of: tracker, since: since, until: nil, cal: cal)
    }

    func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived] {
        let first = cal.dayKey(since), end = until.map(cal.dayKey)
        try await ask("events \(link.metric ?? "") \(first)\(end.map { " to \($0)" } ?? "")")
        return state.withLock { state in
            (state.events[link.metric ?? ""] ?? []).filter { event in
                HealthGate.isOnOrAfter(event.date, first) && end.map { !HealthGate.isOnOrAfter(event.date, $0) } ?? true
            }
        }
    }

    /// The first day of what a test said other apps have.
    func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String? {
        try await ask("first \(metric)\(sport.map { " \($0.rawValue)" } ?? "")", first: true)
        return state.withLock { state in
            guard !state.untold.contains(metric) else { return nil }
            let days: [String] = if let sport {
                state.workouts.filter { $0.sport == sport }.compactMap { JSDate.parse($0.startedAt, cal: cal).map(cal.dayKey) }
            } else {
                Array((state.days[metric] ?? [:]).keys) + (state.events[metric] ?? []).map(\.date)
            }
            return days.min { Analytics.precedes($0, $1) }
        }
    }

    func save(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink, editedAt: Date) async throws {
        let value = entry.entry.value ?? 0, date = entry.value["date"]?.stringValue ?? ""
        try await ask("save \(tracker.rkey) \(date) \(value)")
        state.withLock {
            $0.saved[tracker.uri, default: [:]][entry.rkey] = value <= 0 ? nil
                : (date, fromStored(value, scale: tracker.tracker.effectiveScale), entry)
        }
    }

    func delete(_ entry: EntryRef, of tracker: TrackerRef, link: HealthLink) async throws {
        try await ask("delete \(tracker.rkey) \(entry.rkey)")
        state.withLock { $0.saved[tracker.uri]?[entry.rkey] = nil }
    }

    func contribution(_ link: HealthLink, of tracker: TrackerRef, day: String, cal: JSCalendar) async throws -> Double {
        try await ask("ours \(link.metric ?? "") \(day)")
        return state.withLock { ($0.saved[tracker.uri] ?? [:]).values.filter { $0.date == day }.reduce(0) { $0 + $1.value } }
    }

    func saved(for tracker: TrackerRef, link: HealthLink) async throws -> [EntryRef] {
        try await ask("saved \(tracker.rkey)")
        return state.withLock { ($0.saved[tracker.uri] ?? [:]).values.map(\.entry) }
    }

    func deleteAll(savedFor tracker: TrackerRef, link: HealthLink) async throws -> Int {
        try await ask("delete all \(tracker.rkey)")
        return state.withLock {
            let count = $0.saved[tracker.uri]?.count ?? 0
            $0.saved[tracker.uri] = nil
            return count
        }
    }

    func workouts(sport: SportID, since: Date, until: Date, cal: JSCalendar) async throws -> [HealthWorkout] {
        try await ask("workouts \(sport.rawValue) \(cal.dayKey(since))")
        return state.withLock { state in
            state.workouts.filter { w in
                guard w.sport == sport, let at = JSDate.parse(w.startedAt, cal: cal) else { return w.sport == sport }
                return at >= since && at < until
            }.map {
                var bare = $0
                bare.route = nil
                return bare
            }
        }
    }

    func route(of uuid: String, visibility: RouteVisibility) async throws -> JSONObject? {
        try await ask("route \(uuid) \(visibility.rawValue)")
        return try state.withLock {
            if $0.routesNotAsked { throw HealthSourceError.notAsked }
            return $0.routes[uuid]
        }
    }

    // MARK: HealthAccess

    func isAvailable() -> Bool { state.withLock { $0.isAvailable } }
    func requestStatus(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads]) async -> HealthRequestStatus {
        state.withLock { state in
            let reads = Set(workouts.flatMap { $0.columns + ($0.route ? ["route"] : []) })
            return state.unasked.isDisjoint(with: reads) ? state.requestStatus : .shouldRequest
        }
    }
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus { state.withLock { $0.saveStatus } }
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String] {
        state.withLock { state in state.limits.filter { metrics.contains($0.key) } }
    }
}

/// A device with Apple Health, and an account on it.
@MainActor final class HealthWorld {
    static let today = "2026-10-18"
    typealias V = StoreVectors

    let health: FakeHealth
    let file: HealthDeviceStoreTests.File
    let ledgerFile: HealthDeviceStoreTests.File
    let world: StoreWorld
    let device: HealthDeviceStore
    let overlay: HealthOverlay
    let ledger: HealthWorkoutLedgerStore
    /// Whether the app is on the screen.
    var isInFront: Bool {
        get { screen.isInFront }
        set { screen.isInFront = newValue }
    }
    private final class Screen { var isInFront = true }
    private let screen = Screen()
    var store: TrackerStore { world.store }

    /// - Parameters:
    ///   - earlier: the same phone, launched again.
    ///   - other: another phone of the same person's, on the same host, with the
    ///     same Apple Health.
    init(_ earlier: HealthWorld? = nil, beside other: HealthWorld? = nil, overlay url: URL? = nil, now: String = "2026-10-18T19:20:00.000Z",
         launch: Int = 0) {
        health = earlier?.health ?? other?.health ?? FakeHealth()
        file = earlier?.file ?? .init()
        ledgerFile = earlier?.ledgerFile ?? .init()
        device = HealthDeviceStore(file: file, log: .silent)
        ledger = HealthWorkoutLedgerStore(file: ledgerFile, log: .silent)
        var made: HealthOverlay?
        world = StoreWorld(on: earlier?.world.device, services: earlier?.world.services ?? other?.world.services, now: now, launch: launch, health: { [health, device, ledger, screen] timers in
            let overlay = HealthOverlay(cacheURL: url, timers: timers)
            made = overlay
            var parts = StoreHealth(source: health, access: health, device: device, overlay: overlay, ledger: ledger, flags: HealthCase.flags)
            parts.isInFront = { screen.isInFront }
            return parts
        })
        guard let made else { preconditionFailure("the store took no health") }
        overlay = made
    }

    /// A number tracker linked to a type, on this device: what copies has
    /// agreed to it from `from`.
    @discardableResult
    func link(_ rkey: String, _ metric: String, _ direction: HealthLinkDirection = .read, copiesFrom from: String? = nil,
              pastFrom: String? = nil, here: Bool = true, value: JSONObject = [:], collection: String = "number") -> RepoRecord {
        var record: JSONObject = ["$type": .string("\(V.ns).\(collection)"), "name": .string(rkey.capitalized), "scale": 0, "inputMethod": "value",
                                  "visibility": "public", "createdAt": "2026-10-01T08:00:00.000Z"]
        record.merge(value) { _, given in given }
        record["health"] = .object(HealthCase.link(metric, direction, publish: from == nil ? nil : true, from: from,
                                                   linkedAt: "2026-10-01T08:00:00.000Z").raw)
        let tracker = V.row(collection, rkey, record)
        world.host.put(record, did: V.me, collection: "\(V.ns).\(collection)", rkey: rkey)
        store.trackers = store.trackers.filter { $0.uri != tracker.uri } + [tracker]
        if here {
            device.update(tracker.uri) {
                $0.syncHere = true
                $0.metric = metric
                $0.receipt = HealthReceipt(wordsVersion: 1, copy: from.map {
                    HealthCase.consent(metric, sport: Workout.storedSportOf(tracker), from: $0, copyPast: pastFrom != nil, pastFrom: pastFrom)
                })
            }
        }
        return tracker
    }

    /// The same in the personal space, on the host alone until the account is
    /// read, with an entry of someone's own on `day`.
    func linkInSpace(_ rkey: String, _ metric: String, _ direction: HealthLinkDirection = .read, copiesFrom from: String? = nil,
                     day: String, _ value: Int) -> (tracker: String, entry: String) {
        world.spaces.update {
            $0.status = .ready
            $0.supported = true
            $0.reason = nil
            $0.personal = V.personal
        }
        let uri = V.uri(in: V.personal, "number", rkey), entry = deterministicEntryRkey(trackerUri: uri, date: day)
        world.host.put(["$type": .string("\(V.ns).number"), "name": .string(rkey.capitalized), "scale": 0, "inputMethod": "value",
                        "createdAt": "2026-10-01T08:00:00.000Z",
                        "health": .object(HealthCase.link(metric, direction, publish: from == nil ? nil : true, from: from,
                                                          linkedAt: "2026-10-01T08:00:00.000Z").raw)],
                       did: V.me, collection: "\(V.ns).number", rkey: rkey, space: V.personal)
        world.host.put(["$type": .string("\(V.ns).entry"), "tracker": .string(uri), "trackerKind": "number", "date": .string(day),
                        "value": .int(value), "createdAt": .string("\(day)T08:00:00.000Z")],
                       did: V.me, collection: "\(V.ns).entry", rkey: entry, space: V.personal)
        device.update(uri) {
            $0.syncHere = true
            $0.metric = metric
            $0.receipt = HealthReceipt(wordsVersion: 1, copy: from.map { HealthCase.consent(metric, from: $0, repo: .personalSpace) })
        }
        return (uri, entry)
    }

    /// An entry of someone's own, or one copied before.
    @discardableResult
    func entry(_ tracker: RepoRecord, _ day: String, _ value: Int, auto: Bool = false) -> RepoRecord {
        var record: JSONObject = ["$type": .string("\(V.ns).entry"), "tracker": .string(tracker.uri), "trackerKind": "number",
                                  "date": .string(day), "value": .int(value), "visibility": "unlisted",
                                  "createdAt": .string("\(day)T12:00:00.000Z")]
        if auto { record["auto"] = true }
        let row = V.row("entry", deterministicEntryRkey(trackerUri: tracker.uri, date: day), record)
        world.host.put(record, did: V.me, collection: "\(V.ns).entry", rkey: row.rkey)
        store.entriesByTracker[tracker.uri] = (store.entries(for: tracker.uri) + [row]).inEntryOrder()
        return row
    }

    /// "18 = 250", "18 = 250 auto", by day.
    static func words(_ rows: [RepoRecord]) -> [String] {
        rows.map { row in
            let day = row.value["date"]?.stringValue?.suffix(2) ?? "?"
            return "\(day) = \(row.entry.value ?? -1)\(row.value["auto"] == true ? " auto" : "")\(row.value["backfill"] == true ? " past" : "")"
        }
    }

    func shown(_ tracker: RepoRecord) -> [String] { Self.words(store.readEntries(for: tracker.uri)) }
    func stored(_ tracker: RepoRecord) -> [String] { Self.words(store.entries(for: tracker.uri)) }

    /// The queue's entry writes: "18 = 250 auto", "- 18".
    func queued(_ tracker: RepoRecord) -> [String] {
        let days = Dictionary(uniqueKeysWithValues: (1 ... 31).map { d in
            (deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-\(d < 10 ? "0" : "")\(d)"), "\(d < 10 ? "0" : "")\(d)")
        })
        return world.queued.filter { $0.collection == "\(V.ns).entry" && ($0.record == nil || $0.record?["tracker"] == .string(tracker.uri)) }
            .map { op in
                guard let record = op.record else { return "- \(days[op.rkey] ?? "?")" }
                return Self.words([V.row("entry", op.rkey, record)])[0] + (op.origin == "health" ? "" : " (by hand)")
            }.sorted()
    }
}
