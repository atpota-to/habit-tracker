// The settings rows as data (docs/ios/port/13-screens-social-you.md §11.2, 25
// §3.4; `src/screens/settings/SettingsRows.jsx#useRows`). You draws them as one
// list, the Settings page (`full`) as sections under their groups' headings.
//
// ONE FACT, ONE PLACE. A row's value is the setting itself, and before the
// account's first load it is blank: a default that may not be yours is never
// printed as yours. What this device keeps (Theme, Keyboard shortcuts, the
// accounts signed in here) doesn't wait. What a row can't know yet it leaves
// out too: "None" blocked needs the whole list, "No check-ins" the config.
//
// iOS differs from the web in four rows, each recorded in the spec: Apple
// Health (25 §3.4), Keyboard shortcuts only where there is a keyboard to use,
// the legal pages opened as web pages and left out without an address, and
// Acknowledgements (00 §7 C-79). Checking for a new version has no row: the
// App Store does it.

import Foundation

public enum SettingsRows {
    /// The headings of the Settings page, in its order.
    public enum Group: String, Sendable, CaseIterable, Identifiable {
        case checkins, sharing, device, account, support, about

        public var id: Self { self }

        public var title: String {
            switch self {
            case .checkins: "When you’re asked"
            case .sharing: "Sharing"
            case .device: "Appearance and keys"
            case .account: "Your account"
            case .support: "Support"
            case .about: "About"
            }
        }
    }

    /// Every row there is, in the order they are drawn.
    public enum RowID: String, Sendable, CaseIterable {
        case checkins, pause
        case visibility, engagement, streak, spaces, appleHealth, autoShare
        case theme, units, keys, haptics
        case accounts, notifications, emailNews, emailNotify, blocked, moderation, bskyGraph, data, agent, deleteAccount
        case support, referral, invite
        case replay, privacy, terms, contact, acknowledgements

        public var group: Group {
            switch self {
            case .checkins, .pause: .checkins
            case .visibility, .engagement, .streak, .spaces, .appleHealth, .autoShare: .sharing
            case .theme, .units, .keys, .haptics: .device
            case .accounts, .notifications, .emailNews, .emailNotify, .blocked, .moderation, .bskyGraph, .data, .agent, .deleteAccount: .account
            case .support, .referral, .invite: .support
            case .replay, .privacy, .terms, .contact, .acknowledgements: .about
            }
        }

        public var title: String {
            switch self {
            case .checkins: "Check-ins"
            case .pause: "Pause check-ins"
            case .visibility: "New trackers start as"
            case .engagement: "Who can like and reply"
            case .streak: "Show my streak on my profile"
            case .spaces: "Private spaces"
            case .appleHealth: HealthWords.name
            case .autoShare: "Post to Bluesky as you log"
            case .theme: "Theme"
            case .units: "Units"
            case .keys: "Keyboard shortcuts"
            case .haptics: "Vibrate on a tap"
            case .accounts: "Accounts"
            case .notifications: "Notifications"
            case .emailNews: "Email newsletter"
            case .emailNotify: "Email notifications"
            case .blocked: "Blocked accounts"
            case .moderation: Moderator.row
            case .bskyGraph: BskyGraph.row
            case .data: "Your data"
            case .agent: "Agent access"
            case .deleteAccount: AccountDeletionWords.title
            case .support: "Support the app"
            case .referral: "You were invited"
            case .invite: "Invite friends"
            case .replay: "Replay first run"
            case .privacy: LegalPage.privacy.title
            case .terms: LegalPage.terms.title
            case .contact: LegalPage.contact.title
            case .acknowledgements: "Acknowledgements"
            }
        }

        /// What a press does.
        public var opens: Opens {
            switch self {
            case .checkins, .spaces, .appleHealth, .notifications, .blocked, .moderation, .deleteAccount, .invite, .acknowledgements: .page
            case .replay: .action
            case .privacy: .legal(.privacy)
            case .terms: .legal(.terms)
            case .contact: .legal(.contact)
            case .pause, .visibility, .engagement, .streak, .autoShare, .theme, .units, .keys, .haptics, .accounts, .emailNews,
                 .emailNotify, .bskyGraph,
                 .data, .agent, .support, .referral: .sheet
            }
        }
    }

    /// What a press on a row does: goes to a page further in, opens a sheet,
    /// does something at once, or shows a page of the web.
    public enum Opens: Sendable, Hashable {
        case page, sheet, action
        case legal(LegalPage)
    }

    /// One line: its title and its value, nothing under them. What a choice
    /// reaches, or leaves public, is said in the sheet the row opens.
    public struct Row: Sendable, Hashable, Identifiable {
        public var id: RowID
        /// "" while there is nothing to print: not loaded, not known, or none.
        public var value: String

        public init(_ id: RowID, _ value: String = "") {
            self.id = id
            self.value = value
        }

        public var group: Group { id.group }
        public var title: String { id.title }
        public var opens: Opens { id.opens }

        /// The row said whole.
        public var label: String { value.isEmpty ? title : "\(title), \(value)" }
    }

    public struct Section: Sendable, Hashable, Identifiable {
        public var group: Group
        public var rows: [Row]
        public var id: Group { group }

        public init(group: Group, rows: [Row]) {
            self.group = group
            self.rows = rows
        }
    }

    /// What Apple Health has to do with this account on this device.
    public struct Health: Sendable, Hashable {
        public var available: Bool
        /// The account's trackers with a link this device knows: the ones their
        /// records carry (every device's) and this device's own.
        public var linked: Int

        public init(available: Bool = false, linked: Int = 0) {
            self.available = available
            self.linked = linked
        }
    }

    /// What the rows are read from.
    /// A moderator's queue, as its row says it.
    public struct Staff: Sendable, Hashable {
        /// The open reports; nil until the queue has been read.
        public var reports: Int?

        public init(reports: Int? = nil) { self.reports = reports }
    }

    public struct Inputs: Sendable {
        /// The Settings page; You's list is the short one.
        public var full: Bool
        /// The account's own records have loaded once (`store.status`).
        public var ready: Bool
        public var preferences: PreferencesValue?
        /// What an ordinary tracker starts as (`TrackerStore.defaultVisibility`).
        public var startsAs: TrackerVisibility
        public var checkins: CheckinsValue?
        /// The check-in setup was read, even if there is none.
        public var checkinsKnown: Bool
        public var spaces: SpaceGateInput
        public var health: Health
        /// This device's theme, which the account's record follows.
        public var theme: ThemePreference
        public var keyboardShortcuts: Bool
        /// A hardware keyboard, or an iPad.
        public var hasKeyboard: Bool
        public var canVibrate: Bool
        /// The accounts signed in on this device.
        public var signedInAccounts: Int
        public var unread: Int
        /// The address the account's host shares and its two choices, once read.
        public var email: EmailChoices?
        /// Those you block here, and how far that list can be read
        /// (`TrackerStore.ownGraph(.block)`).
        public var blocked: Int
        public var ownBlocks: OwnRecordsState
        /// A moderator's queue (web D-64); nil for everyone else, who has no row.
        public var moderation: Staff?
        /// Whether your Bluesky follows and blocks count here, and whether the
        /// AppView has said it can count them.
        public var graph: BskyGraph.Settings
        public var graphOffered: Bool
        public var support: SupportInputs
        /// The page's head wears the Supporter badge already (You).
        public var supporterInHead: Bool
        /// Who invited this account, while the question is unanswered.
        public var referrerDid: String?
        public var referrerName: String
        /// The legal pages that have an address.
        public var legal: Set<LegalPage>

        public init(full: Bool, ready: Bool, preferences: PreferencesValue? = nil, startsAs: TrackerVisibility = .public,
                    checkins: CheckinsValue? = nil, checkinsKnown: Bool = false, spaces: SpaceGateInput, health: Health = Health(),
                    theme: ThemePreference = .system, keyboardShortcuts: Bool = true, hasKeyboard: Bool = false,
                    canVibrate: Bool = false, signedInAccounts: Int = 1, unread: Int = 0, email: EmailChoices? = nil, blocked: Int = 0,
                    ownBlocks: OwnRecordsState, moderation: Staff? = nil, graph: BskyGraph.Settings = BskyGraph.Settings(nil), graphOffered: Bool = false, support: SupportInputs, supporterInHead: Bool = false,
                    referrerDid: String? = nil, referrerName: String = "", legal: Set<LegalPage> = []) {
            self.full = full
            self.ready = ready
            self.preferences = preferences
            self.startsAs = startsAs
            self.checkins = checkins
            self.checkinsKnown = checkinsKnown
            self.spaces = spaces
            self.health = health
            self.theme = theme
            self.keyboardShortcuts = keyboardShortcuts
            self.hasKeyboard = hasKeyboard
            self.canVibrate = canVibrate
            self.signedInAccounts = signedInAccounts
            self.unread = unread
            self.email = email
            self.blocked = blocked
            self.ownBlocks = ownBlocks
            self.moderation = moderation
            self.graph = graph
            self.graphOffered = graphOffered
            self.support = support
            self.supporterInHead = supporterInHead
            self.referrerDid = referrerDid
            self.referrerName = referrerName
            self.legal = legal
        }
    }

    /// The rows, in order.
    public static func rows(_ i: Inputs, now: Date, cal: JSCalendar, locale: Locale) -> [Row] {
        let count = (i.checkins?.checkins ?? []).count { $0.id != nil }
        let known = i.checkinsKnown || i.checkins != nil
        let pause = YouSettings.pauseOf(i.checkins, now: now, cal: cal)
        /// The account's own words, blank until it has loaded.
        func mine(_ word: @autoclosure () -> String) -> String { i.ready ? word() : "" }

        var rows = [Row(.checkins, YouSettings.checkinsWord(count, known: known))]
        // Pausing with nothing to pause means nothing; the row comes with the first check-in.
        if count > 0 || pause.paused {
            rows.append(Row(.pause, YouSettings.pauseWord(pause, now: now, cal: cal, locale: locale)))
        }
        rows.append(Row(.visibility, mine(YouSettings.visibilityWord(i.startsAs))))
        // The default reaches new trackers only (docs/MODERATION.md §2): its sheet says so.
        rows.append(Row(.engagement, mine(YouSettings.engagementWord(YouSettings.engagementOf(i.preferences)))))
        // With no check-ins there is no streak to show; the row comes with the first one.
        if !known || count > 0 {
            rows.append(Row(.streak, mine(YouSettings.onOffWord(YouSettings.showStreakOf(i.preferences)))))
        }
        // On You only where they work (no dead end there); Settings always has it, so the reason stays reachable.
        if i.full || i.spaces.supported { rows.append(Row(.spaces, SpacesView.spacesRowValue(i.spaces))) }
        if i.health.linked > 0 || (i.full && i.health.available) {
            rows.append(Row(.appleHealth, mine(healthWord(i.health.linked))))
        }
        if i.full {
            rows.append(Row(.autoShare, mine(i.preferences?.effectiveAutoShareEnabled == false ? "Paused" : "On")))
        }
        rows.append(Row(.theme, YouSettings.themeWord(i.theme)))
        rows.append(Row(.units, mine(YouSettings.unitsWord(YouSettings.unitsOf(i.preferences, locale: locale)))))
        if i.hasKeyboard { rows.append(Row(.keys, YouSettings.onOffWord(i.keyboardShortcuts))) }
        if i.full, i.canVibrate {
            rows.append(Row(.haptics, mine(YouSettings.onOffWord(i.preferences?.effectiveHaptics != false))))
        }
        rows.append(Row(.accounts, AccountList.accountsRowValue(i.signedInAccounts)))
        rows.append(Row(.notifications, YouSettings.notificationsWord(i.unread)))
        // Only where an address is kept: with none there is nothing to choose.
        if i.full, let email = i.email, email.email != nil {
            rows += [Row(.emailNews, YouSettings.onOffWord(email.news)), Row(.emailNotify, YouSettings.onOffWord(email.notifications))]
        }
        // "None" only once the blocks are known to be all of them.
        rows.append(Row(.blocked, i.ownBlocks == .known || i.blocked > 0 ? YouSettings.blockedWord(i.blocked) : ""))
        // For a moderator alone, on Settings: the reports waiting, once read.
        if i.full, let staff = i.moderation {
            rows.append(Row(.moderation, staff.reports.map { $0 > 0 ? Moderator.reportsCount($0) : "No reports" } ?? ""))
        }
        // Offered once the AppView can count them; one that is on can always be turned off.
        if i.full, i.graphOffered || i.graph.isOn { rows.append(Row(.bskyGraph, mine(BskyGraph.word(i.graph)))) }
        rows.append(Row(.data, mine("Download")))
        // Deleting is one press further from Settings than signing out is.
        if i.full { rows += [Row(.agent), Row(.deleteAccount)] }
        if SupportSheetModel.rowShown(i.support) {
            rows.append(Row(.support, SupportSheetModel.rowValue(i.support, supporterInHead: i.supporterInHead)))
        }
        if let did = i.referrerDid, !did.isEmpty { rows.append(Row(.referral, i.referrerName)) }
        rows.append(Row(.invite))
        if i.full {
            rows.append(Row(.replay))
            // A page with no address is left out: a press would open a blank sheet.
            let legal: [(LegalPage, RowID)] = [(.privacy, .privacy), (.terms, .terms), (.contact, .contact)]
            rows += legal.filter { i.legal.contains($0.0) }.map { Row($0.1) }
            // Drawn under the version line.
            rows.append(Row(.acknowledgements))
        }
        return rows
    }

    /// The rows under their headings, for the Settings page; a group with
    /// nothing in it is left out.
    public static func sections(_ rows: [Row]) -> [Section] {
        Group.allCases.compactMap { group in
            let own = rows.filter { $0.group == group }
            return own.isEmpty ? nil : Section(group: group, rows: own)
        }
    }

    /// "Not used", "1 tracker", "3 trackers".
    public static func healthWord(_ linked: Int) -> String {
        linked > 0 ? JSFormat.pluralize(linked, "tracker") : "Not used"
    }

    /// "Version 1.0 (42)", the About section's line: the bundle's short version
    /// and its build.
    public static func versionLine(version: String?, build: String?) -> String {
        let version = version.flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
        guard let build, !build.isEmpty else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }
}
