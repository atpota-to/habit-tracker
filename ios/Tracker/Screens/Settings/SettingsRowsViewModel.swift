// What the settings rows are read from, and what a press on one does
// (docs/ios/port/13-screens-social-you.md §11.2; `SettingsRows.jsx#useRows`):
// You's list and the Settings page share it, so both read and write the same
// way. `SettingsRows` has the rows and their words.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class SettingsRowsViewModel {
    /// The page they are on, and the device it is read on.
    struct Page: Equatable {
        /// The Settings page; You's list is the short one.
        var full: Bool
        /// The page's head wears the Supporter badge (You).
        var supporterInHead: Bool
        /// A hardware keyboard, or an iPad, whose keyboard comes and goes.
        var hasKeyboard: Bool
        var canVibrate: Bool
    }

    /// The sheet a row opened.
    struct Sheet: Identifiable {
        let row: SettingsRows.RowID
        /// How things stood when it opened.
        let pause: PauseState
        /// The invite it asks about, kept once the store has let go of it.
        let invite: ReferralInviteModel?
        let again: LoadRetry
        var id: SettingsRows.RowID { row }
    }

    /// What the app gives a page, from its environment.
    struct Parts {
        let store: TrackerStore
        let spaces: SpaceStore
        let device: CheckinDeviceStore
        let notifications: NotificationStore
        let onboarding: OnboardingState
        let support: SupportModel
        let sync: SyncStatus
        let theme: ThemeController
        let auth: AuthSession
        let router: AppRouter
        let loadErrors: LoadErrorCenter
        let config: AppConfig?
        let social: SocialContext?
        let clock: any StoreClock
    }

    var sheet: Sheet?
    /// The unanswered invite, for its row and its sheet.
    private(set) var invite: ReferralInviteModel?
    /// The address the account's host shares and its two choices: read on the
    /// Settings page, and gone with it.
    let email: EmailChoicesModel
    @ObservationIgnored private let parts: Parts

    init(_ parts: Parts) {
        self.parts = parts
        email = EmailChoicesModel(auth: parts.auth)
    }

    // MARK: The rows

    func rows(_ page: Page, now: Date) -> [SettingsRows.Row] {
        SettingsRows.rows(inputs(page), now: now, cal: parts.clock.cal, locale: parts.clock.locale)
    }

    private func inputs(_ page: Page) -> SettingsRows.Inputs {
        let store = parts.store, notifications = parts.notifications, referrer = store.pendingReferrer
        return SettingsRows.Inputs(
            full: page.full, ready: store.status == .ready, preferences: store.preferences?.preferences,
            startsAs: store.defaultVisibility, checkins: store.checkins?.checkins, checkinsKnown: store.checkinsKnown, spaces: spaces,
            health: SettingsRows.Health(available: store.healthIsAvailable, linked: store.healthTrackers.count),
            theme: parts.theme.choice, keyboardShortcuts: parts.device.keyboardShortcuts, hasKeyboard: page.hasKeyboard,
            canVibrate: page.canVibrate, signedInAccounts: parts.auth.accounts.count(where: \.signedIn),
            unread: NotificationStore.unreadCount(notifications.items, lastSeen: notifications.lastSeen), email: email.choices, blocked: store.graph.blocks.count, ownBlocks: store.ownGraph(.block),
            moderation: moderation,
            graph: store.graphSettings, graphOffered: store.isGraphOffered,
            support: parts.support.inputs(online: parts.sync.online, signedIn: true, backendConfigured: parts.config?.backendURL != nil),
            supporterInHead: page.supporterInHead, referrerDid: referrer?.did,
            referrerName: invite?.referrer == referrer ? invite?.name ?? "" : "", legal: legal)
    }

    /// A moderator's queue, for its row (web D-66): the reports waiting, once
    /// read. nil for everyone else, who has no row.
    private var moderation: SettingsRows.Staff? {
        guard ModeratorHandle.isModerator(auth: parts.auth, backendConfigured: parts.config?.backendURL != nil), let did = parts.store.did,
              let queue = parts.social?.caches.moderator else { return nil }
        return SettingsRows.Staff(reports: queue.holds(did) && queue.loadedAt != nil ? queue.reports.count : nil)
    }

    /// As many groups as its page lists: an Atmosphere Group's space isn't one
    /// of yours to run there.
    private var spaces: SpaceGateInput {
        var spaces = parts.spaces.gateInput
        if let groups = parts.social?.groups { spaces.groupCount = parts.spaces.groups.count { !groups.isKnown($0.authority) } }
        return spaces
    }

    /// The pages this build has an address for.
    private var legal: Set<LegalPage> {
        guard let config = parts.config else { return [] }
        return Set(LegalPage.allCases.filter { $0.url(config) != nil })
    }

    /// Who invited this account, which the row names: its profile is read once.
    func follow(_ referrer: PendingReferrer?) {
        guard invite?.referrer != referrer else { return }
        invite?.stop()
        invite = referrer.flatMap { referrer in parts.social.map { ReferralInviteModel($0, referrer: referrer) } }
        invite?.start()
    }

    /// The Bluesky row is there once the AppView has said it can count its
    /// lists: asked on the Settings page, again when the device is back online.
    func askGraph(_ page: Page) async {
        if page.full { await parts.store.askGraphOffered() }
    }

    /// The email rows are there once an address is known to be kept.
    func readEmail(_ page: Page) async {
        if page.full { await email.read() }
    }

    // MARK: A press

    func press(_ row: SettingsRows.RowID) {
        switch row.opens {
        case .page: open(row)
        case .legal(let page): parts.router.openLegal(page)
        case .action: parts.onboarding.show()
        case .sheet where row == .accounts: _ = parts.router.overlays.openAccounts()
        case .sheet:
            let store = parts.store
            sheet = Sheet(row: row, pause: YouSettings.pauseOf(store.checkins?.checkins, now: parts.clock.now(), cal: parts.clock.cal),
                          invite: row == .referral ? invite : nil, again: LoadRetry(center: parts.loadErrors, store: store))
        }
    }

    private func open(_ row: SettingsRows.RowID) {
        let router = parts.router
        switch row {
        case .checkins: router.openCheckins()
        case .spaces: router.openSpaces()
        case .appleHealth: router.openAppleHealth()
        case .notifications: router.openNotifications()
        case .blocked: router.openBlockedAccounts()
        case .moderation: router.openModeration()
        case .invite: router.openInvites()
        case .deleteAccount: router.openDeleteAccount()
        case .acknowledgements: router.openAcknowledgements()
        default: assertionFailure("\(row) opens no page")
        }
    }
}

extension SettingsRows.RowID {
    /// The page it opens, which Back puts VoiceOver on the row again from.
    var route: AppRoute? {
        switch self {
        case .checkins: .checkins
        case .spaces: .spaces
        case .appleHealth: .appleHealth
        case .notifications: .notifications
        case .blocked: .blockedAccounts
        case .moderation: .moderation
        case .invite: .invites
        case .deleteAccount: .deleteAccount
        case .acknowledgements: .acknowledgements
        default: nil
        }
    }
}
