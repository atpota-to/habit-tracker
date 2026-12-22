// Where each collection's records live (docs/ios/port/02-store.md §1.1, §2.2;
// `LIST_SLICE`, `SINGLETON_SLICE`, `SUBSTRATE_OF`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct StoreCollectionsTests {
    /// The JS maps, by the names the state uses.
    @Test func slices() {
        let lists = [
            "folder": "folders", "challenge": "challenges", "challengeParticipant": "participations", "follow": "follows",
            "like": "likes", "block": "blocks", "dashboard": "dashboards", "dashboard.widget": "widgets",
            "checkin": "checkinRecords", "entryPart": "entryParts", "folderPart": "folderParts",
        ]
        let singles = ["preferences": "preferences", "progress": "progress", "referral": "referral", "profile": "profile",
                       "checkins": "checkins"]
        for collection in TrackerCollection.allCases {
            let name = String(collection.nsid.dropFirst("to.atpota.tracker.".count))
            #expect(ListSlice(collection: collection)?.rawValue == lists[name], "\(name)")
            #expect(SingletonSlice(collection: collection)?.rawValue == singles[name], "\(name)")
        }
        #expect(ListSlice.allCases.count == lists.count && SingletonSlice.allCases.count == singles.count)
        #expect(ListSlice.allCases.allSatisfy { ListSlice(collection: $0.collection) == $0 })
    }

    /// Each name reaches its own slice.
    @Test func byName() {
        var slices = RecordSlices()
        for slice in ListSlice.allCases { slices[slice] = [StoreVectors.row(slice.rawValue, "r")] }
        for slice in SingletonSlice.allCases { slices[slice] = StoreVectors.row(slice.rawValue, "self") }
        #expect(ListSlice.allCases.allSatisfy { slices[$0].map(\.collection) == ["to.atpota.tracker.\($0.rawValue)"] })
        #expect(SingletonSlice.allCases.allSatisfy { slices[$0]?.collection == "to.atpota.tracker.\($0.rawValue)" })
        #expect(slices.entryParts.count == 1 && slices.checkins != nil)
    }

    @Test func limits() {
        #expect(StoreLimits.foregroundResync == .seconds(30) && StoreLimits.flushDelay == .milliseconds(200))
        let counts = [StoreLimits.spaceFailLimit, StoreLimits.checkins, StoreLimits.checkinTrackers,
                      StoreLimits.occurrenceEntries, StoreLimits.pauses, StoreLimits.checkinName, StoreLimits.prompt,
                      StoreLimits.deletedRows]
        #expect(counts.elementsEqual([3, 32, 64, 128, 64, 64, 120, 50]))
    }
}
