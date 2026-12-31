// Your support for the app, as one shared reading (docs/ios/port/
// 24-supporters-storekit.md §6.7; 13-screens-social-you.md §12.7; 00 C-89,
// C-93, C-229; `src/hooks/useSupportInfo.js`). You's head, the Support row
// and its sheet read `inputs`; the app's `AppStoreSupport` sets what StoreKit
// says and hands purchases to `verify`. Until StoreKit is attached `offers`
// stays `.unavailable`, so the row shows to existing supporters alone.
//
// The status, the token, `linkedElsewhere` and the activity belong to one
// account, and an answer to the account that asked: one that comes back after
// a change of account changes nothing here. What the App Store says belongs
// to the storefront and the Apple Account, and outlives the change.

import Foundation
import Observation

/// What became of a purchase handed to the backend, and so whether its
/// transaction is finished: every answer but `.retryLater` is final (C-92).
public enum SupportVerifyOutcome: Sendable, Hashable {
    case verified, otherAccount, unclaimed, rejected, retryLater
}

/// What the backend said of an account's support: a status read, or its answer
/// to a purchase, which says nothing of the free limits.
public enum SupportAnswer: Sendable, Equatable {
    case status(SupportInfo)
    case supporter(SupporterInfo?)
}

@MainActor @Observable public final class SupportModel {
    /// `RECENT_MS`: a read this soon after the last one isn't sent.
    public static let recentRead: Duration = .milliseconds(1500)
    /// The second read after the first: a purchase's record can lag a moment.
    public static let secondRead: Duration = .milliseconds(3000)
    /// `recheckSupportAfterCheckout`'s delays.
    public static let recheckDelays: [Duration] = [.milliseconds(3000), .milliseconds(8000), .milliseconds(15000)]

    /// The backend's status for the active account.
    public private(set) var server: SupportServerReading = .unknown
    /// Every way the active account's support is paid for; nil until the
    /// backend has said (docs/design/account-deletion.md §9.2).
    public private(set) var billing: [SupportBill]?
    public private(set) var store: AppStoreReading = .unknown
    public private(set) var offers: SupportOffersReading = .unavailable
    public private(set) var activity: SupportActivity = .idle
    /// The active account's app account token.
    public private(set) var token: SupportTokenReading = .unknown
    /// The backend said this Apple Account's subscription is another account's.
    public private(set) var linkedElsewhere = false
    /// The backend said this Apple Account's subscription is no account's.
    public private(set) var unclaimed = false
    /// The backend has said this session that it is the active account's.
    public private(set) var claimed = false
    public private(set) var canMakePayments = true
    /// Told of what the backend says of an account's support, and what the app
    /// allows without it (D-43).
    @ObservationIgnored public var didAnswer: ((_ did: String, _ answer: SupportAnswer) -> Void)?

    /// The session token an account's calls go out with; nil when it isn't
    /// signed in here.
    public typealias SessionToken = @Sendable (_ did: String) async -> String?

    @ObservationIgnored private let service: SupporterService
    @ObservationIgnored private let connectivity: any ConnectivityProvider
    @ObservationIgnored private let sessionToken: SessionToken
    @ObservationIgnored private let timers: any StoreTimers

    /// The active account; nil with nobody signed in.
    public private(set) var did: String?
    /// The status read under way: one at a time.
    @ObservationIgnored private var reading: Request?
    @ObservationIgnored private var lastRead: Duration?
    @ObservationIgnored private var again: StoreTimer?
    @ObservationIgnored private var rechecks: [StoreTimer] = []
    /// Every account's token this session, by DID. Never written to disk.
    @ObservationIgnored private var tokens: [String: String] = [:]
    /// The token requests under way, by DID.
    @ObservationIgnored private var asking: [String: Request] = [:]
    @ObservationIgnored private var lastRequest = 0
    /// What the backend has said this session of each subscription: the account
    /// it counts for, and those it doesn't. One without a token can't be told
    /// apart any other way after a switch.
    @ObservationIgnored private var holders: [Purchase: String] = [:]
    @ObservationIgnored private var refusals: [Purchase: Set<String>] = [:]
    /// Those that belong to no account, until a Restore claims them.
    @ObservationIgnored private var ownerless: Set<Purchase> = []

    /// A subscription as the backend answers for it. A new start after a lapse
    /// keeps the original transaction but carries the token of the account that
    /// bought it, so an answer about the one before says nothing of it.
    private struct Purchase: Hashable {
        let originalTransactionID: String
        let token: String?

        init(_ s: AppStoreSubscription) {
            originalTransactionID = s.originalTransactionID
            token = s.appAccountToken?.lowercased()
        }
    }

    /// A call under way, which others wait for rather than sending their own.
    /// Its answer counts only while it is still the one kept here.
    private struct Request {
        let id: Int
        let task: Task<Void, Never>
    }

    public convenience init(service: SupporterService, connectivity: any ConnectivityProvider,
                            sessionToken: @escaping SessionToken) {
        self.init(service: service, connectivity: connectivity, sessionToken: sessionToken, timers: SystemStoreTimers())
    }

    init(service: SupporterService, connectivity: any ConnectivityProvider, sessionToken: @escaping SessionToken,
         timers: any StoreTimers) {
        self.service = service
        self.connectivity = connectivity
        self.sessionToken = sessionToken
        self.timers = timers
    }

    // MARK: What the row and the sheet read

    #if DEBUG
    /// `-support-state`: what is read in place of everything here but the
    /// connection. Set before anything is drawn.
    @ObservationIgnored public var sample: SupportInputs?
    #endif

    /// - Parameter reading: `TrackerStore.support`, for the sheet.
    public func inputs(online: Bool, signedIn: Bool, backendConfigured: Bool, reading: SupportReading? = nil) -> SupportInputs {
        #if DEBUG
        if var sample {
            sample.online = online
            sample.reading = sample.reading ?? reading
            return sample
        }
        #endif
        return SupportInputs(
            backendConfigured: backendConfigured, signedIn: signedIn, online: online, canMakePayments: canMakePayments, server: server,
            store: store, offers: offers, activity: activity, token: token, linkedElsewhere: linkedElsewhere,
            unclaimed: unclaimed, claimed: claimed, reading: reading)
    }

    /// Whether the active account wears the badge.
    public var isSupporter: Bool {
        did != nil && SupportSheetModel.isSupporter(inputs(online: true, signedIn: true, backendConfigured: true))
    }

    // MARK: What the App Store says

    public func storeChanged(_ reading: AppStoreReading) {
        store = reading
        placeSubscription()
    }

    /// Whose the subscription is, as far as this session knows. One that
    /// carries a token needs the account's own to tell, so it is asked for
    /// here as well as by the sheet.
    private func placeSubscription() {
        guard let did, case .subscription(let s) = store else {
            (unclaimed, claimed) = (false, false)
            return
        }
        place(Purchase(s), for: did)
        if s.appAccountToken != nil { wantToken() }
    }

    private func place(_ purchase: Purchase, for did: String) {
        linkedElsewhere = isKnownElsewhere(purchase, from: did)
        unclaimed = ownerless.contains(purchase)
        claimed = holders[purchase] == did
    }

    /// The sheet opened. A subscription that carries another account's token
    /// is that account's, or nobody's since it deleted its data, which only
    /// the backend can say. Asked once a session.
    public func askWhose() async {
        guard let did, case .subscription(let s) = store, let theirs = s.appAccountToken, case .ready(let mine) = token,
              theirs.lowercased() != mine.lowercased(), s.entitles || s.renewal == .inBillingRetry else { return }
        let purchase = Purchase(s)
        guard holders[purchase] == nil, refusals[purchase] == nil, !ownerless.contains(purchase) else { return }
        _ = await answer(s, for: did, claim: false)
    }

    /// Whether the backend has said that a subscription isn't `did`'s.
    private func isKnownElsewhere(_ purchase: Purchase, from did: String) -> Bool {
        holders[purchase].map { $0 != did } ?? refusals[purchase, default: []].contains(did)
    }

    public func offersChanged(_ reading: SupportOffersReading) {
        offers = reading == .loaded([]) ? .unavailable : reading
    }

    public func activityChanged(_ activity: SupportActivity) {
        self.activity = activity
    }

    public func canMakePaymentsChanged(_ value: Bool) {
        canMakePayments = value
    }

    // MARK: The status

    /// Reads the status now, and again `secondRead` later: for a page that
    /// shows it (You, Settings, the sheet), as each does when it opens.
    public func readStatusTwice() {
        guard did != nil else { return }
        again?.cancel()
        again = timers.after(Self.secondRead) { [weak self] in
            self?.again = nil
            self?.beginRead(force: false)
        }
        beginRead(force: false)
    }

    /// `readStatus`: one read at a time, and none `recentRead` after the last
    /// unless forced. Returns once the read under way, if any, has answered.
    public func readStatus(force: Bool = false) async {
        beginRead(force: force)
        await reading?.task.value
    }

    /// The app came back: the status again, once the last read is that old.
    func readStatus(ifOlderThan age: Duration) {
        if let lastRead, timers.now - lastRead <= age { return }
        beginRead(force: false)
    }

    private func beginRead(force: Bool) {
        guard let did, reading == nil else { return }
        if !force, let lastRead, timers.now - lastRead < Self.recentRead { return }
        let id = nextRequest()
        reading = Request(id: id, task: Task { await self.read(as: did, id: id) })
    }

    private func read(as did: String, id: Int) async {
        let info = await service.fetchSupportInfo(token: await sessionToken(did))
        guard reading?.id == id else { return }
        endRead()
        if info.ok {
            answered(info.supporter)
            billing = info.billing
            didAnswer?(did, .status(info))
        } else if case .answered = server {
            // A failed read changes nothing this account already knew: a
            // supporter is never offered a plan again on a flaky connection.
        } else {
            server = connectivity.isOnline ? .failed : .unknown
        }
    }

    private func answered(_ supporter: SupporterInfo?) {
        server = .answered(supporter)
        if supporter?.active == true { stopRechecks() }
    }

    private func endRead() {
        reading = nil
        lastRead = timers.now
    }

    /// `recheckSupportAfterCheckout`: reads again at 3, 8 and 15 s, until the
    /// backend counts the support. Asked for again, it starts over.
    func recheckAfterPurchase() {
        stopRechecks()
        rechecks = Self.recheckDelays.map { delay in
            timers.after(delay) { [weak self] in
                if self?.server.supporter?.active != true { self?.beginRead(force: true) }
            }
        }
    }

    private func stopRechecks() {
        rechecks.forEach { $0.cancel() }
        rechecks = []
    }

    // MARK: The token

    /// The active account's token: asked for once, kept for the session. The
    /// sheet asks as it opens, and a purchase before it starts; after a
    /// failure, asking again tries again.
    public func loadToken() async {
        wantToken()
        guard let did else { return }
        await asking[did]?.task.value
    }

    private func wantToken() {
        guard let did else { return }
        if let kept = tokens[did] {
            token = .ready(kept)
            return
        }
        if token != .unknown { token = .unknown }
        guard asking[did] == nil else { return }
        let id = nextRequest()
        asking[did] = Request(id: id, task: Task { await self.askToken(for: did, id: id) })
    }

    private func askToken(for did: String, id: Int) async {
        let answer = try? await service.appAccountToken(token: await sessionToken(did))
        // Signed out, or forgotten, while it was asked.
        guard asking[did]?.id == id else { return }
        asking[did] = nil
        // What isn't a UUID can't go with a purchase.
        let issued = answer.flatMap { UUID(uuidString: $0) }?.uuidString.lowercased()
        tokens[did] = issued
        // Offline it isn't known, as the status isn't: the sheet says so itself.
        if did == self.did { token = issued.map(SupportTokenReading.ready) ?? (connectivity.isOnline ? .failed : .unknown) }
    }

    // MARK: A purchase

    /// Hands a subscription to the backend, which decides whose it is. The
    /// outcome says whether its transaction is finished, whichever account is
    /// active by then. With nobody signed in it waits.
    ///
    /// - Parameter claim: Restore was pressed: one that is no account's
    ///   becomes this one's. Nothing else claims one.
    public func verify(_ s: AppStoreSubscription, claim: Bool = false) async -> SupportVerifyOutcome {
        guard let did else { return .retryLater }
        return await answer(s, for: did, claim: claim)
    }

    private func answer(_ s: AppStoreSubscription, for did: String, claim: Bool) async -> SupportVerifyOutcome {
        let answer = await service.verifyAppStore(token: await sessionToken(did), signedTransaction: s.signedTransaction,
                                                  signedRenewalInfo: s.signedRenewalInfo, claim: claim)
        let active = did == self.did
        let purchase = Purchase(s)
        // The App Store may hold another subscription by now, which this
        // answer says nothing about.
        let held = if case .subscription(let now) = store { Purchase(now) } else { purchase }
        switch answer {
        case .supporter(let info):
            holders[purchase] = did
            ownerless.remove(purchase)
            didAnswer?(did, .supporter(info))
            if active {
                answered(info)
                place(held, for: did)
                // A status read sent before this answer may not count the purchase.
                if reading != nil { endRead() }
            }
            return .verified
        case .otherAccount:
            refusals[purchase, default: []].insert(did)
            ownerless.remove(purchase)
            if holders[purchase] == did { holders[purchase] = nil }
            if active { place(held, for: did) }
            return .otherAccount
        case .unclaimed(let info):
            ownerless.insert(purchase)
            holders[purchase] = nil
            if active {
                answered(info)
                place(held, for: did)
            }
            return .unclaimed
        case .rejected:
            return .rejected
        case .unavailable:
            if active { recheckAfterPurchase() }
            return .retryLater
        }
    }

    // MARK: Accounts

    /// The active account is now `did`: at launch, at a sign-in, and when the
    /// app moves to another account (C-229). Its status is read as at a
    /// sign-in; the App Store's part is kept, for `AppStoreSupport.refresh()`
    /// to read again, and placed as this account's or another's meanwhile.
    /// Nothing for the account already active.
    public func accountChanged(to did: String) {
        guard !did.isEmpty, did != self.did else { return }
        leaveAccount()
        self.did = did
        placeSubscription()
        readStatusTwice()
    }

    /// `did` was signed out of, or forgotten, here: its token goes.
    public func forgetToken(of did: String) {
        tokens[did] = nil
        asking[did] = nil
    }

    /// Nobody is signed in: nothing of any account is kept. What the App Store
    /// sells stays, as the web keeps whether Stripe is set up: `AppStoreSupport`
    /// goes on reading it, and the next account needn't wait for it.
    public func signedOut() {
        leaveAccount()
        did = nil
        store = .unknown
        tokens = [:]
        asking = [:]
        holders = [:]
        refusals = [:]
        ownerless = []
    }

    private func leaveAccount() {
        again?.cancel()
        again = nil
        stopRechecks()
        reading = nil
        lastRead = nil
        server = .unknown
        billing = nil
        token = .unknown
        linkedElsewhere = false
        (unclaimed, claimed) = (false, false)
        activity = .idle
    }

    private func nextRequest() -> Int {
        lastRequest += 1
        return lastRequest
    }
}
