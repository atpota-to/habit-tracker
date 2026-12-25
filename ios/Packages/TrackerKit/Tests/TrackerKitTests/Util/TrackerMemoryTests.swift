// What the account's watchers remember of each tracker: a change reads the one
// it changed, and nothing remembered ever shows in what they say.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerMemoryTests {
    typealias B = BenchFixtures

    @Test func oneChangeReadsOneTracker() {
        var memory = TrackerMemory<String, Int>(), read: [String] = []
        var trackers = (0 ..< 50).map { B.tracker("number", "t\($0)", ["name": .string("T\($0)")]) }
        var entries = Dictionary(uniqueKeysWithValues: trackers.map { t in (t.uri, (0 ..< 9).map { B.e(t, -$0, $0) }) })
        func ask(_ day: String) -> [String] {
            read = []
            memory.begin(day, count: trackers.count)
            for t in trackers {
                let list = entries[t.uri] ?? []
                let count = memory.value(t.uri, t, list) {
                    read.append(t.rkey)
                    return list.count
                }
                #expect(count == list.count)
            }
            return read
        }
        #expect(ask("one").count == 50 && ask("one").isEmpty)
        entries[trackers[7].uri]?.append(B.e(trackers[7], 1, 4))
        #expect(ask("one") == ["t7"])
        entries[trackers[8].uri]?[3].value["value"] = 99
        trackers[9].value["name"] = "Another"
        #expect(ask("one") == ["t8", "t9"])
        // Read again from the account, and the same.
        entries = entries.mapValues { $0.map { EntryRef(uri: $0.uri, rkey: $0.rkey, collection: $0.collection, value: $0.value) } }
        #expect(ask("one").isEmpty)
        #expect(ask("two").count == 50)
        let gone = trackers.removeLast()
        #expect(ask("two").isEmpty)
        trackers.append(gone)
        entries[gone.uri] = nil
        #expect(ask("two") == ["t49"])
    }

    /// An account that changes, asked after each change by one that remembers
    /// and one that doesn't.
    @Test func whatIsRememberedNeverShows() {
        var random = Mulberry32(62), goals: [JSONValue] = [
            ["type": "reach", "targetValue": 40, "aggregation": "sum", "startDate": .string(B.day(-20)), "endDate": .string(B.day(20)),
             "checkpoints": [["value": 10, "name": "A quarter"], ["value": 20]]],
            ["type": "reach", "targetValue": 9, "aggregation": "sum", "scope": "current", "period": "week"],
            ["type": "reach", "targetValue": 6, "aggregation": "latest"], ["type": "limit", "targetValue": 1, "cadence": ["frequency": "weekly"]],
            ["type": "streak", "cadence": ["frequency": "daily"]], ["type": "range", "min": 2, "max": 8], ["type": "none"],
        ]
        goals.append(["type": "reach", "basis": "field", "key": "kg", "targetValue": 30, "aggregation": "sum"])
        var trackers = (0 ..< 12).map { i in
            B.tracker(["number", "number", "time", "dataset"][i % 4], "t\(i)", [
                "name": .string("T\(i)"), "inputMethod": i % 4 == 1 ? "toggle" : "value", "goal": goals[i % goals.count],
                "fields": [["key": "kg", "label": "Weight", "type": "number", "visibility": i % 8 == 3 ? "private" : "public"]],
            ])
        }
        trackers.append(B.tracker("project", "p", ["name": "P", "milestones": [["id": "a", "title": "One", "done": true],
                                                                               ["id": "b", "title": "Two", "trackerUri": .string(trackers[0].uri)]]]))
        var entries: [String: [EntryRef]] = [:], now = B.now, parts = PartsState()
        let completions = Completions.Memory(), levels = Leveling.Memory()
        var previous: CompletionSnapshot?, said: Set<CompletionSnapshot> = [], counted: Set<LevelStats> = [], events = 0, kinds: Set<Int> = []
        for step in 0 ..< 1500 {
            let at = random.next(trackers.count), t = trackers[at]
            let kind = random.next(16)
            kinds.insert(kind)
            switch kind {
            case 0: trackers[at].value["goal"] = random.next(8) == 0 ? nil : goals[random.next(goals.count)]
            case 1: trackers[at].value["archivedAt"] = t.value["archivedAt"] == nil ? .string(B.at(-1, 9)) : nil
            // Never far from the days the entries are of.
            case 2: now = B.london.addingDays(random.next(4) - 1, to: B.now).addingTimeInterval(Double(random.next(7200)))
            case 3: parts = PartsState(read: random.next(2) == 0, reachable: random.next(3) > 0)
            case 4: if random.next(4) == 0 { entries[t.uri] = nil }
            case 5: entries[t.uri] = entries[t.uri].map { $0.filter { _ in random.next(3) > 0 } }
            case 6: if entries[t.uri]?.isEmpty == false { entries[t.uri]?[0].value["value"] = .int(random.next(9)) }
            default:
                let n = random.next(14) - 12, value = random.next(9)
                var flags: JSONObject = ["fields": [["key": "kg", "value": .int(value)]]]
                if random.next(6) == 0 { flags["auto"] = true }
                if random.next(12) == 0 { flags["backfill"] = true }
                entries[t.uri, default: []].append(B.e(t, n, value, random.next(24), step % 60, flags))
            }
            let next = Self.completions.snapshot(trackers, entries, now: now, partsState: parts, prev: previous, memory: completions)
            #expect(next == Self.completions.snapshot(trackers, entries, now: now, partsState: parts, prev: previous), "step \(step)")
            events += Completions.events(prev: previous, next: next, trackers: trackers).count
            previous = next
            said.insert(next)

            let input = LevelingInput(trackers: trackers, entriesByTracker: entries), stats = Leveling(cal: B.london).deriveStats(input, now: now, memory: levels)
            #expect(stats == Leveling(cal: B.london).deriveStats(input, now: now), "step \(step)")
            counted.insert(stats)
        }
        #expect(kinds.count == 16, "every kind of change was tried")
        #expect(said.count > 500 && counted.count > 500 && events > 100, "\(said.count) snapshots, \(counted.count) counts, \(events) events")
    }

    private static let completions = Completions(engine: B.engine, project: ProjectModel(engine: B.engine, log: .silent), metrics: Metrics(cal: B.london))
}
