// What you say to and about other people (docs/ios/port/02-store.md §1.12,
// §2.17, §3.4; `src/state/trackerStore.js#postComment`, `#followUser`,
// `#likeSubject`, `#blockUser` and the settings beside them).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SocialStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let mira = "did:plc:mira", swim = "at://did:plc:mira/app.ethogram.entry/swim"
    static let now: JSONValue = "2026-10-18T19:20:00.000Z"

    @Test func aReply() async throws {
        await world.signInThenOffline()
        let entry = TrackerCollection.entry.nsid
        let reply = try #require(store.postComment(subjectUri: Self.swim, subjectDid: Self.mira, subjectCollection: entry, text: "  Nice one \n"))
        #expect(reply.value == ["$type": .string(TrackerCollection.comment.nsid), "subject": .string(Self.swim), "text": "Nice one", "visibility": "public",
                                "createdAt": Self.now, "subjectDid": .string(Self.mira), "subjectCollection": .string(entry)])
        #expect(world.sent(reply) == reply.value && reply.space == nil)
        let bare = try #require(store.postComment(subjectUri: Self.swim, subjectDid: nil, subjectCollection: "", text: "Hi", visibility: "unlisted"))
        #expect(bare.value["subjectDid"] == nil && bare.value["subjectCollection"] == nil && bare.value["visibility"] == "unlisted")
    }

    /// In a group's space it stays there; the personal space takes none.
    @Test func aReplyInASpace() async throws {
        await world.signInThenOffline()
        world.openSpaces()
        let reply = try #require(store.postComment(subjectUri: V.uri(in: V.group, "challenge", "crew"), subjectDid: V.me, subjectCollection: nil, text: "Go"))
        #expect(reply.space == V.group && reply.value["visibility"] == "unlisted" && world.queued.map(\.space) == [V.group])
        #expect(store.postComment(subjectUri: V.uri(in: V.personal, "entry", "pulse"), subjectDid: V.me, subjectCollection: nil, text: "Go") == nil)
        #expect(world.queued.count == 1 && world.messages == [LeakRefusal.comment.message])
    }

    @Test func aFollow() async {
        await world.signInThenOffline()
        store.followUser(Self.mira)
        let rkey = followRkey(myDid: V.me, subjectDid: Self.mira)
        #expect(store.isFollowing(Self.mira) && store.follows.map(\.rkey) == [rkey] && world.queuedKeys == ["put follow/\(rkey)"])
        #expect(world.sent(store.follows.first) == ["$type": .string(TrackerCollection.follow.nsid), "subject": .string(Self.mira), "createdAt": Self.now])
        let queued = world.queued
        for nobody in [Self.mira, V.me, ""] { store.followUser(nobody) }
        #expect(world.queued == queued)
        store.unfollowUser(Self.mira)
        #expect(store.follows.isEmpty && world.queuedKeys == ["delete follow/\(rkey)"])
        // Another client chose this one's key, and it is that one that goes.
        store.follows = [V.row("follow", "3kxyz", ["subject": "did:plc:alex"])]
        store.unfollowUser("did:plc:alex")
        #expect(store.follows.isEmpty && world.queuedKeys.contains("delete follow/3kxyz"))
    }

    @Test func aLike() async {
        await world.signInThenOffline()
        world.openSpaces()
        let entry = TrackerCollection.entry.nsid
        #expect(store.likeSubject(subjectUri: Self.swim, subjectDid: Self.mira, subjectCollection: entry) == LikeResult(ok: true))
        let rkey = likeRkey(myDid: V.me, subjectUri: Self.swim)
        #expect(store.isLiked(Self.swim) && store.likes.map(\.rkey) == [rkey] && world.haptics.felt == [.light])
        #expect(world.sent(store.likes.first) == ["$type": .string(TrackerCollection.like.nsid), "subject": .string(Self.swim), "createdAt": Self.now,
                                                  "subjectDid": .string(Self.mira), "subjectCollection": .string(entry)])
        #expect(store.likeSubject(subjectUri: Self.swim).ok && world.queued.count == 1 && world.haptics.felt.count == 1)
        #expect(!store.likeSubject(subjectUri: "").ok && world.messages.isEmpty)
        #expect(store.likeSubject(subjectUri: V.uri(in: V.group, "entry", "crew")) == LikeResult(ok: false, reason: "space"))
        #expect(world.messages == [LeakRefusal.like.message] && world.queued.count == 1)
        store.unlikeSubject(Self.swim)
        #expect(store.likes.isEmpty && world.queuedKeys == ["delete like/\(rkey)"])
    }

    /// Blocking someone stops following them, and nobody blocked is followed.
    @Test func aBlock() async {
        await world.signInThenOffline()
        store.followUser(Self.mira)
        store.blockUser(Self.mira)
        let rkey = blockRkey(myDid: V.me, subjectDid: Self.mira)
        #expect(store.isBlocked(Self.mira) && store.blockedDids == [Self.mira] && !store.isFollowing(Self.mira))
        #expect(Set(world.queuedKeys) == ["put block/\(rkey)", "delete follow/\(followRkey(myDid: V.me, subjectDid: Self.mira))"])
        #expect(world.sent(store.blocks.first) == ["$type": .string(TrackerCollection.block.nsid), "subject": .string(Self.mira), "createdAt": Self.now])
        let queued = world.queued
        store.followUser(Self.mira)
        for nobody in [Self.mira, V.me, ""] { store.blockUser(nobody) }
        #expect(world.queued == queued && store.follows.isEmpty)
        store.unblockUser(Self.mira)
        #expect(!store.isBlocked(Self.mira) && world.queuedKeys.contains("delete block/\(rkey)"))
    }

    // MARK: What yours start from

    @Test func whatNewOnesStartAs() async {
        await world.signInThenOffline()
        #expect(store.defaultEngagement == "everyone" && store.defaultVisibility == .public && !store.showStreak)
        await store.setDefaultEngagement("followers")
        await store.setDefaultVisibility("unlisted")
        await store.setShowStreak(true)
        #expect(store.defaultEngagement == "followers" && store.defaultVisibility == .unlisted && store.showStreak)
        #expect(world.queuedKeys == ["put preferences/self"])
        let sent = world.queued.first?.record
        #expect(sent?["defaultEngagement"] == "followers" && sent?["defaultVisibility"] == "unlisted" && sent?["showStreak"] == true)
        for mode in [nil, ""] as [String?] {
            await store.setDefaultEngagement(mode)
            #expect(world.queued.first?.record?["defaultEngagement"] == "everyone")
        }
        await store.setDefaultVisibility("public")
        #expect(store.defaultVisibility == .public)
        await store.setDefaultVisibility("friends")
        #expect(store.defaultVisibility == .unlisted)
    }

    /// Until the account's own choice is read, nothing new is Public (D-33).
    @Test func beforeItsRead() {
        #expect(store.preferences == nil && store.defaultVisibility == .unlisted)
    }
}
