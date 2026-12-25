import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ZScratchCostTests {
    @Test func costs() async throws {
        guard let root = ProcessInfo.processInfo.environment["F74_ACCOUNTS"] else { return }
        var table: [String: [Double]] = [:]
        var order: [String] = []
        for size in ["75", "150", "300"] {
            let folder = URL(fileURLWithPath: root).appendingPathComponent("account-\(size)")
            let world = try PreviewWorld(PreviewArguments(now: "2026-10-18T19:20:00.000Z"), timeZone: TimeZone(identifier: "Europe/London")!) {
                let name = $0.hasSuffix(".json") ? $0 : "\($0).json"
                return try (try? Data(contentsOf: folder.appendingPathComponent(name)))
                    ?? Data(contentsOf: URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/wt/f74-speed/ios/Tracker/Resources/Preview").appendingPathComponent(name))
            }
            let run = try PreviewRun(world: world)
            try await run.open()
            let store = run.store, cal = world.clock.cal, now = world.clock.now(), locale = world.clock.locale, viewer = store.unitsViewer
            func time(_ name: String, _ n: Int = 1, _ work: () throws -> Void) rethrows {
                var best = Double.infinity
                for _ in 0..<3 { best = min(best, try cpuSeconds { for _ in 0..<n { try work() } }) }
                if table[name] == nil { order.append(name) }
                table[name, default: []].append(best / Double(n) * 1000)
            }
            let trackers = store.trackers, entries = store.effectiveEntriesByTracker
            time("entries count /1000") { _ = entries.values.reduce(0) { $0 + $1.count } }
            table["entries count /1000"]![table["entries count /1000"]!.count - 1] = Double(entries.values.reduce(0) { $0 + $1.count }) / 1000
            let snapshot = StoreSnapshot(store.slices, runningTimer: nil, known: [])
            var data = Data()
            try time("encode snapshot") { data = try TrackerJSON.encoder.encode(snapshot) }
            var json: JSONValue = .null
            try time("decode text") { json = try TrackerJSON.decode(data) }
            time("snapshot from json") { _ = StoreSnapshot(json: json.objectValue!, did: store.did!) }
            time("byTracker") { _ = entries.values.flatMap(\.self).byTracker { $0.value } }
            time("newestFirst") { _ = entries.values.flatMap(\.self).newestFirst() }
            time("overlay") { _ = LocalOverlay.overlay(store.slices, with: LocalWrites(), did: store.did!) }
            time("joinEntryParts") { _ = FieldPrivacy.joinEntryParts(entries, parts: store.entryParts, did: store.did!, trackers: trackers) }
            time("findSessionConflicts") { _ = Analytics.findSessionConflicts(entries) }
            time("slices equal, same buffers") { _ = store.slices == store.slices }
            let copy = StoreSnapshot(json: json.objectValue!, did: store.did!).slices
            time("slices equal, new buffers") { _ = store.slices == copy }
            time("HomeDay phone") { _ = HomeDay(facts(run), layout: .phone) }
            time("HomeDay wide") { _ = HomeDay(facts(run), layout: .wide) }
            time("rows words") {
                for t in trackers {
                    let e = entries[t.uri] ?? []
                    _ = BoardTiles.rowReading(t, e, now: now, ctx: nil, running: nil, liveSeconds: 0, device: nil, viewer: viewer, cal: cal, locale: locale)
                    _ = BoardTiles.metricLines(t, e, now: now, cal: cal, locale: locale, running: nil, liveSeconds: 0, wait: nil, viewer: viewer)
                    _ = OneTap.action(for: t, entries: e, running: nil, device: nil, now: now, cal: cal)
                }
            }
            time("tiles") { for t in trackers { _ = BoardTiles.tileModel(t, entries[t.uri] ?? [], now: now, device: nil, viewer: viewer, cal: cal, locale: locale) } }
            time("checkin groups") {
                _ = BoardGroups.checkinGroups(trackers, checkins: store.checkins.map { CheckinsValue(raw: $0.value) },
                    records: store.checkinRecords.map { OccurrenceRecord($0) }, entriesByTracker: entries, health: [:], now: now, cal: cal,
                    device: { _ in CheckinDevice() }, later: { _, _ in [] })
            }
            time("folder groups") { _ = BoardGroups.folderGroups(trackers, store.folders, withEmpty: true, parts: store.folderParts, privateRead: true, partsLoading: false) }
            time("leveling") { _ = Leveling(cal: cal).derive(LevelingInput(trackers: trackers, entriesByTracker: entries, folders: store.folders), now: now) }
            let busiest = trackers.max { (entries[$0.uri]?.count ?? 0) < (entries[$1.uri]?.count ?? 0) }!
            let list = entries[busiest.uri]!
            table["busiest /100", default: []].append(Double(list.count) / 100); if table["busiest /100"]!.count == 1 { order.append("busiest /100") }
            time("busiest metrics") { _ = TrackerMetrics(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal)).deriveMetrics(busiest, list, now: now, viewer: viewer) }
            let counter = trackers.first { $0.tracker.raw["inputMethod"] == "counter" && $0.tracker.raw["archivedAt"] == nil && $0.spaceURI == nil }!
            time("log one entry", 5) { _ = store.stepCounter(counter, delta: 1) }
            time("widget snapshot") { _ = store.widgetSnapshot(now: now, challenge: nil) }
        }
        var text = ""
        for name in order {
            let v = table[name]!
            text += name.padding(toLength: 30, withPad: " ", startingAt: 0) + v.map { String(format: "%9.2f", $0) }.joined() + String(format: "   x%.1f\n", v[2] / max(v[0], 1e-9))
        }
        try text.write(toFile: ProcessInfo.processInfo.environment["F74_OUT"]!, atomically: true, encoding: .utf8)
    }

    private func facts(_ run: PreviewRun) -> HomeFacts {
        let s = run.store, c = run.world.clock
        return HomeFacts(config: s.checkins.map { CheckinsValue(raw: $0.value) }, records: s.checkinRecords.map { OccurrenceRecord($0) },
                         trackers: s.trackers, entriesByTracker: s.effectiveEntriesByTracker, partsState: s.partsState, now: c.now(), cal: c.cal,
                         locale: c.locale, viewer: s.unitsViewer)
    }
}
