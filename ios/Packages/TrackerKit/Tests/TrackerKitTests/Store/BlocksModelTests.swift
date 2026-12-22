// 13-screens-social-you.md §1.3: whom the social screens leave out for a
// block, both ways. The store has your own; only the AppView knows who blocked
// you, so until it answers nobody is said to be clear.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let table = "trackerapp_block_records"

@MainActor struct BlocksModelTests {
    @Test func bothSidesOfABlock() async throws {
        let social = try await SocialWorld()
        social.net.rows(table, [["did": .string(mira), "subject_did": .string(me)]])
        await social.world.signIn()
        social.store.blockUser(jonas)
        let blocks = BlocksModel(social.cx)
        // Your own hide at once.
        #expect(blocks.both == [jonas] && !blocks.blockedBy(mira).known)
        blocks.start()
        await social.until { blocks.both == [jonas, mira] }
        #expect(blocks.blockedBy(mira) == .init(known: true, blocked: true))
        #expect(blocks.blockedBy(jonas) == .init(known: true))
        blocks.stop()
    }

    /// Unblock counts at once, though the AppView still holds the row.
    @Test func anUnblockCountsBeforeTheAppViewHasIt() async throws {
        let social = try await SocialWorld()
        social.net.rows(table, [["did": .string(me), "subject_did": .string(jonas)], ["did": .string(mira), "subject_did": .string(me)]])
        await social.world.signIn()
        social.store.blockUser(jonas)
        let blocks = BlocksModel(social.cx)
        blocks.start()
        await social.until { blocks.both == [jonas, mira] }
        blocks.unblock(jonas)
        #expect(blocks.both == [mira] && !social.store.isBlocked(jonas))
        blocks.stop()
    }

    @Test func aFailureIsSaidAndReadAgainOnReconnect() async throws {
        let social = try await SocialWorld()
        social.net.fail(table)
        await social.world.signIn()
        let blocks = BlocksModel(social.cx)
        #expect(!blocks.blockedBy(mira).known && !blocks.blockedBy(mira).failed)
        blocks.start()
        #expect(blocks.blockedBy(mira).busy)
        await social.until { blocks.blockedBy(mira).failed }
        #expect(!blocks.blockedBy(mira).known && !blocks.blockedBy(mira).busy)
        social.net.mend(table)
        social.net.rows(table, [["did": .string(mira), "subject_did": .string(me)]])
        await social.set(online: false)
        await social.set(online: true)
        await social.until { blocks.blockedBy(mira).blocked }
        blocks.stop()
    }

    @Test func tryAgainReadsIt() async throws {
        let social = try await SocialWorld()
        social.net.fail(table)
        await social.world.signIn()
        let blocks = BlocksModel(social.cx)
        blocks.start()
        await social.until { blocks.blockedBy(mira).failed }
        social.net.mend(table)
        blocks.retry()
        await social.until { blocks.blockedBy(mira).known }
        #expect(!blocks.blockedBy(mira).blocked)
        blocks.stop()
    }

    /// The rows read for one account say nothing about the next.
    @Test func anotherAccountIsReadAfresh() async throws {
        let social = try await SocialWorld()
        social.net.answer(table) { request in
            let asks = request.url.absoluteString.removingPercentEncoding ?? ""
            return asks.contains(me) ? [["did": .string(mira), "subject_did": .string(me)]] : [["did": .string(jonas), "subject_did": "did:plc:two"]]
        }
        await social.world.signIn()
        let blocks = BlocksModel(social.cx)
        blocks.start()
        await social.until { blocks.both == [mira] }
        let gate = social.net.hold(table)
        await social.change(to: "did:plc:two")
        #expect(blocks.both.isEmpty && !blocks.blockedBy(mira).known)
        gate.open()
        await social.until { blocks.both == [jonas] }
        #expect(!blocks.blockedBy(mira).blocked)
        await social.change(to: nil)
        #expect(blocks.both.isEmpty)
        blocks.stop()
    }
}
