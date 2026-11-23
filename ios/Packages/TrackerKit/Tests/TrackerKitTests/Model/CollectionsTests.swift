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

    /// 01 §6.8's rows about the registry, as the spec writes them.
    @Test func theSpecsVectors() {
        #expect(TrackerCollection.allCases.map(\.nsid) == [
            "to.atpota.tracker.number", "to.atpota.tracker.time", "to.atpota.tracker.list", "to.atpota.tracker.dataset",
            "to.atpota.tracker.game", "to.atpota.tracker.project", "to.atpota.tracker.entry", "to.atpota.tracker.folder",
            "to.atpota.tracker.challenge", "to.atpota.tracker.challengeParticipant", "to.atpota.tracker.comment",
            "to.atpota.tracker.follow", "to.atpota.tracker.like", "to.atpota.tracker.block", "to.atpota.tracker.dashboard",
            "to.atpota.tracker.dashboard.widget", "to.atpota.tracker.preferences", "to.atpota.tracker.progress",
            "to.atpota.tracker.referral", "to.atpota.tracker.profile", "to.atpota.tracker.timer", "to.atpota.tracker.checkins",
            "to.atpota.tracker.checkin",
        ])
        #expect(TrackerCollection.allCases.count == 23)
        #expect(TrackerCollection.dashboardWidget.nsid == "to.atpota.tracker.dashboard.widget")
        #expect(TrackerCollection(nsid: "to.atpota.tracker.checkin") == .checkin)
        #expect(TrackerCollection(nsid: "to.atpota.tracker.checkins") == .checkins)
        #expect(Substrate.allCases.map(\.collection.nsid) == [
            "to.atpota.tracker.number", "to.atpota.tracker.time", "to.atpota.tracker.list", "to.atpota.tracker.dataset",
            "to.atpota.tracker.game", "to.atpota.tracker.project",
        ])
    }

    /// 01 §4.8: the input method a lexicon gives a tracker that names
    /// none. `EnumsTests` reads the same out of each substrate's lexicon.
    @Test func theInputMethodALexiconDefaultsTo() {
        #expect(Substrate.allCases.map(\.lexiconDefaultInputMethod) == [nil, .clock, nil, .form, .scorecard, nil])
        #expect(Substrate.time.lexiconDefaultInputMethod == .clock)
        #expect(Substrate.dataset.lexiconDefaultInputMethod == .form)
        #expect(Substrate.game.lexiconDefaultInputMethod == .scorecard)
        #expect(Substrate.number.lexiconDefaultInputMethod == nil)
        #expect(Substrate.list.lexiconDefaultInputMethod == nil)
        #expect(Substrate.project.lexiconDefaultInputMethod == nil)
    }

    /// The registry against `lexicons/*.json` (01 §1.1): a collection for
    /// every record lexicon and a record lexicon for every collection, each
    /// with the key rule its records are written by.
    @Test(.lexicons) func everyCollectionIsARecordLexicon() throws {
        let lexicons = try LexiconFiles.all()
        #expect(lexicons.count == 25)
        let records = lexicons.filter { $0.mainType == "record" }
        let spaces = lexicons.filter { $0.mainType == "space" }
        #expect(records.count == 23 && spaces.count == 2)
        #expect(records.map(\.id).sorted() == TrackerCollection.allCases.map(\.nsid).sorted())

        var keyRules: [String: [String]] = [:]
        for lexicon in records {
            let collection = try #require(TrackerCollection(nsid: lexicon.id), "\(lexicon.fileName) is no collection")
            #expect(lexicon.fileName == "\(collection.nsid).json")
            #expect(lexicon.name == collection.rawValue)
            // The six singletons are the six records keyed `self`.
            #expect(collection.isSingleton == (lexicon.key == "literal:self"), "\(lexicon.name) is keyed \(lexicon.key)")
            keyRules[lexicon.key, default: []].append(lexicon.name)
        }
        // 01 §1.1's Key column.
        #expect(Set(keyRules.keys) == ["tid", "any", "literal:self"])
        func named(_ collections: [TrackerCollection]) -> [String] { collections.map(\.rawValue).sorted() }
        #expect(keyRules["tid"] == named(Substrate.order.map(\.collection) + [.folder, .challenge, .comment, .dashboard, .dashboardWidget]))
        #expect(keyRules["any"] == named([.entry, .challengeParticipant, .follow, .like, .block, .checkin]))
        #expect(keyRules["literal:self"] == named(TrackerCollection.allCases.filter(\.isSingleton)))

        // A space declaration is no collection: no record is written to it.
        #expect(spaces.map(\.name) == ["group", "personal"])
        for space in spaces {
            #expect(TrackerCollection(nsid: space.id) == nil, "\(space.id)")
            #expect(Substrate(collection: space.id) == nil, "\(space.id)")
        }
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
