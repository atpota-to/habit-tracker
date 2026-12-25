// What an account costs as it grows (docs/ios/port/00-conventions.md §6.4):
// one that holds years is read in proportion to what it holds, and a write
// costs what it writes. Each test compares two sizes of the same account in
// this thread's own processor time, so a busy machine changes neither side.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AccountCostTests {
    typealias V = StoreVectors

    /// The larger account is eight times the smaller. A cost in proportion is
    /// about eight times too, and one that reads everything again for each
    /// thing it reads 64 times.
    private static let most = 24.0

    /// `trackers` trackers of every way of logging, each with `days` entries.
    private struct Account {
        var trackers: [RepoRecord] = [], folders: [RepoRecord] = [], checkins: RepoRecord?, occurrences: [RepoRecord] = []
        var entries: [String: [RepoRecord]] = [:]

        init(trackers count: Int, days: Int) {
            let cal = V.london, model = CheckinModel(cal: cal)
            let today = cal.dayKey(AccountCostTests.now)
            let dates = (0 ..< days).map { model.addDays(today, Double(-$0)) ?? today }
            for i in 0 ..< count {
                let tracker = Self.tracker(i)
                trackers.append(tracker)
                entries[tracker.uri] = dates.enumerated().map { ago, date in Self.entry(tracker, i, ago, date) }
            }
            let ids = (0 ..< max(count / 6, 1)).map { "c\($0)" }
            checkins = V.row("checkins", "self", ["checkins": .array(ids.enumerated().map { k, id in
                ["id": .string(id), "name": .string("Check-in \(k)"), "schedule": ["kind": "times", "count": 1],
                 "trackers": .array(trackers.dropFirst(k * 6).prefix(6).map { .string($0.uri) })]
            })])
            for (k, id) in ids.enumerated() {
                occurrences += dates.dropFirst().map { date in
                    V.row("checkin", "\(id)-\(date)-1", [
                        "checkin": .string(id), "date": .string(date), "n": 1, "skipped": [],
                        "answered": .array(trackers.dropFirst(k * 6).prefix(6).map { .string($0.uri) }),
                        "startedAt": .string("\(date)T07:00:00.000Z"), "finishedAt": .string("\(date)T07:04:00.000Z"),
                    ])
                }
                folders.append(V.row("folder", "f\(k)", ["name": .string("Area \(k)"), "members": .array(trackers.dropFirst(k * 6).prefix(6).map { .string($0.uri) })]))
            }
        }

        private static func tracker(_ i: Int) -> RepoRecord {
            let name = JSONValue.string("Tracker \(i)")
            switch i % 6 {
            case 0: return V.row("number", "t\(i)", ["name": name, "inputMethod": "counter", "scale": 0, "goal": ["type": "streak", "cadence": ["type": "daily"]]])
            case 1: return V.row("number", "t\(i)", ["name": name, "inputMethod": "value", "scale": 3, "unit": "m", "dimension": "distance",
                                                     "metrics": [["key": "m", "label": "This week", "basis": "value", "aggregation": "sum", "period": "week"]]])
            case 2: return V.row("time", "t\(i)", ["name": name, "inputMethod": "clock", "categories": ["Deep", "Admin"]])
            case 3: return V.row("list", "t\(i)", ["name": name, "inputMethod": "note"])
            case 4: return V.row("dataset", "t\(i)", ["name": name, "inputMethod": "form", "fields": [
                ["key": "reps", "label": "Reps", "type": "number"], ["key": "kind", "label": "Kind", "type": "choice", "vocabulary": ["Squat", "Press"]],
            ]])
            default: return V.row("number", "t\(i)", ["name": name, "inputMethod": "toggle", "scale": 0])
            }
        }

        private static func entry(_ tracker: RepoRecord, _ i: Int, _ ago: Int, _ date: String) -> RepoRecord {
            var value: JSONObject = ["tracker": .string(tracker.uri), "trackerKind": .string(tracker.substrate?.rawValue ?? "number"),
                                     "date": .string(date), "createdAt": .string("\(date)T08:00:00.000Z")]
            switch i % 6 {
            case 2:
                value["value"] = .int(1800 + ago)
                value["choice"] = ago % 2 == 0 ? "Deep" : "Admin"
                value["startedAt"] = .string("\(date)T08:00:00.000Z")
                value["endedAt"] = .string("\(date)T08:30:00.000Z")
            case 3:
                value["value"] = 1
                value["note"] = .string("What day \(ago) held")
            case 4: value["fields"] = [["key": "reps", "value": .int(5 + ago % 7)], ["key": "kind", "choice": "Squat"]]
            default: value["value"] = .int(1 + ago % 5)
            }
            return V.row("entry", "e\(i)x\(ago)", value)
        }

        var slices: RecordSlices {
            var slices = RecordSlices()
            slices.trackers = trackers
            slices.entriesByTracker = entries
            slices.checkinRecords = occurrences
            slices.folders = folders
            slices.checkins = checkins
            return slices
        }
    }

    nonisolated private static let now = JSEpoch.date(ms: 1_792_351_200_000)
    private let locale = Locale(identifier: "en_GB")
    private let viewer = UnitsViewer(system: .metric, did: V.me)

    /// The least of a few goes, the two sizes in turn: what else the machine
    /// does only ever adds.
    private func costs(_ goes: Int = 5, small: () throws -> Void, large: () throws -> Void) rethrows -> (small: Double, large: Double) {
        var least = (small: Double.infinity, large: Double.infinity)
        for _ in 0 ..< goes {
            least.small = min(least.small, try cpuSeconds(small))
            least.large = min(least.large, try cpuSeconds(large))
        }
        return least
    }

    private func inProportion(_ name: String, small: () throws -> Void, large: () throws -> Void, sourceLocation: SourceLocation = #_sourceLocation) rethrows {
        let cost = try costs(small: small, large: large)
        #expect(cost.large < cost.small * Self.most, "\(name): \(cost.small * 1000) ms, and \(cost.large * 1000) ms for eight times as much",
                sourceLocation: sourceLocation)
    }

    // MARK: The store

    /// Logging one entry touches its own tracker's, however many the rest hold.
    @Test func aWriteCostsWhatItWrites() async throws {
        func world(days: Int) async throws -> (StoreWorld, RepoRecord) {
            let world = StoreWorld()
            await world.signInThenOffline()
            let account = Account(trackers: 48, days: days), tracker = try #require(account.trackers.first)
            world.store.trackers = account.trackers
            world.store.entriesByTracker = account.entries
            // Its own are the same few in both.
            world.store.entriesByTracker[tracker.uri]?.removeSubrange(40...)
            world.store.folders = account.folders
            world.store.checkins = account.checkins
            world.store.checkinRecords = account.occurrences
            return (world, tracker)
        }
        let small = try await world(days: 40), large = try await world(days: 320)
        func write(_ to: (world: StoreWorld, tracker: RepoRecord)) { for n in 1 ... 20 { to.world.log(to.tracker, n) } }
        let cost = costs { write(small) } large: { write(large) }
        #expect(cost.large < cost.small * 5, "20 writes: \(cost.small * 1000) ms, and \(cost.large * 1000) ms over eight times the entries")
    }

    /// The file is written, read and laid out again.
    @Test func theSnapshot() throws {
        let small = Account(trackers: 48, days: 10).slices, large = Account(trackers: 48, days: 80).slices
        func write(_ slices: RecordSlices) throws -> Data { try TrackerJSON.encoder.encode(StoreSnapshot(slices, runningTimer: nil, known: [])) }
        try inProportion("written") { _ = try write(small) } large: { _ = try write(large) }
        let few = try write(small), many = try write(large)
        func read(_ data: Data) throws -> RecordSlices {
            StoreSnapshot(json: try #require(TrackerJSON.decode(data).objectValue), did: V.me).slices
        }
        #expect(try read(many) == large)
        try inProportion("read") { _ = try read(few) } large: { _ = try read(many) }
    }

    /// What a load does with the pages that came: groups them, puts them in
    /// order, joins the parts and looks for a clock stopped twice.
    @Test func aLoad() {
        func load(_ account: Account, _ rows: [RepoRecord]) {
            let entries = rows.newestFirst().byTracker { $0.value }
            _ = FieldPrivacy.joinEntryParts(entries, parts: [], did: V.me, trackers: account.trackers)
            _ = Analytics.findSessionConflicts(entries)
        }
        let small = Account(trackers: 24, days: 20), large = Account(trackers: 24, days: 160)
        let few = small.entries.values.flatMap(\.self), many = large.entries.values.flatMap(\.self)
        inProportion("a load") { load(small, few) } large: { load(large, many) }
    }

    // MARK: The screens

    /// Home, for eight times the trackers and then eight times the days.
    @Test func home() {
        func day(_ account: Account, _ layout: HomeDay.Layout) {
            _ = HomeDay(HomeFacts(config: CheckinsValue(raw: account.checkins?.value ?? [:]), records: account.occurrences.map(OccurrenceRecord.init),
                                  trackers: account.trackers, entriesByTracker: account.entries, partsState: PartsState(read: true), now: Self.now, cal: V.london,
                                  locale: locale, viewer: viewer), layout: layout)
        }
        let small = Account(trackers: 12, days: 30), wide = Account(trackers: 96, days: 30), long = Account(trackers: 12, days: 240)
        for layout in [HomeDay.Layout.phone, .wide] {
            inProportion("more trackers, \(layout)") { day(small, layout) } large: { day(wide, layout) }
            inProportion("more days, \(layout)") { day(small, layout) } large: { day(long, layout) }
        }
    }

    /// The groups Trackers and its board stand in.
    @Test func groups() {
        func group(_ account: Account) {
            _ = BoardGroups.checkinGroups(account.trackers, checkins: CheckinsValue(raw: account.checkins?.value ?? [:]),
                                          records: account.occurrences.map(OccurrenceRecord.init), entriesByTracker: account.entries, health: [:], now: Self.now,
                                          cal: V.london, device: { _ in CheckinDevice() }, later: { _, _ in [] })
            _ = BoardGroups.folderGroups(account.trackers, account.folders, withEmpty: true, parts: [], privateRead: true, partsLoading: false)
        }
        let small = Account(trackers: 12, days: 30), large = Account(trackers: 96, days: 30)
        inProportion("the groups") { group(small) } large: { group(large) }
    }

    /// One tracker's row, tile and history, for eight times its entries.
    @Test(arguments: 0 ..< 6) func aTracker(_ kind: Int) throws {
        let small = Account(trackers: 6, days: 60), large = Account(trackers: 6, days: 480), tracker = small.trackers[kind]
        let few = try #require(small.entries[tracker.uri]), many = try #require(large.entries[tracker.uri])
        let cal = V.london, now = Self.now
        func row(_ entries: [RepoRecord]) {
            _ = BoardTiles.rowReading(tracker, entries, now: now, device: nil, viewer: viewer, cal: cal, locale: locale)
            _ = BoardTiles.metricLines(tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer)
            _ = BoardTiles.tileModel(tracker, entries, now: now, device: nil, viewer: viewer, cal: cal, locale: locale)
        }
        inProportion("a row and a tile") { row(few) } large: { row(many) }
        func history(_ entries: [RepoRecord]) {
            _ = TrackerPage.historyItems(tracker, entries, now: now, cal: cal, locale: locale, viewer: viewer)
        }
        #expect(TrackerPage.historyItems(tracker, many, now: now, cal: cal, locale: locale, viewer: viewer).count >= many.count)
        inProportion("the history") { history(few) } large: { history(many) }
    }
}
