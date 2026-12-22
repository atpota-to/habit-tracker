// KeyValueStore (docs/ios/port/00-conventions.md §3.9): the in-memory store
// and `UserDefaults` keep, replace and remove the same things.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct KeyValueStoreTests {
    /// What both stores must do.
    static func exercise(_ kv: some KeyValueStore) {
        #expect(kv.string(forKey: "tracker-share-a") == nil)
        #expect(kv.data(forKey: "tracker-share-a") == nil)

        kv.setString("{\"counts\":{}}", forKey: "tracker-share-a")
        #expect(kv.string(forKey: "tracker-share-a") == "{\"counts\":{}}")
        kv.setString("", forKey: "tracker-share-a")
        #expect(kv.string(forKey: "tracker-share-a") == "", "an empty string is kept, not removed")
        kv.setString("é ’ 👟", forKey: "tracker-share-a")
        #expect(kv.string(forKey: "tracker-share-a") == "é ’ 👟")
        kv.setString(nil, forKey: "tracker-share-a")
        #expect(kv.string(forKey: "tracker-share-a") == nil)
        kv.setString(nil, forKey: "tracker-share-a")

        kv.setData(Data([1, 2, 3]), forKey: "runningClock")
        #expect(kv.data(forKey: "runningClock") == Data([1, 2, 3]))
        #expect(kv.string(forKey: "runningClock") == nil)
        kv.setData(nil, forKey: "runningClock")
        #expect(kv.data(forKey: "runningClock") == nil)

        for key in ["tracker-spaces-did:plc:a", "tracker-spaces-did:plc:b", "tracker-share-did:plc:a", "ui-theme"] {
            kv.setString("x", forKey: key)
        }
        kv.setData(Data([9]), forKey: "tracker-spaces-data")
        kv.removeAll(withPrefix: "tracker-spaces-")
        #expect(kv.string(forKey: "tracker-spaces-did:plc:a") == nil)
        #expect(kv.string(forKey: "tracker-spaces-did:plc:b") == nil)
        #expect(kv.data(forKey: "tracker-spaces-data") == nil)
        #expect(kv.string(forKey: "tracker-share-did:plc:a") == "x")
        #expect(kv.string(forKey: "ui-theme") == "x")
    }

    @Test func memory() {
        let kv = MemoryKeyValueStore()
        Self.exercise(kv)
        #expect(kv.keys == ["tracker-share-did:plc:a", "ui-theme"])
        #expect(MemoryKeyValueStore().keys.isEmpty)
    }

    @Test func userDefaults() {
        let suite = "to.atpota.tracker.tests.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        Self.exercise(UserDefaultsKeyValueStore(suiteName: suite))
        // A second store over the suite reads what the first wrote.
        #expect(UserDefaultsKeyValueStore(suiteName: suite).string(forKey: "ui-theme") == "x")
        #expect(UserDefaults(suiteName: suite)?.string(forKey: "ui-theme") == "x")
    }

    /// The store is handed about as `any KeyValueStore`, across actors.
    @Test func sharedAcrossTasks() async {
        let kv: any KeyValueStore = MemoryKeyValueStore()
        await withTaskGroup(of: Void.self) { group in
            for n in 0 ..< 50 { group.addTask { kv.setString("\(n)", forKey: "k\(n)") } }
        }
        #expect((0 ..< 50).allSatisfy { kv.string(forKey: "k\($0)") == "\($0)" })
    }
}
