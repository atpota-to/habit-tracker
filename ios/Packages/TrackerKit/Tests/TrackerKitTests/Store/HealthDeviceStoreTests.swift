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

    @Test func noFile() {
        let store = HealthDeviceStore(file: nil, log: .silent)
        #expect(store.update(D.steps) { $0.syncHere = true })
        store.reload()
        #expect(store.entry(D.steps)?.syncHere == true)
    }
}
