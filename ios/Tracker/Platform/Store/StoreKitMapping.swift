// StoreKit's answers as TrackerKit's plain values (docs/ios/port/
// 24-supporters-storekit.md §7.2; 00 C-89): what is sold here, what this Apple
// Account holds, and the words for a purchase that failed.

import Foundation
import StoreKit
import TrackerKit

nonisolated enum StoreKitMapping {
    /// The plan a product sells; nil for one that isn't billed as the plan says.
    static func offer(_ product: Product) -> SupportOffer? {
        guard let plan = SupportPlans.plan(forProductID: product.id), product.type == .autoRenewable,
              product.subscription?.subscriptionPeriod == (plan == .monthly ? .monthly : .yearly) else { return nil }
        return SupportOffer(plan: plan, displayPrice: product.displayPrice)
    }

    /// The group's reading: this Apple Account's own subscription, one that
    /// counts now first, else the one that ran longest.
    static func reading(_ statuses: [Product.SubscriptionInfo.Status]) -> AppStoreReading {
        let mine = statuses.compactMap { subscription($0.transaction, $0) }
        if let live = mine.first(where: \.entitles) { return .subscription(live) }
        return mine.max { ($0.expiresAt ?? .distantPast) < ($1.expiresAt ?? .distantPast) }.map(AppStoreReading.subscription) ?? .none
    }

    /// nil for one shared by a family member, or that Apple didn't sign.
    /// - Parameter status: Without it the transaction is a current entitlement,
    ///   which counts; whether it renews, and when, isn't known.
    static func subscription(
        _ transaction: VerificationResult<Transaction>, _ status: Product.SubscriptionInfo.Status?
    ) -> AppStoreSubscription? {
        guard case .verified(let bought) = transaction, bought.ownershipType == .purchased,
              let plan = SupportPlans.plan(forProductID: bought.productID) else { return nil }
        let renewal: Product.SubscriptionInfo.RenewalInfo? = if case .verified(let info) = status?.renewalInfo { info } else { nil }
        return AppStoreSubscription(
            plan: plan, originalTransactionID: String(bought.originalID), renewal: status.map { self.renewal($0.state) } ?? .subscribed,
            willAutoRenew: renewal?.willAutoRenew ?? false, expiresAt: status == nil ? nil : bought.expirationDate,
            gracePeriodEndsAt: renewal?.gracePeriodExpirationDate, revokedAt: bought.revocationDate,
            refunded: bought.revocationDate != nil && bought.revocationType != .familyRevocation,
            appAccountToken: bought.appAccountToken?.uuidString.lowercased(), environment: bought.environment.rawValue,
            signedTransaction: transaction.jwsRepresentation, signedRenewalInfo: status?.renewalInfo.jwsRepresentation,
            purchasedAt: bought.purchaseDate)
    }

    private static func renewal(_ state: Product.SubscriptionInfo.RenewalState) -> AppStoreSubscription.Renewal {
        switch state {
        case .subscribed: .subscribed
        case .inGracePeriod: .inGracePeriod
        case .inBillingRetryPeriod: .inBillingRetry
        case .revoked: .revoked
        default: .expired
        }
    }

    /// What to say of a purchase that threw; nil when the person closed the
    /// sheet, who knows already.
    static func words(for error: any Error) -> String? {
        switch error {
        case StoreKitError.userCancelled: nil
        case StoreKitError.networkError: SupportWords.networkFailed
        case StoreKitError.notAvailableInStorefront: SupportWords.notInStorefront
        case Product.PurchaseError.purchaseNotAllowed: SupportWords.notAllowed
        case Product.PurchaseError.productUnavailable: SupportWords.planUnavailable
        default: SupportWords.purchaseFailed
        }
    }
}
