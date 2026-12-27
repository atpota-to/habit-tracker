// The App Store's side of supporting the app (docs/ios/port/
// 24-supporters-storekit.md §7; 00 C-41, C-92, C-229). The app's one user of
// StoreKit: it tells `SupportModel` what is sold here and what this Apple
// Account holds, opens Apple's own sheets, and hands what was bought to the
// backend.
//
// StoreKit offers a transaction again until it is finished, so one is finished
// only once the backend has answered for it, whatever it answered.

import Foundation
import Observation
import StoreKit
import TrackerKit
import UIKit

@MainActor @Observable final class AppStoreSupport {
    /// Coming back to the app within this long of the last reading doesn't
    /// read again, as the account isn't (`TrackerStore.foregroundResync`).
    static let recent: Duration = .seconds(30)

    /// The App Store's id for the plans' group, once it has said what it sells.
    @ObservationIgnored private(set) var groupID: String?
    @ObservationIgnored private let model: SupportModel
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private var products: [SupportPlan: Product] = [:]
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []
    /// The question of what is sold, which others wait for rather than asking.
    @ObservationIgnored private var asking: Task<Void, Never>?
    /// The transactions being settled, by id: StoreKit may hand over the same
    /// one from its queue and as a purchase.
    @ObservationIgnored private var settling: [UInt64: Task<Void, Never>] = [:]
    /// The newest support StoreKit has handed over since the app opened.
    @ObservationIgnored private var bought: VerificationResult<Transaction>?
    @ObservationIgnored private var readAt: ContinuousClock.Instant?

    init(model: SupportModel, toasts: ToastCenter) {
        self.model = model
        self.toasts = toasts
    }

    isolated deinit { listeners.forEach { $0.cancel() } }

    // MARK: When it reads

    /// From the app's launch on: a purchase approved, renewed or refunded while
    /// the app was away is handed over as soon as something listens for it. A
    /// sample account never starts it, and nothing here then reaches the App
    /// Store, or puts up a sheet of Apple's.
    func start() {
        guard !isStarted else { return }
        model.offersChanged(.loading)
        listeners = [
            Task { [weak self] in
                for await result in Transaction.updates { await self?.handle(result, .queue) }
            },
            // It renewed, was turned off, ran out or was refunded.
            Task { [weak self] in
                // As it is handed over: asked now, the App Store can still say what it said before.
                for await status in Product.SubscriptionInfo.Status.updates { self?.changed(to: status) }
            },
            // Another country's App Store: other prices, or none.
            Task { [weak self] in
                for await _ in Storefront.updates { await self?.loadOffers(again: true) }
            },
        ]
        Task { await refresh() }
    }

    private var isStarted: Bool { !listeners.isEmpty }

    /// Reads everything again: at launch, for a new account, when the sheet
    /// opens, once the network is back.
    func refresh() async {
        guard isStarted else { return }
        readAt = .now
        model.canMakePaymentsChanged(AppStore.canMakePayments)
        await loadOffers()
        await readStatus()
        // What was bought with nobody signed in, or with the backend away.
        guard model.did != nil else { return }
        for await result in Transaction.unfinished { await handle(result, .queue) }
    }

    /// The app is in front again.
    func becameActive() async {
        if let readAt, .now - readAt < Self.recent { return }
        await refresh()
    }

    // MARK: What is sold

    /// - Parameter again: Even when the prices are known.
    func loadOffers(again: Bool = false) async {
        if again {
            asking?.cancel()
            asking = nil
        } else if case .loaded = model.offers {
            return
        }
        if asking == nil {
            // One that sells nothing here is asked again without a word, or the
            // row would come and go.
            if model.offers == .failed { model.offersChanged(.loading) }
            asking = Task { await askForOffers() }
        }
        await asking?.value
    }

    private func askForOffers() async {
        let found = try? await Product.products(for: SupportPlans.productIDs)
        guard !Task.isCancelled else { return }
        asking = nil
        guard let found else { return model.offersChanged(.failed) }
        products = [:]
        var offers: [SupportOffer] = []
        for id in SupportPlans.productIDs {
            guard let product = found.first(where: { $0.id == id }), let offer = StoreKitMapping.offer(product) else { continue }
            products[offer.plan] = product
            offers.append(offer)
            groupID = product.subscription?.subscriptionGroupID
        }
        model.offersChanged(offers.isEmpty ? .unavailable : .loaded(offers))
    }

    // MARK: What this Apple Account holds

    /// Reads this Apple Account's subscription. When the App Store can't say,
    /// what was known before stands.
    func readStatus() async {
        let statuses: [Product.SubscriptionInfo.Status]? = if let groupID { try? await Product.SubscriptionInfo.status(for: groupID) } else { nil }
        if let statuses, !statuses.isEmpty {
            let reading = StoreKitMapping.reading(statuses)
            if case .subscription(let listed) = reading, let justBought, listed.ended(before: justBought) {
                return model.storeChanged(.subscription(justBought))
            }
            return model.storeChanged(reading)
        }
        // Nobody has said what is sold (offline at launch), the status can't be
        // read, or there is none, which a read that failed can also say. What
        // this Apple Account is entitled to still finds a supporter.
        for await result in Transaction.currentEntitlements {
            guard case .verified(let held) = result, SupportPlans.plan(forProductID: held.productID) != nil,
                  let subscription = StoreKitMapping.subscription(result, await held.subscriptionStatus) else { continue }
            groupID = groupID ?? held.subscriptionGroupID
            return model.storeChanged(.subscription(subscription))
        }
        if let justBought { return model.storeChanged(.subscription(justBought)) }
        // No support to find. The plans wait for a reading, so a status that
        // can't be read counts as one once the App Store has said what it sells.
        let isAsked = switch model.offers {
        case .loaded, .unavailable: true
        case .loading, .failed: false
        }
        if statuses != nil || isAsked && model.store == .unknown { model.storeChanged(.none) }
    }

    /// Handed over and still running: the App Store's own lists have it a
    /// moment later, and until then may have only what ended before it.
    private var justBought: AppStoreSubscription? {
        guard let bought, bought.unsafePayloadValue.expirationDate ?? .distantPast > .now else { return nil }
        return StoreKitMapping.subscription(bought, nil)
    }

    private func changed(to status: Product.SubscriptionInfo.Status) {
        guard let subscription = StoreKitMapping.subscription(status.transaction, status) else { return }
        // It says nothing of the support held now.
        if case .subscription(let held) = model.store, subscription.ended(before: held) { return }
        model.storeChanged(.subscription(subscription))
    }

    // MARK: Buying

    /// Opens the App Store's sheet for a plan.
    /// - Parameter buy: SwiftUI's `purchase`, which knows the window it goes over.
    func purchase(_ plan: SupportPlan, buy: (Product, Set<Product.PurchaseOption>) async throws -> Product.PurchaseResult) async {
        guard model.activity == .idle, case .ready(let token) = model.token, let token = UUID(uuidString: token) else { return }
        guard let product = products[plan] else {
            toasts.push(SupportWords.planUnavailable, .error)
            return
        }
        let did = model.did
        model.activityChanged(.purchasing(plan))
        do {
            switch try await buy(product, [.appAccountToken(token)]) {
            case .success(let result):
                if model.did == did {
                    if case .verified = result {
                        toasts.push(SupportWords.thankYouToast, ttl: .milliseconds(6000))
                    } else {
                        toasts.push(SupportWords.unverified, .error)
                    }
                }
                // Before the plans could be pressed again.
                remember(result)
                await readStatus()
                activity(of: did, is: .idle)
                await handle(result, .purchase)
            // Ask to Buy: the queue hands it over once it is approved.
            case .pending: activity(of: did, is: .pending)
            case .userCancelled: activity(of: did, is: .idle)
            @unknown default: activity(of: did, is: .idle)
            }
        } catch {
            activity(of: did, is: .idle)
            if model.did == did, let words = StoreKitMapping.words(for: error) { toasts.push(words, .error) }
        }
    }

    /// Asks the App Store again for what this Apple Account has bought. The
    /// one way a subscription that is no account's becomes this one's.
    /// - Parameter sync: The App Store's own, which may ask for the password.
    func restore(sync: () async throws -> Void = { try await AppStore.sync() }) async {
        guard isStarted, model.activity == .idle || model.activity == .pending else { return }
        let did = model.did
        // Ask to Buy still waits for its answer, unless its support is found.
        let before = model.activity
        model.activityChanged(.restoring)
        do {
            try await sync()
            await loadOffers()
            await readStatus()
        } catch StoreKitError.userCancelled {
            return activity(of: did, is: before)
        } catch {
            activity(of: did, is: before)
            if model.did == did { toasts.push(SupportWords.restoreFailed, .error) }
            return
        }
        guard model.did == did else { return }
        let isFound = if case .subscription(let held) = model.store { held.entitles } else { false }
        model.activityChanged(isFound ? .idle : before)
        switch model.store {
        case .subscription(let held) where held.entitles || held.renewal == .inBillingRetry:
            guard held.environment != AppStore.Environment.xcode.rawValue else { return }
            let isAsked = model.unclaimed, outcome = await model.verify(held, claim: true)
            // Asked for by name: that it wasn't is said.
            if isAsked, outcome == .retryLater, model.did == did { toasts.push(SupportWords.restoreFailed, .error) }
        case .unknown: toasts.push(SupportWords.restoreFailed, .error)
        default: toasts.push(SupportWords.nothingToRestore)
        }
    }

    /// Opens the App Store's sheet of this Apple Account's subscriptions, and
    /// reads again once it is down.
    func manage() async {
        guard isStarted else { return }
        do {
            guard let scene = UIWindow.inFront?.windowScene else { throw StoreKitError.unknown }
            if let groupID {
                try await AppStore.showManageSubscriptions(in: scene, subscriptionGroupID: groupID)
            } else {
                try await AppStore.showManageSubscriptions(in: scene)
            }
        } catch {
            toasts.push(SupportWords.manageFailed, .error)
        }
        await refresh()
    }

    /// Apple's sheet may outlast the account it was opened for.
    private func activity(of did: String?, is activity: SupportActivity) {
        if model.did == did { model.activityChanged(activity) }
    }

    // MARK: What was bought

    private enum Source { case purchase, queue }

    private func handle(_ result: VerificationResult<Transaction>, _ source: Source) async {
        // One Apple didn't sign is never finished, so the App Store offers it again.
        guard case .verified(let transaction) = result else { return }
        // No longer sold, or not the app's.
        guard SupportPlans.plan(forProductID: transaction.productID) != nil else { return await transaction.finish() }
        remember(result)
        let work = settling[transaction.id] ?? Task { await settle(Purchased(result, transaction)) }
        settling[transaction.id] = work
        await work.value
        settling[transaction.id] = nil
        guard source == .queue, model.activity == .pending, case .subscription(let held) = model.store, held.entitles else { return }
        model.activityChanged(.idle)
        if model.isSupporter { toasts.push(SupportWords.approvedToast) }
    }

    private func remember(_ result: VerificationResult<Transaction>) {
        guard case .verified(let new) = result, SupportPlans.plan(forProductID: new.productID) != nil else { return }
        let held = bought?.unsafePayloadValue
        if new.revocationDate != nil || new.isUpgraded {
            if held?.id == new.id { bought = nil }
        } else if new.purchaseDate >= held?.purchaseDate ?? .distantPast {
            bought = result
        }
    }

    /// A transaction, as far as settling it goes.
    struct Purchased {
        /// nil for one a family member shares, whose own app hands it over.
        var subscription: AppStoreSubscription?
        var environment: AppStore.Environment
        var finish: () async -> Void
    }

    /// Hands it to the backend, and tells the App Store it is dealt with once
    /// the backend has answered for it.
    func settle(_ purchased: Purchased) async {
        await readStatus()
        // Xcode's own App Store, whose word no backend can check.
        guard purchased.environment != .xcode, let bought = purchased.subscription else { return await purchased.finish() }
        // What is held now says more, with its renewal, when it is of this
        // purchase or one since. Otherwise the transaction speaks for itself.
        let held = if case .subscription(let held) = model.store, held.covers(bought) { held } else { bought }
        if await model.verify(held) != .retryLater { await purchased.finish() }
    }
}

private extension AppStoreSupport.Purchased {
    init(_ result: VerificationResult<Transaction>, _ bought: Transaction) {
        self.init(subscription: StoreKitMapping.subscription(result, nil), environment: bought.environment, finish: bought.finish)
    }
}
