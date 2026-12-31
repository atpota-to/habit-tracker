// C-293 (docs/ios/port/03-services.md §2.8.17): groups' pictures are kept in
// memory only, each read once at a time, and go with the account that read
// them.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

struct AtGroupPicturesTests {
    private static let a = "did:plc:a", b = "did:plc:b", crew = "did:plc:crew"

    /// What is read, and what it answers.
    private final class Reads: Sendable {
        private let state = Mutex<(asked: [String], size: Int, fails: Bool)>(([], 1, false))
        var asked: [String] { state.withLock { $0.asked } }
        func set(size: Int = 1, fails: Bool = false) { state.withLock { ($0.size, $0.fails) = (size, fails) } }
        func read(_ did: String, _ group: String, _ cid: String) throws -> AtGroupPicture {
            try state.withLock { state in
                state.asked.append("\(did.last!) \(group.dropFirst(8)) \(cid)")
                if state.fails { throw URLError(.notConnectedToInternet) }
                return AtGroupPicture(data: Data(count: state.size), type: "image/png")
            }
        }
    }

    private let reads = Reads()
    private let device = BFFRig.Device(offline: false, now: BFFRig.now)

    private func pictures(_ gate: FakeStoreServices.Gate? = nil) -> AtGroupPictures {
        AtGroupPictures(clock: device) { [reads] did, group, cid in
            let picture = try reads.read(did, group, cid)
            try await gate?.wait()
            return picture
        }
    }

    @Test func readOnceForEachAccount() async {
        let pictures = pictures()
        for _ in 0 ..< 2 {
            for did in [Self.a, Self.b] { #expect(await pictures.picture(of: Self.crew, cid: "c1", as: did) != nil) }
        }
        #expect(await pictures.picture(of: Self.crew, cid: "c2", as: Self.a) != nil)
        #expect(reads.asked == ["a crew c1", "b crew c1", "a crew c2"])
        // Nothing to ask for.
        for cid in [nil, ""] { #expect(await pictures.picture(of: Self.crew, cid: cid, as: Self.a) == nil) }
        #expect(await pictures.picture(of: "crew.test", cid: "c1", as: Self.a) == nil)
        #expect(reads.asked.count == 3)
    }

    /// Everyone who wants it waits for the one read, whoever asked first goes.
    @Test func oneReadAtATime() async {
        let gate = FakeStoreServices.Gate(), pictures = pictures(gate)
        let first = Task { await pictures.picture(of: Self.crew, cid: "c", as: Self.a) }
        while !gate.isWaiting { await Task.yield() }
        first.cancel()
        let others = (0 ..< 5).map { _ in Task { await pictures.picture(of: Self.crew, cid: "c", as: Self.a) } }
        for _ in 0 ..< 100 { await Task.yield() }
        gate.open()
        for other in others { #expect(await other.value != nil) }
        #expect(reads.asked.count == 1)
    }

    @Test func aFailureIsLeftAloneFiveMinutes() async {
        let pictures = pictures()
        reads.set(fails: true)
        #expect(await pictures.picture(of: Self.crew, cid: "c", as: Self.a) == nil)
        reads.set()
        device.pass(4 * 60 + 59)
        #expect(await pictures.picture(of: Self.crew, cid: "c", as: Self.a) == nil && reads.asked.count == 1)
        device.pass(1)
        #expect(await pictures.picture(of: Self.crew, cid: "c", as: Self.a) != nil && reads.asked.count == 2)
    }

    /// The account goes: what was read for it does too, one still being read among it.
    @Test func goesWithItsAccount() async {
        let gate = FakeStoreServices.Gate(), pictures = pictures(gate)
        let going = Task { await pictures.picture(of: Self.crew, cid: "c", as: Self.a) }
        let waiting = Task { await pictures.picture(of: Self.crew, cid: "c", as: Self.a) }
        let staying = Task { await pictures.picture(of: Self.crew, cid: "c", as: Self.b) }
        while reads.asked.count < 2 { await Task.yield() }
        for _ in 0 ..< 100 { await Task.yield() }
        await pictures.clear(did: Self.a)
        gate.open()
        #expect(await going.value == nil)
        #expect(await waiting.value == nil)
        #expect(await staying.value != nil)
        // Kept nowhere, so asked for again, and the other's isn't.
        #expect(await pictures.picture(of: Self.crew, cid: "c", as: Self.a) != nil)
        #expect(await pictures.picture(of: Self.crew, cid: "c", as: Self.b) != nil)
        #expect(reads.asked.filter { $0 == "a crew c" }.count == 2 && reads.asked.filter { $0 == "b crew c" }.count == 1)
    }

    /// The longest unasked for goes first, by how many there are and by their size.
    @Test func theOldestGo() async {
        let pictures = pictures()
        for n in 0 ..< AtGroupPictures.most { _ = await pictures.picture(of: Self.crew, cid: "c\(n)", as: Self.a) }
        _ = await pictures.picture(of: Self.crew, cid: "c0", as: Self.a)
        _ = await pictures.picture(of: Self.crew, cid: "more", as: Self.a)
        let asked = reads.asked.count
        _ = await pictures.picture(of: Self.crew, cid: "c0", as: Self.a)
        #expect(reads.asked.count == asked)
        _ = await pictures.picture(of: Self.crew, cid: "c1", as: Self.a)
        #expect(reads.asked.count == asked + 1)

        // One as big as the lot is still shown, and then goes first.
        reads.set(size: AtGroupPictures.mostBytes)
        #expect(await pictures.picture(of: Self.crew, cid: "big", as: Self.a) != nil)
        let before = reads.asked.count
        _ = await pictures.picture(of: Self.crew, cid: "big", as: Self.a)
        #expect(reads.asked.count == before)
        reads.set()
        _ = await pictures.picture(of: Self.crew, cid: "small", as: Self.a)
        _ = await pictures.picture(of: Self.crew, cid: "big", as: Self.a)
        #expect(reads.asked.count == before + 2)
    }

    /// Through the backend, as the account it is for, out of the group's meta space.
    @Test func overTheBackend() async {
        let rig = await GroupRig.signedIn()
        rig.backend.edit { $0.blobs["bafk"] = (Data([7]), "image/png") }
        let pictures = AtGroupPictures(client: rig.client, clock: rig.device)
        #expect(await pictures.picture(of: GroupBackend.crew, cid: "bafk", as: GroupBackend.blair) == AtGroupPicture(data: Data([7]), type: "image/png"))
        #expect(rig.backend.calls.last.map { [$0.did, $0.route] } == [GroupBackend.blair, "blob"])
        #expect(rig.backend.calls.last?.body == ["space": "at:space/did:plc:crew/org.atgrp.meta/self", "repo": .string(GroupBackend.crew), "cid": "bafk"])
        #expect(await pictures.picture(of: GroupBackend.crew, cid: "gone", as: GroupBackend.blair) == nil)
        // Nothing of it on the device.
        #expect(rig.kv.keys.allSatisfy { !$0.contains("bafk") })
    }
}
