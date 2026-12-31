// Who invited this account (docs/ios/port/02-store.md §2.20; vectors §5.14,
// from `scripts/check-referrals.mjs`): offered when a link names somebody,
// written once on a yes, and never over an answer there may already be.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ReferralStoreTests {
    typealias V = StoreVectors
    static let mira = "did:plc:mira"
    let world = StoreWorld(handles: ["me.test": V.me])
    var store: TrackerStore { world.store }
    var code: String? { world.device.kv.string(forKey: ReferralService.pendingRefKey) }

    func linked(by ref: String) { world.device.kv.setString(ref, forKey: ReferralService.pendingRefKey) }

    func attributed(to did: String) {
        world.host.put(["referrer": .string(did)], did: V.me, collection: TrackerCollection.referral.nsid, rkey: "self")
    }

    // MARK: The offer

    @Test func anOffer() async {
        linked(by: Self.mira)
        await world.signIn()
        #expect(store.pendingReferrer == PendingReferrer(did: Self.mira, ref: Self.mira) && code == Self.mira && world.queued.isEmpty)
    }

    @Test func yourOwnLink() async {
        linked(by: "me.test")
        await world.signIn()
        #expect(store.pendingReferrer == nil && code == nil && world.queued.isEmpty)
    }

    @Test func alreadySaid() async {
        attributed(to: "did:plc:alex")
        linked(by: Self.mira)
        await world.signIn()
        #expect(store.pendingReferrer == nil && code == nil)
    }

    // MARK: The record

    @Test func recorded() async {
        #expect(await store.recordReferral(Self.mira) == ReferralResult(ok: false, reason: .signedOut))
        await world.signIn()
        #expect(await store.recordReferral("") == ReferralResult(ok: false, reason: .signedOut))
        #expect(await store.recordReferral(V.me) == ReferralResult(ok: false, reason: .self))
        #expect(world.queued.isEmpty)
        #expect(await store.recordReferral(Self.mira) == ReferralResult(ok: true))
        #expect(store.referral?.value == ["$type": .string(TrackerCollection.referral.nsid), "referrer": .string(Self.mira),
                                          "via": "link", "createdAt": "2026-10-18T19:20:00.000Z"])
        #expect(world.queuedKeys == ["put referral/self"] && world.queued[0].record == store.referral?.value)
        #expect(await store.recordReferral("did:plc:alex") == ReferralResult(ok: false, reason: .attributed))
        #expect(store.referral?.value["referrer"] == .string(Self.mira) && world.queued.count == 1)
    }

    /// Never merged: a record that says nobody is replaced whole.
    @Test func overOneThatNamesNobody() async {
        world.host.put(["note": "old"], did: V.me, collection: TrackerCollection.referral.nsid, rkey: "self")
        await world.signIn()
        #expect(store.referral?.value["note"] == "old")
        #expect(await store.recordReferral(Self.mira, via: "code") == ReferralResult(ok: true))
        #expect(store.referral?.value["note"] == nil && store.referral?.value["via"] == "code" && store.referral?.cid == nil)
    }

    /// Unread isn't "nobody": there may be one, so nothing is written, and
    /// nothing is said.
    @Test func unread() async {
        world.services.fail { $0.reads(.referral) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(await store.recordReferral(Self.mira) == ReferralResult(ok: false, reason: .unconfirmed))
        #expect(store.referral == nil && world.queued.isEmpty && world.toasts.toasts.isEmpty)
        world.services.answer()
        attributed(to: "did:plc:alex")
        #expect(await store.recordReferral(Self.mira) == ReferralResult(ok: false, reason: .attributed))
        #expect(store.referral?.value["referrer"] == "did:plc:alex" && world.queued.isEmpty)
    }

    // MARK: The answer

    @Test func yes() async {
        linked(by: Self.mira)
        await world.signIn()
        #expect(await store.acceptReferral() == ReferralResult(ok: true))
        #expect(store.pendingReferrer == nil && code == nil && store.referral?.value["referrer"] == .string(Self.mira))
        #expect(await store.acceptReferral() == ReferralResult(ok: false, reason: .noPending))
    }

    /// A yes that couldn't be saved is asked again; one that is settled some
    /// other way isn't.
    @Test func aYesThatWaits() async {
        linked(by: Self.mira)
        world.services.fail { $0.reads(.referral) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(store.pendingReferrer?.did == Self.mira)
        #expect(await store.acceptReferral() == ReferralResult(ok: false, reason: .unconfirmed))
        #expect(store.pendingReferrer?.did == Self.mira && code == Self.mira)
        world.services.answer()
        attributed(to: "did:plc:alex")
        #expect(await store.acceptReferral() == ReferralResult(ok: false, reason: .attributed))
        #expect(store.pendingReferrer == nil && code == nil && world.queued.isEmpty)

        store.pendingReferrer = PendingReferrer(did: V.me, ref: "me.test")
        linked(by: "me.test")
        #expect(await store.acceptReferral() == ReferralResult(ok: false, reason: .self))
        #expect(store.pendingReferrer == nil && code == nil)
    }

    /// The answer comes after the account has gone: the next one's offer is
    /// its own.
    @Test func aYesFromWhoeverLeft() async {
        linked(by: Self.mira)
        world.services.fail { $0.reads(.referral) ? StoreWorld.error(502) : nil }
        await world.signIn()
        world.services.answer()
        let gate = world.services.hold { $0.reads(.referral) }
        async let answer = store.acceptReferral()
        await world.settle()
        #expect(gate.isWaiting)
        store.reset()
        store.pendingReferrer = PendingReferrer(did: Self.mira, ref: Self.mira)
        gate.open()
        #expect(await answer == ReferralResult(ok: false, reason: .unconfirmed))
        #expect(store.pendingReferrer?.did == Self.mira && code == Self.mira && world.queued.isEmpty)
    }

    @Test func no() async {
        linked(by: Self.mira)
        await world.signIn()
        store.declineReferral()
        #expect(store.pendingReferrer == nil && code == nil && store.referral == nil && world.queued.isEmpty)
    }
}
