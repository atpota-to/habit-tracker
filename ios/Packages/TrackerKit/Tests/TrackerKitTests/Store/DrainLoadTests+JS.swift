import Foundation
import Testing
@testable import TrackerKit

/// The store's queue and drain beside trackerStore.js's, step by step
/// (`js-store-core-drain.json`, `ios/Tools/trackerkit-data/store-core.mjs`):
/// each sequence starts signed in and online on a fresh rig, as the JS run
/// starts from `resetTrackers` and `initTrackers`, and after every step the
/// writes made, the toasts up, `refused`, the outbox, the sync words, the
/// flush's debounce and what a claim answered are the JS's.
extension DrainLoadTests {
    @Test func theDrainStepByStepAsTheJS() async throws {
        let fixture = try JSStoreCoreFixture.load()
        #expect(fixture.did == Self.me && fixture.start == ISOTime.string(StoreRig.start))
        #expect(fixture.flushDebounceMs == 200 && StoreConstants.flushDebounce == .milliseconds(fixture.flushDebounceMs))
        var steps = 0
        for sequence in fixture.sequences {
            let rig = try StoreRig()
            await rig.signIn()
            for (index, step) in sequence.steps.enumerated() {
                let at = "\(sequence.name), step \(index + 1) (\(step.do))"
                rig.services.preview.clearCalls()
                rig.services.preview.clearFailures()
                rig.services.preview.script(writes: try (step.answers ?? []).map(JSStoreCoreFixture.error))
                var result: Bool?
                switch step.do {
                case "put":
                    rig.store.enqueuePut(try #require(step.collection), rkey: try #require(step.rkey), record: try #require(step.record),
                                         space: step.space)
                case "delete":
                    rig.store.enqueueDelete(try #require(step.collection), rkey: try #require(step.rkey), space: step.space)
                case "deletes":
                    rig.store.enqueueDeletes(try #require(step.collection), rkeys: try #require(step.rkeys), space: step.space)
                case "flush":
                    await rig.store.flush()
                case "tick":
                    rig.timers.advance(by: StoreConstants.flushDebounce)
                case "claim":
                    result = rig.store.claimRefused(step.uri)
                case "wasRefused":
                    result = rig.store.wasRefused(step.uri)
                case "forget":
                    rig.store.forgetRefused(step.uri)
                case "close":
                    for toast in rig.toasts.toasts { rig.toasts.dismiss(toast.id) }
                case "offline":
                    rig.network.isOnline = false
                case "online":
                    rig.network.isOnline = true
                case "wait":
                    rig.clock.advance(by: Double(try #require(step.ms)) / 1000)
                case "reset":
                    rig.store.reset()
                case "init":
                    rig.store.initialize(did: Self.me, handle: "me.test")
                default:
                    Issue.record("\(at): a step this test does not know")
                }
                await rig.store.backgroundWork()

                let calls = rig.services.writes.map { write in
                    JSStoreCoreFixture.Call(kind: write.kind == .putRecord || write.kind == .spacePutRecord ? "put" : "delete",
                                            collection: write.collection ?? "", rkey: write.rkey ?? "", space: write.space,
                                            record: write.kind == .putRecord || write.kind == .spacePutRecord ? write.record : nil)
                }
                #expect(calls == step.calls, "\(at): the writes")
                #expect(rig.toasts.toasts.map { JSStoreCoreFixture.Toast(message: $0.message, kind: $0.kind.rawValue) } == step.toasts,
                        "\(at): the toasts")
                #expect(rig.store.refused == step.refused, "\(at): refused")
                #expect(rig.outbox.ops(for: Self.me).map { JSStoreCoreFixture.Queued(key: $0.key, type: $0.type.rawValue) } == step.queued,
                        "\(at): the outbox")
                #expect(JSStoreCoreFixture.Sync(online: rig.sync.online, pending: rig.sync.pending, syncing: rig.sync.syncing) == step.sync,
                        "\(at): the sync words")
                #expect((rig.store.flushTimer != nil) == step.timer, "\(at): the debounce")
                #expect(result == step.result, "\(at): the answer")
                // HOOK(3k, TrackerStore+Load.swift): `step.loads`, the loads
                // the step started (a dropped put's reload, a resync's), once
                // the store loads: `rig.services.count(.loadEntriesByTracker)`.
                steps += 1
            }
        }
        #expect(steps > 300)
    }
}
