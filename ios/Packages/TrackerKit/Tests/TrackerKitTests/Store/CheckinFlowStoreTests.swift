// A whole check-in over the store and the preview's account, as the screen
// answers it: the engine, the cards' models and `TrackerStore.perform`. The
// records it queues are held to what the web writes for the same presses:
// `scripts/preview/shoot.mjs checkin:evening --tz Europe/London --writes
// --click …`, its last write of each record.

import Foundation
import Testing
@testable import TrackerKit

@Suite("A check-in over the store", .enabled(if: PreviewRig.isInRepo))
@MainActor struct CheckinFlowStoreTests {
    /// The screen, without the screen.
    @MainActor final class Desk: CheckinFlowEffects {
        let run: PreviewRun
        var engine: CheckinFlowEngine
        /// The trackers Apple Health fills in here.
        var health: [String: HealthDeviceEntry] = [:]
        /// Where it went when it was over.
        var done: (rkey: String?, last: CarriedUndo?)?
        var store: TrackerStore { run.store }

        /// The account loaded, then offline, so that every write waits.
        ///
        /// - Parameter asks: the trackers the evening asks about instead of its own.
        init(_ variant: String = "default", asks: [String] = [], start: CheckinStart = CheckinStart()) async throws {
            run = try PreviewRun(PreviewArguments(variant))
            engine = CheckinFlowEngine(checkin: "evening", start: start)
            try await run.open()
            if !asks.isEmpty {
                let uris = try asks.map { name in try #require(store.trackers.first { $0.tracker.name == name }).uri }
                _ = await store.updateCheckin("evening", ["trackers": .set(.array(uris.map(JSONValue.string)))])
            }
            run.world.connectivity.isOnline = false
            run.sync.set(online: false)
            send(.update)
        }

        func reading() -> CheckinFlowEngine.Reading { store.checkinReading(for: "evening", waited: false, health: health) }

        func perform(_ effect: CheckinFlowEngine.Effect) -> OkResult? {
            switch effect {
            case .showSummary(let rkey): done = (rkey, nil)
            case .done(let rkey, let last): done = (rkey, last)
            default: return store.perform(effect)
            }
            return nil
        }

        var name: String? { engine.current?.tracker.tracker.name }
        func card() throws -> SequenceItem { try #require(engine.current) }
        func answer(_ answer: CheckinFlowEngine.Answer?) throws { send(.answer(try card(), try #require(answer))) }

        /// Presses Log on an amount or a count as it opens.
        func log() throws {
            let item = try card()
            var amount = AmountCard(store.checkinFlow, item.tracker, entries: store.entries(for: item.uri), date: engine.date ?? "")
            try answer(amount.log())
        }

        func repeatCard() throws -> RepeatCard {
            let item = try card(), entries = store.entries(for: item.uri), flow = store.checkinFlow
            return try #require(flow.repeatCard(
                item.tracker, entries: entries, answered: flow.occurrenceEntries(engine.occurrence, tracker: item.tracker, entries: entries),
                date: engine.date ?? "", today: engine.today, reviewing: engine.reviewing))
        }

        /// The records waiting to be sent, the last of each, a new entry's rkey
        /// as t1, t2 in the order they were made, and a tracker by its name.
        func queued() throws -> [String: JSONValue] {
            let ops = store.outbox.ops(for: try #require(store.did))
            var names = Dictionary(uniqueKeysWithValues: store.trackers.map { ($0.uri, $0.tracker.name) })
            let made = ops.filter { $0.collection.hasSuffix(".entry") && $0.rkey.hasPrefix("3m") }.map(\.rkey).sorted()
            for (i, rkey) in made.enumerated() { names["at://\(store.did ?? "")/to.atpota.tracker.entry/\(rkey)"] = "t\(i + 1)" }
            func named(_ value: JSONValue) -> JSONValue {
                switch value {
                case .string(let text): .string(names[text] ?? text)
                case .array(let list): .array(list.map(named))
                case .object(let object): .object(object.mapValues(named))
                default: value
                }
            }
            var out: [String: JSONValue] = [:]
            for op in ops {
                let key = made.firstIndex(of: op.rkey).map { "t\($0 + 1)" } ?? op.record?["tracker"]?.stringValue.flatMap { names[$0] } ?? op.rkey
                out[key] = op.type == .delete ? "deleted" : named(.object(op.record ?? [:]))
            }
            return out
        }
    }

    private static let at = "2026-10-18T19:20:00.000Z"

    private static func occurrence(answered: JSONValue, skipped: JSONValue = [], entries: JSONValue? = nil, finished: Bool = true) -> JSONValue {
        var value: JSONObject = [
            "$type": "to.atpota.tracker.checkin", "checkin": "evening", "date": "2026-10-18", "n": 1, "answered": answered,
            "skipped": skipped, "startedAt": .string(at), "createdAt": .string(at), "updatedAt": .string(at),
        ]
        value["entries"] = entries
        if finished { value["finishedAt"] = .string(at) }
        return .object(value)
    }

    private static func entry(_ tracker: String, _ kind: String, _ more: JSONObject, visibility: String = "public", made: String = at) -> JSONValue {
        let value: JSONObject = [
            "$type": "to.atpota.tracker.entry", "tracker": .string(tracker), "trackerKind": .string(kind), "date": "2026-10-18",
            "visibility": .string(visibility), "createdAt": .string(made),
        ]
        return .object(value.merging(more) { $1 })
    }

    private static func lift(_ exercise: String, _ weight: Int) -> JSONObject {
        ["fields": [
            ["key": "exercise", "text": .string(exercise)], ["key": "sets", "value": 5], ["key": "reps", "value": 5],
            ["key": "weight", "value": .int(weight)],
        ]]
    }

    /// The day's glasses so far were logged before the check-in.
    private static let earlier = "2026-10-18T17:40:00.000Z"

    @Test func everyCardAnsweredWritesWhatTheWebWrites() async throws {
        let desk = try await Desk()
        #expect(desk.name == "Water")
        try desk.log()
        #expect(desk.name == "Stretch" && desk.engine.strip?.text == "Water: 5 of 8")
        try desk.answer(.number(1))
        #expect(desk.name == "Mood")
        try desk.answer(.number(4))
        #expect(desk.name == "Run")
        try desk.log()
        #expect(desk.name == "Strength" && desk.engine.strip?.text == "Run: 5.9 km")
        try desk.answer(desk.repeatCard().answer)
        #expect(desk.name == "Garden log")
        try desk.answer(.note("First frost on the beans"))
        #expect(desk.done?.rkey == "evening-2026-10-18-1" && desk.done?.last?.name == "Garden log")
        #expect(try desk.queued() == [
            "evening-2026-10-18-1": Self.occurrence(
                answered: ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"], entries: ["t1", "t2", "t3"]),
            "Water": Self.entry("Water", "number", ["value": 5], made: Self.earlier),
            "Stretch": Self.entry("Stretch", "number", ["value": 1]),
            "Mood": Self.entry("Mood", "number", ["value": 4], visibility: "unlisted"),
            "Run": Self.entry("Run", "number", ["value": 59]),
            "t1": Self.entry("Strength", "dataset", Self.lift("Squat", 800)),
            "t2": Self.entry("Strength", "dataset", Self.lift("Bench", 550)),
            "t3": Self.entry("Garden log", "list", ["value": 1, "note": "First frost on the beans"]),
        ])
    }

    /// A note before the answer, a no, one for later, a skip, last time's rows
    /// changed first, nothing today: a no and Later write no entry of their own.
    @Test func aNoteALaterASkipAndAChangedForm() async throws {
        let desk = try await Desk()
        desk.send(.saveNote(try desk.card(), "Mostly tea"))
        try desk.log()
        try desk.answer(.number(0))
        #expect(desk.name == "Mood")
        desk.send(.later(try desk.card()))
        #expect(desk.name == "Run")
        desk.send(.skip(try desk.card()))
        #expect(desk.name == "Strength" && desk.engine.strip?.text == "Run: no run today")
        let item = try desk.card()
        var form = WorkoutForm(desk.store.checkinFlow, item.tracker, seeds: try desk.repeatCard().entries, changes: false, locks: .empty)
        form.set("exercise", in: form.rows[0].id, to: .text("Front squat"))
        guard case .log(let rows) = form.submit() else { return #expect(Bool(false), "the form has something wrong") }
        try desk.answer(rows)
        #expect(desk.name == "Garden log")
        desk.send(.skip(try desk.card()))
        #expect(desk.done?.rkey == "evening-2026-10-18-1")
        #expect(try desk.queued() == [
            "evening-2026-10-18-1": Self.occurrence(
                answered: ["Water", "Stretch", "Strength"], skipped: ["Run", "Garden log"], entries: ["t1", "t2"]),
            "Water": Self.entry("Water", "number", ["value": 5, "note": "Mostly tea"], made: Self.earlier),
            "Stretch": Self.entry("Stretch", "number", ["value": 0]),
            "t1": Self.entry("Strength", "dataset", Self.lift("Front squat", 800)),
            "t2": Self.entry("Strength", "dataset", Self.lift("Bench", 550)),
        ])

        // The summary reads it back; Later is this device's alone.
        let (state, summary) = desk.store.checkinSummary(for: "evening", rkey: desk.done?.rkey, now: desk.run.world.clock.now(), desktop: false, health: [:])
        #expect(state == .ready)
        #expect(summary?.rows.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(summary?.rows.map(\.kind) == [.answered, .answered, .later, .skipped, .answered, .skipped])
    }

    @Test func undoTakesTheAnswerBackAndBackChangesOne() async throws {
        let desk = try await Desk()
        try desk.log()
        desk.send(.undo)
        #expect(desk.name == "Water")
        try desk.log()
        try desk.answer(.number(1))
        desk.send(.undo)
        let stretch = try desk.card()
        #expect(desk.name == "Stretch" && !desk.store.entries(for: stretch.uri).contains { $0.value["date"] == "2026-10-18" })
        try desk.answer(.number(0))
        desk.send(.back)
        #expect(desk.name == "Stretch" && desk.engine.reviewing)
        try desk.answer(.number(1))
        #expect(desk.name == "Mood" && desk.done == nil)
        #expect(try desk.queued() == [
            "evening-2026-10-18-1": Self.occurrence(answered: ["Water", "Stretch"], finished: false),
            "Water": Self.entry("Water", "number", ["value": 5], made: Self.earlier),
            "Stretch": Self.entry("Stretch", "number", ["value": 1]),
        ])
    }

    /// The kinds the sample's evening doesn't ask. A game played today is its
    /// card's answer already (D-19), as the flow opens.
    @Test func aTimeAGameAndAStep() async throws {
        let desk = try await Desk("depth", asks: ["Reading", "Game night", "Kitchen reno"])
        #expect(desk.name == "Reading" && desk.engine.sequence.first?.tracker.tracker.name == "Game night")
        let reading = try desk.card(), flow = desk.store.checkinFlow
        var time = TimeCard(flow, reading.tracker, answered: [], date: "2026-10-18", today: "2026-10-18", reviewing: false, running: nil)
        time.show(.amount)
        try desk.answer(time.answer)
        #expect(desk.name == "Kitchen reno" && desk.engine.strip?.text == "Reading: 30m")
        let project = try desk.card()
        let step = CheckinFlow.projectCard(project.tracker, steps: desk.store.projectMilestoneStatus(project.tracker), reviewing: false)
        guard step.button == "Mark Splashback done", case .step(let id) = step.press else { return #expect(Bool(false), "\(step)") }
        try desk.answer(.step(id))
        #expect(desk.done?.last?.name == "Kitchen reno")

        let queued = try desk.queued()
        #expect(queued["evening-2026-10-18-1"] == Self.occurrence(
            answered: ["Game night", "Reading", "Kitchen reno"],
            entries: ["at://did:plc:preview7harness7fixturez/to.atpota.tracker.entry/3my6awsncnik2", "t1"]))
        #expect(queued["t1"] == Self.entry("Reading", "time", [
            "value": 1800, "choice": "Fiction", "startedAt": "2026-10-18T18:50:00.000Z", "endedAt": .string(Self.at),
        ]))
        let steps = queued[project.tracker.rkey]?.objectValue?["milestones"]?.arrayValue?.compactMap(\.objectValue) ?? []
        #expect(steps.count == 12 && steps.filter { $0["done"] == true }.last?["title"] == "Splashback" && steps[6]["done"] == false)
        #expect(queued.count == 4 && queued["self"] != nil)
    }

    /// A tracker Apple Health fills in on this device isn't asked, nor on the
    /// summary, though its record says nothing of it.
    @Test func whatAppleHealthFillsIn() async throws {
        let desk = try await Desk()
        let run = try #require(desk.store.trackers.first { $0.tracker.name == "Run" })
        desk.health = [run.uri: CheckinHealthTests.linked(run, "read", .device).health[run.uri]!]
        desk.send(.update)
        #expect(desk.engine.sequence.map(\.tracker.tracker.name) == ["Water", "Stretch", "Mood", "Strength", "Garden log"])
        while desk.done == nil { desk.send(.skip(try desk.card())) }
        let (_, summary) = desk.store.checkinSummary(for: "evening", rkey: desk.done?.rkey, now: desk.run.world.clock.now(), desktop: false,
                                                     health: desk.health)
        #expect(summary?.rows.map(\.name) == ["Water", "Stretch", "Mood", "Strength", "Garden log"])
    }

    @Test func theClockAndAChoice() async throws {
        let desk = try await Desk("journal", asks: ["Reading", "Sky"])
        try desk.answer(.startClock(category: "Fiction"))
        #expect(desk.name == "Sky" && desk.engine.strip?.text == "Reading: clock started")
        #expect(desk.store.outbox.ops(for: desk.store.did ?? "").first { $0.collection.hasSuffix(".timer") }?.record == [
            "$type": "to.atpota.tracker.timer", "tracker": .string(try #require(desk.store.trackers.first { $0.tracker.name == "Reading" }).uri),
            "startedAt": .string(Self.at), "createdAt": .string(Self.at), "category": "Fiction",
        ])
        try desk.answer(.choice("Cloudy"))
        #expect(desk.done?.last?.name == "Sky")
        #expect(try desk.queued()["t1"] == Self.entry("Sky", "list", ["value": 1, "choice": "Cloudy"], visibility: "unlisted"))
    }
}
