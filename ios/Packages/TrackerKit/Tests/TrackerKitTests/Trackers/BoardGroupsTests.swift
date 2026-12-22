// TrackerList: `src/utils/trackers.js` (docs/ios/port/05-utils-trackers.md
// §2.1; vectors from check-tracker-models.mjs' 'trackers and folders').
// 05's step adds the rest of `TrackerList` and `BoardGroups` with their rows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct BoardGroupsTests {
    static func folder(_ uri: String, space: String? = nil, _ value: JSONObject = [:]) -> FolderRef {
        FolderRef(uri: uri, rkey: "d1", collection: "to.atpota.tracker.folder", space: space, value: value)
    }

    @Test func aGroupsDescriptor() {
        let space = "at://did:plc:auth/space/to.atpota.tracker.space.group/3kx"
        let uri = "\(space)/did:plc:test/to.atpota.tracker.folder/d1"
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri, space: space, ["name": "Run crew"])))
        #expect(TrackerList.isSpaceDescriptor(Self.folder(uri)))
        let area = "at://did:plc:test/to.atpota.tracker.folder/f1"
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, ["name": "Health"])))
        // A `space` field is enough, and an empty one is none.
        #expect(TrackerList.isSpaceDescriptor(Self.folder(area, space: space)))
        #expect(!TrackerList.isSpaceDescriptor(Self.folder(area, space: "")))
    }
}
