// Who a screen leaves out for a block: `src/hooks/useChallengeBlocks.js`
// (docs/ios/port/13-screens-social-you.md §1.3).

import Testing
@testable import TrackerKit

@Suite struct BlockSetTests {
    static let me = "did:plc:me", mira = "did:plc:mira", rowan = "did:plc:rowan", sam = "did:plc:sam"
    static let edges = BlockEdges(outgoing: [mira], incoming: [rowan])

    @Test func bothWays() {
        // The store's own blocks known: the AppView's row of one you undid
        // doesn't count.
        #expect(BlockSet.both(own: [Self.sam], edges: Self.edges, ownRecords: .known) == [Self.sam, Self.rowan])
        for state in [OwnRecordsState.wait, .failed, .offline] {
            #expect(BlockSet.both(own: [], edges: Self.edges, ownRecords: state) == [Self.mira, Self.rowan])
        }
        #expect(BlockSet.both(own: [Self.sam], edges: nil, ownRecords: .known) == [Self.sam])
    }

    @Test func oneAccountsSideOfIt() {
        func read(_ owner: String?, _ edges: BlockEdges? = Self.edges, failed: Bool = false, busy: Bool = false) -> BlockSet.BlockedBy {
            BlockSet.blockedBy(viewer: Self.me, owner: owner, edges: edges, failed: failed, busy: busy)
        }
        #expect(read(Self.rowan) == .init(blocked: true))
        #expect(read(Self.mira) == .init(iBlocked: true))
        #expect(read(Self.sam) == .init())
        // Nothing of theirs is shown until it is known.
        #expect(read(Self.rowan, nil) == .init(known: false))
        #expect(read(Self.rowan, nil, failed: true, busy: true) == .init(known: false, failed: true, busy: true))
        // Yours, or nobody's: nothing to ask.
        #expect(read(Self.me, nil, failed: true) == .init() && read(nil, nil) == .init())
        #expect(BlockSet.blockedBy(viewer: nil, owner: Self.rowan, edges: Self.edges) == .init())
        #expect(BlockSet.asks(viewer: Self.me, owner: Self.rowan) && !BlockSet.asks(viewer: "", owner: Self.rowan)
            && !BlockSet.asks(viewer: Self.me, owner: Self.me))
    }

    @Test func unblockCountsAtOnce() {
        let after = BlockSet.unblocking(Self.mira, in: Self.edges)
        #expect(after == BlockEdges(outgoing: [], incoming: [Self.rowan]))
        #expect(BlockSet.unblocking(Self.rowan, in: Self.edges) == Self.edges && BlockSet.unblocking(Self.mira, in: nil) == nil)
    }
}
