// `src/utils/trackers.js` (docs/ios/port/05-utils-trackers.md §2.1): which
// folder records group trackers. Only `isSpaceDescriptor` is here so far
// (04's `Leveling` counts with it); the rest of `TrackerList` and
// `boardGroups.js`' `BoardGroups` are 05's step and join this file.

import Foundation

public enum TrackerList {
    /// `isSpaceDescriptor(folder)`: is this folder a group space's descriptor
    /// (the record inside the space whose name is the group's) rather than an
    /// area? Every area lives in the public repo.
    public static func isSpaceDescriptor(_ folder: FolderRef) -> Bool {
        !(folder.space ?? "").isEmpty || SpaceURI.isSpace(folder.uri)
    }
}
