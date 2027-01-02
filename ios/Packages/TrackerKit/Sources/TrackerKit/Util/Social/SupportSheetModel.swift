// What the Support row and its sheet say and offer (docs/ios/port/
// 24-supporters-storekit.md §6.4, §8.1 to §8.3; 00 C-89, C-91). Two readings
// meet here: the backend's, which counts every way to pay, and this device's
// App Store, which knows a purchase before the backend does. Someone who
// supports already is never offered a plan, whichever of the two says so, and
// a plan can't be bought before both have answered.
//
// One Apple Account can hold only one supporter subscription, while the app
// can hold several accounts: a subscription belongs to the account whose
// token it carries, and never counts for another.

import Foundation

/// The backend's answer. `.answered(nil)` means not a supporter; `.unknown`
/// (not asked yet) and `.failed` (asked, no answer) are never read as that.
public enum SupportServerReading: Sendable, Equatable {
    case unknown
    case failed
    case answered(SupporterInfo?)

    public var supporter: SupporterInfo? {
        if case .answered(let info) = self { return info }
        return nil
    }
}

/// Everything the row and the sheet read, gathered by `SupportModel`.
public struct SupportInputs: Sendable, Equatable {
    public var backendConfigured: Bool
    public var signedIn: Bool
    public var online: Bool
    /// False where Screen Time turns purchases off.
    public var canMakePayments: Bool
    /// The active account's status, over every provider.
    public var server: SupportServerReading
    public var store: AppStoreReading
    public var offers: SupportOffersReading
    public var activity: SupportActivity
    public var token: SupportTokenReading
    /// The backend said this Apple Account's subscription is another account's.
    public var linkedElsewhere: Bool
    /// The backend said it is no account's: the one it was bought for deleted
    /// its data (docs/design/account-deletion.md §9.6).
    public var unclaimed: Bool
    /// The backend counts it for the active account, whichever token it still
    /// carries: a Restore has just claimed it.
    public var claimed: Bool
    /// What this phone keeps of the server's answer, the free limits with it
    /// (`TrackerStore.support`, D-43).
    public var reading: SupportReading?

    public init(
        backendConfigured: Bool = true, signedIn: Bool = true, online: Bool = true, canMakePayments: Bool = true,
        server: SupportServerReading = .answered(nil), store: AppStoreReading = .unknown,
        offers: SupportOffersReading = .loading, activity: SupportActivity = .idle,
        token: SupportTokenReading = .unknown, linkedElsewhere: Bool = false, unclaimed: Bool = false, claimed: Bool = false,
        reading: SupportReading? = nil
    ) {
        self.backendConfigured = backendConfigured
        self.signedIn = signedIn
        self.online = online
        self.canMakePayments = canMakePayments
        self.server = server
        self.store = store
        self.offers = offers
        self.activity = activity
        self.token = token
        self.linkedElsewhere = linkedElsewhere
        self.unclaimed = unclaimed
        self.claimed = claimed
        self.reading = reading
    }
}

public enum SupportSheetState: String, Sendable, CaseIterable {
    case hidden, loading, offer, purchasing, pending, unavailable, cannotPay, tokenFailed
    case active, ending, grace, billingRetry, unclaimed, linkedElsewhere
    case web, patreon, otherAppleAccount
}

public enum SupportAction: Sendable, Hashable {
    case subscribe(SupportOffer, primary: Bool)
    /// The plans' places, while their prices load.
    case loadingPrices
    /// The system's own sheet for this Apple Account's subscriptions.
    case manage
    /// Restore, which makes a subscription that is no account's this one's.
    case claim
}

public struct SupportSheetContent: Sendable, Hashable {
    public var state: SupportSheetState
    public var description: String
    /// What there is without supporting, for someone who doesn't, and from when
    /// for support that ended lately (D-43).
    public var without: String?
    public var reading: String?
    public var actions: [SupportAction] = []
    /// The plan whose button is busy (`SupportWords.purchasing`).
    public var busyPlan: SupportPlan?
    /// No plan can be pressed, nor Manage: offline, a purchase or a restore
    /// under way, or an answer still to come.
    public var actionsDisabled = false
    public var notes: [String] = []
    /// The row under the plans: Terms of use, Privacy policy, Restore purchases.
    public var showsLinks = false
    /// Restore purchases can't be pressed: offline, or while it or a purchase
    /// is under way. Unlike a plan it waits for no answer.
    public var restoreDisabled = false
    public var restoring = false
}

public enum SupportSheetModel {
    // MARK: Whose support

    /// Whether the active account wears the badge: the backend counts its
    /// support, or this device holds a subscription of its own that does.
    public static func isSupporter(_ i: SupportInputs) -> Bool {
        if i.server.supporter?.active == true { return true }
        if case .subscription(let s) = i.store { return s.entitles && isMine(i, s) }
        return false
    }

    /// Whether this Apple Account's subscription is the active account's: it
    /// carries that account's token, or none, which is the active account's
    /// until the backend says otherwise. While the account's own token isn't
    /// known, one that carries a token may be another's, so it doesn't count.
    static func isMine(_ i: SupportInputs, _ s: AppStoreSubscription) -> Bool {
        if i.unclaimed || isLinkedElsewhere(i, s) { return false }
        if i.claimed || s.appAccountToken == nil { return true }
        if case .ready = i.token { return true }
        return false
    }

    /// Whether it is known to be another account's.
    static func isLinkedElsewhere(_ i: SupportInputs, _ s: AppStoreSubscription) -> Bool {
        if i.linkedElsewhere { return true }
        guard !i.claimed, let theirs = s.appAccountToken, case .ready(let mine) = i.token else { return false }
        return theirs.lowercased() != mine.lowercased()
    }

    /// The providers whose support the backend counts now. An active answer
    /// always counts for one, even if it names none: a supporter is never
    /// read as someone to sell to.
    static func providers(_ i: SupportInputs) -> [String] {
        guard let supporter = i.server.supporter, supporter.active else { return [] }
        return supporter.sources.isEmpty ? [supporter.source ?? "stripe"] : supporter.sources
    }

    // MARK: The row

    /// Shown while there is a way to support, or something to say about the
    /// support you give. Until the App Store says it sells neither plan here,
    /// there may be one.
    public static func rowShown(_ i: SupportInputs) -> Bool {
        guard i.backendConfigured, i.signedIn else { return false }
        if isSupporter(i) { return true }
        if case .subscription = i.store { return true }
        return i.offers != .unavailable
    }

    /// `supporterInHead`: the page's head wears the badge already (You).
    public static func rowValue(_ i: SupportInputs, supporterInHead: Bool) -> String {
        guard isSupporter(i), !supporterInHead else { return "" }
        return withoutPaying(i).map(SupportWords.rowValue(_:)) ?? SupportWords.rowValue
    }

    /// How someone who doesn't pay came by what supporters have (web D-55, D-71):
    /// nil where anything paid for counts too, here or elsewhere.
    static func withoutPaying(_ i: SupportInputs) -> SupportReading.Via? {
        if case .subscription(let s) = i.store, s.entitles, isMine(i, s) { return nil }
        let providers = providers(i), ways = Set(providers.compactMap(SupportReading.Via.init(rawValue:)))
        guard !ways.isEmpty, ways.count == Set(providers).count else { return nil }
        return [.anisota, .grant, .invites].first(where: ways.contains)
    }

    // MARK: The sheet

    /// `day` prints a date as the reading says it (`YouSettings.longDay`).
    public static func resolve(_ i: SupportInputs, now: Date, day: (Date) -> String) -> SupportSheetContent {
        guard i.backendConfigured, i.signedIn else {
            return SupportSheetContent(state: .hidden, description: LimitsWords.pitch(i.reading?.limits))
        }
        var sheet = ownSubscription(i, day: day) ?? otherSupport(i) ?? offer(i, day: day)
        if !isSupporter(i) {
            let without = LimitsWords.without(i.reading, now: now, day: day)
            sheet.without = without.isEmpty ? nil : without
            // It says that support has ended, and what follows from when.
            if sheet.without != nil, let until = i.reading?.graceEnds, now < until, sheet.state == .offer || sheet.state == .loading,
               sheet.reading != SupportWords.refunded {
                sheet.reading = nil
            }
        }
        if !i.online, !sheet.actions.isEmpty || sheet.showsLinks {
            sheet.actionsDisabled = true
            sheet.restoreDisabled = true
            sheet.notes.append(SupportWords.offline)
        }
        return sheet
    }

    /// This Apple Account's subscription, while it runs or Apple still tries
    /// to take the payment.
    private static func ownSubscription(_ i: SupportInputs, day: (Date) -> String) -> SupportSheetContent? {
        guard case .subscription(let s) = i.store else { return nil }
        let retrying = s.renewal == .inBillingRetry, elsewhere = i.unclaimed || isLinkedElsewhere(i, s)
        // One refunded while Apple still retries reads as ended to its own
        // account; to another account it is still that one's subscription.
        guard s.entitles || (retrying && (elsewhere || s.revokedAt == nil)) else { return nil }
        let providers = providers(i)
        // Whose it is may not be known yet, so the thanks wait for `isSupporter`.
        var sheet = SupportSheetContent(state: .active, description: isSupporter(i) ? SupportWords.thanks : LimitsWords.pitch(i.reading?.limits),
                                        actions: [.manage])
        if i.unclaimed {
            sheet.state = .unclaimed
            sheet.reading = SupportWords.unclaimed
            sheet.actions = [.claim]
            sheet.restoring = i.activity == .restoring
            sheet.actionsDisabled = i.activity != .idle && i.activity != .pending
            return sheet
        }
        if elsewhere {
            sheet.state = .linkedElsewhere
            sheet.reading = SupportWords.linkedElsewhere
            return sheet
        }
        if retrying {
            sheet.state = .billingRetry
            sheet.reading = SupportWords.billingRetry
            // Support that counts another way is not what didn't renew.
            let another = providers.contains { $0 != "apple" }
            sheet.description = another ? SupportWords.thanks : isMine(i, s) ? SupportWords.didNotRenew : LimitsWords.pitch(i.reading?.limits)
        } else if s.renewal == .inGracePeriod {
            sheet.state = .grace
            sheet.reading = (s.gracePeriodEndsAt ?? s.expiresAt).map { SupportWords.grace(until: day($0)) } ?? SupportWords.billingRetry
        } else if let end = s.expiresAt {
            sheet.state = s.willAutoRenew ? .active : .ending
            sheet.reading = s.willAutoRenew ? SupportWords.renews(s.plan, on: day(end)) : SupportWords.ends(s.plan, on: day(end))
        }
        if providers.contains("stripe") { sheet.notes.append(SupportWords.alsoOnTheWeb) }
        return sheet
    }

    /// Support the backend counts that this device's App Store doesn't hold:
    /// read only, and never a second payment.
    private static func otherSupport(_ i: SupportInputs) -> SupportSheetContent? {
        let providers = providers(i)
        guard !providers.isEmpty else { return nil }
        var sheet = SupportSheetContent(state: .web, description: SupportWords.thanks, reading: SupportWords.onTheWeb)
        if providers.contains("apple") {
            sheet.state = .otherAppleAccount
            // Until this device's reading arrives, it may be this Apple
            // Account's own. So may one that has just ended here: the backend
            // hears of that later.
            var mayBeOwn = i.store == .unknown
            if case .subscription(let s) = i.store { mayBeOwn = !isLinkedElsewhere(i, s) }
            sheet.reading = mayBeOwn ? nil : SupportWords.otherAppleAccount
        } else if providers.contains("patreon"), !providers.contains("stripe") {
            sheet.state = .patreon
            sheet.reading = SupportWords.onPatreon
        } else if let via = withoutPaying(i) {
            sheet.description = SupportWords.thanks(via)
            sheet.reading = nil
        }
        return sheet
    }

    /// Not a supporter, as far as anyone has said: the plans, or why they
    /// can't be bought.
    private static func offer(_ i: SupportInputs, day: (Date) -> String) -> SupportSheetContent {
        var sheet = SupportSheetContent(state: .offer, description: LimitsWords.pitch(i.reading?.limits), reading: former(i, day: day))
        if i.activity == .pending {
            sheet.state = .pending
            sheet.reading = SupportWords.pending
            sheet.showsLinks = true
            return sheet
        }
        if !i.canMakePayments {
            sheet.state = .cannotPay
            sheet.reading = SupportWords.cannotPay
            return sheet
        }
        switch i.offers {
        case .unavailable:
            sheet.state = .unavailable
            sheet.reading = SupportWords.unavailable
            return sheet
        case .failed where i.online:
            sheet.state = .tokenFailed
            sheet.reading = SupportWords.tokenFailed
            return sheet
        case .failed, .loading:
            sheet.state = .loading
            sheet.actions = [.loadingPrices]
            sheet.actionsDisabled = true
        case .loaded(let offers):
            sheet.actions = offers.enumerated().map { .subscribe($0.element, primary: $0.offset == 0) }
        }
        sheet.notes = [SupportWords.renewalTerms]
        sheet.showsLinks = true
        if i.activity == .restoring {
            sheet.restoring = true
            sheet.restoreDisabled = true
            sheet.actionsDisabled = true
        }
        guard sheet.state == .offer else { return sheet }

        // The plans' own conditions: a token to buy with, and both readings
        // in, so someone who supports already never sees a plan to press.
        if case .purchasing(let plan) = i.activity {
            sheet.state = .purchasing
            sheet.busyPlan = plan
            sheet.restoreDisabled = true
            sheet.actionsDisabled = true
        } else if i.token == .failed || i.server == .failed {
            sheet.state = .tokenFailed
            sheet.reading = SupportWords.tokenFailed
            sheet.actionsDisabled = true
        } else if i.token == .unknown || i.server == .unknown || i.store == .unknown {
            sheet.actionsDisabled = true
        }
        return sheet
    }

    /// How this account's subscription here ended. Another account's says
    /// nothing about this one.
    private static func former(_ i: SupportInputs, day: (Date) -> String) -> String? {
        guard case .subscription(let s) = i.store, isMine(i, s) else { return nil }
        if s.refunded { return SupportWords.refunded }
        if s.revokedAt != nil || s.renewal == .revoked { return SupportWords.endedNoDate }
        return s.expiresAt.map { SupportWords.ended(on: day($0)) } ?? SupportWords.endedNoDate
    }
}
