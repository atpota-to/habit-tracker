import Foundation
import Observation
import Synchronization
import Testing
import TrackerKit

/// The small stores (02 §1.17, §2.24, §3.8) through what the app can reach
/// of them: the two key-value stores (00 §3.9), `ToastCenter` (00 §3.12),
/// `SyncStatus`, `CelebrationCenter` and `OnboardingState`, with 02 §5.22's
/// cases. The timed ones run in real time, as check-shell runs them
/// (`RealTime`, below).
///
/// `SmallStoresStepTests.swift` adds to this suite: each store beside the
/// JS, step by step, on a clock moved by hand.
@Suite struct SmallStoresTests {
    // MARK: The key-value stores

    /// The two stores. Every case of a key-value store runs against both.
    enum StoreKind: String, CaseIterable, Sendable {
        case memory, userDefaults

        /// Whether two keys that are one `String` to Swift (é composed and
        /// decomposed, K and the Kelvin sign) are two keys of the store, as
        /// they are of localStorage (00 §3.9).
        ///
        /// Apple's `UserDefaults` compares its keys by their code units.
        /// The one in swift-corelibs-foundation, which only these tests
        /// meet, compares them as Swift compares strings wherever two land
        /// in one bucket of its table, so there such a pair is one key or
        /// two by how the two hash and what else the table holds. Nothing
        /// can be asserted of it, and the cases about such pairs run
        /// against `UserDefaults` on Apple platforms only.
        var tellsTwinsApart: Bool {
            #if canImport(Darwin)
            true
            #else
            self == .memory
            #endif
        }

        static let thatTellTwinsApart = allCases.filter(\.tellsTwinsApart)
    }

    /// Hands a test empty stores of one kind, each its own, and takes away
    /// what the `UserDefaults` ones kept when the test is over.
    final class Stores {
        let kind: StoreKind
        private var suites: [String] = []

        init(_ kind: StoreKind) {
            self.kind = kind
        }

        func make() -> any KeyValueStore {
            switch kind {
            case .memory:
                return MemoryKeyValueStore()
            case .userDefaults:
                let suite = "trackerkit-tests-\(UUID().uuidString)"
                suites.append(suite)
                return UserDefaultsKeyValueStore(suiteName: suite)
            }
        }

        /// Empties every store made so far, which stay in use: for a test
        /// that needs an empty store thousands of times.
        func empty(_ stores: [any KeyValueStore]) {
            switch kind {
            case .memory:
                for store in stores { store.removeAll(withPrefix: "") }
            case .userDefaults:
                for suite in suites {
                    UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
                }
            }
        }

        func cleanUp() {
            for suite in suites {
                UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            }
            suites = []
        }
    }

    @Test(arguments: StoreKind.allCases)
    func aStringIsKeptUntilItIsRemoved(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let store = stores.make()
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

    @Test(arguments: StoreKind.allCases)
    func bytesAreKeptUntilTheyAreRemoved(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let store = stores.make()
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
    @Test(arguments: StoreKind.allCases)
    func aKeyHoldsOneValue(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let store = stores.make()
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

    @Test(arguments: StoreKind.allCases)
    func keysAreToldApartExactly(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let store = stores.make()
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
    @Test(arguments: StoreKind.thatTellTwinsApart)
    func twoSpellingsOfOneCharacterAreTwoKeys(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        // The Kelvin sign is not K.
        let signs = stores.make()
        signs.setString("v", forKey: "\u{212A}")
        #expect(signs.string(forKey: "K") == nil)
        #expect(signs.string(forKey: "\u{212A}") == "v")

        // é composed and é decomposed are two keys, each with its own value.
        let accents = stores.make()
        accents.setString("nfd", forKey: "e\u{301}")
        accents.setString("nfc", forKey: "\u{E9}")
        #expect(accents.string(forKey: "e\u{301}") == "nfd")
        #expect(accents.string(forKey: "\u{E9}") == "nfc")
        accents.setData(Data([1]), forKey: "\u{E9}")                           // the other kind replaces only its own key
        #expect(accents.string(forKey: "e\u{301}") == "nfd" && accents.string(forKey: "\u{E9}") == nil)
        accents.setString(nil, forKey: "e\u{301}")                            // and removing one leaves the other
        #expect(accents.string(forKey: "e\u{301}") == nil && accents.data(forKey: "\u{E9}") == Data([1]))
    }

    @Test(arguments: StoreKind.allCases)
    func aPrefixIsReadByCodeUnitsToo(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        // CR LF starts with CR, though the two are one Character.
        let lines = stores.make()
        lines.setString("v", forKey: "\r\n")
        lines.removeAll(withPrefix: "\r")
        #expect(lines.string(forKey: "\r\n") == nil)

        // "e" + U+0301 + "x" starts with "e", and does not start with the composed é.
        let accents = stores.make()
        accents.setString("v", forKey: "e\u{301}x")
        accents.removeAll(withPrefix: "\u{E9}")
        #expect(accents.string(forKey: "e\u{301}x") == "v")
        accents.removeAll(withPrefix: "e")
        #expect(accents.string(forKey: "e\u{301}x") == nil)
    }

    /// Two keys that are one `String` to Swift, both there at once: each is
    /// removed by a prefix that starts it and kept by one that does not.
    /// `UserDefaults` lists its keys as a Swift dictionary, which shows one
    /// of such a pair, so its store looks again after each key it removes
    /// and tries both spellings of what it is shown.
    @Test(arguments: StoreKind.thatTellTwinsApart)
    func twoSpellingsBothThereAreEachRemovedByTheirOwnPrefix(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let nfd = "e\u{301}x"
        let nfc = "\u{E9}x"

        let byLetter = stores.make()
        byLetter.setString("nfd", forKey: nfd)
        byLetter.setString("nfc", forKey: nfc)
        byLetter.removeAll(withPrefix: "e")                                    // starts the decomposed one only
        #expect(byLetter.string(forKey: nfd) == nil)
        #expect(byLetter.string(forKey: nfc) == "nfc")

        let byAccent = stores.make()
        byAccent.setString("nfc", forKey: nfc)                                 // the other order of writing
        byAccent.setString("nfd", forKey: nfd)
        byAccent.removeAll(withPrefix: "\u{E9}")                               // starts the composed one only
        #expect(byAccent.string(forKey: nfc) == nil)
        #expect(byAccent.string(forKey: nfd) == "nfd")

        let both = stores.make()
        both.setString("nfd", forKey: nfd)
        both.setData(Data([1]), forKey: nfc)
        both.setString("kelvin", forKey: "\u{212A}")
        both.setString("k", forKey: "K")
        both.removeAll(withPrefix: "")                                         // every key starts with nothing
        #expect(both.string(forKey: nfd) == nil && both.data(forKey: nfc) == nil)
        #expect(both.string(forKey: "\u{212A}") == nil && both.string(forKey: "K") == nil)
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
    ///
    /// A pair that is one `String` to Swift is left out for a store that
    /// cannot tell such a pair apart (`tellsTwinsApart`): eight pairs, each
    /// way round, of `UserDefaults` off Apple platforms.
    @Test(arguments: StoreKind.allCases)
    func keysAreToldApartAsLocalStorageTellsThem(_ kind: StoreKind) throws {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let rows = try JSCoreFixture.load("js-value-types", as: KeysFixture.self).keys.rows
        let keys = rows.map { String(decoding: $0.units, as: UTF16.self) }
        #expect(rows.count == 44)
        // Each key is the fixture's code units (none was repaired on the way in).
        #expect(zip(keys, rows).allSatisfy { Array($0.utf16) == $1.units })
        var wrong: [String] = []
        var checked = 0
        var twins = 0
        // Two stores for the whole test, emptied after each pair.
        let store = stores.make()
        let other = stores.make()
        for (i, row) in rows.enumerated() {
            for j in rows.indices {
                if keys[i] == keys[j], row.units != rows[j].units {
                    twins += 1
                    if !kind.tellsTwinsApart { continue }
                }
                let pair = "set \(row.units), then \(rows[j].units)"
                let same = row.same.contains(j)

                store.setString("first", forKey: keys[i])
                if (store.string(forKey: keys[j]) == "first") != same { wrong.append("\(pair): found is \(!same), JS \(same)") }
                store.setData(Data([2]), forKey: keys[j])
                // One key: the bytes replaced the string. Two keys: both are there.
                if (store.string(forKey: keys[i]) == nil) != same { wrong.append("\(pair): replaced is \(!same), JS \(same)") }
                if store.data(forKey: keys[j]) != Data([2]) { wrong.append("\(pair): the second value was not kept") }

                let starts = row.startsWith.contains(j)
                other.setString("first", forKey: keys[i])
                other.setData(Data([3]), forKey: "\u{1F511}kept")                // no key of the fixture starts this one
                other.removeAll(withPrefix: keys[j])
                if (other.string(forKey: keys[i]) == nil) != starts { wrong.append("\(pair) as a prefix: removed is \(!starts), JS \(starts)") }
                if (other.data(forKey: "\u{1F511}kept") == nil) != rows[j].units.isEmpty { wrong.append("\(pair) as a prefix: took a key that does not start with it") }
                checked += 1
                stores.empty([store, other])
                if store.string(forKey: keys[i]) != nil || store.data(forKey: keys[j]) != nil || other.string(forKey: keys[i]) != nil || other.data(forKey: "\u{1F511}kept") != nil {
                    wrong.append("\(pair): the stores were not emptied for the next pair")
                }
            }
        }
        #expect(twins == 16)
        #expect(checked == (kind.tellsTwinsApart ? 44 * 44 : 44 * 44 - twins))
        #expect(wrong.isEmpty, "\(wrong.count) answers differ from the JS:\n\(wrong.prefix(8).joined(separator: "\n"))")
        // The fixture holds what this is about: a prefix that ends inside a Character, and one that is not one to Swift.
        let crlf = try #require(keys.firstIndex { Array($0.utf16) == [13, 10] })
        let cr = try #require(keys.firstIndex { Array($0.utf16) == [13] })
        #expect(rows[crlf].startsWith.contains(cr) && !keys[crlf].hasPrefix(keys[cr]))
        let kelvin = try #require(keys.firstIndex { Array($0.utf16) == [0x212A] })
        let k = try #require(keys.firstIndex { Array($0.utf16) == [75] })
        #expect(!rows[kelvin].same.contains(k) && keys[kelvin] == keys[k])
    }

    @Test(arguments: StoreKind.allCases)
    func removingByPrefixTakesEveryKeyThatStartsWithIt(_ kind: StoreKind) {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let store = stores.make()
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
    @Test(arguments: StoreKind.allCases)
    func aStoreIsItsOwnAndCanBeShared(_ kind: StoreKind) async {
        let stores = Stores(kind)
        defer { stores.cleanUp() }
        let first = stores.make()
        let second = stores.make()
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

    // MARK: UserDefaultsKeyValueStore

    /// Two stores over one suite are one store: the app's, a widget's and
    /// an intent's all open the App Group's.
    @Test func twoStoresOverOneSuiteAreOne() {
        let suite = "trackerkit-tests-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        let app = UserDefaultsKeyValueStore(suiteName: suite)
        let widget = UserDefaultsKeyValueStore(suiteName: suite)
        app.setString("dark", forKey: "ui-theme")
        app.setData(Data([7]), forKey: "runningClock")
        #expect(widget.string(forKey: "ui-theme") == "dark")
        #expect(widget.data(forKey: "runningClock") == Data([7]))
        widget.removeAll(withPrefix: "ui-")
        #expect(app.string(forKey: "ui-theme") == nil && app.data(forKey: "runningClock") == Data([7]))
        // And it is the suite's own defaults that hold them.
        #expect(UserDefaults(suiteName: suite)?.data(forKey: "runningClock") == Data([7]))
    }

    /// What something else left in the suite that is neither a string nor
    /// bytes reads as nothing, and still goes with its prefix.
    @Test func aValueOfAnotherKindReadsAsNothing() throws {
        let suite = "trackerkit-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(42, forKey: "tracker-count")
        defaults.set(true, forKey: "tracker-flag")
        defaults.set(["a", "b"], forKey: "tracker-list")
        let store = UserDefaultsKeyValueStore(suiteName: suite)
        for key in ["tracker-count", "tracker-flag", "tracker-list"] {
            #expect(store.string(forKey: key) == nil && store.data(forKey: key) == nil, "\(key)")
        }
        store.removeAll(withPrefix: "tracker-")
        #expect(defaults.object(forKey: "tracker-count") == nil && defaults.object(forKey: "tracker-flag") == nil && defaults.object(forKey: "tracker-list") == nil)
    }

    /// No suite is the app's own defaults. Nothing is written there: the
    /// test only reads a key no one has set.
    @Test func noSuiteIsTheAppsOwnDefaults() {
        let store = UserDefaultsKeyValueStore(suiteName: nil)
        #expect(store.string(forKey: "trackerkit-tests-never-set-\(UUID().uuidString)") == nil)
        store.removeAll(withPrefix: "trackerkit-tests-never-set-")             // and removing nothing ends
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

    // MARK: Observation

    /// How often something a view reads was about to change. Observation
    /// tells a reader once, as the change is made, and the reader reads
    /// again: `watch` is one such reading.
    final class Changes: Sendable {
        private let seen = Mutex(0)

        var count: Int {
            seen.withLock { $0 }
        }

        @MainActor func watch(_ read: () -> Void) {
            withObservationTracking(read, onChange: { self.seen.withLock { $0 += 1 } })
        }
    }

    // MARK: ToastCenter (02 §5.22)

    /// "Toast ids 1, 2, 3…; `push(ttl: nil)` stays; dismiss removes."
    @MainActor @Test func toastIdsCountFromOneAndDismissRemoves() {
        let toasts = ToastCenter()
        #expect(toasts.toasts.isEmpty)
        let a = toasts.push("Saved", ttl: nil)
        let b = toasts.push("Couldn\u{2019}t queue an offline change.", .error, ttl: nil)
        let c = toasts.push("Signed out", ttl: .zero, dismissible: false)
        #expect(a == 1 && b == 2 && c == 3)
        #expect(toasts.toasts.map(\.id) == [1, 2, 3])
        toasts.dismiss(b)
        #expect(toasts.toasts.map(\.id) == [1, 3] && !toasts.isShowing(b) && toasts.isShowing(a))
        toasts.dismiss(b)                                                       // twice is once
        toasts.dismiss(99)                                                      // and one that never was is nothing
        #expect(toasts.toasts.map(\.id) == [1, 3])
        #expect(toasts.push("Saved", ttl: nil) == 4)                            // an id is never used again
        // Two centers count for themselves.
        #expect(ToastCenter().push("Saved", ttl: nil) == 1)
    }

    /// A toast is what it was pushed as, and a bare push is a plain notice
    /// that can be closed (toastStore.js's defaults).
    @MainActor @Test func aToastIsWhatItWasPushedAs() {
        let toasts = ToastCenter()
        let seen = Tally()
        toasts.push("Saved")
        toasts.push("Entry deleted", .success, ttl: .milliseconds(2500), action: ToastAction(label: "Undo") { seen.count += 1 })
        toasts.push("Signed out", .error, ttl: nil, dismissible: false)
        let plain = toasts.toasts[0]
        #expect(plain.id == 1 && plain.message == "Saved" && plain.kind == .info && plain.action == nil && plain.dismissible)
        let undo = toasts.toasts[1]
        #expect(undo.id == 2 && undo.message == "Entry deleted" && undo.kind == .success && undo.action?.label == "Undo" && undo.dismissible)
        undo.action?.perform()
        #expect(seen.count == 1)
        let state = toasts.toasts[2]
        #expect(state.id == 3 && state.kind == .error && state.action == nil && !state.dismissible)
        #expect(ToastCenter.actionTTL == .milliseconds(8000))
        // A toast can be made by hand, for a preview of the view that draws one.
        let sample = ToastCenter.Toast(id: 9, message: "Level 7 \u{B7} Sapling", kind: .success)
        #expect(sample.id == 9 && sample.action == nil && sample.dismissible)
    }

    /// The list is observed: a view that reads it is told when a toast
    /// goes up and when one comes down.
    @MainActor @Test func theToastsAreObserved() {
        let toasts = ToastCenter()
        let changes = Changes()
        changes.watch { _ = toasts.toasts }
        let id = toasts.push("Saved", ttl: nil)
        #expect(changes.count == 1)
        changes.watch { _ = toasts.toasts }
        toasts.hold(id, true)                                                   // nothing a view reads
        toasts.dismiss(99)
        #expect(changes.count == 1)
        toasts.dismiss(id)
        #expect(changes.count == 2)
    }

    // MARK: SyncStatus (02 §5.22)

    @MainActor @Test func syncStartsOnlineWithNothingQueued() {
        let sync = SyncStatus()
        #expect(sync.online && sync.pending == 0 && !sync.syncing && !sync.waited)
        #expect(SyncStatus.waitInterval == .milliseconds(3000))
    }

    /// check-shell "syncStore · the online flag follows the browser, signed
    /// in or out": the app's network monitor sets it with no account bound
    /// and nothing else about the store set.
    @MainActor @Test func theOnlineFlagFollowsTheDevice() {
        let sync = SyncStatus()
        sync.set(online: true)
        sync.set(online: false)
        #expect(!sync.online, "offline: the flag drops")
        sync.set(online: true)
        #expect(sync.online, "back online: the flag rises again")
        #expect(sync.pending == 0 && !sync.syncing && !sync.waited)
    }

    /// A `set` that changes nothing tells no one: the store sets `pending`
    /// after every write.
    @MainActor @Test func aSetThatChangesNothingTellsNoOne() {
        let sync = SyncStatus()
        sync.set(pending: 2)
        let changes = Changes()
        let read = {
            _ = sync.online
            _ = sync.pending
            _ = sync.syncing
            _ = sync.waited
        }
        changes.watch(read)
        sync.set(pending: 2)
        sync.set(online: true, syncing: false)
        sync.set()
        #expect(changes.count == 0)
        sync.set(pending: 3)
        #expect(changes.count == 1)
        changes.watch(read)
        sync.set(online: false, pending: 0, syncing: true)                      // one reading is told once, of the first change
        #expect(changes.count == 2)
        #expect(!sync.online && sync.pending == 0 && sync.syncing)
    }

    // MARK: CelebrationCenter (02 §5.22)

    private static let goal = ["title": "Goal reached \u{B7} Stretch", "kind": "goal"]
    private static let water = ["title": "Goal reached \u{B7} Water", "kind": "goal"]
    private static let project = ["title": "Project complete", "kind": "project"]

    /// "`hold()`, `celebrate(a)`, `celebrate(b)`, release → `pending == b`
    /// (id 2), `held == false`; releasing twice is a no-op; nested holds
    /// release only on the last."
    @MainActor @Test func aHoldKeepsTheLastCelebrationUntilItIsReleased() {
        let center = CelebrationCenter()
        #expect(center.pending == nil && !center.held && center.retracted == nil)
        let release = center.hold()
        #expect(center.held)
        #expect(center.celebrate(Self.goal) == 1)
        #expect(center.celebrate(Self.water) == 2)
        #expect(center.pending == nil, "held: nothing is said yet")
        release()
        #expect(center.pending == CelebrationCenter.Pending(id: 2, payload: Self.water))
        #expect(!center.held)
        release()                                                              // twice is once
        #expect(center.pending?.id == 2 && !center.held)

        // Nested holds release only on the last.
        center.clear()
        let outer = center.hold()
        let inner = center.hold()
        center.celebrate(Self.project)
        inner()
        #expect(center.held && center.pending == nil)
        inner()                                                                // a second call does not release the outer one
        #expect(center.held && center.pending == nil)
        outer()
        #expect(!center.held && center.pending == CelebrationCenter.Pending(id: 3, payload: Self.project))
    }

    /// check-shell "celebrationStore · retractCelebration".
    @MainActor @Test func aCelebrationIsTakenBack() {
        let center = CelebrationCenter()
        let a: Int = center.celebrate(Self.goal)                               // celebrate returns its id
        center.retract(a)
        #expect(center.pending == nil, "not said yet: dropped before it is said")
        #expect(center.retracted == nil)
        let b = center.celebrate(Self.water)
        center.clear()
        center.retract(b)
        #expect(center.retracted == b, "already said: Celebration is told to take its toast down")
        let release = center.hold()
        let c = center.celebrate(Self.project)
        center.retract(c)
        release()
        #expect(center.pending == nil && !center.held, "held and taken back: never said")
        #expect(center.retracted == b, "and the one taken back during the hold was never marked")
        center.retract(nil)                                                     // no id: nothing
        #expect(center.retracted == b && center.pending == nil)
    }

    /// A celebration without a hold is pending at once, and a hold keeps
    /// what was pending before it.
    @MainActor @Test func aCelebrationIsPendingUntilItIsCleared() {
        let center = CelebrationCenter()
        let id = center.celebrate(Self.goal)
        #expect(center.pending == CelebrationCenter.Pending(id: id, payload: Self.goal))
        let release = center.hold()
        #expect(center.pending?.id == id && center.held)
        release()
        #expect(center.pending?.id == id && !center.held)
        center.clear()
        #expect(center.pending == nil && center.retracted == nil)
    }

    @MainActor @Test func theCelebrationIsObserved() {
        let center = CelebrationCenter()
        let changes = Changes()
        let read = {
            _ = center.pending
            _ = center.held
            _ = center.retracted
        }
        changes.watch(read)
        let id = center.celebrate(Self.goal)
        #expect(changes.count == 1)
        changes.watch(read)
        let release = center.hold()
        #expect(changes.count == 2)
        changes.watch(read)
        center.celebrate(Self.water)                                            // waits behind the hold: nothing a view reads changed
        center.retract(nil)
        #expect(changes.count == 2)
        release()
        #expect(changes.count == 3)
        changes.watch(read)
        center.retract(id)                                                      // said already: `retracted`
        #expect(changes.count == 4 && center.retracted == id)
    }

    // MARK: OnboardingState

    @MainActor @Test func firstRunIsReplayedByHand() {
        let onboarding = OnboardingState()
        #expect(!onboarding.open)
        let changes = Changes()
        changes.watch { _ = onboarding.open }
        onboarding.show()
        #expect(onboarding.open && changes.count == 1)
        changes.watch { _ = onboarding.open }
        onboarding.show()                                                       // open already: no one is told
        #expect(onboarding.open && changes.count == 1)
        onboarding.close()
        #expect(!onboarding.open && changes.count == 2)
        onboarding.close()
        #expect(!onboarding.open)
    }

    // MARK: In real time

    /// The cases that wait on the real clock, one at a time so that none
    /// holds the main actor while another is counting milliseconds. The
    /// waits are check-shell's.
    @Suite(.serialized) struct RealTime {
        static func sleep(_ ms: Int) async {
            try? await Task.sleep(for: .milliseconds(ms))
        }

        /// After check-shell's sleep, waits for what a timer does, up to ten
        /// minutes: on a shared machine a whole run can hold the timer's
        /// task for two minutes (unit 3e saw 124 s). A passing wait returns
        /// as soon as `done` holds.
        @MainActor static func settle(_ done: () -> Bool) async {
            let give = ContinuousClock.now + .seconds(600)
            while !done(), ContinuousClock.now < give { await sleep(5) }
        }

        /// check-shell "toastStore · a toast waits while held, and an
        /// action buys time", its sleeps as they are.
        @MainActor @Test func aToastWaitsWhileHeldAndAnActionBuysTime() async {
            let toasts = ToastCenter()
            let a = toasts.push("Saved", .info, ttl: .milliseconds(40))
            toasts.hold(a, true)
            await Self.sleep(90)
            #expect(toasts.isShowing(a), "held (focus or the pointer inside), it outlives its ttl")
            toasts.hold(a, false)
            await Self.sleep(90)
            await Self.settle { !toasts.isShowing(a) }
            #expect(!toasts.isShowing(a), "let go, it runs on with what it had left and goes")

            let b = toasts.push("Unblocked @sam.", .info, ttl: .milliseconds(40), action: ToastAction(label: "Undo") {})
            await Self.sleep(90)
            #expect(ToastCenter.actionTTL >= .milliseconds(8000) && toasts.isShowing(b), "a toast with an action lives at least 8000 ms")
            toasts.dismiss(b)
            #expect(!toasts.isShowing(b), "dismissed, it goes at once")
            toasts.hold(b, true)
            toasts.hold(b, false)
            #expect(!toasts.isShowing(b), "holding a toast that has gone does nothing")

            let c = toasts.push("Signed out", .info, ttl: .zero)
            toasts.hold(c, true)
            toasts.hold(c, false)
            await Self.sleep(20)
            #expect(toasts.isShowing(c), "ttl 0 (a toast that stands for a state) has no timer to run")
            toasts.dismiss(c)
            #expect(toasts.toasts.isEmpty)
        }

        /// A timed toast goes by itself and its reader is told. One
        /// dismissed first is not taken down a second time when its timer
        /// would have run, and one with no ttl stays, however long.
        @MainActor @Test func aTimedToastGoesByItselfOnce() async {
            let toasts = ToastCenter()
            let a = toasts.push("Saved", ttl: .milliseconds(30))
            let b = toasts.push("Saved", ttl: .milliseconds(30))
            toasts.dismiss(a)
            let c = toasts.push("Signed out", ttl: nil)
            #expect(toasts.toasts.map(\.id) == [b, c])
            let changes = Changes()
            changes.watch { _ = toasts.toasts }
            await Self.sleep(90)
            await Self.settle { toasts.toasts.map(\.id) == [c] }
            #expect(toasts.toasts.map(\.id) == [c])
            #expect(changes.count == 1)
        }

        /// check-shell "syncStore · waited", its wait as it is. Beside it,
        /// a wait that was broken off: the busy spell ended before the
        /// interval was up, so it never says so.
        @MainActor @Test func changesThatWaitAreSaidOnlyAfterTheWait() async {
            let sync = SyncStatus()
            let broken = SyncStatus()
            sync.set(pending: 0, syncing: false)
            #expect(!sync.waited, "nothing to sync: not waited")
            sync.set(pending: 1)
            #expect(!sync.waited, "a change just queued: not waited yet")
            sync.set(pending: 0)
            #expect(!sync.waited, "synced in a moment: never says so")
            sync.set(pending: 1)
            sync.set(syncing: true)
            sync.set(online: false)
            broken.set(pending: 1)
            broken.set(pending: 0)
            let changes = Changes()
            changes.watch { _ = sync.waited }
            try? await Task.sleep(for: SyncStatus.waitInterval + .milliseconds(50))
            await Self.settle { sync.waited }
            #expect(sync.waited, "still waiting after the wait (a flush, offline between): waited")
            #expect(changes.count == 1)
            #expect(!sync.online && sync.pending == 1 && sync.syncing)
            #expect(!broken.waited)
            sync.set(online: true, pending: 0, syncing: false)
            #expect(!sync.waited, "synced: cleared")
            #expect(sync.online && sync.pending == 0 && !sync.syncing)
        }
    }
}
