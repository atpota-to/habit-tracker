// Every word the Support row, its sheet and its toasts say on iOS
// (docs/ios/port/24-supporters-storekit.md §6.5, §8.3, §8.4). The strings the
// web has too are its own (`src/screens/settings/SettingsRows.jsx`,
// `src/hooks/useSupportReturn.js`). No outside way to pay is named with a link
// or a price, in any storefront (C-91).

import Foundation

public enum SupportWords {
    public static let title = "Support the app"
    public static let rowValue = "Supporter"

    // MARK: The lede

    /// With no limits to lift; `LimitsWords.pitch` says the rest.
    public static let pitch = "Support pays for running the app, and a supporter badge shows beside your name."
    public static let thanks = "You’re a supporter. Thank you."
    public static let didNotRenew = "Your support didn’t renew."

    // MARK: The plans

    /// A plan's button: the amount billed, the most prominent price on the sheet.
    public static func priceLabel(_ offer: SupportOffer) -> String {
        switch offer.plan {
        case .monthly: "\(offer.displayPrice) a month"
        case .yearly: "\(offer.displayPrice) a year"
        }
    }

    public static func priceAccessibility(_ offer: SupportOffer) -> String {
        switch offer.plan {
        case .monthly: "Support monthly, \(offer.displayPrice) a month"
        case .yearly: "Support yearly, \(offer.displayPrice) a year"
        }
    }

    public static let purchasing = "Waiting for the App Store"
    public static let loadingPrices = "Loading prices"

    // MARK: Notes

    public static let renewalTerms = "It renews automatically until you cancel. To stop the next payment, cancel at least a day before it renews."
    public static let offline = "You’re offline. Supporting needs a connection."

    // MARK: Links and the foot

    public static let terms = "Terms of use"
    public static let privacy = "Privacy policy"
    public static let restore = "Restore purchases"
    public static let restoring = "Restoring"
    public static let manage = "Manage your support"
    /// The foot for a supporter (`SupportSheetModel.isSupporter`). Never
    /// "Close", which is the sheet's ×.
    public static let done = "Done"
    /// The foot for everyone else.
    public static let notNow = "Not now"

    // MARK: Readings, one line under the lede

    public static func planWord(_ plan: SupportPlan) -> String {
        switch plan {
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        }
    }

    /// `day` here and below is `YouSettings.longDay`'s.
    public static func renews(_ plan: SupportPlan, on day: String) -> String {
        "\(planWord(plan)) through the App Store. It renews on \(day)."
    }

    public static func ends(_ plan: SupportPlan, on day: String) -> String {
        "\(planWord(plan)) through the App Store. It ends on \(day)."
    }

    public static func grace(until day: String) -> String {
        "The App Store couldn’t take the last payment. Your badge stays until \(day) while it tries again."
    }

    public static let billingRetry = "The App Store is still trying to take the payment. The badge comes back once it does."

    public static func ended(on day: String) -> String { "Your support ended on \(day)." }

    public static let endedNoDate = "Your support has ended."
    public static let refunded = "Your support was refunded, so the badge is off."
    public static let onTheWeb = "You support the app on the web. You can change it there."
    public static let onPatreon = "You support the app on Patreon. You can change it there."
    /// In place of `thanks`, for someone who doesn't pay (web D-55, D-73): the web's
    /// `utils/supportPitch.js#thanksWords`, word for word.
    public static func thanks(_ via: SupportReading.Via) -> String {
        switch via {
        case .anisota: "Everything a supporter has comes with your Anisota membership. Thank you."
        case .grant: "You’ve been given everything a supporter has."
        case .invites: "You’re a supporter because you brought friends here. Thank you."
        }
    }
    /// In place of `rowValue`: the web's `supportRowWord`.
    public static func rowValue(_ via: SupportReading.Via) -> String {
        switch via {
        case .anisota: "Anisota member"
        case .grant: "Full access"
        case .invites: rowValue
        }
    }
    public static let alsoOnTheWeb = "You also support the app on the web. You can change that there."
    public static let otherAppleAccount = "You support the app through the App Store with another Apple Account."
    public static let linkedElsewhere = "This Apple Account already supports the app for another account you use here."
    /// One bought for an account whose data was deleted since.
    public static let unclaimed = "This Apple Account pays for support that isn’t linked to an account. Restore it to this one?"
    public static let claim = "Restore"
    public static let pending = "Waiting for approval. It goes through on its own once it’s approved."
    public static let cannotPay = "Purchases are turned off on this device."
    public static let unavailable = "Supporting through the App Store isn’t available here yet."
    public static let tokenFailed = "Supporting isn’t available right now. Try again later."

    // MARK: Toasts

    public static let thankYouToast = "Thank you for supporting the app. Your badge shows once the payment is confirmed."
    public static let approvedToast = "You’re a supporter. Thank you."
    public static let nothingToRestore = "There’s no support to restore on this Apple Account."
    public static let restoreFailed = "Couldn’t restore. Try again."
    public static let networkFailed = "Couldn’t reach the App Store. Try again."
    public static let notInStorefront = "Supporting isn’t available in your country or region."
    public static let notAllowed = "Purchases are turned off on this device."
    public static let planUnavailable = "That plan isn’t available right now."
    public static let unverified = "The App Store couldn’t confirm the purchase. Try again later."
    public static let purchaseFailed = "Couldn’t start the purchase. Try again."
    public static let manageFailed = "Couldn’t open your subscriptions. Try again."
}
