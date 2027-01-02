// Supporters' pure halves (docs/ios/port/24-supporters-storekit.md §6.2 to
// §6.5, vectors §6.8). The words shared with the web are its own
// (`SettingsRows.jsx`, `useSupportReturn.js`).

import Foundation
import Testing
@testable import TrackerKit

private let renewal = Date(timeIntervalSince1970: 1_792_972_800)   // 2026-10-26T00:00:00Z
private let day: @Sendable (Date) -> String = { _ in "Monday 26 October" }
private let monthly = SupportOffer(plan: .monthly, displayPrice: "£2.99")
private let yearly = SupportOffer(plan: .yearly, displayPrice: "£24.99")
private let mine = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"
private let theirs = "00000000-0000-4000-8000-000000000000"

private func subscription(_ r: AppStoreSubscription.Renewal = .subscribed, renew: Bool = true, token: String? = mine,
                          revoked: Bool = false, refunded: Bool = false) -> AppStoreSubscription {
    AppStoreSubscription(
        plan: .monthly, originalTransactionID: "2000000123456789", renewal: r, willAutoRenew: renew,
        expiresAt: renewal, gracePeriodEndsAt: r == .inGracePeriod ? renewal : nil,
        revokedAt: revoked ? renewal : nil, refunded: refunded, appAccountToken: token,
        environment: "Production", signedTransaction: "eyJ.x.y")
}

private func sub(_ r: AppStoreSubscription.Renewal = .subscribed, renew: Bool = true, token: String? = mine,
                 revoked: Bool = false, refunded: Bool = false) -> AppStoreReading {
    .subscription(subscription(r, renew: renew, token: token, revoked: revoked, refunded: refunded))
}

private func resolve(_ i: SupportInputs) -> SupportSheetContent { SupportSheetModel.resolve(i, now: Date(timeIntervalSince1970: 1_792_454_400), day: day) }

private func through(_ sources: String...) -> SupportServerReading {
    .answered(SupporterInfo(active: true, source: sources.first, sources: sources))
}

@Suite struct SupportSheetModelTests {
    // MARK: The plans

    @Test func plans() {
        #expect(SupportPlans.plan(forProductID: "app.ethogram.supporter.yearly") == .yearly)
        #expect(SupportPlans.plan(forProductID: "app.ethogram.supporter") == nil)
        // Plan B's product is configured, not sold (§3.4).
        #expect(SupportPlans.plan(forProductID: "app.ethogram.supporter.oneyear") == nil)
        #expect(SupportPlans.productIDs.map { SupportPlans.plan(forProductID: $0) } == [.monthly, .yearly])
        #expect(SupportPlan.allCases.map(SupportPlans.productID(for:)) == SupportPlans.productIDs)
        #expect(SupportPlan.allCases.map(\.rawValue) == ["monthly", "yearly"])
        #expect(SupportPlans.groupReferenceName == "Supporter")
    }

    // MARK: What this device knows

    @Test func whatEntitles() {
        #expect(subscription().entitles)
        #expect(subscription(renew: false).entitles)
        #expect(subscription(.inGracePeriod).entitles)
        #expect(!subscription(.inBillingRetry).entitles)
        #expect(!subscription(.expired).entitles)
        #expect(!subscription(.revoked, revoked: true).entitles)
        // A revoked transaction never does, whatever its state still says.
        #expect(!subscription(.subscribed, revoked: true).entitles)
    }

    // MARK: The offer

    @Test func offerWithPrices() {
        let s = resolve(SupportInputs(store: .none, offers: .loaded([monthly, yearly]), token: .ready(mine)))
        #expect(s.state == .offer)
        #expect(s.description == SupportWords.pitch)
        #expect(s.actions == [.subscribe(monthly, primary: true), .subscribe(yearly, primary: false)])
        #expect(s.notes == [SupportWords.renewalTerms])
        #expect(s.showsLinks && !s.actionsDisabled && s.reading == nil)
    }

    @Test func waitsForTheBackendsAnswer() {
        let u = resolve(SupportInputs(server: .unknown, store: .none, offers: .loaded([monthly]), token: .ready(mine)))
        #expect(u.state == .offer && u.actionsDisabled)
        let f = resolve(SupportInputs(server: .failed, store: .none, offers: .loaded([monthly]), token: .ready(mine)))
        #expect(f.state == .tokenFailed && f.actionsDisabled)
        // Your own active subscription shows whatever the backend says.
        #expect(resolve(SupportInputs(server: .failed, store: sub(), token: .ready(mine))).state == .active)
    }

    @Test func waitsForTheToken() {
        let s = resolve(SupportInputs(store: .none, offers: .loaded([monthly]), token: .unknown))
        #expect(s.state == .offer && s.actionsDisabled)
        let f = resolve(SupportInputs(store: .none, offers: .loaded([monthly]), token: .failed))
        #expect(f.state == .tokenFailed && f.actionsDisabled && f.reading == SupportWords.tokenFailed)
    }

    /// Until StoreKit has answered, this Apple Account may subscribe already.
    @Test func waitsForTheAppStore() {
        let s = resolve(SupportInputs(store: .unknown, offers: .loaded([monthly]), token: .ready(mine)))
        #expect(s.state == .offer && s.actionsDisabled && s.reading == nil)
    }

    @Test func loadingAndOffline() {
        let l = resolve(SupportInputs(store: .unknown, offers: .loading))
        #expect(l.state == .loading && l.actions == [.loadingPrices] && l.actionsDisabled)
        let o = resolve(SupportInputs(online: false, store: .none, offers: .failed))
        #expect(o.state == .loading && o.notes == [SupportWords.renewalTerms, SupportWords.offline])
        let u = resolve(SupportInputs(store: .none, offers: .failed))
        #expect(u.state == .tokenFailed && u.actions.isEmpty)
    }

    @Test func purchasingAndPending() {
        let p = resolve(SupportInputs(store: .none, offers: .loaded([monthly, yearly]), activity: .purchasing(.yearly), token: .ready(mine)))
        #expect(p.state == .purchasing && p.busyPlan == .yearly && p.actionsDisabled)
        let a = resolve(SupportInputs(store: .none, offers: .loaded([monthly]), activity: .pending, token: .ready(mine)))
        #expect(a.state == .pending && a.reading == SupportWords.pending && a.actions.isEmpty && a.showsLinks)
        let r = resolve(SupportInputs(store: .none, offers: .loaded([monthly]), activity: .restoring, token: .ready(mine)))
        #expect(r.state == .offer && r.restoring && r.actionsDisabled)
    }

    // MARK: This Apple Account's own

    @Test func activeRenewingAndEnding() {
        let r = resolve(SupportInputs(store: sub(), offers: .loaded([monthly]), token: .ready(mine)))
        #expect(r.state == .active && r.description == SupportWords.thanks)
        #expect(r.reading == "Monthly through the App Store. It renews on Monday 26 October.")
        #expect(r.actions == [.manage] && !r.showsLinks)
        let e = resolve(SupportInputs(store: sub(renew: false), token: .ready(mine)))
        #expect(e.state == .ending && e.reading == "Monthly through the App Store. It ends on Monday 26 October.")
    }

    @Test func graceKeepsTheBadgeRetryDoesNot() {
        let g = SupportInputs(store: sub(.inGracePeriod), token: .ready(mine))
        #expect(resolve(g).state == .grace)
        #expect(SupportSheetModel.isSupporter(g))
        let b = SupportInputs(store: sub(.inBillingRetry), token: .ready(mine))
        let s = resolve(b)
        #expect(s.state == .billingRetry && s.description == SupportWords.didNotRenew && s.actions == [.manage])
        #expect(!SupportSheetModel.isSupporter(b))
    }

    /// A payment Apple still tries to take, from someone whose support counts
    /// on the web: that support didn't lapse.
    @Test func retryBesideAnotherWay() {
        let s = resolve(SupportInputs(server: through("stripe"), store: sub(.inBillingRetry), token: .ready(mine)))
        #expect(s.state == .billingRetry && s.description == SupportWords.thanks && s.reading == SupportWords.billingRetry)
        #expect(s.notes == [SupportWords.alsoOnTheWeb] && s.actions == [.manage])
        // The backend may not have heard of the lapse yet: Apple alone isn't another way.
        #expect(resolve(SupportInputs(server: through("apple"), store: sub(.inBillingRetry), token: .ready(mine))).description
            == SupportWords.didNotRenew)
    }

    @Test func expiredAndRefundedOfferAgain() {
        let x = resolve(SupportInputs(store: sub(.expired), offers: .loaded([monthly]), token: .ready(mine)))
        #expect(x.state == .offer && x.reading == "Your support ended on Monday 26 October." && !x.actionsDisabled)
        let r = resolve(SupportInputs(store: sub(.revoked, revoked: true, refunded: true), offers: .loaded([monthly]), token: .ready(mine)))
        #expect(r.state == .offer && r.reading == SupportWords.refunded)
        let f = resolve(SupportInputs(store: sub(.revoked, revoked: true), offers: .loaded([monthly]), token: .ready(mine)))
        #expect(f.state == .offer && f.reading == SupportWords.endedNoDate)
    }

    // MARK: Support another way

    @Test func stripeAndPatreonAreReadOnly() {
        let web = SupportServerReading.answered(SupporterInfo(active: true, tier: "monthly", source: "stripe", sources: ["stripe"]))
        let w = resolve(SupportInputs(server: web, store: .none, offers: .loaded([monthly]), token: .ready(mine)))
        #expect(w.state == .web && w.actions.isEmpty && w.reading == SupportWords.onTheWeb && w.description == SupportWords.thanks)
        #expect(resolve(SupportInputs(server: through("patreon"), store: .none)).state == .patreon)
        let both = resolve(SupportInputs(server: through("apple", "stripe"), store: sub(), token: .ready(mine)))
        #expect(both.state == .active && both.notes == [SupportWords.alsoOnTheWeb])
        let other = resolve(SupportInputs(server: through("apple"), store: .none, offers: .loaded([monthly]), token: .ready(mine)))
        #expect(other.state == .otherAppleAccount && other.actions.isEmpty)
        // Before this device's StoreKit reading arrives, that Apple Account may be this one.
        let early = resolve(SupportInputs(server: through("apple"), store: .unknown))
        #expect(early.state == .otherAppleAccount && early.reading == nil && early.description == SupportWords.thanks)
        // Nor is it another's when this one's own has just ended: the backend hears of that later.
        for ended in [sub(.expired), sub(.expired, token: nil), sub(.revoked, revoked: true, refunded: true)] {
            let s = resolve(SupportInputs(server: through("apple"), store: ended, offers: .loaded([monthly]), token: .ready(mine)))
            #expect(s.state == .otherAppleAccount && s.reading == nil && s.actions.isEmpty)
        }
        let anothers = resolve(SupportInputs(server: through("apple"), store: sub(.expired, token: theirs), token: .ready(mine)))
        #expect(anothers.reading == SupportWords.otherAppleAccount)
        // A web supporter whose old Apple subscription lapsed is still read-only.
        let lapsed = resolve(SupportInputs(server: web, store: sub(.expired), offers: .loaded([monthly]), token: .ready(mine)))
        #expect(lapsed.state == .web)
        // Both: the plan that can be cancelled is named.
        #expect(resolve(SupportInputs(server: through("patreon", "stripe"), store: .none)).state == .web)
    }

    /// Full access without paying (web D-55): never told they support it on the
    /// web, never offered a plan, and said how they came by it.
    @Test func withoutPaying() {
        for (source, words, row) in [
            ("anisota", "Everything a supporter has comes with your Anisota membership. Thank you.", "Anisota member"),
            ("grant", "You’ve been given everything a supporter has.", "Full access"),
            ("invites", "You’re a supporter because you brought friends here. Thank you.", "Supporter"),
        ] {
            for store in [AppStoreReading.none, .unknown, sub(.expired)] {
                let s = resolve(SupportInputs(server: through(source), store: store, offers: .loaded([monthly]), token: .ready(mine)))
                #expect(s.state == .web && s.description == words && s.reading == nil && s.actions.isEmpty && s.notes.isEmpty, "\(source)")
            }
            let only = SupportInputs(server: through(source), store: .none)
            #expect(SupportSheetModel.rowValue(only, supporterInHead: false) == row && SupportSheetModel.rowValue(only, supporterInHead: true) == "")
            // Paying as well: the support that can be changed is the one named.
            let paying = resolve(SupportInputs(server: through("stripe", source), store: .none))
            #expect(paying.description == SupportWords.thanks && paying.reading == SupportWords.onTheWeb)
            #expect(SupportSheetModel.rowValue(SupportInputs(server: through("stripe", source), store: .none), supporterInHead: false) == "Supporter")
            #expect(resolve(SupportInputs(server: through("patreon", source), store: .none)).state == .patreon)
            let apple = resolve(SupportInputs(server: through("apple", source), store: sub(), token: .ready(mine)))
            #expect(apple.state == .active && apple.notes.isEmpty)
            // Bought here a moment ago, the server not told yet.
            #expect(SupportSheetModel.rowValue(SupportInputs(server: through(source), store: sub(), token: .ready(mine)), supporterInHead: false) == "Supporter")
        }
        #expect(resolve(SupportInputs(server: through("grant", "anisota"), store: .none)).description == SupportWords.thanks(.anisota))
        #expect(resolve(SupportInputs(server: through("invites", "grant"), store: .none)).description == SupportWords.thanks(.grant))
    }

    /// An active answer that names no provider is still a supporter's.
    @Test func activeWithNoSources() {
        for (source, state) in [("patreon", SupportSheetState.patreon), ("apple", .otherAppleAccount), ("stripe", .web), (nil, .web)] {
            let server = SupportServerReading.answered(SupporterInfo(active: true, source: source, sources: []))
            let s = resolve(SupportInputs(server: server, store: .none, offers: .loaded([monthly]), token: .ready(mine)))
            #expect(s.state == state && s.actions.isEmpty, "\(source ?? "nil")")
        }
        let lapsed = SupportServerReading.answered(SupporterInfo(active: false, tier: "monthly", source: "stripe", sources: []))
        #expect(resolve(SupportInputs(server: lapsed, store: .none, offers: .loaded([monthly]), token: .ready(mine))).state == .offer)
    }

    // MARK: Another account's

    @Test func linkedElsewhere() {
        let i = SupportInputs(store: sub(token: theirs), offers: .loaded([monthly]), token: .ready(mine))
        let s = resolve(i)
        #expect(s.state == .linkedElsewhere && s.reading == SupportWords.linkedElsewhere && s.actions == [.manage])
        #expect(!SupportSheetModel.isSupporter(i))
        // No token on the transaction (bought before tokens): mine until verify says otherwise.
        #expect(SupportSheetModel.isSupporter(SupportInputs(store: sub(token: nil), token: .ready(mine))))
        #expect(resolve(SupportInputs(store: sub(token: nil), token: .ready(mine), linkedElsewhere: true)).state == .linkedElsewhere)
        // A token can't be ruled out as another DID's until this DID's token loads: no badge yet.
        #expect(!SupportSheetModel.isSupporter(SupportInputs(store: sub(), token: .unknown)))
        #expect(SupportSheetModel.isSupporter(SupportInputs(store: sub(token: nil), token: .unknown)))
        // The same token in capitals is the same token.
        #expect(SupportSheetModel.isSupporter(SupportInputs(store: sub(token: mine.uppercased()), token: .ready(mine))))
    }

    /// Refunded while Apple still tries to take the next payment: another
    /// account's is still named as another's, with no plan to press, and this
    /// account's own reads as refunded (24 §6.4's order).
    @Test func refundedWhileRetrying() {
        for token in [theirs, nil] {
            let s = resolve(SupportInputs(server: .answered(nil), store: sub(.inBillingRetry, token: token, revoked: true, refunded: true),
                                          offers: .loaded([monthly]), token: .ready(mine), linkedElsewhere: token == nil))
            #expect(s.state == .linkedElsewhere && s.reading == SupportWords.linkedElsewhere)
            #expect(s.description == SupportWords.pitch && s.actions == [.manage])
        }
        let own = resolve(SupportInputs(server: .answered(nil), store: sub(.inBillingRetry, revoked: true, refunded: true),
                                        offers: .loaded([monthly]), token: .ready(mine)))
        #expect(own.state == .offer && own.reading == SupportWords.refunded)
    }

    /// While whose it is can't be told, the sheet names the subscription and
    /// thanks nobody, as the head wears no badge.
    @Test(arguments: [SupportTokenReading.unknown, .failed]) func whoseItIsUnknown(_ token: SupportTokenReading) {
        let s = resolve(SupportInputs(store: sub(token: theirs), offers: .loaded([monthly]), token: token))
        #expect(s.state == .active && s.description == SupportWords.pitch && s.actions == [.manage])
        #expect(resolve(SupportInputs(store: sub(.inBillingRetry, token: theirs), token: token)).description == SupportWords.pitch)
        let known = resolve(SupportInputs(server: through("apple"), store: sub(token: theirs), token: token))
        #expect(known.description == SupportWords.thanks)
    }

    /// How another account's subscription ended isn't told as this one's.
    @Test func anotherAccountsEnding() {
        for i in [SupportInputs(store: sub(.expired, token: theirs), offers: .loaded([monthly]), token: .ready(mine)),
                  SupportInputs(store: sub(.expired, token: nil), offers: .loaded([monthly]), token: .ready(mine), linkedElsewhere: true),
                  SupportInputs(store: sub(.revoked, token: theirs, revoked: true, refunded: true), offers: .loaded([monthly]),
                                token: .ready(mine))] {
            let s = resolve(i)
            #expect(s.state == .offer && s.reading == nil && !s.actionsDisabled)
        }
    }

    // MARK: Two readings of one subscription

    /// The App Store's lists lag behind what it hands over, and a new start
    /// keeps the first purchase's id.
    @Test func whichReadingStands() {
        func of(_ r: AppStoreSubscription.Renewal, at days: Double?, id: String = "2000000123456789", revoked: Bool = false) -> AppStoreSubscription {
            var s = subscription(r, revoked: revoked)
            s.purchasedAt = days.map { renewal.addingTimeInterval($0 * 86400) }
            s.originalTransactionID = id
            return s
        }
        let now = of(.subscribed, at: 0)
        #expect(of(.expired, at: -40).ended(before: now) && of(.revoked, at: -40, revoked: true).ended(before: now))
        #expect(of(.expired, at: 0, id: "1").ended(before: now))
        // The same purchase, ended since; an older one's end that is all there is; one that still counts.
        #expect(!of(.expired, at: 0).ended(before: now) && !of(.expired, at: 30).ended(before: now))
        #expect(!of(.expired, at: -40).ended(before: of(.expired, at: 0)) && !of(.inGracePeriod, at: -40).ended(before: now))
        #expect(!of(.expired, at: nil).ended(before: of(.subscribed, at: nil)))

        #expect(now.covers(now) && now.covers(of(.expired, at: -40)) && now.covers(of(.revoked, at: -40, revoked: true)))
        #expect(!now.covers(of(.subscribed, at: 30)) && !now.covers(of(.expired, at: -40, id: "1")))
        // Refunded: only a reading that knows of it says so.
        #expect(!now.covers(of(.revoked, at: 0, revoked: true)) && of(.revoked, at: 0, revoked: true).covers(now))
    }

    // MARK: Nothing to sell, and the row

    @Test func cannotPayAndUnavailable() {
        let c = resolve(SupportInputs(canMakePayments: false, store: .none, offers: .loaded([monthly])))
        #expect(c.state == .cannotPay && c.actions.isEmpty && !c.showsLinks)
        let u = SupportInputs(store: .none, offers: .unavailable)
        #expect(resolve(u).state == .unavailable)
        #expect(!SupportSheetModel.rowShown(u))
        #expect(SupportSheetModel.rowShown(SupportInputs(store: .unknown, offers: .loading)))
        // Until StoreKit is attached: existing supporters alone (C-93).
        #expect(SupportSheetModel.rowShown(SupportInputs(server: through("stripe"), offers: .unavailable)))
        #expect(!SupportSheetModel.rowShown(SupportInputs(server: .failed, offers: .unavailable)))
    }

    @Test func rowAndHidden() {
        #expect(!SupportSheetModel.rowShown(SupportInputs(backendConfigured: false)))
        #expect(resolve(SupportInputs(signedIn: false)).state == .hidden)
        let s = SupportInputs(store: sub(), token: .ready(mine))
        #expect(SupportSheetModel.rowValue(s, supporterInHead: false) == "Supporter")
        #expect(SupportSheetModel.rowValue(s, supporterInHead: true) == "")
    }

    @Test func offlineDisablesManage() {
        let s = resolve(SupportInputs(online: false, store: sub(), token: .ready(mine)))
        #expect(s.actionsDisabled && s.notes == [SupportWords.offline])
        let w = resolve(SupportInputs(online: false, server: through("stripe"), store: .none))
        #expect(w.notes.isEmpty)   // nothing to press: no offline line (web parity)
    }

    // MARK: Every combination

    /// Over every combination of what the two sides can say: a plan is offered
    /// only to someone neither side counts, can be pressed only once every
    /// answer is in, and nobody is thanked who doesn't wear the badge.
    @Test func neverSellsToASupporter() {
        let servers: [SupportServerReading] = [
            .unknown, .failed, .answered(nil), .answered(SupporterInfo(active: false, source: "stripe")),
            .answered(SupporterInfo(active: true)), through("stripe"), through("patreon"), through("apple"),
            through("apple", "stripe"), through("patreon", "stripe"), through("elsewhere"),
        ]
        var stores: [AppStoreReading] = [.unknown, .none]
        for token in [mine, theirs, nil] {
            for r in [AppStoreSubscription.Renewal.subscribed, .inGracePeriod, .inBillingRetry, .expired, .revoked] {
                stores += [sub(r, token: token), sub(r, renew: false, token: token),
                           sub(r, token: token, revoked: true), sub(r, token: token, revoked: true, refunded: true)]
            }
        }
        var seen: Set<SupportSheetState> = []
        for server in servers { for store in stores { for online in [true, false] { for canPay in [true, false] {
            for offers in [SupportOffersReading.loading, .loaded([monthly, yearly]), .unavailable, .failed] {
                for activity in [SupportActivity.idle, .purchasing(.monthly), .pending, .restoring] {
                    // Known to be another account's, or nobody's until Restore claims it.
                    for token in [SupportTokenReading.unknown, .ready(mine), .failed] { for (linked, unclaimed) in [(false, false), (true, false), (false, true)] {
                        let i = SupportInputs(online: online, canMakePayments: canPay, server: server, store: store, offers: offers,
                                              activity: activity, token: token, linkedElsewhere: linked, unclaimed: unclaimed)
                        let s = resolve(i)
                        seen.insert(s.state)
                        let supporter = SupportSheetModel.isSupporter(i)
                        var live = false, ofTheirs = linked || unclaimed
                        if case .subscription(let held) = store {
                            ofTheirs = ofTheirs || (held.appAccountToken == theirs && token != .unknown && token != .failed)
                            live = held.entitles || (held.renewal == .inBillingRetry && (ofTheirs || held.revokedAt == nil))
                        }
                        let sells = s.actions.contains { if case .subscribe = $0 { true } else { false } }
                        guard !sells || (server.supporter?.active != true && !live && !supporter) else {
                            Issue.record("sells to a supporter: \(i)"); return
                        }
                        let pressable = sells && !s.actionsDisabled
                        var answered = false
                        if case .answered = server { answered = true }
                        let ready = answered && store != .unknown && token == .ready(mine) && online && canPay && activity == .idle
                        guard !pressable || ready else { Issue.record("a plan to press too soon: \(i)"); return }
                        guard s.description != SupportWords.thanks || supporter else { Issue.record("thanks nobody's support: \(i)"); return }
                        guard supporter == false || !ofTheirs || server.supporter?.active == true else {
                            Issue.record("another account's badge: \(i)"); return
                        }
                        guard s.actions.contains(.claim) == (s.state == .unclaimed), s.state != .unclaimed || (unclaimed && live) else {
                            Issue.record("a claim nobody can make: \(i)"); return
                        }
                        guard online || s.notes.contains(SupportWords.offline) == (!s.actions.isEmpty || s.showsLinks) else {
                            Issue.record("the offline line: \(i)"); return
                        }
                        guard SupportSheetModel.rowShown(i) || (!supporter && offers == .unavailable) else {
                            Issue.record("the row: \(i)"); return
                        }
                    } }
                }
            }
        } } } }
        #expect(seen == Set(SupportSheetState.allCases).subtracting([.hidden]))
    }

    // MARK: The backend's answer

    @Test func lenientSupporterInfo() throws {
        let old = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":true,"tier":"monthly","source":"stripe"}"#.utf8))
        #expect(old.sources == ["stripe"])
        let new = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":true,"tier":"yearly","source":"apple","sources":["apple","stripe"]}"#.utf8))
        #expect(new.sources == ["apple", "stripe"])
        let none = try JSONDecoder().decode(SupporterInfo.self, from: Data(#"{"active":false}"#.utf8))
        #expect(none.sources.isEmpty)
    }

    // MARK: The samples

    /// `-support-state` shows each row of 24 §8.3 as the table writes it.
    @Test(arguments: SupportSample.allCases) func samples(_ sample: SupportSample) {
        let now = Date(timeIntervalSince1970: 1_792_454_400)
        let inputs = SupportInputs(sample, now: now)
        let sheet = SupportSheetModel.resolve(inputs, now: now) { $0 > now ? "Saturday 24 October" : "Monday 12 October" }
        #expect(sheet.state == SupportSheetState(rawValue: sample.rawValue) ?? .offer)
        let thanks = "You’re a supporter. Thank you.", manage: [SupportAction] = [.manage]
        let plans: [SupportAction] = [.subscribe(monthly, primary: true), .subscribe(yearly, primary: false)]
        let terms = "It renews automatically until you cancel. To stop the next payment, cancel at least a day before it renews."
        let (description, reading, actions, disabled): (String, String?, [SupportAction], Bool) = switch sample {
        case .hidden: (SupportWords.pitch, nil, [], false)
        case .loading: (SupportWords.pitch, nil, [.loadingPrices], true)
        case .offer: (SupportWords.pitch, nil, plans, false)
        case .purchasing, .waiting, .restoring: (SupportWords.pitch, nil, plans, true)
        case .ended: (SupportWords.pitch, "Your support ended on Monday 12 October.", plans, false)
        case .refunded: (SupportWords.pitch, "Your support was refunded, so the badge is off.", plans, false)
        case .pending: (SupportWords.pitch, "Waiting for approval. It goes through on its own once it’s approved.", [], false)
        case .tokenFailed: (SupportWords.pitch, "Supporting isn’t available right now. Try again later.", plans, true)
        case .unavailable: (SupportWords.pitch, "Supporting through the App Store isn’t available here yet.", [], false)
        case .cannotPay: (SupportWords.pitch, "Purchases are turned off on this device.", [], false)
        case .active: (thanks, "Monthly through the App Store. It renews on Saturday 24 October.", manage, false)
        case .ending: (thanks, "Yearly through the App Store. It ends on Saturday 24 October.", manage, false)
        case .grace:
            (thanks, "The App Store couldn’t take the last payment. Your badge stays until Saturday 24 October while it tries again.", manage, false)
        case .billingRetry:
            ("Your support didn’t renew.", "The App Store is still trying to take the payment. The badge comes back once it does.", manage, false)
        case .unclaimed:
            (SupportWords.pitch, "This Apple Account pays for support that isn’t linked to an account. Restore it to this one?", [.claim], false)
        case .linkedElsewhere:
            (SupportWords.pitch, "This Apple Account already supports the app for another account you use here.", manage, false)
        case .web: (thanks, "You support the app on the web. You can change it there.", [], false)
        case .patreon: (thanks, "You support the app on Patreon. You can change it there.", [], false)
        case .otherAppleAccount: (thanks, "You support the app through the App Store with another Apple Account.", [], false)
        }
        #expect(sheet.description == description && sheet.reading == reading)
        #expect(sheet.actions == actions && sheet.actionsDisabled == disabled)
        #expect(sheet.busyPlan == (sample == .purchasing ? .monthly : nil) && sheet.restoring == (sample == .restoring))
        let sells = actions == plans || actions == [.loadingPrices]
        #expect(sheet.notes == (sells ? [terms] : []) && sheet.showsLinks == (sells || sample == .pending))
        #expect(sheet.restoreDisabled == (sample == .purchasing || sample == .restoring))
        // Only what something could be pressed on says that the connection is gone.
        let offline = SupportSheetModel.resolve({ var i = inputs; i.online = false; return i }(), now: now) { _ in "" }
        #expect(offline.notes.contains(SupportWords.offline) == (!actions.isEmpty || sheet.showsLinks))
        #expect(offline.restoreDisabled || !offline.showsLinks)
    }

    // MARK: Words

    @Test func thePlansWords() {
        #expect(SupportWords.priceLabel(monthly) == "£2.99 a month")
        #expect(SupportWords.priceLabel(yearly) == "£24.99 a year")
        #expect(SupportWords.priceAccessibility(monthly) == "Support monthly, £2.99 a month")
        #expect(SupportWords.priceAccessibility(yearly) == "Support yearly, £24.99 a year")
        #expect(SupportWords.renews(.monthly, on: "Monday 26 October")
            == "Monthly through the App Store. It renews on Monday 26 October.")
        #expect(SupportWords.ends(.yearly, on: "Monday 26 October")
            == "Yearly through the App Store. It ends on Monday 26 October.")
    }

    @Test func copyRules() {
        let all = [
            SupportWords.pitch, SupportWords.thanks, SupportWords.didNotRenew, SupportWords.renewalTerms, SupportWords.offline,
            SupportWords.billingRetry, SupportWords.refunded, SupportWords.onTheWeb, SupportWords.onPatreon,
            SupportWords.thanks(.anisota), SupportWords.thanks(.grant), SupportWords.thanks(.invites), SupportWords.alsoOnTheWeb, SupportWords.otherAppleAccount, SupportWords.linkedElsewhere, SupportWords.pending,
            SupportWords.cannotPay, SupportWords.unavailable, SupportWords.tokenFailed, SupportWords.thankYouToast,
            SupportWords.approvedToast, SupportWords.nothingToRestore, SupportWords.restoreFailed, SupportWords.networkFailed,
            SupportWords.notInStorefront, SupportWords.notAllowed, SupportWords.planUnavailable, SupportWords.unverified,
            SupportWords.purchaseFailed, SupportWords.manageFailed, SupportWords.endedNoDate,
            SupportWords.ended(on: "Monday 26 October"), SupportWords.renews(.yearly, on: "Monday 26 October"),
            SupportWords.ends(.yearly, on: "Monday 26 October"), SupportWords.grace(until: "Monday 26 October"),
        ]
        for s in all {
            #expect(!s.contains("!") && !s.contains("—") && !s.contains("–") && !s.contains("'"), "\(s)")
            #expect(!s.lowercased().contains("encrypt") && !s.lowercased().contains("private"), "\(s)")
        }
    }
}
