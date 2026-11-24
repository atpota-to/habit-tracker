import Foundation
import Testing
@testable import TrackerKit

/// The store's small types and tables (02 §1.1, §2.21, §3.2; 00 §3.16):
/// the slice maps, the refusals' words and the constants, against
/// `js-store-outbox-store.json` (trackerStore.js's own `LIST_SLICE`,
/// `SINGLETON_SLICE`, `SUBSTRATE_OF`, `LEAK_REFUSED`, `NOT_LOADED`,
/// `droppedWords` and toasts). It imports the package `@testable` for the
/// constants, which only the store reads.
@Suite struct StoreTypesTests {
    private static func fixture() throws -> JSStoreOutboxFixture.Store {
        try JSStoreOutboxFixture.load("js-store-outbox-store")
    }

    // MARK: The slice maps

    @Test func theListSlicesAreTheJSs() throws {
        let pairs = try Self.fixture().slices.list
        #expect(ListSlice.allCases.map { [$0.collection.nsid, $0.rawValue] } == pairs)
        for pair in pairs { #expect(ListSlice(nsid: pair[0])?.rawValue == pair[1]) }
        let listed = Set(pairs.map { $0[0] })
        for collection in TrackerCollection.allCases where !listed.contains(collection.nsid) {
            #expect(ListSlice(collection: collection) == nil, "\(collection)")
        }
        #expect(ListSlice(nsid: "to.atpota.tracker.habit") == nil && ListSlice(nsid: "") == nil)
    }

    @Test func theSingletonSlicesAreTheJSs() throws {
        let pairs = try Self.fixture().slices.singleton
        #expect(SingletonSlice.allCases.map { [$0.collection.nsid, $0.rawValue] } == pairs)
        for pair in pairs { #expect(SingletonSlice(nsid: pair[0])?.rawValue == pair[1]) }
        let listed = Set(pairs.map { $0[0] })
        for collection in TrackerCollection.allCases where !listed.contains(collection.nsid) {
            #expect(SingletonSlice(collection: collection) == nil, "\(collection)")
        }
        // The running clock is a singleton of the repo, and no slice.
        #expect(TrackerCollection.timer.isSingleton && SingletonSlice(collection: .timer) == nil)
    }

    @Test func theSubstrateMapIsTheJSs() throws {
        let pairs = try Self.fixture().slices.substrate
        #expect(Substrate.order.map { [$0.collection.nsid, $0.rawValue] } == pairs)
        for pair in pairs { #expect(TrackerCollection(nsid: pair[0])?.substrate?.rawValue == pair[1]) }
        let listed = Set(pairs.map { $0[0] })
        for collection in TrackerCollection.allCases where !listed.contains(collection.nsid) {
            #expect(collection.substrate == nil, "\(collection)")
        }
    }

    @Test func noCollectionIsKeptInTwoPlaces() {
        for collection in TrackerCollection.allCases {
            let places = [collection.substrate != nil, collection == .entry, ListSlice(collection: collection) != nil,
                          SingletonSlice(collection: collection) != nil].filter { $0 }.count
            #expect(places <= 1, "\(collection)")
        }
    }

    // MARK: The words

    @Test func theLeakAndNotLoadedWordsAreTheJSs() throws {
        let words = try Self.fixture().words
        #expect(LeakRefusal.allCases.map { [$0.rawValue, $0.message] } == words.leak)
        #expect(NotLoadedRefusal.allCases.map { [$0.rawValue, $0.message] } == words.notLoaded)
        // Compared by code unit: the apostrophes are curly.
        for (refusal, pair) in zip(LeakRefusal.allCases, words.leak) { #expect(refusal.message.utf8.elementsEqual(pair[1].utf8)) }
        for (refusal, pair) in zip(NotLoadedRefusal.allCases, words.notLoaded) { #expect(refusal.message.utf8.elementsEqual(pair[1].utf8)) }
        #expect(StoreRefusal.leak(.like).message == LeakRefusal.like.message)
        #expect(StoreRefusal.notLoaded(.checkins).message == NotLoadedRefusal.checkins.message)
    }

    @Test func notLoadedHasWordsForThreeSlices() {
        #expect(NotLoadedRefusal(slice: .preferences) == .preferences)
        #expect(NotLoadedRefusal(slice: .profile) == .profile)
        #expect(NotLoadedRefusal(slice: .checkins) == .checkins)
        #expect(NotLoadedRefusal(slice: .progress) == nil && NotLoadedRefusal(slice: .referral) == nil)
    }

    /// Every refusal the store words itself is one of its toasts, letter for
    /// letter; the two that carry words say those.
    @Test func everyRefusalSaysAToastOfTheStore() throws {
        let toasts = try Self.fixture().words.toasts
        let fixed: [StoreRefusal] = [.archived, .connected, .linkedMilestone, .clockOrphaned, .clockNotLoaded, .clockArchived,
                                     .checkinSpaceTracker, .checkinCap]
        for refusal in fixed {
            #expect(toasts.contains { $0.utf8.elementsEqual(refusal.message.utf8) }, "\(refusal): \(refusal.message)")
        }
        #expect(StoreRefusal.guardrail("Below the minimum of 2 km").message == "Below the minimum of 2 km")
        #expect(StoreRefusal.space("Couldn’t add that member.").message == "Couldn’t add that member.")
        #expect(StoreRefusal.checkinCap.message == "You can have up to 32 check-ins.")
        #expect(StoreRefusal.clockArchived.message.last == "n")
    }

    @Test func theDroppedWritesWordsAreTheJSs() throws {
        let dropped = try Self.fixture().words.dropped
        for row in dropped { #expect(StoreConstants.droppedWords(row.n).utf8.elementsEqual(row.words.utf8), "\(row.n)") }
        #expect(dropped.map(\.n).contains(1) && dropped.count == 5)
    }

    // MARK: The constants

    @Test func theConstantsAreTheJSs() throws {
        let constants = try Self.fixture().constants
        #expect(constants["foregroundResyncMinMs"] == 30_000 && StoreConstants.foregroundResyncMinInterval == .milliseconds(30_000))
        #expect(constants["flushDebounceMs"] == 200 && StoreConstants.flushDebounce == .milliseconds(200))
        #expect(constants["spaceFailLimit"] == StoreConstants.spaceFailLimit)
        #expect(constants["maxCheckins"] == StoreConstants.maxCheckins)
        #expect(constants["maxCheckinTrackers"] == StoreConstants.maxCheckinTrackers)
        #expect(constants["maxOccurrenceEntries"] == StoreConstants.maxOccurrenceEntries)
        #expect(constants["maxPauses"] == StoreConstants.maxPauses)
        #expect(constants["checkinNameMax"] == StoreConstants.checkinNameMax)
        #expect(constants["promptMax"] == StoreConstants.promptMax)
        #expect(constants.count == 9)
    }

    // MARK: The values

    @Test func theResultsStartAsTheJSAnswersStart() {
        #expect(OkResult(ok: true) == OkResult(ok: true, rkey: nil, refusal: nil))
        #expect(OkResult(ok: false, refusal: .archived) != OkResult(ok: false))
        #expect(CounterResult(ok: false).value == nil)
        #expect(ConnectionSyncResult(ok: true).capped == nil && ConnectionSyncResult(ok: true).changed == nil)
        #expect(ProfileImportResult(ok: false, empty: true) == ProfileImportResult(ok: false, empty: true, refused: false))
        #expect(LikeResult(ok: false, reason: "space").reason == "space")
        #expect(SpaceBundle(space: "at://did:plc:me/space/to.atpota.tracker.personal/self").trackers.isEmpty)
    }

    /// The JS `reason` strings; `noPending` is `'none'`, and inside an
    /// optional it is a reason, not nil (00 §6.4 pitfall 2).
    @Test func theReferralReasonsAreTheJSStrings() {
        #expect([ReferralReason.attributed, .self, .unconfirmed, .signedOut, .noPending].map(\.rawValue)
            == ["attributed", "self", "unconfirmed", "signedOut", "none"])
        let pending: ReferralReason? = .noPending
        #expect(pending != nil && ReferralResult(ok: false, reason: .noPending).reason == .noPending)
    }

    @Test func aPendingReferrerAndASliceReadAsTheJSWritesThem() throws {
        let referrer = try JSONDecoder().decode(PendingReferrer.self, from: Data(#"{"did":"did:plc:mira","ref":"mira.test"}"#.utf8))
        #expect(referrer == PendingReferrer(did: "did:plc:mira", ref: "mira.test"))
        #expect(try JSONDecoder().decode([SingletonSlice].self, from: Data(#"["preferences","checkins"]"#.utf8)) == [.preferences, .checkins])
        #expect(SingletonSlice(rawValue: "bogus") == nil)
    }
}
