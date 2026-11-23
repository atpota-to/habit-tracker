import Foundation
import Testing
import TrackerKit

/// The collection registry (01 §3.1, §4.8) against trackerService.js's own
/// `NS`, `TRACKER_COLLECTIONS` and `TRACKER_SUBSTRATES` (`js-model-registry.json`).
@Suite struct CollectionsTests {
    struct Registry: Decodable {
        var ns: String
        /// Key to NSID. A dictionary here, so the order is checked through
        /// `OrderedJSON` below.
        var collections: [String: String]
        var substrates: [String]
    }

    private static func registry() throws -> Registry {
        try JSCoreFixture.load("js-model-registry")
    }

    /// The Swift case for a key of `TRACKER_COLLECTIONS`. The key and the
    /// raw value are the same word for every collection but one.
    private static func collection(forKey key: String) -> TrackerCollection? {
        key == "dashboardWidget" ? .dashboardWidget : TrackerCollection(rawValue: key)
    }

    @Test func theNamespaceIsTheWebs() throws {
        #expect(trackerNS == (try Self.registry().ns))
        #expect(singletonRkey == "self")
    }

    @Test func everyCollectionOfTheWebIsACase() throws {
        let registry = try Self.registry()
        #expect(registry.collections.count == TrackerCollection.allCases.count)
        for (key, nsid) in registry.collections {
            let collection = try #require(Self.collection(forKey: key), "TRACKER_COLLECTIONS.\(key) has no case")
            #expect(collection.nsid == nsid, "\(key)")
            #expect(TrackerCollection(nsid: nsid) == collection, "\(key)")
        }
        #expect(TrackerCollection.dashboardWidget.rawValue == "dashboard.widget")
        #expect(TrackerCollection.checkins.nsid != TrackerCollection.checkin.nsid)
    }

    /// The cases are in `TRACKER_COLLECTIONS`' key order, read from the
    /// fixture with its order kept.
    @Test func theCasesAreInTheRegistrysOrder() throws {
        let url = try #require(Bundle.module.url(forResource: "js-model-registry", withExtension: "json", subdirectory: "Fixtures"))
        guard case .object(let top) = try OrderedJSON.parse(Data(contentsOf: url)),
              case .object(let collections)? = top.first(where: { $0.key == "collections" })?.value
        else {
            Issue.record("js-model-registry.json has no collections object")
            return
        }
        #expect(collections.map { Self.collection(forKey: $0.key) } == TrackerCollection.allCases)
    }

    @Test func substrates() throws {
        let registry = try Self.registry()
        #expect(Substrate.order.map(\.rawValue) == registry.substrates)
        #expect(Substrate.allCases == Substrate.order)
        for substrate in Substrate.allCases {
            let nsid = try #require(registry.collections[substrate.rawValue])
            #expect(substrate.collection.nsid == nsid)
            #expect(substrate.collection.substrate == substrate)
            #expect(Substrate(collection: nsid) == substrate)
        }
        // Only the six tracker collections have one.
        #expect(TrackerCollection.allCases.filter { $0.substrate != nil } == Substrate.order.map(\.collection))
        #expect(TrackerCollection.entry.substrate == nil)
        #expect(Substrate(collection: TrackerCollection.entry.nsid) == nil)
    }

    @Test func anNSIDThatIsNotOurs() {
        for nsid in [
            "", "number", "to.atpota.tracker", "to.atpota.tracker.", "to.atpota.tracker.habit", "to.atpota.trackerxnumber",
            "app.bsky.feed.post", "To.atpota.tracker.number", "to.atpota.tracker.number ", " to.atpota.tracker.number",
            "to.atpota.tracker.number.x", "to.atpota.tracker.dashboardWidget", "to.atpota.tracker.\u{301}number", "to.atpota.tracker.Number",
        ] {
            #expect(TrackerCollection(nsid: nsid) == nil, "\(nsid.debugDescription)")
            #expect(Substrate(collection: nsid) == nil, "\(nsid.debugDescription)")
        }
        #expect(TrackerCollection(nsid: "to.atpota.tracker.dashboard.widget") == .dashboardWidget)
    }

    /// 01 §3.1: the six collections that hold one record at `self`.
    @Test func singletons() {
        #expect(TrackerCollection.allCases.filter(\.isSingleton) == [.preferences, .progress, .referral, .profile, .timer, .checkins])
        #expect(!TrackerCollection.checkin.isSingleton)
    }

    /// A lexicon enum is its raw string in JSON and in `Codable`, and an
    /// unknown string is nil, not an error, when read from a record.
    @Test func aLexEnumIsItsRawString() throws {
        #expect(Substrate.game.json == .string("game"))
        #expect(Substrate(json: .string("dataset")) == .dataset)
        #expect(Substrate(json: .string("habit")) == nil)
        #expect(Substrate(json: .string("Number")) == nil)
        #expect(Substrate(json: .int(0)) == nil)
        #expect(Substrate(json: .null) == nil)
        #expect(String(decoding: try JSONEncoder().encode([Substrate.number, .project]), as: UTF8.self) == #"["number","project"]"#)
        #expect(try JSONDecoder().decode([Substrate].self, from: Data(#"["time","list"]"#.utf8)) == [.time, .list])
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Substrate.self, from: Data(#""habit""#.utf8)) }
    }
}
