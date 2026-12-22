// Supporters' pure halves (docs/ios/port/24-supporters-storekit.md §6.2 to
// §6.5, vectors §6.8). The words shared with the web are its own
// (`SettingsRows.jsx`, `useSupportReturn.js`).

import Foundation
import Testing
@testable import TrackerKit

private let renewal = Date(timeIntervalSince1970: 1_792_972_800)   // 2026-10-26T00:00:00Z
private let monthly = SupportOffer(plan: .monthly, displayPrice: "£2.99")
private let yearly = SupportOffer(plan: .yearly, displayPrice: "£24.99")
private let mine = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"

private func subscription(_ r: AppStoreSubscription.Renewal = .subscribed, renew: Bool = true, token: String? = mine,
                          revoked: Bool = false, refunded: Bool = false) -> AppStoreSubscription {
    AppStoreSubscription(
        plan: .monthly, originalTransactionID: "2000000123456789", renewal: r, willAutoRenew: renew,
        expiresAt: renewal, gracePeriodEndsAt: r == .inGracePeriod ? renewal : nil,
        revokedAt: revoked ? renewal : nil, refunded: refunded, appAccountToken: token,
        environment: "Production", signedTransaction: "eyJ.x.y")
}

@Suite struct SupportSheetModelTests {
    // MARK: The plans

    @Test func plans() {
        #expect(SupportPlans.plan(forProductID: "to.atpota.tracker.supporter.yearly") == .yearly)
        #expect(SupportPlans.plan(forProductID: "to.atpota.tracker.supporter") == nil)
        // Plan B's product is configured, not sold (§3.4).
        #expect(SupportPlans.plan(forProductID: "to.atpota.tracker.supporter.oneyear") == nil)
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
            SupportWords.alsoOnTheWeb, SupportWords.otherAppleAccount, SupportWords.linkedElsewhere, SupportWords.pending,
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
