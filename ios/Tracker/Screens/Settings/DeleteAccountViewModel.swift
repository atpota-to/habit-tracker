// What the Delete account page says, and what its confirmation begins
// (docs/design/account-deletion.md §13.1, §13.2). Everything said of the
// account is read as the page opens; nothing goes before "Delete it all", and
// then only once the backend has said again that it can.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class DeleteAccountViewModel {
    /// What the app gives the page, from its environment.
    struct Parts {
        let store: TrackerStore
        let spaces: SpaceStore
        let groups: AtGroupStore
        let support: SupportModel
        let auth: AuthSession
        let sync: SyncStatus
        let deletion: AccountDeletionModel
        /// nil in a sample account, which saves nothing to Apple Health.
        let health: HealthSync?
        let clock: any StoreClock
    }

    /// The page the account itself is deleted on.
    enum HostPage: Equatable {
        case asking
        /// Neither the backend nor the network named the account's server.
        case unknown
        case found(AccountDeletionModel.HostPage)

        var name: String? { if case .found(let page) = self { page.name } else { nil } }
    }

    /// The confirmation is up.
    private(set) var isAsking = false
    /// Why "Delete it all" began nothing.
    private(set) var problem: String?
    /// Counts the times one was said, so the same words are said again.
    private(set) var problemTurn = 0
    private(set) var hostPage = HostPage.asking
    /// The backend has answered about their support, or couldn't be asked.
    private(set) var isSupportRead = false
    private var savedToHealth = false
    /// When the confirmation came up, and the account it asks about: a press
    /// answers for that one alone.
    @ObservationIgnored private var cameUp: ContinuousClock.Instant?
    @ObservationIgnored private var askedOf: String?
    @ObservationIgnored private let parts: Parts
    @ObservationIgnored private let instant: () -> ContinuousClock.Instant

    init(_ parts: Parts, instant: @escaping () -> ContinuousClock.Instant = { .now }) {
        self.parts = parts
        self.instant = instant
    }

    // MARK: What it is drawn from

    /// Reads what the page names and nothing here has read yet.
    func start() async {
        guard let did = parts.auth.session?.did else { return }
        for group in parts.spaces.groups where group.mine {
            Task { await parts.spaces.loadLabel(group.uri) }
            Task { await parts.spaces.loadMembers(group.uri) }
        }
        async let host: Void = findHost()
        async let saved = parts.health?.hasSaved(ofAccount: did)
        await parts.support.readStatus(force: true)
        isSupportRead = true
        savedToHealth = await (try? saved) ?? false
        await host
    }

    func findHost() async {
        if hostPage.name == nil { hostPage = .asking }
        hostPage = await parts.deletion.hostPage().map(HostPage.found) ?? .unknown
    }

    /// - Parameter asked: leaves out a group whose members are still being
    ///   read, on the page, where it comes in a moment. The confirmation names
    ///   every one.
    private func facts(asked: Bool) -> DeletionPageFacts {
        let store = parts.store, spaces = parts.spaces, groups = parts.groups, support = parts.support
        // One the spaces' own list lost counts too, when a record names it.
        let hasSpaces = !spaces.allSpaceUris.isEmpty || store.did.map { !store.spacesKnown(of: $0, spaces).isEmpty } ?? false
        return DeletionPageFacts(
            counts: counts, ownGroups: spaces.ownGroups(asked: asked), hasSpaces: hasSpaces,
            isInOthersGroup: spaces.groups.contains { !$0.mine && groups.group(ofSpace: $0.uri) == nil },
            // A list that couldn't be read may have one in it.
            isInAtGroup: !groups.mine.isEmpty || groups.status == .error, hasChallenges: !store.challenges.isEmpty,
            hasLibraryTracker: store.trackers.contains { Library.libraryOf($0) != nil }, savedToHealth: savedToHealth,
            billing: support.billing, isBillingUnread: isBillingUnread, everSupported: support.server.supporter != nil)
    }

    /// Nothing is counted before a whole load has come back.
    private var counts: DeletionCounts? { parts.store.loadedAt == nil ? nil : parts.store.deletionCounts }

    /// What goes on being billed whichever way they choose. Nothing is said of
    /// it until it was asked.
    var billing: [DeletionBillingLine] {
        guard isSupportRead || parts.support.billing != nil else { return [] }
        return AccountDeletionWords.billing(parts.support.billing, store: parts.support.store, now: parts.clock.now(),
                                            locale: parts.clock.locale, cal: parts.clock.cal)
    }

    var goes: [String] { AccountDeletionWords.goes(facts(asked: true), locale: parts.clock.locale) }
    var stays: [String] { AccountDeletionWords.stays(facts(asked: true)) }
    var howLong: String? { AccountDeletionWords.howLong(counts?.total, host: hostPage.name) }
    var confirmLines: [String] { AccountDeletionWords.confirmLines(facts(asked: false), locale: parts.clock.locale) }
    var accountLede: String { AccountDeletionWords.accountLede(host: hostPage.name, handle: parts.auth.session?.handle) }
    /// What Stripe goes on doing when the account itself is deleted.
    var accountStripe: String? {
        if AccountDeletionWords.hasStripe(parts.support.billing) { return AccountDeletionWords.accountStripe }
        return isBillingUnread ? AccountDeletionWords.accountStripePerhaps : nil
    }
    private var isBillingUnread: Bool { isSupportRead && parts.support.billing == nil }
    /// The button that begins it: another try once our server didn't answer.
    var confirmLabel: String {
        problem == AccountDeletionWords.notYet ? AccountDeletionWords.button(.tryAgain, host: nil) : AccountDeletionWords.confirm
    }
    var isOnline: Bool { parts.sync.online }
    var isChecking: Bool { parts.deletion.isChecking }

    // MARK: The confirmation

    func ask() {
        problem = nil
        cameUp = instant()
        askedOf = parts.auth.session?.did
        isAsking = true
    }

    /// Keep it, or the sheet put away: nothing begins.
    func keep() {
        parts.deletion.keep()
        isAsking = false
    }

    /// "Delete it all". Once it has begun the app draws its own screen for it.
    /// A press in the sheet's first moment is the end of a double press on
    /// "Delete my data": it answers a question nobody has read.
    func confirm() async {
        guard let cameUp, let askedOf, AskedAgain.wasRead(since: cameUp, at: instant()) else { return }
        problem = nil
        switch await parts.deletion.begin(askedOf, flag) {
        case nil, .dropped: isAsking = false
        case .noAnswer: say(AccountDeletionWords.notYet)
        case .notKept: say(AccountDeletionWords.cantKeep)
        }
    }

    private func say(_ words: String) {
        problem = words
        problemTurn += 1
    }

    /// What this device remembers of it: every space it knows of among them, so
    /// none is forgotten when a list doesn't name it (§6).
    private var flag: DeletionFlag {
        let session = parts.auth.session
        return DeletionFlag(handle: session?.handle, total: counts?.total,
                            spaces: session.map { parts.store.spacesKnown(of: $0.did, parts.spaces) } ?? [], billing: parts.support.billing)
    }
}
