// 13-screens-social-you.md §2.8: the activity page over a fake network: the
// card it shows, a block either way, a read that fails and is asked again.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira"
private let run = "at://did:plc:mira/to.atpota.tracker.entry/3krun", tracker = "at://did:plc:mira/to.atpota.tracker.number/run"
private let blocks = "trackerapp_block_records"

@MainActor struct ActivityPageModelTests {
    private func world() async throws -> SocialWorld {
        let social = try await SocialWorld()
        social.net.put(mira, .entry, "3krun", ["$type": "to.atpota.tracker.entry", "tracker": .string(tracker), "trackerKind": "number", "value": 5,
                                               "date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"])
        social.net.put(mira, .number, "run", ["$type": "to.atpota.tracker.number", "name": "Run", "inputMethod": "value", "unit": "km", "visibility": "public",
                                              "createdAt": "2026-10-01T10:00:00.000Z"])
        await social.world.signIn()
        return social
    }

    private func card(_ page: ActivityPageModel) -> GatedCard? {
        guard case .card(let card) = page.state else { return nil }
        return card
    }

    @Test func itReadsTheEntryOffItsOwnersHost() async throws {
        let social = try await world(), page = ActivityPageModel(social.cx, uri: run)
        #expect(page.state == .loading && page.title == "Check-in")
        page.start()
        await social.until { card(page) != nil }
        #expect(card(page)?.card.lead.uri == run && card(page)?.card.lead.name == "Run" && card(page)?.gate.allowed == true)
        // Someone you block goes at once, and comes back.
        social.store.blockUser(mira)
        #expect(card(page) == nil && page.title == "Check-in")
        page.unblock()
        await social.until { card(page) != nil }
        page.stop()
    }

    @Test func aBlockThatCantBeReadHoldsThePage() async throws {
        let social = try await world()
        social.net.fail(blocks)
        let page = ActivityPageModel(social.cx, uri: run)
        page.start()
        await social.until { page.state == .missing(.unresolved(.failed, what: "check-in"), .blocks) }
        social.net.mend(blocks)
        page.retry(.blocks)
        await social.until { card(page) != nil }
        #expect(!page.isBusy(.blocks) && !page.isBusy(.item))
        page.stop()
    }

    @Test func oneThatIsNotThereIsGone() async throws {
        let social = try await world(), page = ActivityPageModel(social.cx, uri: "at://did:plc:mira/to.atpota.tracker.entry/none")
        page.start()
        await social.until { if case .missing(let record, nil) = page.state { record.why == .gone } else { false } }
        page.stop()
    }
}
