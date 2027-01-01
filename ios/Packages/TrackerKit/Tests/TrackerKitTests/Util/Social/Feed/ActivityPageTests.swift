// 13-screens-social-you.md §2.8: one check-in's own page, whose card is led by
// the entry its address names, and what stands in its place. The readings were
// taken by running Activity.jsx on Node.

import Foundation
import Testing
@testable import TrackerKit

private typealias B = FriendsBench

struct ActivityPageTests {
    // MARK: The card

    @Test func itLeadsWithTheEntryItsAddressNames() throws {
        let given = try #require(FriendsFeed.clusterItems(B.miraEvening, cal: B.cal).first)
        let water = B.miraEvening[1]
        #expect(given.lead.uri != water.uri)
        let card = try #require(ActivityPage.card(water, given: given, mine: nil, cal: B.cal))
        #expect(card.lead.uri == water.uri && card.items.map(\.uri) == B.miraEvening.map(\.uri))
        // Opened cold it stands alone.
        let cold = try #require(ActivityPage.card(water, given: nil, mine: nil, cal: B.cal))
        #expect(cold.items.map(\.uri) == [water.uri])
    }

    /// The card it was opened from, whole, however far apart its entries were
    /// logged (a friend's check-in, whose own record isn't read here).
    @Test func aCardsEntriesStayTogether() throws {
        let items = [B.miraMorning[0]] + B.miraEvening
        #expect(FriendsFeed.clusterItems(items, cal: B.cal).count == 2)
        let given = try #require(FriendsFeed.clusterItems(items, gapMin: .infinity, cal: B.cal).first)
        let card = try #require(ActivityPage.card(B.miraEvening[3], given: given, mine: nil, cal: B.cal))
        #expect(card.items.map(\.uri) == items.map(\.uri) && card.lead.uri == B.miraEvening[3].uri)
    }

    @Test func yoursBringsTheRestOfItsCheckin() throws {
        let preview = B.preview, index = FriendsFeed.occurrenceIndex(records: preview.records, config: preview.checkins, model: B.model)
        let full = FriendsFeed.clusterItems(preview.own, occurrenceOf: { index($0) }, cal: B.cal).first { $0.occ != nil && $0.items.count > 1 }
        let feed = try #require(full), first = feed.items[0]
        var bare = first
        (bare.actorName, bare.target) = (nil, nil)
        func mine(_ items: [FeedItem]) -> ActivityPage.Mine {
            ActivityPage.Mine(name: "Alex Rivera", avatar: "https://a", trackers: preview.trackers, defaultEngagement: "mutuals", items: items,
                              occurrenceOf: { index($0) })
        }
        let card = try #require(ActivityPage.card(bare, given: nil, mine: mine(preview.own), cal: B.cal))
        #expect(card.items.map(\.uri) == feed.items.map(\.uri) && card.lead.uri == first.uri && card.occ == feed.occ)
        #expect(card.actorName == "Alex Rivera" && card.lead.target == first.target && card.actorAvatar == "https://a")
        // One kept off your profile shows on its own page only.
        let hidden = preview.own.map { item in
            var item = item
            if item.uri == feed.items[1].uri { item.entry?.value["visibility"] = "unlisted" }
            return item
        }
        let rest = try #require(ActivityPage.card(bare, given: nil, mine: mine(hidden), cal: B.cal))
        #expect(rest.items.count == feed.items.count - 1)
        // So does one whose tracker went off it since (D-38).
        let gone = feed.items[1].trackerUri
        let off = preview.own.map { item in
            var item = item
            if item.trackerUri == gone { item.tracker?.value["visibility"] = "unlisted" }
            return item
        }
        let left = try #require(ActivityPage.card(bare, given: nil, mine: mine(off), cal: B.cal))
        #expect(!left.items.contains { $0.trackerUri == gone } && left.items.count == feed.items.count { $0.trackerUri != gone })
    }

    // MARK: What stands there

    private let mira = PersonRef(did: B.mira.did, handle: B.mira.handle, name: B.mira.name)

    private func state(_ card: GatedCard? = nil, isMine: Bool = false, youBlocked: Bool = false, _ blocks: BlockSet.BlockedBy = .init(),
                       own: OwnRecordsState = .known, signedIn: Bool = true, isLoading: Bool = false, hasFailed: Bool = false,
                       online: Bool = true) -> ActivityPage.State {
        ActivityPage.state(card: card, isMine: isMine, youBlocked: youBlocked, blocks: blocks, own: own, signedIn: signedIn, person: mira,
                           isLoading: isLoading, hasFailed: hasFailed, online: online)
    }

    private var shown: GatedCard {
        GatedCard(card: ActivityPage.card(B.miraRun, given: nil, mine: nil, cal: B.cal)!, gate: CardGate(allowed: true, reason: "", needsEdge: false))
    }

    @Test func aBlockEitherWayShowsNothingOfIt() {
        #expect(state(shown, youBlocked: true) == .blockedByYou(who: "Mira Okafor") && state(shown, .init(blocked: true)) == .blockedByThem)
        // The AppView's word on your own block stands only while yours aren't known.
        #expect(state(shown, .init(iBlocked: true)) == .card(shown) && state(shown, .init(iBlocked: true), own: .wait) == .blockedByYou(who: "Mira Okafor"))
        #expect(state(shown, isMine: true, youBlocked: true, .init(blocked: true)) == .card(shown))
        // A visitor has blocked nobody.
        #expect(state(shown, youBlocked: true, signedIn: false) == .card(shown))
        #expect(ActivityPage.title(.blockedByThem, viewerDid: B.ME) == "Check-in")
    }

    @Test func itHoldsUntilTheBlockIsKnown() {
        #expect(state(shown, .init(known: false)) == .loading)
        #expect(state(shown, .init(known: false, failed: true))
            == .missing(MissingRecord(.failed, "This check-in didn’t load"), .blocks))
        #expect(state(shown, .init(known: false, failed: true), online: false)
            == .missing(MissingRecord(.offline, "This check-in needs a connection", "It opens once you’re back online."), nil))
    }

    @Test func aFailedReadIsNeverGone() {
        #expect(state(isLoading: true) == .loading)
        #expect(state(hasFailed: true)
            == .missing(MissingRecord(.failed, "This check-in didn’t load", "Its owner’s server didn’t answer. Try again in a moment."), .item))
        #expect(state(hasFailed: true, online: false) == .missing(.unresolved(.offline, what: "check-in"), nil))
        #expect(state() == .missing(MissingRecord(.gone, "This check-in is gone", "It may have been deleted, or the link is wrong.", announced: true), nil))
    }

    @Test func itsTitle() {
        #expect(ActivityPage.title(state(shown), viewerDid: B.ME) == "Mira Okafor’s check-in")
        #expect(ActivityPage.title(state(shown, isMine: true), viewerDid: B.mira.did) == "Your check-in")
    }

    // MARK: A link not looked up

    @Test func aLinkNamesWhatItOpens() {
        #expect(MissingRecord.unresolved(.failed, what: "challenge") == MissingRecord(.failed, "This challenge didn’t load"))
        #expect(MissingRecord.unresolved(.offline, what: "challenge").title == "This challenge needs a connection")
        #expect(MissingRecord.unresolved(.missing, what: "challenge")
            == MissingRecord(.gone, "No account has that handle", "The link may be mistyped, or the handle may have changed.", announced: true))
    }
}
