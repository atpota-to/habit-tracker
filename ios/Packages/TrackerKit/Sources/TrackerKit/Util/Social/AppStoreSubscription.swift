// What the App Store says about supporting the app, as plain values
// (docs/ios/port/24-supporters-storekit.md §6.3). TrackerKit never imports
// StoreKit: the app's `StoreKitMapping` builds these from it, `SupportModel`
// keeps them, and `SupportSheetModel` reads them beside the backend's answer.

import Foundation

/// This Apple Account's supporter subscription, whichever of the app's
/// accounts bought it: from StoreKit's verified transaction and renewal info.
public struct AppStoreSubscription: Sendable, Hashable {
    public enum Renewal: String, Sendable, Hashable {
        case subscribed, inGracePeriod, inBillingRetry, expired, revoked
    }

    public var plan: SupportPlan
    /// The same for as long as this Apple Account subscribes, renewals and
    /// a new start after a lapse included.
    public var originalTransactionID: String
    public var renewal: Renewal
    public var willAutoRenew: Bool
    public var expiresAt: Date?
    public var gracePeriodEndsAt: Date?
    /// Set when the latest transaction was revoked.
    public var revokedAt: Date?
    /// Whether that was a refund, rather than a Family Sharing revoke.
    public var refunded: Bool
    /// The account it was bought for: a lower-cased UUID, or nil when the
    /// purchase carried none (made outside the app, or before tokens).
    public var appAccountToken: String?
    /// `Production`, `Sandbox` or `Xcode`.
    public var environment: String
    /// The latest transaction and the renewal info as Apple signed them, for
    /// `/api/appstore/verify`. Never logged.
    public var signedTransaction: String
    public var signedRenewalInfo: String?
    /// When the latest period was paid for.
    public var purchasedAt: Date?

    public init(
        plan: SupportPlan, originalTransactionID: String, renewal: Renewal, willAutoRenew: Bool,
        expiresAt: Date?, gracePeriodEndsAt: Date? = nil, revokedAt: Date? = nil, refunded: Bool = false,
        appAccountToken: String?, environment: String, signedTransaction: String, signedRenewalInfo: String? = nil,
        purchasedAt: Date? = nil
    ) {
        self.plan = plan
        self.originalTransactionID = originalTransactionID
        self.renewal = renewal
        self.willAutoRenew = willAutoRenew
        self.expiresAt = expiresAt
        self.gracePeriodEndsAt = gracePeriodEndsAt
        self.revokedAt = revokedAt
        self.refunded = refunded
        self.appAccountToken = appAccountToken
        self.environment = environment
        self.signedTransaction = signedTransaction
        self.signedRenewalInfo = signedRenewalInfo
        self.purchasedAt = purchasedAt
    }

    /// Supporting now, as far as this device knows: paid for, or in the grace
    /// period after a payment that failed.
    public var entitles: Bool { revokedAt == nil && (renewal == .subscribed || renewal == .inGracePeriod) }

    /// Whether this is what ended before `other`, which counts now. The App
    /// Store's lists lag a moment behind what it hands over, and support taken
    /// up again keeps the first purchase's id.
    public func ended(before other: AppStoreSubscription) -> Bool {
        guard !entitles, other.entitles else { return false }
        return originalTransactionID != other.originalTransactionID || Self.isLater(other.purchasedAt, purchasedAt)
    }

    /// Whether the backend knows all that `other` says once it has this: the
    /// same subscription, paid for at the same time or since, and refunded if
    /// `other` was.
    public func covers(_ other: AppStoreSubscription) -> Bool {
        guard originalTransactionID == other.originalTransactionID, !Self.isLater(other.purchasedAt, purchasedAt) else { return false }
        return other.revokedAt == nil || revokedAt != nil || Self.isLater(purchasedAt, other.purchasedAt)
    }

    private static func isLater(_ a: Date?, _ b: Date?) -> Bool { a ?? .distantPast > b ?? .distantPast }
}

/// The device's reading of the Supporter group.
public enum AppStoreReading: Sendable, Hashable {
    /// Not read yet.
    case unknown
    /// Read: this Apple Account never subscribed.
    case none
    /// The group's latest status, in any state.
    case subscription(AppStoreSubscription)
}

/// A plan as the App Store sells it in this storefront.
public struct SupportOffer: Sendable, Hashable {
    public var plan: SupportPlan
    /// As the App Store writes it for this storefront (`£2.99`).
    public var displayPrice: String

    public init(plan: SupportPlan, displayPrice: String) {
        self.plan = plan
        self.displayPrice = displayPrice
    }
}

public enum SupportOffersReading: Sendable, Hashable {
    case loading
    /// Never empty: an empty answer is `.unavailable`.
    case loaded([SupportOffer])
    /// The App Store sells neither plan here.
    case unavailable
    /// It couldn't be asked (offline, an error).
    case failed
}

/// What the person is doing with the App Store.
public enum SupportActivity: Sendable, Hashable {
    case idle
    case purchasing(SupportPlan)
    /// Ask to Buy: waiting for approval.
    case pending
    case restoring
}

/// The active account's own app account token, which its purchases carry.
public enum SupportTokenReading: Sendable, Hashable {
    case unknown
    /// A lower-cased UUID, from `POST /api/appstore/account-token`.
    case ready(String)
    case failed
}
