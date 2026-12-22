// The two ways to support the app on iOS (docs/ios/port/
// 24-supporters-storekit.md §3.1, §6.2; 00 §2's App Store products row): the
// App Store subscriptions and the plans they sell. The ids are constants, as
// the backend's `PRODUCT_TIERS` are: product ids belong to the bundle id, so
// they never differ between builds.

import Foundation

/// A plan, named as the web's Stripe plans are (`backend/lib/stripe.js`
/// `PLAN_ENV`), so a tier reads the same from either provider.
public enum SupportPlan: String, Sendable, Codable, CaseIterable, Hashable {
    case monthly, yearly
}

public enum SupportPlans {
    public static let monthlyID = "to.atpota.tracker.supporter.monthly"
    public static let yearlyID = "to.atpota.tracker.supporter.yearly"
    /// In the order the sheet shows them: monthly first, the web's primary button.
    public static let productIDs: [String] = [monthlyID, yearlyID]
    /// The subscription group's reference name in App Store Connect.
    public static let groupReferenceName = "Supporter"

    /// The plan a product sells; nil for any other product.
    public static func plan(forProductID id: String) -> SupportPlan? {
        switch id {
        case monthlyID: .monthly
        case yearlyID: .yearly
        default: nil
        }
    }

    public static func productID(for plan: SupportPlan) -> String {
        switch plan {
        case .monthly: monthlyID
        case .yearly: yearlyID
        }
    }
}
