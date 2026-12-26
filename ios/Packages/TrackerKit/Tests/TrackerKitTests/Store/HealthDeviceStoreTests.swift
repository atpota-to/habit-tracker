// The Health device file's store (docs/ios/port/25-health-opt-in.md §9.2,
// §9.6 D6): what it writes, and that it never writes over what it couldn't
// read.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct HealthDeviceStoreTests {
    /// A file in memory that can be made to fail.
    final class File: HealthDeviceFile, @unchecked Sendable {
        struct Failure: Error {}
        var data: Data?
        var aside: Data?
        var readFails = false, writeFails = false, moveFails = false
        private(set) var writes = 0

        init(_ text: String? = nil) { data = text.map { Data($0.utf8) } }

        func read() throws -> Data? {
            if readFails { throw Failure() }
            return data
        }
        func write(_ data: Data) throws {
            if writeFails { throw Failure() }
            self.data = data
            writes += 1
        }
        func moveAside() throws {
            if moveFails { throw Failure() }
            aside = data
            data = nil
        }
        func removeAside() throws { aside = nil }
        func readAside() throws -> Data? { aside }
        func writeAside(_ data: Data) throws { aside = data }
        var state: HealthDeviceState { .decode(data) }
    }

    typealias D = HealthDeviceStateTests

    @Test func writesThrough() {
        let file = File()
        let store = HealthDeviceStore(file: file, log: .silent)
        #expect(store.state == HealthDeviceState())
        #expect(store.update(D.steps) { $0.syncHere = true; $0.metric = "steps" })
        #expect(store.entry(D.steps) == HealthDeviceEntry(syncHere: true, metric: "steps"))
        #expect(file.state == store.state && file.writes == 1)
        // The same again writes nothing.
        #expect(store.update(D.steps) { $0.syncHere = true })
        #expect(file.writes == 1)
        store.remove(D.steps)
        #expect(file.state == HealthDeviceState() && file.writes == 2)
        // A second launch reads it back.
        store.update(D.cycle) { $0.localLink = ["metric": "menstrualFlow"] }
        #expect(HealthDeviceStore(file: file, log: .silent).state == store.state)
        store.removeAll(did: "did:plc:abc")
        #expect(file.state.trackers.isEmpty)
    }

    /// What wasn't understood may be the account's that signs out: it goes,
    /// whether it was set aside before or is still where it was.
    @Test(arguments: [false, true]) func whatWasNotReadLeavesWithTheAccount(isSetAside: Bool) {
        let file = File("{\"version\": 99, \"trackers\": {\"\(D.steps)\": {}}}")
        let store = HealthDeviceStore(file: file, log: .silent)
        if isSetAside {
            store.update(D.steps) { $0.syncHere = true }
            #expect(file.aside != nil)
        }
        store.removeAll(did: "did:plc:abc")
        #expect(file.aside == nil && file.state == HealthDeviceState())
        #expect(!String(decoding: file.data ?? Data(), as: UTF8.self).contains("did:plc:abc"))
        #expect(HealthDeviceStore(file: file, log: .silent).state == HealthDeviceState())
    }

    /// An account's data was deleted (docs/design/account-deletion.md §8.2): a
    /// copy set aside may be another account's only one, so with others here
    /// it is read once more, and only this account's part goes.
    @Test func erasingOneAccount() {
        let mine = "at://did:plc:abc/to.atpota.tracker.number/a", theirs = "at://did:plc:other/to.atpota.tracker.number/b"
        func text(_ uris: String...) -> String { "{\"version\":1,\"trackers\":{" + uris.map { "\"\($0)\":{\"syncHere\":true}" }.joined(separator: ",") + "}}" }
        func names(_ data: Data?) -> [Bool] { [mine, theirs].map { String(decoding: data ?? Data(), as: UTF8.self).replacing("\\/", with: "/").contains($0) } }

        let file = File(text(mine, theirs)), store = HealthDeviceStore(file: file, log: .silent)
        file.aside = Data(text(mine, theirs).utf8)
        #expect(store.eraseAll(did: "did:plc:abc", isAlone: false))
        #expect(names(file.data) == [false, true] && names(file.aside) == [false, true])
        // Its own alone: the copy goes whole.
        file.aside = Data(text(mine).utf8)
        #expect(store.eraseAll(did: "did:plc:abc", isAlone: false) && file.aside == nil)
        // One that still can't be read stays for whoever it is of.
        file.aside = Data("{".utf8)
        #expect(store.eraseAll(did: "did:plc:abc", isAlone: false) && file.aside == Data("{".utf8))
        // Nobody else is here: whatever it is, it goes.
        #expect(store.eraseAll(did: "did:plc:abc", isAlone: true) && file.aside == nil)

        // What couldn't be written or read isn't said to be gone.
        store.update(mine) { $0.syncHere = true }
        file.writeFails = true
        #expect(!store.eraseAll(did: "did:plc:abc", isAlone: false) && names(file.data)[0])
        file.writeFails = false
        #expect(store.eraseAll(did: "did:plc:abc", isAlone: false) && names(file.data) == [false, true])
        let held = File(text(mine))
        held.readFails = true
        #expect(!HealthDeviceStore(file: held, log: .silent).eraseAll(did: "did:plc:abc", isAlone: false))
    }

    /// D6: a file that can't be read yet.
    @Test func heldUntilRead() {
        let file = File(D.example)
        file.readFails = true
        let store = HealthDeviceStore(file: file, log: .silent)
        #expect(store.state.trackers.isEmpty)
        #expect(!store.update("at://did:plc:abc/to.atpota.tracker.number/new") { $0.syncHere = true })
        #expect(!store.update(D.steps) { $0.syncHere = false })
        store.remove(D.run)
        #expect(store.entry(D.steps) == HealthDeviceEntry())
        #expect(file.writes == 0 && file.data == Data(D.example.utf8))
        store.reload()
        #expect(file.writes == 0)

        file.readFails = false
        store.reload()
        // The file's own, with what was changed since made again on it.
        #expect(store.state.trackers.count == 3)
        #expect(store.entry(D.run) == nil)
        #expect(store.entry(D.steps)?.syncHere == false)
        #expect(store.entry(D.steps)?.receipt == D.d1.trackers[D.steps]?.receipt)
        #expect(store.entry(D.cycle) == D.d1.trackers[D.cycle])
        #expect(file.state == store.state && file.writes == 1 && file.aside == nil)
        #expect(store.update(D.steps) { $0.syncHere = true })
        #expect(file.writes == 2)
    }

    @Test func nothingMissedWritesNothing() {
        let file = File(D.example)
        file.readFails = true
        let store = HealthDeviceStore(file: file, log: .silent)
        file.readFails = false
        store.reload()
        #expect(store.state == D.d1 && file.writes == 0)
        // Read already: another foreground reads nothing.
        file.data = nil
        store.reload()
        #expect(store.state == D.d1 && file.writes == 0)
    }

    /// D6: another version, or bytes that aren't the file.
    @Test(arguments: [#"{"version": 2, "trackers": {}}"#, "{", #"{"version":1,"trackers":{"a":7}}"#])
    func movedAsideFirst(_ text: String) {
        let file = File(text)
        let store = HealthDeviceStore(file: file, log: .silent)
        #expect(store.state.trackers.isEmpty && file.aside == nil && file.data == Data(text.utf8))
        file.moveFails = true
        #expect(!store.update(D.steps) { $0.syncHere = true })
        #expect(file.data == Data(text.utf8) && file.writes == 0)
        file.moveFails = false
        store.reload()
        #expect(file.aside == Data(text.utf8) && file.state == store.state)
        file.aside = nil
        store.update(D.steps) { $0.metric = "steps" }
        #expect(file.aside == nil && file.writes == 2)
    }

    @Test func aFailedWriteIsMadeAgain() {
        let file = File()
        let store = HealthDeviceStore(file: file, log: .silent)
        file.writeFails = true
        #expect(!store.update(D.steps) { $0.syncHere = true })
        #expect(store.entry(D.steps)?.syncHere == true)
        // Nothing changes, and it still isn't on disk.
        #expect(!store.update(D.steps) { $0.syncHere = true })
        file.writeFails = false
        store.reload()
        #expect(file.state == store.state && file.writes == 1)
    }

    /// §9.5 step 7: a consent that couldn't be written turns nothing on, now or later.
    @Test func aConsentThatIsntOnDisk() {
        typealias K = HealthCase
        let agree: (inout HealthDeviceEntry) -> Void = {
            $0.syncHere = true
            $0.metric = "steps"
            $0.receipt = HealthReceipt(wordsVersion: 1, copy: K.consent())
        }
        func publish(_ store: HealthDeviceStore) -> PublishDecision {
            K.base.with { $0.entry = store.entry(D.steps) }.publish()
        }
        // The write fails.
        let file = File()
        let store = HealthDeviceStore(file: file, log: .silent)
        file.writeFails = true
        #expect(!store.updateOnDisk(D.steps, agree))
        #expect(store.state == HealthDeviceState() && publish(store) == .hold(.notSyncedHere))
        file.writeFails = false
        store.reload()
        #expect(file.state == HealthDeviceState() && publish(store) == .hold(.notSyncedHere))
        #expect(store.updateOnDisk(D.steps, agree))
        #expect(file.state == store.state && publish(store) == .publish(backfill: false))
        let writes = file.writes
        #expect(store.updateOnDisk(D.steps, agree) && file.writes == writes)

        // The file can't be read yet.
        let locked = File(#"{"version":1,"trackers":{}}"#)
        locked.readFails = true
        let held = HealthDeviceStore(file: locked, log: .silent)
        #expect(!held.updateOnDisk(D.steps, agree) && publish(held) == .hold(.notSyncedHere))
        locked.readFails = false
        held.reload()
        #expect(publish(held) == .hold(.notSyncedHere) && locked.writes == 0)

        // Moved aside, then not written: what was read is written again.
        let damaged = File(#"{"version":1,"trackers":{"a":7,"b":{"syncHere":true}}}"#)
        let mixed = HealthDeviceStore(file: damaged, log: .silent)
        damaged.writeFails = true
        #expect(!mixed.updateOnDisk(D.steps, agree))
        damaged.writeFails = false
        mixed.reload()
        #expect(damaged.state.trackers == ["b": HealthDeviceEntry(syncHere: true)] && damaged.aside != nil)
    }

    /// One consent this build can't read, among whole entries: the file is kept.
    @Test func aDamagedConsentIsKept() {
        let text = D.example.replacingOccurrences(of: #""origin":"settings""#, with: #""origin":"widget""#)
        let file = File(text)
        let store = HealthDeviceStore(file: file, log: .silent)
        #expect(store.state.trackers.count == 3 && store.entry(D.steps)?.receipt?.copy == nil)
        #expect(store.update(D.steps) { $0.limitedFrom = nil })
        #expect(file.aside == Data(text.utf8))
    }

    @Test func noFile() {
        let store = HealthDeviceStore(file: nil, log: .silent)
        #expect(store.update(D.steps) { $0.syncHere = true })
        store.reload()
        #expect(store.entry(D.steps)?.syncHere == true)
    }
}
