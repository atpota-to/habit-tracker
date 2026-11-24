import Foundation
import Testing
@testable import TrackerKit

/// The entry writers beside trackerStore.js's, step by step
/// (`js-store-entries-steps.json`, `ios/Tools/trackerkit-data/store-entries.mjs`):
/// each sequence starts signed in on a fresh rig whose PDS holds the
/// fixture's trackers and entries, as the JS run starts from
/// `resetTrackers` and `initTrackers`, with the same TIDs to hand out. After
/// every step the answer, the tracker's list (its order and every row the
/// step made or changed), the ops the step queued, the outbox's size, the
/// toasts and haptics the step raised and the double stops are the JS's.
extension EntryWriterTests {
    @Test func theEntryWritersStepByStepAsTheJS() async throws {
        let fixture = try JSStoreEntriesFixture.load()
        #expect(fixture.did == Self.me && fixture.start == ISOTime.string(StoreRig.start))
        let seeds = fixture.trackers.values.filter { $0.loaded != false }.map(\.record) + fixture.entries.map(\.record)
        var steps = 0
        for sequence in fixture.sequences {
            let rig = try StoreRig(tids: fixture.tids)
            rig.services.preview.seed(seeds, did: Self.me)
            await rig.signIn()
            let store = rig.store
            #expect(store.status == .ready && store.trackers.count == seeds.count - fixture.entries.count, "\(sequence.name): the load")
            #expect(rig.outbox.count(for: Self.me) == 0, "\(sequence.name): the load queued nothing")
            #expect(store.timerConflicts == fixture.loadedConflicts, "\(sequence.name): the double stops")
            for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
            for (index, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(index + 1) (\(step.do))"
                let def = try step.tracker.map { try #require(fixture.trackers[$0], "\(at): no tracker \($0)") }
                var tracker = def.map { def in store.trackers.first { $0.uri == def.uri } ?? def.record }
                if let passed = step.passed, var held = tracker {
                    for (key, value) in passed { held.value[key] = value }
                    tracker = held
                }
                let entry = step.entry.map { RepoRecord(uri: "", rkey: $0.rkey, collection: TrackerCollection.entry.nsid, value: $0.value) }
                let session = step.session.map { RepoRecord(uri: "", rkey: $0, collection: TrackerCollection.entry.nsid, value: [:]) }
                let uri = def?.uri ?? ""
                let before = Dictionary((store.entriesByTracker[uri] ?? []).map { ($0.rkey, $0.value) }, uniquingKeysWith: { a, _ in a })
                let beforeOps = Dictionary(rig.outbox.ops(for: Self.me).map { ($0.key, $0.id) }, uniquingKeysWith: { a, _ in a })
                rig.haptics.fired = []

                let answer = try Self.perform(step, tracker: tracker, entry: entry, session: session, rig: rig, at: at)

                #expect(answer == step.answer, "\(at): the answer")
                let rows = store.entriesByTracker[uri]
                #expect(rows?.map(\.rkey) == step.rows.order, "\(at): the list's order")
                var made: [String: JSONObject] = [:]
                for row in rows ?? [] where before[row.rkey] != row.value { made[row.rkey] = row.value }
                #expect(made == step.rows.set, "\(at): the rows made or changed")
                let ops = rig.outbox.ops(for: Self.me).filter { beforeOps[$0.key] != $0.id }.sorted { $0.key.utf16.lexicographicallyPrecedes($1.key.utf16) }
                let spelled = ops.map { op in
                    let record: JSONValue? = op.record.map { record in made[op.rkey] == record ? .string("row") : .object(record) }
                    return JSStoreEntriesFixture.Op(key: op.key, type: op.type.rawValue, space: op.space, record: record)
                }
                #expect(spelled == step.ops, "\(at): the ops queued")
                #expect(rig.outbox.count(for: Self.me) == step.queued, "\(at): the outbox's size")
                #expect(rig.toasts.toasts.map { JSStoreEntriesFixture.Toast(message: $0.message, kind: $0.kind.rawValue) } == step.toasts,
                        "\(at): the toasts")
                #expect(rig.haptics.fired.map(\.rawValue) == step.haptics, "\(at): the haptics")
                if let conflicts = step.conflicts { #expect(store.timerConflicts == conflicts, "\(at): the double stops") }
                for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
                steps += 1
            }
            await rig.store.backgroundWork()
        }
        #expect(steps > 300)
    }

    /// One step's action, called as the JS step calls it; its answer as
    /// JSON (nil for none). The typed arguments (00 C-7) are made from the
    /// step's JSON as a caller holding the JS's values would make them: a
    /// visibility word that is not `public` is `.unlisted`, a cell, a round
    /// and a photo are the objects spelled, and a result word that is not
    /// one is nil for `setGameResult` (the JS clears for it too).
    private static func perform(_ step: JSStoreEntriesFixture.Step, tracker: TrackerRef?, entry: EntryRef?, session: EntryRef?,
                                rig: StoreRig, at: String) throws -> JSONValue? {
        typealias F = JSStoreEntriesFixture
        let store = rig.store
        if step.do == "wait" {
            rig.clock.advance(by: Double(try #require(step.ms)) / 1000)
            return nil
        }
        let t = try #require(tracker, "\(at): no tracker")
        let opts = step.opts
        let fields = step.fields
        switch step.do {
        case "logNumber":
            let op: CounterOp = F.string(opts, "op") == "add" ? .add : .set
            return json(store.logNumber(t, value: try #require(step.value), op: op, date: F.string(opts, "date"), note: F.string(opts, "note")))
        case "applyPreset":
            return store.applyPreset(t, preset: step.preset.map(Preset.init(raw:)), note: step.note).map(json)
        case "clearDay":
            store.clearDay(t, date: step.date)
        case "editDay":
            return json(store.editDay(t, date: try #require(step.date), value: try #require(step.value), note: F.given(opts, "note")))
        case "tapToggle":
            return store.tapToggle(t, entries: store.entriesByTracker[t.uri] ?? [], note: F.string(opts, "note")).map(json)
        case "untapToggle":
            store.untapToggle(t, entries: store.entriesByTracker[t.uri] ?? [])
        case "stepCounter":
            let result = store.stepCounter(t, delta: try #require(step.delta), date: F.string(opts, "date"), note: F.string(opts, "note"))
            var out: JSONObject = ["ok": .bool(result.ok)]
            if let value = result.value { out["value"] = .int(value) }
            return .object(out)
        case "addListEntry":
            return json(store.addListEntry(t, text: F.string(fields, "text"), title: F.string(fields, "title"), choice: F.string(fields, "choice"),
                                           date: F.string(fields, "date"), images: try F.images(fields)))
        case "editListEntry":
            return json(store.editListEntry(t, entry: try #require(entry), text: F.given(fields, "text"), title: F.given(fields, "title"),
                                            choice: F.given(fields, "choice"), images: try F.images(fields)))
        case "deleteListEntry":
            store.deleteListEntry(t, entry: try #require(entry))
        case "addRow":
            return json(store.addRow(t, fields: try F.objects(fields, "fields").map(FieldValue.init(raw:)), date: F.string(fields, "date"),
                                     note: F.string(fields, "note"), images: try F.images(fields)))
        case "editRow":
            let cells = fields?["fields"] == nil ? nil : try F.objects(fields, "fields").map(FieldValue.init(raw:))
            return json(store.editRow(t, entry: try #require(entry), fields: cells, note: F.given(fields, "note")))
        case "deleteRow":
            store.deleteRow(t, entry: try #require(entry))
        case "deleteTimeEntry":
            store.deleteTimeEntry(t, entry: try #require(entry))
        case "restoreEntry":
            store.restoreEntry(t, entry: try #require(entry))
        case "setEntryVisibility":
            // visibility === 'public' ? 'public' : 'unlisted'
            let word = try #require(step.visibility)
            return json(store.setEntryVisibility(t, entry: try #require(entry), visibility: word == "public" ? .public : .unlisted))
        case "startGameSession":
            return json(store.startGameSession(t, opponent: F.string(fields, "opponent"), date: F.string(fields, "date")))
        case "addGameRound":
            return json(store.addGameRound(t, session: try #require(session), round: GameRound(raw: step.round ?? [:])))
        case "editGameRound":
            return json(store.editGameRound(t, session: try #require(session), index: try #require(step.index),
                                            round: GameRound(raw: step.round ?? [:])))
        case "deleteGameRound":
            return json(store.deleteGameRound(t, session: try #require(session), index: try #require(step.index)))
        case "endGameSession":
            return json(store.endGameSession(t, session: try #require(session), result: F.result(fields)))
        case "setGameResult":
            return json(store.setGameResult(t, session: try #require(session), result: step.result.flatMap(GameResult.init(rawValue:))))
        case "setGameOpponent":
            return json(store.setGameOpponent(t, session: try #require(session), opponent: step.opponent))
        case "deleteGameSession":
            store.deleteGameSession(t, session: try #require(session))
        case "cancelGameSession":
            store.cancelGameSession(t, session: try #require(session))
        case "logGameSession":
            return json(store.logGameSession(t, rounds: try F.objects(fields, "rounds").map(GameRound.init(raw:)), opponent: F.string(fields, "opponent"),
                                             result: F.result(fields), date: F.string(fields, "date")))
        default:
            Issue.record("\(at): a step this test does not know")
        }
        return nil
    }

    /// `{ ok }` or `{ ok, rkey }`, as the JS answers.
    private static func json(_ result: OkResult) -> JSONValue {
        var out: JSONObject = ["ok": .bool(result.ok)]
        if let rkey = result.rkey { out["rkey"] = .string(rkey) }
        return .object(out)
    }
}
