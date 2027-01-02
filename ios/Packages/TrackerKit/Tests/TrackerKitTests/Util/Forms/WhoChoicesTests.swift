// WhoWords and PickedIDs against `src/screens/tracker/settings/WhoFields.jsx`
// and `SharingSection.jsx` (docs/ios/port/12-screens-trackers.md §10.7, §10.8,
// §11.5).

import Testing
@testable import TrackerKit

@Suite struct WhoChoicesTests {
    @Test func whichCheckins() {
        var p = PickedIDs(["morning"])
        p.set("evening", true)
        #expect(p.ids == ["morning", "evening"])
        // Ticked again it goes last, once.
        p.set("morning", true)
        #expect(p.ids == ["evening", "morning"] && p.contains("morning"))
        // Not in a check-in, and back to the choice there was.
        p.setNone(true)
        #expect(p.ids.isEmpty)
        p.setNone(false)
        #expect(p.ids == ["evening", "morning"])
        p.set("evening", false)
        p.set("morning", false)
        #expect(p.ids.isEmpty)
        p.setNone(false)
        #expect(p.ids == ["morning"])
        // With nothing to bring back it picks none itself.
        var none = PickedIDs()
        none.setNone(false)
        #expect(none.ids.isEmpty)
    }

    /// Every description of a private space says it isn't encrypted.
    @Test func aPrivateSpace() {
        #expect(WhoWords.space(choices: 1) == "Only you. It can't be moved out later. \(SpaceCopy.notEncrypted)")
        #expect(WhoWords.space(choices: 2) == "\(TrackerVisibilityWords.space.description) \(SpaceCopy.notEncrypted)")
        #expect(WhoWords.inSpace(label: "Crew km") == "A private space: Crew km")
        #expect(WhoWords.inSpace(label: "") == "A private space" && WhoWords.inSpace(label: nil) == "A private space")
    }

    @Test func underAColumnAndUnderRoutes() {
        let moved = TrackerForm.columnMovedNote(from: .public, to: .private, rows: 15, name: "Distance")
        #expect(WhoWords.columnNote(unavailable: false, moved: moved)
            == "The 15 rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space.")
        #expect(WhoWords.columnNote(unavailable: true, moved: nil) == TrackerForm.columnUnavailableNote)
        #expect(WhoWords.columnNote(unavailable: true, moved: "Moved.") == "\(TrackerForm.columnUnavailableNote) Moved.")
        #expect(WhoWords.routesNote(unavailable: false, moved: TrackerForm.routesMovedNote(from: "private", to: "", routed: 2))
            == "Routes already saved stay in your private space.")
        #expect(WhoWords.routesNote(unavailable: false, moved: "").isEmpty)
    }

    @Test func whoCanLikeAndReply() {
        // Its own, else the account's default in New tracker, else what
        // settings read for none.
        #expect(WhoWords.engagementShown("mutuals", unset: "nobody", fallback: "") == .mutuals)
        #expect(WhoWords.engagementShown("", unset: "nobody", fallback: "") == .nobody)
        #expect(WhoWords.engagementShown("", unset: nil, fallback: "followers") == .followers)
        #expect(WhoWords.engagementShown("", unset: nil, fallback: "") == .everyone)
        #expect(WhoWords.narrowerNote(shown: .nobody, saved: .everyone) == "Likes and replies it already has stay.")
        #expect(WhoWords.narrowerNote(shown: .everyone, saved: .nobody) == nil)
        #expect(WhoWords.narrowerNote(shown: .mutuals, saved: .mutuals) == nil)
        #expect(WhoWords.narrowerNote(shown: .mutuals, saved: nil) == nil)
    }

    @Test func whyItCantBeInAnArea() {
        #expect(WhoWords.areasBlocked(nil, partWritable: false) == nil)
        #expect(WhoWords.areasBlocked(.group, partWritable: true) == "A tracker in a group or circle can’t be in an area.")
        #expect(WhoWords.areasBlocked(.personal, partWritable: false) == "Your private space isn’t available here, so this tracker can’t join an area.")
        #expect(WhoWords.areasBlocked(.personal, partWritable: true) == nil)
        #expect(WhoWords.areaName("") == "An area" && WhoWords.areaName("Body") == "Body")
    }

    /// The stored trigger while the goal still offers it, else each time.
    @Test func whenItPosts() {
        let offered = [TriggerOption(value: .cadence, label: "Each time"), TriggerOption(value: .goal, label: "On the goal")]
        #expect(WhoWords.trigger("goal", offered: offered) == .goal)
        #expect(WhoWords.trigger("record", offered: offered) == .cadence)
        #expect(WhoWords.trigger(nil, offered: []) == .cadence)
    }
}
