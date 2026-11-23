import Foundation
import Testing
import TrackerKit

/// The small stores' value types, which unit 2w declared ahead of the
/// stores themselves: the key-value store's protocol with its in-memory
/// form (00 §3.9), and what a toast is made of (00 §3.12). 02 gives no case
/// for any of them alone; these hold each to what 00 declares.
///
/// K3.3 adds 02 §5.22's cases with `ToastCenter` and the other stores.
@Suite struct SmallStoresTests {
    // MARK: MemoryKeyValueStore

    @Test func aStringIsKeptUntilItIsRemoved() {
        let store = MemoryKeyValueStore()
        #expect(store.string(forKey: "tracker-last-clock") == nil)
        store.setString("at://did:plc:me/to.atpota.tracker.time/3kread", forKey: "tracker-last-clock")
        #expect(store.string(forKey: "tracker-last-clock") == "at://did:plc:me/to.atpota.tracker.time/3kread")
        store.setString("", forKey: "tracker-last-clock")
        #expect(store.string(forKey: "tracker-last-clock") == "")              // "" is a value, as in localStorage
        store.setString(nil, forKey: "tracker-last-clock")
        #expect(store.string(forKey: "tracker-last-clock") == nil)
        store.setString(nil, forKey: "never-set")                              // removing what is not there is nothing
        #expect(store.string(forKey: "never-set") == nil)
    }

    @Test func bytesAreKeptUntilTheyAreRemoved() {
        let store = MemoryKeyValueStore()
        let bytes = Data([0x00, 0xFF, 0x7B, 0x7D])
        #expect(store.data(forKey: "runningClock") == nil)
        store.setData(bytes, forKey: "runningClock")
        #expect(store.data(forKey: "runningClock") == bytes)
        store.setData(Data(), forKey: "runningClock")
        #expect(store.data(forKey: "runningClock") == Data())
        store.setData(nil, forKey: "runningClock")
        #expect(store.data(forKey: "runningClock") == nil)
    }

    /// A key holds one value, of one kind.
    @Test func aKeyHoldsOneValue() {
        let store = MemoryKeyValueStore()
        store.setString("light", forKey: "ui-theme")
        #expect(store.data(forKey: "ui-theme") == nil)
        store.setData(Data("dark".utf8), forKey: "ui-theme")
        #expect(store.string(forKey: "ui-theme") == nil)
        #expect(store.data(forKey: "ui-theme") == Data("dark".utf8))
        store.setString("system", forKey: "ui-theme")
        #expect(store.string(forKey: "ui-theme") == "system" && store.data(forKey: "ui-theme") == nil)
        // Removing through either setter removes the key, whatever it held.
        store.setData(nil, forKey: "ui-theme")
        #expect(store.string(forKey: "ui-theme") == nil)
        store.setData(Data([1]), forKey: "ui-theme")
        store.setString(nil, forKey: "ui-theme")
        #expect(store.data(forKey: "ui-theme") == nil)
    }

    @Test func keysAreToldApartExactly() {
        let store = MemoryKeyValueStore()
        store.setString("a", forKey: "tracker-share-did:plc:a")
        store.setString("A", forKey: "tracker-share-did:plc:A")
        store.setString("b", forKey: "tracker-share-did:plc:a ")
        #expect(store.string(forKey: "tracker-share-did:plc:a") == "a")
        #expect(store.string(forKey: "tracker-share-did:plc:A") == "A")
        #expect(store.string(forKey: "tracker-share-did:plc:a ") == "b")
        #expect(store.string(forKey: "tracker-share-did:plc") == nil)
    }

    /// A key is its code units, as localStorage and `UserDefaults` hold
    /// one: not what Swift's `==` and `hasPrefix` call the same string or
    /// its start. The JS answers are a `Map`'s and `startsWith`'s.
    @Test func twoSpellingsOfOneCharacterAreTwoKeys() {
        // The Kelvin sign is not K.
        let signs = MemoryKeyValueStore()
        signs.setString("v", forKey: "\u{212A}")
        #expect(signs.string(forKey: "K") == nil)
        #expect(signs.string(forKey: "\u{212A}") == "v")

        // é composed and é decomposed are two keys, each with its own value.
        let accents = MemoryKeyValueStore()
        accents.setString("nfd", forKey: "e\u{301}")
        accents.setString("nfc", forKey: "\u{E9}")
        #expect(accents.string(forKey: "e\u{301}") == "nfd")
        #expect(accents.string(forKey: "\u{E9}") == "nfc")
        accents.setData(Data([1]), forKey: "\u{E9}")                           // the other kind replaces only its own key
        #expect(accents.string(forKey: "e\u{301}") == "nfd" && accents.string(forKey: "\u{E9}") == nil)
        accents.setString(nil, forKey: "e\u{301}")                            // and removing one leaves the other
        #expect(accents.string(forKey: "e\u{301}") == nil && accents.data(forKey: "\u{E9}") == Data([1]))
    }

    @Test func aPrefixIsReadByCodeUnitsToo() {
        // CR LF starts with CR, though the two are one Character.
        let lines = MemoryKeyValueStore()
        lines.setString("v", forKey: "\r\n")
        lines.removeAll(withPrefix: "\r")
        #expect(lines.string(forKey: "\r\n") == nil)

        // "e" + U+0301 + "x" starts with "e", and does not start with the composed é.
        let accents = MemoryKeyValueStore()
        accents.setString("v", forKey: "e\u{301}x")
        accents.removeAll(withPrefix: "\u{E9}")
        #expect(accents.string(forKey: "e\u{301}x") == "v")
        accents.removeAll(withPrefix: "e")
        #expect(accents.string(forKey: "e\u{301}x") == nil)
    }

    private struct KeysFixture: Decodable {
        var keys: Keys

        struct Keys: Decodable { var rows: [Row] }
        struct Row: Decodable { var units: [UInt16]; var same: [Int]; var startsWith: [Int] }
    }

    /// Every pair of `js-value-types.json`'s keys, each way round: whether
    /// a value set under one is found under the other, whether setting the
    /// other replaces it, and whether removing by the other as a prefix
    /// takes it, as a JS `Map` and `startsWith` answer.
    @Test func keysAreToldApartAsLocalStorageTellsThem() throws {
        let rows = try JSCoreFixture.load("js-value-types", as: KeysFixture.self).keys.rows
        let keys = rows.map { String(decoding: $0.units, as: UTF16.self) }
        #expect(rows.count == 44)
        // Each key is the fixture's code units (none was repaired on the way in).
        #expect(zip(keys, rows).allSatisfy { Array($0.utf16) == $1.units })
        var wrong: [String] = []
        var checked = 0
        for (i, row) in rows.enumerated() {
            for j in rows.indices {
                let pair = "set \(row.units), then \(rows[j].units)"
                let same = row.same.contains(j)

                let store = MemoryKeyValueStore()
                store.setString("first", forKey: keys[i])
                if (store.string(forKey: keys[j]) == "first") != same { wrong.append("\(pair): found is \(!same), JS \(same)") }
                store.setData(Data([2]), forKey: keys[j])
                // One key: the bytes replaced the string. Two keys: both are there.
                if (store.string(forKey: keys[i]) == nil) != same { wrong.append("\(pair): replaced is \(!same), JS \(same)") }
                if store.data(forKey: keys[j]) != Data([2]) { wrong.append("\(pair): the second value was not kept") }

                let starts = row.startsWith.contains(j)
                let other = MemoryKeyValueStore()
                other.setString("first", forKey: keys[i])
                other.setData(Data([3]), forKey: "\u{1F511}kept")                // no key of the fixture starts this one
                other.removeAll(withPrefix: keys[j])
                if (other.string(forKey: keys[i]) == nil) != starts { wrong.append("\(pair) as a prefix: removed is \(!starts), JS \(starts)") }
                if (other.data(forKey: "\u{1F511}kept") == nil) != rows[j].units.isEmpty { wrong.append("\(pair) as a prefix: took a key that does not start with it") }
                checked += 1
            }
        }
        #expect(checked == 44 * 44)
        #expect(wrong.isEmpty, "\(wrong.count) answers differ from the JS:\n\(wrong.prefix(8).joined(separator: "\n"))")
        // The fixture holds what this is about: a prefix that ends inside a Character, and one that is not one to Swift.
        let crlf = try #require(keys.firstIndex { Array($0.utf16) == [13, 10] })
        let cr = try #require(keys.firstIndex { Array($0.utf16) == [13] })
        #expect(rows[crlf].startsWith.contains(cr) && !keys[crlf].hasPrefix(keys[cr]))
        let kelvin = try #require(keys.firstIndex { Array($0.utf16) == [0x212A] })
        let k = try #require(keys.firstIndex { Array($0.utf16) == [75] })
        #expect(!rows[kelvin].same.contains(k) && keys[kelvin] == keys[k])
    }

    @Test func removingByPrefixTakesEveryKeyThatStartsWithIt() {
        let store = MemoryKeyValueStore()
        store.setString("{}", forKey: "tracker-checkin-device-did:plc:a")
        store.setString("{}", forKey: "tracker-checkin-later-did:plc:a")
        store.setData(Data([1]), forKey: "tracker-checkin-device-did:plc:b")
        store.setString("1", forKey: "tracker-share-did:plc:a")
        store.setString("1", forKey: "tracker-checkin-")
        store.setString("light", forKey: "ui-theme")

        store.removeAll(withPrefix: "tracker-checkin-device-")
        #expect(store.string(forKey: "tracker-checkin-device-did:plc:a") == nil)
        #expect(store.data(forKey: "tracker-checkin-device-did:plc:b") == nil)   // either kind
        #expect(store.string(forKey: "tracker-checkin-later-did:plc:a") == "{}")
        #expect(store.string(forKey: "tracker-checkin-") == "1")                 // shorter than the prefix

        store.removeAll(withPrefix: "tracker-checkin-")                          // the key that is the prefix goes too
        #expect(store.string(forKey: "tracker-checkin-later-did:plc:a") == nil && store.string(forKey: "tracker-checkin-") == nil)
        #expect(store.string(forKey: "tracker-share-did:plc:a") == "1" && store.string(forKey: "ui-theme") == "light")

        store.removeAll(withPrefix: "no-such-")                                  // nothing starts with it
        #expect(store.string(forKey: "ui-theme") == "light")
        store.removeAll(withPrefix: "")                                          // every key starts with nothing
        #expect(store.string(forKey: "tracker-share-did:plc:a") == nil && store.string(forKey: "ui-theme") == nil)
    }

    /// Two stores share nothing, and one store can be shared: it is what a
    /// util is handed as `any KeyValueStore` (04's `ClockMemory`).
    @Test func aStoreIsItsOwnAndCanBeShared() async {
        let first = MemoryKeyValueStore()
        let second = MemoryKeyValueStore()
        first.setString("1", forKey: "k")
        #expect(second.string(forKey: "k") == nil)

        let shared: any KeyValueStore = first
        await withTaskGroup(of: Void.self) { group in
            for n in 0..<200 {
                group.addTask {
                    shared.setString("\(n)", forKey: "key-\(n)")
                    shared.setData(Data([UInt8(n)]), forKey: "bytes-\(n)")
                }
            }
        }
        #expect((0..<200).allSatisfy { first.string(forKey: "key-\($0)") == "\($0)" && first.data(forKey: "bytes-\($0)") == Data([UInt8($0)]) })
        #expect(first.string(forKey: "k") == "1")
    }

    // MARK: ToastKind, ToastAction

    /// toastStore.js's `type` strings.
    @Test func aToastsKindIsSpelledAsTheJSSpellsIt() {
        #expect([ToastKind.info, .success, .error].map(\.rawValue) == ["info", "success", "error"])
        #expect(ToastKind(rawValue: "error") == .error)
        #expect(ToastKind(rawValue: "warning") == nil)
    }

    @MainActor private final class Tally {
        var count = 0
    }

    @MainActor @Test func anActionKeepsItsLabelAndDoesWhatItWasGiven() {
        let undone = Tally()
        let undo = ToastAction(label: "Undo") { undone.count += 1 }
        #expect(undo.label == "Undo")
        #expect(undone.count == 0)                 // making one runs nothing
        undo.perform()
        undo.perform()
        #expect(undone.count == 2)
        // A copy is the same action: it is handed to a toast and kept there.
        let kept = undo
        kept.perform()
        #expect(undone.count == 3 && kept.label == "Undo")
    }

    /// An action can be made off the main actor (a util builds one for its
    /// toast closure) and is run on it.
    @Test func anActionIsMadeAnywhereAndRunOnTheMainActor() async {
        let action = ToastAction(label: "See it") { MainActor.assertIsolated() }
        await MainActor.run { action.perform() }
        #expect(action.label == "See it")
    }
}
