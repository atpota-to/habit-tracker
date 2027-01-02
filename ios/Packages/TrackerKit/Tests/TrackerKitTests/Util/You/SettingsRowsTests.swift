// The settings rows: `src/screens/settings/SettingsRows.jsx#useRows`
// (docs/ios/port/13-screens-social-you.md §11.2 and 25 §3.4), You's short list
// and the Settings page's sections.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SettingsRowsTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let locale = Locale(identifier: "en_US")
    /// 18 October 2026, 20:20.
    static let now = Date(timeIntervalSince1970: 1_792_351_200)

    /// An account with three check-ins, spaces that work and nothing to sell.
    static func inputs(full: Bool = true) -> SettingsRows.Inputs {
        SettingsRows.Inputs(
            full: full, ready: true, preferences: PreferencesValue(raw: ["defaultEngagement": "following", "units": "metric"]),
            checkins: CheckinsValue(raw: ["checkins": [["id": "m", "name": "Morning"], ["id": "e", "name": "Evening"], ["id": "r", "name": "Random"]]]),
            checkinsKnown: true, spaces: SpaceGateInput(status: "ready", supported: true, groupCount: 2), blocked: 2, ownBlocks: .known,
            support: SupportInputs(offers: .unavailable), legal: Set(LegalPage.allCases))
    }

    static func rows(_ i: SettingsRows.Inputs) -> [SettingsRows.Row] { SettingsRows.rows(i, now: now, cal: cal, locale: locale) }
    static func value(_ id: SettingsRows.RowID, _ i: SettingsRows.Inputs) -> String? { rows(i).first { $0.id == id }?.value }

    @Test func theSettingsPage() {
        let rows = Self.rows(Self.inputs())
        #expect(rows.map(\.id) == [.checkins, .pause, .visibility, .engagement, .streak, .spaces, .autoShare, .theme, .units, .accounts, .notifications,
                                   .blocked, .data, .agent, .deleteAccount, .invite, .replay, .privacy, .terms, .contact, .acknowledgements])
        #expect(rows.map(\.label) == [
            "Check-ins, 3", "Pause check-ins, Off", "New trackers start as, Public", "Who can like and reply, People you follow",
            "Show my streak on my profile, Off", "Private spaces, 2 circles", "Post to Bluesky as you log, On", "Theme, System", "Units, Metric",
            "Accounts", "Notifications", "Blocked accounts, 2", "Your data, Download", "Agent access", "Delete account", "Invite friends", "Replay first run",
            "Privacy policy", "Terms of use", "Contact", "Acknowledgements",
        ])
        // A row is one line, its title and its value: what a choice reaches, or
        // leaves public, is said in the sheet the row opens.
        #expect(Mirror(reflecting: rows[0]).children.compactMap(\.label) == ["id", "value"])
    }

    /// Settings draws them under their headings; a heading with nothing is left out.
    @Test func sections() {
        let all = SettingsRows.sections(Self.rows(Self.inputs()))
        #expect(all.map(\.group.title) == ["When you’re asked", "Sharing", "Appearance and keys", "Your account", "Support", "About"])
        #expect(all.map { $0.rows.count } == [2, 5, 2, 6, 1, 5])
        #expect(SettingsRows.sections([SettingsRows.Row(.theme)]).map(\.group) == [.device])
        #expect(SettingsRows.sections([]).isEmpty)
    }

    /// You's list: no posting, agent, Delete account, replay, legal pages or version, and
    /// Private spaces only where they work.
    @Test func youIsTheShortList() {
        var i = Self.inputs(full: false)
        #expect(Self.rows(i).map(\.id) == [.checkins, .pause, .visibility, .engagement, .streak, .spaces, .theme, .units, .accounts, .notifications,
                                           .blocked, .data, .invite])
        i.spaces = SpaceGateInput(status: "unsupported", reason: "pds")
        #expect(Self.value(.spaces, i) == nil)
        i.full = true
        #expect(Self.value(.spaces, i) == "Not available")
        i.spaces = SpaceGateInput(status: "checking")
        #expect(Self.value(.spaces, i) == "")
        i.spaces = SpaceGateInput(status: "ready", supported: true)
        #expect(Self.value(.spaces, i) == "Just you")
    }

    /// The two email rows (D-41): on the Settings page alone, and only where an
    /// address is kept.
    @Test func theEmailRows() {
        var i = Self.inputs()
        i.email = EmailChoices(email: "me@example.test", news: true)
        #expect(Self.value(.emailNews, i) == "On" && Self.value(.emailNotify, i) == "Off")
        let ids = Self.rows(i).map(\.id)
        #expect(ids.firstIndex(of: .emailNews) == ids.firstIndex(of: .notifications).map { $0 + 1 })
        #expect(Self.rows(i).filter { $0.id == .emailNews || $0.id == .emailNotify }.map(\.title) == ["Email newsletter", "Email notifications"])
        #expect(SettingsRows.RowID.emailNews.opens == .sheet && SettingsRows.RowID.emailNotify.group == .account)
        i.email = EmailChoices()
        #expect(Self.value(.emailNews, i) == nil && Self.value(.emailNotify, i) == nil)
        i = Self.inputs(full: false)
        i.email = EmailChoices(email: "me@example.test")
        #expect(Self.value(.emailNews, i) == nil)
    }

    /// Before the first load the account's rows print no value; the device's do.
    @Test func nothingIsPrintedBeforeTheFirstLoad() {
        var i = Self.inputs()
        i.ready = false
        i.preferences = nil
        i.checkins = nil
        i.checkinsKnown = false
        i.blocked = 0
        i.ownBlocks = .wait
        i.hasKeyboard = true
        i.canVibrate = true
        i.health = SettingsRows.Health(available: true)
        i.signedInAccounts = 2
        let said = Self.rows(i).filter { !$0.value.isEmpty }.map(\.id)
        #expect(said == [.spaces, .theme, .keys, .accounts])
        #expect(Self.value(.pause, i) == nil, "nothing to pause yet")
        #expect(Self.value(.streak, i) == "", "the check-ins aren't known, so the row stays")
        i.checkinsKnown = true
        #expect(Self.value(.checkins, i) == YouSettings.checkinsWord(0))
        #expect(Self.value(.streak, i) == nil, "no check-ins, no streak")
    }

    @Test func pausedStaysReachableWithNoCheckins() {
        var i = Self.inputs()
        i.checkins = CheckinsValue(raw: ["checkins": [], "pausedUntil": "2026-10-24"])
        #expect(Self.value(.pause, i)?.isEmpty == false)
        i.checkins = CheckinsValue(raw: ["checkins": [], "pausedUntil": "2026-10-01"])
        #expect(Self.value(.pause, i) == nil)
        // A check-in without an id isn't one.
        i.checkins = CheckinsValue(raw: ["checkins": [["name": "Morning"]]])
        #expect(Self.value(.pause, i) == nil)
    }

    /// "None" only once the blocks are known to be all of them.
    @Test func blockedWaits() {
        var i = Self.inputs()
        i.blocked = 0
        #expect(Self.value(.blocked, i) == "None")
        i.ownBlocks = .failed
        #expect(Self.value(.blocked, i) == "")
        i.blocked = 1
        #expect(Self.value(.blocked, i) == "1")
    }

    /// Settings alone, once the AppView can count them; one that is on can
    /// always be reached. Before the first load its value is blank.
    @Test func blueskyFollowsAndBlocks() {
        var i = Self.inputs()
        #expect(Self.value(.bskyGraph, i) == nil)
        i.graphOffered = true
        #expect(Self.value(.bskyGraph, i) == "Off")
        #expect(Self.rows(i).map(\.id).drop { $0 != .blocked }.prefix(2) == [.blocked, .bskyGraph])
        i.ready = false
        #expect(Self.value(.bskyGraph, i) == "")
        i.ready = true
        i.graph = BskyGraph.Settings(blocks: true)
        i.graphOffered = false
        #expect(Self.value(.bskyGraph, i) == "Blocks")
        i.full = false
        #expect(Self.value(.bskyGraph, i) == nil)
    }

    @Test func whatTheDeviceHas() {
        var i = Self.inputs()
        #expect(Self.value(.keys, i) == nil && Self.value(.haptics, i) == nil)
        i.hasKeyboard = true
        i.keyboardShortcuts = false
        i.canVibrate = true
        #expect(Self.value(.keys, i) == "Off" && Self.value(.haptics, i) == "On")
        i.preferences = PreferencesValue(raw: ["haptics": false, "autoShareEnabled": false])
        #expect(Self.value(.haptics, i) == "Off" && Self.value(.autoShare, i) == "Paused")
        // You's list has no Vibrate row, as the web's hasn't.
        i.full = false
        #expect(Self.value(.haptics, i) == nil && Self.value(.keys, i) == "Off")
    }

    /// 25 §3.4: You shows it only once something is linked, Settings wherever
    /// the device has Apple Health.
    @Test func appleHealth() {
        var i = Self.inputs()
        #expect(Self.value(.appleHealth, i) == nil)
        i.health = SettingsRows.Health(available: true)
        #expect(Self.value(.appleHealth, i) == "Not used")
        i.full = false
        #expect(Self.value(.appleHealth, i) == nil)
        i.health = SettingsRows.Health(available: true, linked: 1)
        #expect(Self.value(.appleHealth, i) == "1 tracker")
        // Linked on another device, where this one has none.
        i.health = SettingsRows.Health(available: false, linked: 3)
        #expect(Self.value(.appleHealth, i) == "3 trackers")
        let ids = Self.rows(i).map(\.id)
        #expect(ids[ids.firstIndex(of: .spaces)! + 1] == .appleHealth)
    }

    @Test func supportAndInvites() {
        var i = Self.inputs()
        i.support = SupportInputs(server: .answered(SupporterInfo(active: true)), offers: .unavailable)
        #expect(Self.value(.support, i) == "Supporter")
        i.supporterInHead = true
        #expect(Self.value(.support, i) == "", "You's head wears the badge")
        i.referrerDid = "did:plc:mira"
        i.referrerName = "Mira Okafor"
        let ids = Self.rows(i).map(\.id)
        #expect(ids.filter { [.support, .referral, .invite].contains($0) } == [.support, .referral, .invite])
        #expect(Self.value(.referral, i) == "Mira Okafor")
        i.referrerDid = ""
        #expect(Self.value(.referral, i) == nil)
    }

    /// A legal page with no address would open a blank sheet (00 §7).
    @Test func aLegalPageNeedsAnAddress() {
        var i = Self.inputs()
        i.legal = [.terms]
        #expect(Self.rows(i).map(\.id).suffix(3) == [.replay, .terms, .acknowledgements])
        #expect(SettingsRows.RowID.terms.opens == .legal(.terms))
        #expect(SettingsRows.RowID.checkins.opens == .page && SettingsRows.RowID.theme.opens == .sheet && SettingsRows.RowID.replay.opens == .action)
    }

    @Test func theVersionLine() {
        #expect(SettingsRows.versionLine(version: "1.0", build: "42") == "Version 1.0 (42)")
        #expect(SettingsRows.versionLine(version: "1.0", build: nil) == "Version 1.0")
        #expect(SettingsRows.versionLine(version: "", build: "") == "Version unknown")
    }

    // MARK: A moderator's row (web D-66)

    @Test func theModerationRowIsForAModeratorOnSettings() {
        var i = Self.inputs(full: true)
        #expect(!SettingsRows.rows(i, now: Self.now, cal: Self.cal, locale: Self.locale).contains { $0.id == .moderation })
        // Nothing is said until the queue has been read.
        i.moderation = SettingsRows.Staff()
        let rows = SettingsRows.rows(i, now: Self.now, cal: Self.cal, locale: Self.locale).map(\.id)
        #expect(rows.firstIndex(of: .moderation) == rows.firstIndex(of: .blocked).map { $0 + 1 })
        #expect(Self.value(.moderation, i) == "")
        i.moderation = SettingsRows.Staff(reports: 0)
        #expect(Self.value(.moderation, i) == "No reports")
        i.moderation = SettingsRows.Staff(reports: 1)
        #expect(Self.value(.moderation, i) == "1 report")
        i.moderation = SettingsRows.Staff(reports: 4)
        #expect(Self.value(.moderation, i) == "4 reports")
        #expect(SettingsRows.RowID.moderation.title == "Moderation" && SettingsRows.RowID.moderation.opens == .page
            && SettingsRows.RowID.moderation.group == .account)
        // Never on You.
        var you = Self.inputs(full: false)
        you.moderation = SettingsRows.Staff(reports: 4)
        #expect(!SettingsRows.rows(you, now: Self.now, cal: Self.cal, locale: Self.locale).contains { $0.id == .moderation })
    }
}
