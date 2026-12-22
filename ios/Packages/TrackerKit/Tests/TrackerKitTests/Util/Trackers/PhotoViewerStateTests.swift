// A journal entry's photos up close:
// `src/screens/tracker/journal/PhotoViewer.jsx`
// (docs/ios/port/12-screens-trackers.md §8.2, §13).

import Testing
@testable import TrackerKit

@Suite struct PhotoViewerStateTests {
    static let photos: [EntryImage] = [
        EntryImage(raw: ["alt": " The canal at dusk "]), EntryImage(raw: [:]), EntryImage(raw: ["alt": "A heron"]),
    ]

    @Test func stepsSayWhichPhotoIsShown() {
        var viewer = PhotoViewerState(photos: Self.photos)
        #expect(viewer.title == "Photo 1 of 3" && viewer.isFirst && !viewer.isLast)
        #expect(viewer.caption == "The canal at dusk" && viewer.label == "The canal at dusk"
            && viewer.waitingLabel == "The canal at dusk")
        // Opening is announced by the sheet.
        #expect(viewer.said.isEmpty)
        viewer.step(-1)
        #expect(viewer.index == 0 && viewer.said.isEmpty)
        viewer.step(1)
        #expect(viewer.title == "Photo 2 of 3" && viewer.said == "Photo 2 of 3: no description")
        #expect(viewer.caption == "No description" && viewer.label == "A photo with no description"
            && viewer.waitingLabel == "A photo")
        viewer.step(1)
        #expect(viewer.isLast && viewer.said == "Photo 3 of 3: A heron")
        viewer.step(1)
        #expect(viewer.index == 2 && viewer.said == "Photo 3 of 3: A heron")
    }

    @Test func aSwipeReadsAsAStep() {
        var viewer = PhotoViewerState(photos: Self.photos, index: 2)
        #expect(viewer.title == "Photo 3 of 3")
        viewer.show(0)
        #expect(viewer.said == "Photo 1 of 3: The canal at dusk")
        viewer.show(3)
        viewer.show(-1)
        viewer.show(0)
        #expect(viewer.index == 0)
    }

    @Test func anIndexPastThePhotosIsHeld() {
        #expect(PhotoViewerState(photos: Self.photos, index: 9).index == 2)
        #expect(PhotoViewerState(photos: Self.photos, index: -1).index == 0)
        var empty = PhotoViewerState(photos: [])
        empty.step(1)
        #expect(empty.index == 0 && empty.isFirst && empty.isLast && empty.caption == "No description")
    }
}
