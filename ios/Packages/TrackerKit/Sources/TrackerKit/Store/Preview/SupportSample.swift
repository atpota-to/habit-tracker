// Each way the Support sheet can read, for the screenshots and the UI tests
// (docs/ios/port/24-supporters-storekit.md §8.7): no fixture can bring the App
// Store with it.

#if DEBUG
import Foundation

/// A row of 24 §8.3. The first ones are `SupportSheetState`'s own, by name.
public enum SupportSample: String, Sendable, CaseIterable {
    case hidden, loading, offer, purchasing, pending, unavailable, cannotPay, tokenFailed
    case active, ending, grace, billingRetry, unclaimed, linkedElsewhere
    case web, patreon, otherAppleAccount
    /// An offer, with an answer still to come; after support that ended, or was
    /// refunded; and while what was bought is looked for.
    case waiting, ended, refunded, restoring
}

public extension SupportInputs {
    /// The sample account's own app account token.
    static let sampleToken = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"
    /// Anyone else's.
    static let anothersToken = "00000000-0000-4000-8000-00000000000b"

    /// What everyone says for the sheet to read as `sample`.
    init(_ sample: SupportSample, now: Date) {
        self.init(
            store: .none,
            offers: .loaded([SupportOffer(plan: .monthly, displayPrice: "£2.99"), SupportOffer(plan: .yearly, displayPrice: "£24.99")]),
            token: .ready(Self.sampleToken))
        let soon = now.addingTimeInterval(6 * 86_400)
        func held(
            _ renewal: AppStoreSubscription.Renewal, _ plan: SupportPlan = .monthly, renews: Bool = true, until: Date? = nil,
            refunded: Bool = false, token: String = Self.sampleToken
        ) -> AppStoreReading {
            .subscription(AppStoreSubscription(
                plan: plan, originalTransactionID: "1", renewal: renewal, willAutoRenew: renews, expiresAt: until ?? soon,
                gracePeriodEndsAt: renewal == .inGracePeriod ? soon : nil, revokedAt: refunded ? now : nil, refunded: refunded,
                appAccountToken: token, environment: "Xcode", signedTransaction: "", signedRenewalInfo: nil))
        }
        func counted(_ source: String) -> SupportServerReading {
            .answered(SupporterInfo(active: true, tier: "monthly", source: source, sources: [source]))
        }
        switch sample {
        case .hidden: backendConfigured = false
        case .loading: offers = .loading
        case .offer: break
        case .purchasing: activity = .purchasing(.monthly)
        case .pending: activity = .pending
        case .unavailable: offers = .unavailable
        case .cannotPay: canMakePayments = false
        case .tokenFailed: token = .failed
        case .active: store = held(.subscribed)
        case .ending: store = held(.subscribed, .yearly, renews: false)
        case .grace: store = held(.inGracePeriod)
        case .billingRetry: store = held(.inBillingRetry)
        case .unclaimed:
            store = held(.subscribed, token: Self.anothersToken)
            unclaimed = true
        case .linkedElsewhere: store = held(.subscribed, token: Self.anothersToken)
        case .web: server = counted("stripe")
        case .patreon: server = counted("patreon")
        case .otherAppleAccount: server = counted("apple")
        case .waiting: token = .unknown
        case .ended: store = held(.expired, renews: false, until: now.addingTimeInterval(-6 * 86_400))
        case .refunded: store = held(.revoked, renews: false, refunded: true)
        case .restoring: activity = .restoring
        }
    }
}
#endif
