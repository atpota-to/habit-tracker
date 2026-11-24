import Foundation
import Testing
@testable import TrackerKit

/// The store's load, time sessions and running clock beside
/// trackerStore.js's, step by step (`js-store-load-steps.json`,
/// `ios/Tools/trackerkit-data/store-load.mjs`): each sequence starts signed
/// out and online on a fresh rig over an empty PDS, as the JS run starts from
/// `resetTrackers`, and after every step what the store holds, the outbox,
/// the toasts, the writes and loads the step made, and what its call
/// answered are the JS's.
extension DrainLoadTests {
    @Test func theLoadAndTheClockStepByStepAsTheJS() async throws {
        let fixture = try JSStoreLoadFixture.load()
        #expect(fixture.did == Self.me && fixture.start == ISOTime.string(StoreRig.start))
        var steps = 0
        for sequence in fixture.sequences {
            let rig = try StoreRig(tids: fixture.tids)
            let store = rig.store
            var expected: JSONObject = [:]
            // The holds not yet let go, by collection, the oldest first.
            var holds: [String: [PreviewStoreServices.Hold]] = [:]

            func rkey(_ value: JSONValue?) -> String {
                let text = value?.stringValue ?? ""
                guard text.hasPrefix("tid:"), let n = Int(text.dropFirst(4)), fixture.tids.indices.contains(n - 1) else { return text }
                return fixture.tids[n - 1]
            }
            func tracker(_ value: JSONValue?) -> TrackerRef {
                let uri = value?.stringValue ?? ""
                if let held = store.trackers.first(where: { $0.uri == uri }) { return held }
                let parts = uri.split(separator: "/", omittingEmptySubsequences: false)
                return RepoRecord(uri: uri, rkey: parts.last.map(String.init) ?? "",
                                  collection: parts.dropLast().last.map(String.init) ?? "", value: [:])
            }
            func entry(_ trackerUri: JSONValue?, _ key: JSONValue?) -> EntryRef {
                let key = rkey(key)
                if let held = store.entriesByTracker[trackerUri?.stringValue ?? ""]?.first(where: { $0.rkey == key }) { return held }
                return RepoRecord(uri: buildAtUri(did: Self.me, collection: TrackerCollection.entry.nsid, rkey: key), rkey: key,
                                  collection: TrackerCollection.entry.nsid, value: [:])
            }
            /// `String??` from a key: absent is `.none`, null `.some(nil)`.
            func optional(_ step: JSONObject, _ key: String) -> String?? {
                guard let value = step[key] else { return .none }
                return .some(value.stringValue)
            }

            for (index, step) in sequence.steps.enumerated() {
                let name = step["do"]?.stringValue ?? ""
                let at = "\(sequence.name), step \(index + 1) (\(name))"
                rig.services.preview.clearCalls()
                var result: JSONValue?
                switch name {
                case "seed":
                    let records = (step["records"]?.arrayValue ?? []).compactMap(\.objectValue).map { record in
                        let collection = record["collection"]?.stringValue ?? ""
                        let key = record["rkey"]?.stringValue ?? ""
                        return RepoRecord(uri: buildAtUri(did: Self.me, collection: collection, rkey: key), rkey: key,
                                          cid: record["cid"]?.stringValue, collection: collection, value: record["value"]?.objectValue ?? [:])
                    }
                    rig.services.preview.seed(records, did: Self.me)
                case "paint":
                    rig.snapshots.write(StoreSnapshot(json: try #require(step["snapshot"]), did: Self.me), did: Self.me)
                case "init":
                    store.initialize(did: Self.me, handle: "me.test")
                case "reset":
                    store.reset()
                case "load":
                    store.spawn { await store.load() }
                case "fail":
                    let collection = try #require(step["collection"]?.stringValue)
                    rig.services.preview.fail(JSStoreLoadFixture.read(collection), with: try JSStoreLoadFixture.error(step["error"]),
                                              times: step["times"]?.intValue)
                case "clearFailures":
                    rig.services.preview.clearFailures()
                case "hold":
                    let collection = try #require(step["collection"]?.stringValue)
                    holds[collection, default: []].append(rig.services.preview.hold(JSStoreLoadFixture.read(collection)))
                case "release":
                    let collection = try #require(step["collection"]?.stringValue)
                    let hold = try #require(holds[collection]?.first, "\(at): nothing held")
                    holds[collection]?.removeFirst()
                    if step["error"] != nil {
                        hold.release(throwing: try JSStoreLoadFixture.error(step["error"]))
                    } else {
                        hold.release()
                    }
                case "offline":
                    rig.network.isOnline = false
                case "online":
                    rig.network.isOnline = true
                case "wait":
                    rig.clock.advance(by: Double(try #require(step["ms"]?.intValue)) / 1000)
                case "tick":
                    rig.timers.advance(by: StoreConstants.flushDebounce)
                case "put":
                    store.enqueuePut(try #require(step["collection"]?.stringValue), rkey: try #require(step["rkey"]?.stringValue),
                                     record: try #require(step["record"]?.objectValue))
                case "startClock":
                    result = JSStoreLoadFixture.answer(store.startClock(tracker(step["tracker"]), category: step["category"]?.stringValue,
                                                                        note: step["note"]?.stringValue))
                case "stopClock":
                    result = JSStoreLoadFixture.answer(store.stopClock())
                case "cancelClock":
                    store.cancelClock()
                case "settleLocalClock":
                    result = .bool(store.settleLocalClock())
                case "restoreClock":
                    let running = try #require(step["running"]?.objectValue)
                    result = JSStoreLoadFixture.answer(store.restoreClock(RunningClock(
                        trackerUri: running["trackerUri"]?.stringValue ?? "", startedAt: running["startedAt"]?.stringValue ?? "",
                        category: running["category"]?.stringValue, note: running["note"]?.stringValue)))
                case "setClockCategory":
                    store.setClockCategory(step["value"]?.stringValue)
                case "setClockNote":
                    store.setClockNote(step["value"]?.stringValue)
                case "addTimeEntry":
                    result = JSStoreLoadFixture.answer(store.addTimeEntry(
                        tracker(step["tracker"]), startedAt: step["startedAt"]?.stringValue ?? "", endedAt: step["endedAt"]?.stringValue ?? "",
                        category: step["category"]?.stringValue, note: step["note"]?.stringValue,
                        durationSeconds: step["durationSeconds"]?.doubleValue))
                case "editTimeEntry":
                    result = JSStoreLoadFixture.answer(store.editTimeEntry(
                        tracker(step["tracker"]), entry: entry(step["tracker"], step["rkey"]), startedAt: step["startedAt"]?.stringValue,
                        endedAt: step["endedAt"]?.stringValue, category: optional(step, "category"), note: optional(step, "note")))
                case "deleteTimeEntry":
                    store.deleteTimeEntry(tracker(step["tracker"]), entry: entry(step["tracker"], step["rkey"]))
                case "resolveTimerConflict":
                    let drop = (step["drop"]?.arrayValue ?? []).map(rkey)
                    let keep = step["keep"].map(rkey)
                    result = JSStoreLoadFixture.answer(store.resolveTimerConflict(
                        trackerUri: step["tracker"]?.stringValue ?? "", drop: drop, keep: keep))
                default:
                    Issue.record("\(at): a step this test does not know")
                }
                // Everything that can run, runs: all of it when nothing is
                // held, else as far as the held reads let it.
                if holds.values.allSatisfy(\.isEmpty) { await store.backgroundWork() }
                await rig.settle()

                for (key, value) in step["after"]?.objectValue ?? [:] { expected[key] = value }
                let seen = JSStoreLoadFixture.observe(rig)
                for key in expected.keys.sorted() {
                    #expect(seen[key] == expected[key], "\(at): \(key)")
                }
                #expect(result == step["result"], "\(at): the answer")
                steps += 1
            }
            let stillHeld = holds.values.contains { !$0.isEmpty }
            #expect(!stillHeld, "\(sequence.name): a read is still held")
            await store.backgroundWork()
        }
        #expect(steps > 400)
    }
}
