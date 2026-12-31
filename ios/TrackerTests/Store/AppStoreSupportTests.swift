// The App Store's side of support (docs/ios/port/24-supporters-storekit.md
// §7, §10.3), against an App Store of the test's own: Xcode's, over
// `Config/Tracker.storekit`.
//
// Nothing here may call `Product.purchase`: in an app xcodebuild started it
// passes the test's App Store by, reaches Apple's sandbox and asks for an Apple
// Account (seen on iOS 27.2). `SKTestSession.buyProduct` stays on this Mac, so it
// does the buying. `AppStore.sync` and `AppStore.showManageSubscriptions` may ask
// for one too, and aren't called either.

import Foundation
import StoreKit
import StoreKitTest
import Synchronization
import Testing
import TrackerKit
@testable import Tracker

/// One App Store at a time, so one test at a time.
@MainActor @Suite(.serialized) struct AppStoreSupportTests {
    /// The app's backend: what it answers, and what it was asked.
    private final class Backend: HTTPTransport {
        struct State {
            var verify = (status: 200, body: #"{"success":true,"supporter":{"active":true,"tier":"monthly","source":"apple","sources":["apple"]}}"#)
            var token = AppStoreSupportTests.token
            var asked: [String] = []
            /// The transactions it was handed, as Apple signed them.
            var handed: [String] = []
        }

        let state = Mutex(State())

        var verifies: Int { state.withLock { $0.asked.count { $0 == "/api/appstore/verify" } } }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let path = request.url.path()
            let handed = request.body.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }?["signedTransaction"]
            let (status, body) = state.withLock { state in
                state.asked.append(path)
                if let handed { state.handed.append(handed) }
                return switch path {
                case "/api/appstore/verify": state.verify
                case "/api/appstore/account-token": (200, #"{"success":true,"appAccountToken":"\#(state.token)"}"#)
                default: (200, #"{"success":true,"supporter":null,"stripeConfigured":true}"#)
                }
            }
            return HTTPResponse(status: status, headers: ["content-type": "application/json"], body: Data(body.utf8))
        }
    }

    private final class Online: ConnectivityProvider {
        let isOnline = true
    }

    nonisolated static let token = "8f6c2a4e-6b1d-4c7e-9a43-2f0d3b1e5c77"
    private static let another = "00000000-0000-4000-8000-00000000000b"
    /// Tenths of a second the App Store's test server is given to say what
    /// changed: a minute, on a machine that others are building on.
    private static let patience = 600

    private let session: SKTestSession
    private let backend = Backend()
    private let toasts = ToastCenter()
    private let model: SupportModel
    private let support: AppStoreSupport

    init() async throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Config/Tracker.storekit").standardized
        session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        // In its own time: until then the last test's purchase is this one's.
        // Asked again every five seconds: on a busy machine it can lose the first.
        for tenth in 1 ... Self.patience where await !Self.isCleared() {
            if tenth.isMultiple(of: 50) { session.clearTransactions() }
            try await Task.sleep(for: .milliseconds(100))
        }
        try #require(await Self.isCleared())
        let config = AppConfig(backendURL: URL(string: "https://backend.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                               oauthCallbackURL: AppConfig.defaultOAuthCallback)
        model = SupportModel(service: SupporterService(config: config, transport: backend, db: nil), connectivity: Online(),
                             sessionToken: { _ in "session" })
        support = AppStoreSupport(model: model, toasts: toasts)
        model.accountChanged(to: "did:plc:me")
        await model.readStatus()
        await model.loadToken()
        try #require(model.token == .ready(Self.token) && model.server == .answered(nil))
    }

    private static func isCleared() async -> Bool {
        for await _ in Transaction.all { return false }
        for await _ in Transaction.unfinished { return false }
        let statuses = try? await Product.SubscriptionInfo.status(for: "21800001")
        return statuses?.isEmpty ?? true
    }

    // MARK: What stands

    private var held: AppStoreSubscription? {
        if case .subscription(let held) = model.store { held } else { nil }
    }

    private var sheet: SupportSheetContent {
        SupportSheetModel.resolve(model.inputs(online: true, signedIn: true, backendConfigured: true), now: Date()) { _ in "that day" }
    }

    private var words: [String] { toasts.toasts.map(\.message) }

    /// The App Store's test server says what changed a moment later.
    private func until(_ isDone: () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0 ..< Self.patience {
            await support.readStatus()
            if isDone() { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        Issue.record("still \(model.store)", sourceLocation: sourceLocation)
    }

    /// Bought in the App Store's own way, for whoever's `token` it is.
    @discardableResult private func buy(_ plan: SupportPlan = .monthly, for token: String? = token) async throws -> Transaction {
        let options: Set<Product.PurchaseOption> = token.flatMap(UUID.init).map { [.appAccountToken($0)] } ?? []
        return try await session.buyProduct(identifier: SupportPlans.productID(for: plan), options: options)
    }

    /// The sheet's button, with the test's App Store in place of Apple's sheet.
    private func press(_ plan: SupportPlan = .monthly, failing error: (any Error)? = nil) async {
        await support.purchase(plan) { product, options in
            if let error { throw error }
            return .success(.verified(try await session.buyProduct(identifier: product.id, options: options)))
        }
    }

    // MARK: What is sold

    @Test func prices() async {
        await support.loadOffers()
        #expect(model.offers == .loaded([SupportOffer(plan: .monthly, displayPrice: "£2.99"), SupportOffer(plan: .yearly, displayPrice: "£24.99")]))
        #expect(support.groupID == "21800001")
        #expect(sheet.actionsDisabled, "whether you support already isn't known")
        await support.readStatus()
        #expect(model.store == .none)
        #expect(sheet.state == .offer && !sheet.actionsDisabled)
    }

    @Test func pricesThatDontCome() async throws {
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        await support.loadOffers()
        #expect(model.offers == .failed && support.groupID == nil)
        #expect(sheet.state == .tokenFailed)
        // Not a word about what this Apple Account holds, since the App Store couldn't be asked.
        await support.readStatus()
        #expect(model.store == .unknown)
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await support.loadOffers()
        await support.readStatus()
        #expect(sheet.state == .offer && !sheet.actionsDisabled)
    }

    // MARK: What this Apple Account holds

    @Test func bought() async throws {
        await support.loadOffers()
        let transaction = try await buy()
        try await until { held?.renewal == .subscribed }
        #expect(held?.plan == .monthly && held?.appAccountToken == Self.token && held?.environment == "Xcode")
        #expect(held?.originalTransactionID == String(transaction.originalID))
        #expect(sheet.state == .active && sheet.reading == "Monthly through the App Store. It renews on that day." && model.isSupporter)
        #expect(backend.verifies == 0)
    }

    /// The plans never came, so nor did their group.
    @Test func foundWithNoPrices() async throws {
        try await buy(.yearly)
        try await until { held != nil }
        #expect(held?.plan == .yearly && model.isSupporter && support.groupID == "21800001")
    }

    /// A status that can't be read leaves the plans neither shut for good nor
    /// offered to who just bought one.
    @Test func aStatusThatFails() async throws {
        await support.loadOffers()
        try await session.setSimulatedError(.generic(.networkError(URLError(.timedOut))), forAPI: .subscriptionStatus)
        await support.readStatus()
        #expect(model.store == .none && sheet.state == .offer && !sheet.actionsDisabled)
        await press()
        #expect(model.isSupporter && sheet.actions == [.manage])
        // Asked again, it still counts, whatever more is known of it by now.
        await support.readStatus()
        #expect(model.isSupporter && held?.appAccountToken == Self.token)
        try await session.setSimulatedError(nil, forAPI: .subscriptionStatus)
        try await until { held?.expiresAt != nil }
        #expect(sheet.state == .active)
    }

    @Test func gracePeriod() async throws {
        await support.loadOffers()
        try await buy()
        session.billingGracePeriodIsEnabled = true
        session.shouldEnterBillingRetryOnRenewal = true
        try session.forceRenewalOfSubscription(productIdentifier: SupportPlans.monthlyID)
        try await until { held?.renewal == .inGracePeriod }
        #expect(held?.gracePeriodEndsAt != nil)
        #expect(sheet.state == .grace && model.isSupporter)
    }

    @Test func billingRetry() async throws {
        await support.loadOffers()
        try await buy()
        session.billingGracePeriodIsEnabled = false
        session.shouldEnterBillingRetryOnRenewal = true
        try session.forceRenewalOfSubscription(productIdentifier: SupportPlans.monthlyID)
        try await until { held?.renewal == .inBillingRetry }
        #expect(sheet.state == .billingRetry && !model.isSupporter)
    }

    @Test func turnedOff() async throws {
        await support.loadOffers()
        let transaction = try await buy()
        try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
        try await until { held?.willAutoRenew == false }
        #expect(sheet.state == .ending && sheet.reading == "Monthly through the App Store. It ends on that day.")
    }

    @Test func expired() async throws {
        await support.loadOffers()
        try await buy()
        try session.expireSubscription(productIdentifier: SupportPlans.monthlyID)
        try await until { held?.renewal == .expired }
        #expect(sheet.state == .offer && sheet.reading == "Your support ended on that day." && !model.isSupporter)
    }

    @Test func refunded() async throws {
        await support.loadOffers()
        let transaction = try await buy()
        try session.refundTransaction(identifier: UInt(transaction.id))
        try await until { held?.revokedAt != nil }
        #expect(held?.refunded == true)
        #expect(sheet.state == .offer && sheet.reading == SupportWords.refunded && !model.isSupporter)
    }

    @Test func anothersSubscription() async throws {
        await support.loadOffers()
        try await buy(for: Self.another)
        try await until { held != nil }
        #expect(sheet.state == .linkedElsewhere && sheet.actions == [.manage] && !model.isSupporter)
    }

    /// Both plans are one level of one group, so nobody can hold both.
    @Test func fromMonthlyToYearly() async throws {
        await support.loadOffers()
        try await buy(.monthly)
        try await buy(.yearly)
        try await until { held != nil }
        let group = try #require(support.groupID)
        #expect(try await Product.SubscriptionInfo.status(for: group).count == 1)
        #expect(sheet.state == .active)
    }

    // MARK: Buying

    @Test func aPurchase() async throws {
        await support.loadOffers()
        await support.readStatus()
        await press()
        // At once, whether or not the App Store's lists have it yet.
        #expect(model.isSupporter && sheet.actions == [.manage] && model.activity == .idle)
        #expect(held?.appAccountToken == Self.token)
        #expect(words == [SupportWords.thankYouToast])
        #expect(backend.verifies == 0, "no backend can check Xcode's own App Store")
        try await until { sheet.state == .active }
        // Finished in the App Store's own time.
        func left() async -> [UInt64] {
            var ids: [UInt64] = []
            for await result in Transaction.unfinished { ids.append(result.unsafePayloadValue.id) }
            return ids
        }
        for _ in 0 ..< Self.patience where await !left().isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        #expect(await left().isEmpty)
    }

    /// Bought again after it ran out: for a moment the App Store's own lists
    /// still have only the one that ended.
    @Test func boughtAgain() async throws {
        await support.loadOffers()
        try await buy()
        try session.expireSubscription(productIdentifier: SupportPlans.monthlyID)
        try await until { held?.renewal == .expired }
        await press()
        #expect(model.isSupporter && sheet.actions == [.manage])
        try await until { held?.expiresAt != nil && held?.entitles == true }
        #expect(sheet.state == .active)
    }

    /// Turned off in Apple's sheet, then refunded, while the app is open.
    @Test func whatChangesMeanwhile() async throws {
        support.start()
        await support.refresh()
        let transaction = try await buy()
        func wait(for state: SupportSheetState) async throws {
            for _ in 0 ..< Self.patience where sheet.state != state { try await Task.sleep(for: .milliseconds(100)) }
            #expect(sheet.state == state)
        }
        try await wait(for: .active)
        try session.disableAutoRenewForTransaction(identifier: UInt(transaction.id))
        try await wait(for: .ending)
        try session.refundTransaction(identifier: UInt(transaction.id))
        try await wait(for: .offer)
        #expect(sheet.reading == SupportWords.refunded)
    }

    @Test func purchasesThatFail() async throws {
        await support.loadOffers()
        let errors: [(any Error, String)] = [
            (StoreKitError.networkError(URLError(.notConnectedToInternet)), "Couldn’t reach the App Store. Try again."),
            (StoreKitError.notAvailableInStorefront, "Supporting isn’t available in your country or region."),
            (Product.PurchaseError.productUnavailable, "That plan isn’t available right now."),
            (Product.PurchaseError.purchaseNotAllowed, "Purchases are turned off on this device."),
            (StoreKitError.unknown, "Couldn’t start the purchase. Try again."),
        ]
        for (error, said) in errors {
            await press(failing: error)
            #expect(words.last == said && toasts.toasts.last?.kind == .error)
            #expect(model.activity == .idle)
        }
        await press(failing: StoreKitError.userCancelled)
        #expect(words.count == errors.count && model.activity == .idle)
    }

    /// A purchase Apple's signature doesn't vouch for: said to who bought it,
    /// and to nobody else.
    @Test func unconfirmed() async throws {
        await support.loadOffers()
        let transaction = try await buy()
        func press(_ meanwhile: () -> Void = {}) async {
            await support.purchase(.monthly) { _, _ in
                meanwhile()
                return .success(.unverified(transaction, .invalidSignature))
            }
        }
        await press { model.accountChanged(to: "did:plc:other") }
        #expect(toasts.toasts.isEmpty && model.activity == .idle)
        model.accountChanged(to: "did:plc:me")
        await model.loadToken()
        await press()
        #expect(words == [SupportWords.unverified] && toasts.toasts.last?.kind == .error && model.activity == .idle)
    }

    /// Nothing bought, nothing said: closing Apple's sheet, and a press while
    /// it is up.
    @Test func aPurchaseCancelled() async throws {
        await support.loadOffers()
        await support.purchase(.yearly) { _, options in
            #expect(options == [.appAccountToken(UUID(uuidString: Self.token)!)])
            #expect(model.activity == .purchasing(.yearly) && sheet.busyPlan == .yearly)
            await support.purchase(.monthly) { _, _ in
                Issue.record("two of Apple's sheets")
                return .userCancelled
            }
            return .userCancelled
        }
        #expect(model.activity == .idle && toasts.toasts.isEmpty)
    }

    /// A parent's yes comes through the queue, long after the sheet has gone.
    @Test func askToBuy() async throws {
        support.start()
        await support.refresh()
        await support.purchase(.monthly) { _, _ in .pending }
        #expect(model.activity == .pending && sheet.state == .pending && toasts.toasts.isEmpty)
        try await buy()
        for _ in 0 ..< Self.patience where model.activity == .pending { try await Task.sleep(for: .milliseconds(100)) }
        #expect(sheet.state == .active && model.isSupporter && model.activity == .idle)
        #expect(words == [SupportWords.approvedToast])
    }

    /// Restoring finds nothing of what a parent hasn't said yes to yet, and
    /// the plans stay away meanwhile.
    @Test func restoringWhileItWaits() async throws {
        support.start()
        await support.refresh()
        await support.purchase(.monthly) { _, _ in .pending }
        await support.restore { throw StoreKitError.userCancelled }
        #expect(sheet.state == .pending)
        await support.restore { throw StoreKitError.networkError(URLError(.notConnectedToInternet)) }
        #expect(sheet.state == .pending && words == [SupportWords.restoreFailed])
        await support.restore { #expect(model.activity == .restoring) }
        #expect(sheet.state == .pending && words.last == SupportWords.nothingToRestore)
        try await buy()
        for _ in 0 ..< Self.patience where model.activity == .pending { try await Task.sleep(for: .milliseconds(100)) }
        #expect(model.isSupporter && words.last == SupportWords.approvedToast)
    }

    /// Apple's sheet outlasts the account it was opened for: nothing of it is
    /// said or shown to the next one.
    @Test func boughtAsTheAccountChanged() async throws {
        support.start()
        await support.refresh()
        func changes() { model.accountChanged(to: "did:plc:other") }
        func back() async throws {
            #expect(model.activity == .idle && sheet.state != .pending && toasts.toasts.isEmpty)
            model.accountChanged(to: "did:plc:me")
            await model.loadToken()
            #expect(model.token == .ready(Self.token) && model.activity == .idle)
        }
        await support.purchase(.monthly) { _, _ in
            changes()
            return .pending
        }
        try await back()
        await support.purchase(.monthly) { _, _ in
            changes()
            throw StoreKitError.unknown
        }
        try await back()
        await support.restore { changes() }
        try await back()
        await support.purchase(.monthly) { product, options in
            changes()
            return .success(.verified(try await session.buyProduct(identifier: product.id, options: options)))
        }
        // The backend gives this stand-in the same token for anyone, so whose it
        // is isn't asked here: AccountSwitchTests does.
        #expect(toasts.toasts.isEmpty && model.activity == .idle)
    }

    // MARK: Restoring

    @Test func restoring() async throws {
        support.start()
        await support.refresh()
        await support.restore { #expect(sheet.restoring && sheet.actionsDisabled) }
        #expect(words == [SupportWords.nothingToRestore] && model.activity == .idle)
        let group = try #require(support.groupID)
        try await buy()
        await support.restore {
            while try await Product.SubscriptionInfo.status(for: group).isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        }
        #expect(model.isSupporter && words.count == 1 && backend.verifies == 0)
        await support.restore { throw StoreKitError.networkError(URLError(.notConnectedToInternet)) }
        #expect(words.last == SupportWords.restoreFailed && model.activity == .idle)
        await support.restore { throw StoreKitError.userCancelled }
        #expect(words.count == 2, "closing the password's sheet is no failure")
    }

    // MARK: Finishing

    /// A transaction no backend answered for stays with the App Store, which
    /// hands it over again. Xcode's own are always finished, so the rest is
    /// asked of one that says it comes from the sandbox.
    @Test(arguments: [
        (200, #"{"success":true,"supporter":null}"#, true), (409, #"{"success":false,"code":"other_account"}"#, true),
        (400, #"{"success":false,"code":"invalid"}"#, true), (422, #"{"success":false,"code":"not_ours"}"#, true),
        (503, #"{"success":false,"code":"retry"}"#, false), (500, #"{"success":false}"#, false),
    ])
    func finishing(_ status: Int, _ body: String, _ isFinished: Bool) async throws {
        await support.loadOffers()
        try await buy()
        try await until { held?.signedRenewalInfo != nil }
        let now = try #require(held)
        backend.state.withLock { $0.verify = (status, body) }
        /// Whether it was finished, and what the backend was handed for it:
        /// "held" for the one held by then, which Xcode may have signed again.
        func settle(_ change: (inout AppStoreSubscription) -> Void = { _ in }) async -> (Bool, [String]) {
            var bought = now, isDone = false
            (bought.signedTransaction, bought.signedRenewalInfo) = ("its.own.words", nil)
            change(&bought)
            backend.state.withLock { $0.handed = [] }
            await support.settle(.init(subscription: bought, environment: .sandbox) { isDone = true })
            return (isDone, backend.state.withLock { $0.handed }.map { $0 == held?.signedTransaction ? "held" : $0 })
        }
        // Of the purchase held now, or one before it: that says more.
        #expect(await settle() == (isFinished, ["held"]))
        #expect(await settle { $0.purchasedAt = .distantPast } == (isFinished, ["held"]))
        // One the App Store's lists haven't got to yet, or another
        // subscription, goes in its own words: it is never let go unheard.
        #expect(await settle { $0.purchasedAt = .distantFuture } == (isFinished, ["its.own.words"]))
        #expect(await settle { $0.originalTransactionID = "1" } == (isFinished, ["its.own.words"]))
        #expect(await settle { $0.revokedAt = .now } == (isFinished, ["its.own.words"]))
        // Nobody to count it for.
        model.signedOut()
        #expect(await settle() == (false, []))
        // A family member's is theirs to hand over.
        var isDone = false
        await support.settle(.init(subscription: nil, environment: .sandbox) { isDone = true })
        #expect(isDone && backend.state.withLock { $0.handed }.isEmpty)
    }

    /// Nothing is asked of the App Store before the app starts it, as a sample
    /// account never does.
    @Test func notStarted() async {
        await support.refresh()
        await support.becameActive()
        await support.restore { Issue.record("asked the App Store") }
        await support.manage()
        #expect(model.offers == .unavailable && model.store == .unknown && toasts.toasts.isEmpty)
    }
}
