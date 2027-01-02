// An Atmosphere Group's page in words (`src/screens/groups/AtGroupPage.jsx`):
// what the head calls it, how you stand with it and what the button does,
// members, people waiting, Run the group, and what is asked before leaving,
// removing and deleting.
//
// Its challenges' words, the members' reads and the line about members whose
// servers didn't answer are `GroupPage`'s: the web draws both pages from them.
// The sheets are `AtGroupAdmin`'s.

import Foundation

public enum AtGroupPage {
    /// Why anything here waits offline.
    public static let needsConnection = "This needs a connection."

    // MARK: Where there is no page

    public static let offTitle = "Groups aren’t available here"
    /// `hostLacksSpaces`: this account's server is what is missing, not the app's.
    public static func off(hostLacksSpaces: Bool) -> (title: String, text: String) {
        ("Groups don’t work on this account yet",
         hostLacksSpaces ? "A group keeps what’s in it in private spaces, and the server that hosts your account doesn’t serve them yet."
             : "This app isn’t set up for Atmosphere Groups yet.")
    }

    /// Nothing has that name. A look-up that had no answer isn't this: it is
    /// `profileFailed`.
    public static let missingTitle = "That group couldn’t be found"
    public static let missing = (title: "Nothing answered to that name",
                                 text: "Check the group’s handle, or ask whoever shared it for its link.")
    public static let allGroups = "Groups and challenges"

    // MARK: The head

    /// What stands in for its name while the group loads.
    public static let loadingTitle = "A group"
    public static let loading = "Loading the group"
    public static let finding = "Finding the group…"
    public static let profileFailed = ReadFailure(online: "Couldn’t load the group.", offline: "The group needs a connection.")
    public static let profileClosed = "Only its members can see what this group says about itself."

    /// The handle to show: the group's own, else the one the page was opened
    /// by. nil for a DID.
    public static func handle(_ known: String?, ref: String) -> String? {
        if let known = nonEmpty(known) { return known }
        guard !ref.utf8.starts(with: "did:".utf8) else { return nil }
        return nonEmpty(ref.unicodeScalars.first == "@" ? String(ref.unicodeScalars.dropFirst()) : ref)
    }

    /// "Group · 12 members" once they were counted, else how to join it.
    public static func kicker(members: Int?, joinPolicy: String?) -> String {
        let words = members.map { AtGroups.memberCount($0) } ?? AtGroups.joinPolicyShort(joinPolicy)
        return words.isEmpty ? "Group" : "Group · \(words)"
    }

    /// Its website without `https://` and a slash at the end.
    public static func site(_ website: String) -> String {
        var s = website.unicodeScalars[...]
        for scheme in ["http://", "https://"] where website.utf8.starts(with: scheme.utf8) {
            s = s.dropFirst(scheme.utf8.count)
        }
        return String(s.last == "/" ? s.dropLast() : s)
    }

    /// Reporting what strangers wrote here (C-298; `AtGroupPage.jsx`).
    public static let reportLabel = "Report the group"
    public static let moreLabel = "More: report the group"

    // MARK: How you stand with it

    /// What the button does.
    public enum Press: Sendable, Hashable {
        /// Open Ask to join, for a message.
        case ask
        case join, withdraw, confirm
    }

    public enum Standing: Sendable, Hashable {
        /// You're in it, and who else is hasn't been read yet or couldn't be
        /// (`atgroups.js#countsAsMember`).
        case reading
        case known(AtGroupJoinState)

        /// `mine`: the group is one of yours. `roster`: nil until it was read.
        public init(mine: Bool, roster: AtGroupRoster?, did: String?, pending: Bool, invited: Bool, joinPolicy: String?) {
            guard let roster else {
                self = mine ? .reading : .known(AtGroupJoinState(pending: pending, invited: invited, joinPolicy: joinPolicy))
                return
            }
            let me = roster.member(did)
            self = .known(AtGroupJoinState(member: me != nil, isConfirmed: me?.isConfirmed, pending: pending,
                                           invited: invited, joinPolicy: joinPolicy))
        }

        private var state: AtGroupJoinState? {
            if case .known(let state) = self { state } else { nil }
        }

        /// In it, on both sides.
        public var isMember: Bool { state == .member }

        /// The same for the page's words: one of yours is yours until its list
        /// says otherwise.
        public var countsAsMember: Bool { self == .reading || isMember }

        /// The button; nil where there is nothing to press.
        public var action: String? { state?.action }

        public var press: Press? {
            switch state {
            case .approval, .unknown: .ask
            case .invited, .open: .join
            case .pending: .withdraw
            case .confirm: .confirm
            case .member, .closed, nil: nil
            }
        }

        public var busyLabel: String {
            switch state {
            case .pending: "Withdrawing"
            case .confirm: "Confirming"
            default: "Asking"
            }
        }

        /// Withdrawing is no step on, so its button is the quieter one.
        public var isQuiet: Bool { state == .pending }

        /// An invite can be turned down too.
        public var canTurnDown: Bool { state == .invited }

        /// The line under the button, "" for none; an invite's own words when
        /// it came with some.
        public func line(invite message: String? = nil) -> String {
            if state == .invited, let message = nonEmpty(message) { return "The group invited you: “\(message)”" }
            return state?.line ?? ""
        }
    }

    public static let turnDown = "Turn down"

    // Said once it is done.
    public static func youAreIn(_ name: String) -> String { "You’re in \(name)." }
    public static let asked = "Asked. An admin lets you in."
    public static let withdrawn = "Your request is withdrawn."
    public static let turnedDown = "The invite is turned down."

    /// What asking or joining is answered with. The web says nothing where the
    /// host's answer can't be read (C-294).
    public static func said(_ outcome: AtGroupJoinOutcome, name: String) -> (words: String, failed: Bool) {
        switch outcome {
        case .admitted: (youAreIn(name), false)
        case .pending: (asked, false)
        case .unknown: ("Couldn’t ask to join.", true)
        }
    }

    // MARK: Tracking in it

    public static let challengesTitle = "Challenges"
    /// In place of its challenges, before the group has anywhere to keep them.
    public static func noTracking(canSetUp: Bool) -> String {
        canSetUp ? "Set up tracking, and the group can start challenges together."
            : "Nothing to track here yet. Someone who runs the group sets up tracking first."
    }
    public static let setUp = (label: "Set up tracking", busy: "Setting up", done: "Tracking is set up. Start a challenge in the group.")

    // MARK: Its rules and members

    public static let rulesTitle = "Rules"
    /// After a rule's title: ". Only miles you ran.", or "".
    public static func ruleText(_ rule: AtGroupRule) -> String { rule.text.isEmpty ? "" : ". \(rule.text)" }

    public static let membersTitle = "Members"

    /// Someone's name, else their handle, else a stand-in.
    public static func personName(displayName: String?, handle: String?, nobody: String = "A member") -> String {
        nonEmpty(displayName) ?? nonEmpty(handle).map { "@\($0)" } ?? nobody
    }

    /// Their handle, for the line under a name; "" where the name is it.
    static func underName(displayName: String?, handle: String?) -> String {
        guard nonEmpty(displayName) != nil, let handle = nonEmpty(handle) else { return "" }
        return "@\(handle)"
    }

    /// `roles`: `AtGroupRoster.rolesWords`.
    public static func memberRow(roles: String, displayName: String?, handle: String?, you: Bool) -> (title: String, subtitle: String) {
        (you ? "You" : personName(displayName: displayName, handle: handle),
         roles.isEmpty && !you ? underName(displayName: displayName, handle: handle) : roles)
    }

    public static let changeRoles = "Change roles"
    /// What a swipe across a member shows, where there's room for a word.
    public static let remove = "Remove"

    /// What a member's three dots hold. Both are done as the group.
    public static func memberActions(_ member: AtGroupMember, abilities: AtGroupAbilities, signedIn: Bool,
                                     you: Bool) -> (roles: Bool, remove: Bool) {
        guard signedIn, !you else { return (false, false) }
        return (abilities.assignRoles, abilities.canRemove(member))
    }

    /// People let in who haven't said yes; nil for none.
    public static func unconfirmed(_ count: Int) -> String? {
        switch count {
        case ...0: nil
        case 1: "One person it let in hasn’t confirmed yet."
        default: "\(count) people it let in haven’t confirmed yet."
        }
    }

    // MARK: People waiting

    public static let requestsTitle = "Waiting to join"
    public static let requestsLoading = "Loading requests to join"
    public static let requestsFailed = ReadFailure(online: "Couldn’t load the requests.", offline: "Requests need a connection.")
    public static let noRequests = "Nobody is waiting to join."

    public static func requestRow(message: String?, displayName: String?, handle: String?) -> (title: String, subtitle: String) {
        (personName(displayName: displayName, handle: handle),
         nonEmpty(message) ?? underName(displayName: displayName, handle: handle))
    }

    public static let letIn = (label: "Let in", busy: "Letting in")
    public static func letInSpoken(_ name: String) -> String { "Let in \(name)" }
    public static func turnDownSpoken(_ name: String) -> String { "Turn down \(name)’s request" }
    public static func isIn(_ name: String) -> String { "\(name) is in." }
    public static func requestTurnedDown(_ name: String) -> String { "\(name)’s request is turned down." }

    // MARK: Run the group

    public static let runTitle = "Run the group"
    public static let sessionLoading = "Checking whether you’re signed in as the group"
    /// The web keeps loading here (C-294).
    public static let sessionFailed = ReadFailure(online: "Couldn’t reach the group’s host.", offline: needsConnection)

    public static func signInLine(_ name: String) -> String {
        "To change \(name), sign in as it. Its host asks you to approve this app, and the app can then do only what your roles let you."
    }
    public static let signIn = (label: "Sign in as the group", busy: "Opening", done: "You’re signed in as the group.")
    /// `words`: the host's or the server's own, for plain text only.
    public static func signInRefused(_ words: String?) -> String {
        nonEmpty(words).map { "Couldn’t sign in as the group: \($0)" } ?? "Couldn’t sign in as the group."
    }
    public static let signedIn = "You’re signed in as the group on this app."
    public static let signOut = (label: "Sign out as the group", done: "You’re signed out as the group.")
    public static let deleteLabel = "Delete the group"

    /// A row of it: one thing to change.
    public struct RunRow: Sendable, Hashable, Identifiable {
        public enum ID: String, CaseIterable, Sendable, Hashable {
            case details, joinPolicy, visibility, listing, roles, rules, tracking, setUp, invite, invitesOut
        }

        public var id: ID
        /// What it is now; "" where that isn't known, or there is nothing to say.
        public var value: String

        public init(_ id: ID, value: String = "") {
            self.id = id
            self.value = value
        }

        public var title: String {
            switch id {
            case .details: "Details"
            case .joinPolicy: AtGroupAdmin.joinPolicy.title
            case .visibility: AtGroupAdmin.visibility.title
            case .listing: AtGroupAdmin.listing.title
            case .roles: AtGroupAdmin.rolesTitle
            case .rules: AtGroupAdmin.rules.title
            case .tracking: AtGroupAdmin.tracking.title
            case .setUp: AtGroupPage.setUp.label
            case .invite: "Invite people"
            case .invitesOut: AtGroupAdmin.invitesOutTitle
            }
        }

        public var subtitle: String {
            switch id {
            case .details: "Name, picture and about"
            case .setUp: "So the group can start challenges together"
            default: ""
            }
        }
    }

    /// Its rows, each only with its ability. `publicRead` and `isListed`: nil
    /// until they were read.
    public static func runRows(_ abilities: AtGroupAbilities, roster: AtGroupRoster?, joinPolicy: String?,
                               publicRead: Bool?, isListed: Bool?, hasTrackerSpace: Bool) -> [RunRow] {
        var rows: [RunRow] = []
        func add(_ id: RunRow.ID, if may: Bool, _ value: String? = nil) {
            if may { rows.append(RunRow(id, value: value ?? "")) }
        }
        add(.details, if: abilities.editProfile)
        add(.joinPolicy, if: abilities.editJoinPolicy, AtGroups.joinPolicyShort(joinPolicy))
        add(.visibility, if: abilities.editVisibility, publicRead.map { $0 ? "Anyone" : "Members" })
        add(.listing, if: abilities.editVisibility, isListed.map { $0 ? "Listed" : "Not listed" })
        add(.roles, if: abilities.editRoles || abilities.assignRoles, roster.map { "\($0.roles.count)" })
        add(.rules, if: abilities.editRules, roster.map { "\($0.rules.count)" })
        add(.tracking, if: hasTrackerSpace && abilities.configureTracking)
        add(.setUp, if: !hasTrackerSpace && abilities.createSpace)
        add(.invite, if: abilities.invite)
        add(.invitesOut, if: abilities.invite)
        return rows
    }

    // MARK: The foot

    public static func note(member: Bool) -> String {
        member ? "Only the group’s members can open what’s in it." : "What’s in the group is for its members."
    }
    public static let railLabel = "About this group"
    public static let leaveLabel = "Leave the group"
    public static let leaveOffline = "Leaving needs a connection."

    /// Ask to join, with a message its admins see.
    public static func ask(_ name: String) -> AtGroupSheet {
        AtGroupSheet("Ask to join \(name)", "Its admins see your request, and the message if you write one.", go: "Ask to join", busy: "Asking")
    }
    public static let messageLabel = "Message (optional)"

    /// Asked before something that can't be taken back.
    public enum Confirm: Sendable, Hashable {
        case leave
        case remove(did: String, name: String)
        case delete

        /// Why it waits offline.
        public var offline: String {
            switch self {
            case .leave: AtGroupPage.leaveOffline
            case .remove, .delete: AtGroupPage.needsConnection
            }
        }

        public func ask(_ group: String) -> ChallengePage.Ask {
            switch self {
            case .leave:
                ChallengePage.Ask(title: "Leave \(group)?",
                                  message: "You stop seeing what’s in the group. What you logged in it stays in your own repo there. To come back, you ask again.",
                                  keep: "Stay", go: "Leave", busy: "Leaving")
            case .remove(let did, let name):
                GroupPage.Confirm.remove(did: did, name: name).ask(group, kind: .group)
            case .delete:
                ChallengePage.Ask(title: "Delete \(group)?",
                                  message: "The group’s account and its spaces go for good, in every app, and nobody can open what was logged in it again.",
                                  keep: "Keep it", go: "Delete the group", busy: "Deleting")
            }
        }

        /// Said once it is done.
        public func done(_ group: String) -> String {
            switch self {
            case .leave: "You left \(group)."
            case .remove(let did, let name): GroupPage.Confirm.remove(did: did, name: name).done(group)
            case .delete: "\(group) is deleted."
            }
        }
    }
}

/// A sheet's title, the line under it, and its button.
public struct AtGroupSheet: Sendable, Hashable {
    public var title: String
    /// "" for none.
    public var line: String
    public var go: String
    public var busy: String

    public init(_ title: String, _ line: String = "", go: String = "Save", busy: String = "Saving") {
        self.title = title
        self.line = line
        self.go = go
        self.busy = busy
    }
}

private func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
