// The thread's gate (docs/ios/port/13-screens-social-you.md §2.7, §20;
// `src/hooks/useThread.js`): every sentence and its order. Swift against the
// hook's own lines in Node 22 over random inputs is in the item's notes.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ThreadGateTests {
    static let me = "did:plc:me", mira = "did:plc:mira"
    static let uri = "at://did:plc:mira/to.atpota.tracker.entry/1"

    static func item(_ engagement: String? = nil, owner: String? = mira, live: Bool = false) -> FeedItem {
        FeedItem(id: uri, uri: uri, actorDid: owner, engagement: engagement, live: live)
    }

    /// The gate with the edge read, unless `edge` is left out.
    static func gate(_ engagement: String?, follows: Bool = false, own: OwnRecordsState = .known,
                     edge: Bool?? = nil) -> ThreadGate {
        let it = item(engagement)
        let first = ThreadGate(uri: uri, item: it, viewerDid: me, follows: follows, own: own)
        guard let edge, let key = first.edgeKey else { return first }
        return ThreadGate(uri: uri, item: it, viewerDid: me, follows: follows, own: own,
                          edge: .init(key: key, ownerFollowsViewer: edge))
    }

    @Test func open() {
        for mode in [nil, "", "everyone"] {
            let g = Self.gate(mode)
            #expect(g.allowed && g.ready && g.reason == "" && g.mode == "everyone" && !g.isMine && g.edgeKey == nil)
        }
        #expect(Self.gate("followers", follows: true).allowed)
        #expect(Self.gate("nobody").reason == "Responses are turned off here.")
        #expect(Self.gate("followers").reason == "Only followers can respond here.")
        // Your own is always open to you.
        let own = ThreadGate(uri: Self.uri, item: Self.item("nobody", owner: Self.me), viewerDid: Self.me, blockedOwner: true)
        #expect(own.allowed && own.isMine && own.ready)
    }

    /// The owner's follow of you is asked for only when the mode turns on it,
    /// and an answer about another owner never opens the gate.
    @Test func edge() {
        let waiting = Self.gate("following")
        #expect(waiting.edgeKey == "\(Self.me) \(Self.mira)" && !waiting.allowed && !waiting.ready)
        #expect(Self.gate("following", edge: true).allowed)
        let unknown = Self.gate("following", edge: .some(nil))
        #expect(!unknown.allowed && unknown.ready && unknown.reason == "Only people the owner follows can respond here.")
        #expect(Self.gate("mutuals", follows: true, edge: true).allowed)
        #expect(Self.gate("mutuals", follows: true, edge: false).reason == "Only mutuals can respond here.")
        let stale = ThreadGate(uri: Self.uri, item: Self.item("following"), viewerDid: Self.me,
                               edge: .init(key: "\(Self.me) did:plc:jonas", ownerFollowsViewer: true))
        #expect(!stale.allowed && !stale.ready)
    }

    /// Until your follows are read, a gate that needs yours says why it waits.
    @Test func followsNotRead() {
        #expect(Self.gate("followers", own: .failed).reason
            == "Likes and replies wait for who you follow, which couldn’t be loaded.")
        #expect(Self.gate("followers", own: .offline).reason
            == "Likes and replies wait for who you follow, which loads when you’re back online.")
        #expect(Self.gate("followers", own: .wait).reason == "")
        #expect(Self.gate("followers", follows: true, own: .failed).allowed)
        // They don't follow you: that settles it.
        #expect(Self.gate("mutuals", own: .failed, edge: false).reason == "Only mutuals can respond here.")
        #expect(Self.gate("nobody", own: .failed).reason == "Responses are turned off here.")
    }

    @Test func closed() {
        let live = ThreadGate(uri: Self.uri, item: Self.item(live: true), viewerDid: Self.me)
        #expect(!live.allowed && live.ready && live.reason == "Still running. It files when you stop the clock.")
        let space = ThreadGate(uri: "at://\(Self.mira)/space/to.atpota.tracker.group/3abc/\(Self.mira)/to.atpota.tracker.entry/1",
                               item: Self.item(), viewerDid: Self.me)
        #expect(!space.allowed && space.ready)
        #expect(space.reason == "Likes and replies aren’t available in a private space yet.")
        let blocked = ThreadGate(uri: Self.uri, item: Self.item(), viewerDid: Self.me, blockedOwner: true)
        #expect(!blocked.allowed && blocked.ready)
        #expect(blocked.reason == "You blocked this account, so you can’t like or reply.")
    }

    /// Nothing is allowed until the item names its owner, and signed out
    /// nothing is said.
    @Test func unknownAndSignedOut() {
        let cold = ThreadGate(uri: Self.uri, item: nil, viewerDid: Self.me)
        #expect(!cold.allowed && !cold.ready && cold.reason == "" && cold.mode == "everyone")
        let ownerless = ThreadGate(uri: Self.uri, item: Self.item(owner: nil), viewerDid: Self.me, blockedOwner: true)
        #expect(!ownerless.allowed && !ownerless.ready && ownerless.reason == "")
        for mode in [nil, "followers", "following", "mutuals", "nobody"] {
            let out = ThreadGate(uri: Self.uri, item: Self.item(mode), viewerDid: nil, follows: true)
            #expect(!out.allowed && out.ready && out.reason == "" && out.edgeKey == nil)
        }
        #expect(!ThreadGate(uri: nil, item: Self.item(), viewerDid: Self.me).allowed)
    }
}
