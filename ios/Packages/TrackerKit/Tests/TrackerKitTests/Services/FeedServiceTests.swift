import Testing
import TrackerKit

/// `Relationship`, which unit 2w declared ahead of the service that
/// answers with it (03 §2.8.7 `loadRelationship`). 03 gives no case for
/// the value alone: its three answers are §5.10's.
///
/// K3.2 adds 03 §5.10's cases with the service itself.
@Suite struct FeedServiceTests {
    /// §5.10's three answers of `loadRelationship`, as values: nothing
    /// known, both read as no, and each side by itself.
    @Test func eachSideIsKnownOrNot() {
        let unknown = Relationship()
        #expect(unknown.viewerFollowsOwner == nil && unknown.ownerFollowsViewer == nil)
        #expect(unknown == Relationship(viewerFollowsOwner: nil, ownerFollowsViewer: nil))

        let neither = Relationship(viewerFollowsOwner: false, ownerFollowsViewer: false)
        #expect(neither != unknown)                            // a no is not "not known"
        #expect(neither.viewerFollowsOwner == false && neither.ownerFollowsViewer == false)

        // What a screen builds before the AppView has said (useThread): its own follow, the owner's side unknown.
        var mine = Relationship(viewerFollowsOwner: true)
        #expect(mine.viewerFollowsOwner == true && mine.ownerFollowsViewer == nil)
        mine.ownerFollowsViewer = true
        #expect(mine == Relationship(viewerFollowsOwner: true, ownerFollowsViewer: true))
        #expect(Relationship(ownerFollowsViewer: true) != Relationship(viewerFollowsOwner: true))
    }
}
