// Running an Atmosphere Group: the words and drafts of the sheets its page
// opens (`src/screens/groups/GroupAdminSheets.jsx`, and `AtGroupPage.jsx`'s
// own). Each writes as the group, and its host has the last word on every
// write; what it refuses is said in `AtGroups.errorWords`.

import Foundation

public enum AtGroupAdmin {
    public static let cancel = "Cancel"
    /// Closes a sheet that saves nothing of its own.
    public static let done = "Done"
    /// From an editor to the list it opened from.
    public static let back = "Back"

    // MARK: Details

    public static let details = AtGroupSheet("Edit the group’s details")
    public static let nameLabel = "Name"
    public static let aboutLabel = "About it"
    public static let websiteLabel = "Website (optional)"
    public static func pictureLabel(has: Bool) -> String { has ? "Change the picture" : "Add a picture" }
    public static let detailsSaved = "The group’s details are saved."

    /// There was nothing left for a change to go over.
    static let detailsGone = "The group’s details are gone. Save again to write them anew."

    public struct DetailsDraft: Sendable, Hashable {
        public var displayName: String
        public var description: String
        public var website: String

        public init(displayName: String = "", description: String = "", website: String = "") {
            self.displayName = displayName
            self.description = description
            self.website = website
        }

        public init(_ about: AtGroupProfile.About?) {
            self.init(displayName: about?.displayName ?? "", description: about?.description ?? "", website: about?.website ?? "")
        }

        /// What each field lacks, for showing once a save was tried.
        public var nameProblem: String? {
            JSText.trim(displayName).isEmpty ? "Give the group a name." : nil
        }

        /// `/^https?:\/\/\S+$/i`, or nothing.
        public var websiteProblem: String? {
            let site = JSText.trim(website)
            let scheme = GoalText.jsLowerCase(site)
            let start = ["http://", "https://"].first { scheme.utf8.starts(with: $0.utf8) }
            guard !site.isEmpty, start.map({ site.utf8.count == $0.utf8.count }) ?? true
                || site.unicodeScalars.contains(where: JSText.isWhitespace) else { return nil }
            return "A web address starting with http:// or https://."
        }

        /// The first of them.
        public var problem: AtGroupProblem? {
            nameProblem.map { AtGroupProblem(field: "name", message: $0) }
                ?? websiteProblem.map { AtGroupProblem(field: "website", message: $0) }
        }

        /// What to save. The picture is the store's to add, once it is up.
        public func patch(from opened: DetailsDraft) -> AtGroupAboutPatch {
            AtGroupAboutPatch(
                displayName: AtGroups.changed(displayName, from: opened.displayName).map { JSText.utf16Prefix(JSText.trim($0), AtGrp.nameMax) },
                description: AtGroups.changed(description, from: opened.description),
                website: AtGroups.changed(website, from: opened.website).map(JSText.trim))
        }
    }

    // MARK: Who can join

    public static let joinPolicy = AtGroupSheet("Who can join", "Someone the group invites can join whichever you choose.")

    /// The choice it opens on: how people join now, asking where it isn't set.
    /// nil for a way this app doesn't know, which no card names.
    public static func startPolicy(_ current: String?) -> AtGroupJoinPolicy? {
        guard let current, !current.isEmpty else { return .approval }
        return AtGroupJoinPolicy(rawValue: current)
    }

    public static func canSave(_ policy: AtGroupJoinPolicy?, over current: String?) -> Bool {
        policy.map { $0.rawValue != current } ?? false
    }

    public static func policySaved(_ policy: AtGroupJoinPolicy) -> String { "\(policy.label)." }

    // MARK: Who can see it

    public static let visibility = AtGroupSheet(
        "Who can see it", "Its name, picture, about and how to join. What’s inside the group is for members either way.")
    public static let settingsLoading = "Reading its settings"
    public static let settingsFailed = ReadFailure(online: "Couldn’t read its settings.", offline: "Its settings need a connection.")

    /// Who reads its name and about: the meta space's policy.
    public enum Visibility: String, CaseIterable, Sendable, Hashable {
        case anyone, members

        public init(publicRead: Bool) { self = publicRead ? .anyone : .members }

        public var publicRead: Bool { self == .anyone }
        public var title: String { self == .anyone ? "Anyone, in any app" : "Only its members" }
        public var subtitle: String {
            self == .anyone ? "So people can find it and ask to join." : "Others see its handle and nothing more."
        }
        public var saved: String {
            self == .anyone ? "Anyone can see its name and about now." : "Only members see its name and about now."
        }
    }

    // MARK: Who can find it

    public static let listing = AtGroupSheet(
        "Who can find it", "Listing it publishes a public record saying the account is a group, which apps that support Atmosphere Groups use to show it.")
    public static let listingLoading = "Reading whether it’s listed"
    public static let listingFailed = ReadFailure(online: "Couldn’t read whether it’s listed.", offline: "Its settings need a connection.")

    /// Whether it publishes a declaration.
    public enum Listing: String, CaseIterable, Sendable, Hashable {
        case listed, unlisted

        public init(isListed: Bool) { self = isListed ? .listed : .unlisted }

        public var isListed: Bool { self == .listed }
        public var title: String { self == .listed ? "Listed for finding" : "Not listed" }
        public var subtitle: String {
            self == .listed ? "People can come across it and ask to join." : "People join by its handle or an invite."
        }
        public var saved: String {
            self == .listed ? "The group is listed for finding." : "The group isn’t listed any more."
        }

        /// Listed, where only its members can see what is listed. `publicRead`:
        /// nil where that wasn't read.
        public func note(publicRead: Bool?) -> String? {
            self == .listed && publicRead == false
                ? "Only its members can see its name and about, so apps won’t show it until Who can see it is Anyone." : nil
        }
    }

    // MARK: Who takes part in tracking

    public static let tracking = AtGroupSheet(
        "Who takes part in tracking", "People with these roles see the group’s challenges and log into them.")
    public static let trackingLoading = "Reading who takes part"
    public static let trackingNobody = "Pick at least one role, or nobody can take part."
    public static let trackingSaved = "Saved. Who takes part changes at once."

    /// Under a role's checkbox; "" for none.
    public static func trackingRoleNote(_ role: String) -> String {
        role == AtGrp.memberRole ? "Everyone in the group" : ""
    }

    /// Save waits for a change.
    public static func trackingChanged(_ picked: [String], from current: [String]) -> Bool {
        picked.count != current.count || picked.contains { !current.contains($0) }
    }

    // MARK: A member's roles

    public static func memberRoles(_ name: String) -> AtGroupSheet {
        AtGroupSheet("\(name)’s roles", "Everyone in the group has the member role too.")
    }
    public static let someRolesOnly = "Your roles let you give or take only some of these."
    public static func memberRolesSaved(_ name: String) -> String { "\(name)’s roles are saved." }

    /// The roles being ticked for someone.
    public struct MemberRolesDraft: Sendable, Hashable {
        public let from: [String]
        public private(set) var picked: Set<String>

        public init(_ member: AtGroupMember) {
            from = member.roles
            picked = Set(member.roles)
        }

        /// The roles offered: every one but `member`.
        public static func offered(_ roster: AtGroupRoster?) -> [AtGroupRole] {
            (roster?.roles ?? []).filter { $0.id != AtGrp.memberRole }
        }

        public mutating func set(_ role: String, on: Bool) {
            if on { picked.insert(role) } else { picked.remove(role) }
        }

        /// What a save writes: `member`, then the ticked ones the group still has.
        public func roles(in roster: AtGroupRoster?) -> [String] {
            [AtGrp.memberRole] + Self.offered(roster).map(\.id).filter(picked.contains)
        }

        public func canSave(in roster: AtGroupRoster?, assignable: AtGroupAssignable) -> Bool {
            AtGroups.canChangeRoles(assignable, from: from, to: roles(in: roster))
        }

        /// Some of them aren't yours to give.
        public static func isLimited(_ roster: AtGroupRoster?, assignable: AtGroupAssignable) -> Bool {
            offered(roster).contains { !assignable.contains($0.id) }
        }
    }

    // MARK: Roles

    public static let rolesTitle = "Roles"
    public static let newRole = "New role"
    public static let someRolesEditable = "You can change only the roles yours let you give."

    public struct RoleRow: Sendable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var subtitle: String
        /// "Nobody", "1 person", "3 people": the confirmed who hold it. "" while
        /// the members are read, and where the only ones who hold it are on a
        /// host that didn't answer.
        public var value: String
        public var isEditable: Bool

        public init(id: String, title: String, subtitle: String, value: String, isEditable: Bool) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
            self.value = value
            self.isEditable = isEditable
        }
    }

    public static func roleRows(_ roster: AtGroupRoster?, abilities: AtGroupAbilities) -> [RoleRow] {
        (roster?.roles ?? []).map { role in
            RoleRow(id: role.id, title: role.name, subtitle: AtGroups.roleSummary(role.permissions),
                    value: holders(of: role.id, in: roster),
                    isEditable: abilities.canEditRole(role.id))
        }
    }

    private static func holders(of role: String, in roster: AtGroupRoster?) -> String {
        let all = (roster?.members ?? []).filter { $0.roles.contains(role) }, n = all.count { $0.isConfirmed == true }
        if roster?.hasAskedAll == false || n == 0 && all.contains(where: { $0.isConfirmed == nil }) { return "" }
        return switch n {
        case 0: "Nobody"
        case 1: "1 person"
        default: "\(n) people"
        }
    }

    // MARK: The role editor

    /// nil for a new one.
    public static func roleEditor(_ role: AtGroupRole?) -> AtGroupSheet {
        AtGroupSheet(role?.name ?? newRole, go: role == nil ? "Make the role" : "Save")
    }
    public static let roleAboutLabel = "What it’s for (optional)"
    public static let defaultRole = (label: "New members get it", sub: "Given to everyone the group lets in.")
    public static let capabilities = (legend: "What it can do", hint: "Only what your own roles let you give.")
    public static let gives = (legend: "Which roles it can give",
                               hint: "Holders can give or take these, and remove people who have only these.")
    public static let everyRole = (label: "Every role", sub: "Including roles made later.")
    public static let removeRole = (label: "Remove this role", busy: "Removing")

    /// The draft an editor opens on: the role as it is, or a new one.
    public static func roleDraft(_ role: AtGroupRole?) -> AtGroupRoleDraft {
        guard let role else { return AtGroupRoleDraft() }
        let held = AtGroups.capabilities(in: role.permissions)
        return AtGroupRoleDraft(displayName: role.name, description: role.description, isDefault: role.isDefault,
                                capabilities: held.ids, other: held.other, canAssign: role.canAssign)
    }

    /// Under a new role's name, once the name makes an id.
    public static func roleHint(_ name: String) -> String? {
        let id = AtGroups.roleId(from: name)
        return id.isEmpty ? nil : "Its id: \(id)"
    }

    /// The permissions it has that the app doesn't name; nil for none.
    public static func otherPermissions(_ count: Int) -> String? {
        switch count {
        case ...0: nil
        case 1: "It has one more permission this app doesn’t name. It stays as it is."
        default: "It has \(count) more permissions this app doesn’t name. They stay as they are."
        }
    }

    /// The roles it could be let give: the ones you may give, less itself.
    public static func giveable(_ roster: AtGroupRoster?, assignable: AtGroupAssignable, role: String?) -> [AtGroupRole] {
        (roster?.roles ?? []).filter { $0.id != role && assignable.contains($0.id) }
    }

    /// `name` as typed.
    public static func roleSaved(_ name: String, isNew: Bool) -> String {
        "\(JSText.trim(name)) \(isNew ? "is a role now." : "is saved.")"
    }

    /// A role or a rule taken away.
    public static func gone(_ name: String) -> String { "\(name) is gone." }

    // MARK: Rules

    public static let rules = AtGroupSheet("Rules", "Members see them in this order.", go: "Add a rule")
    public static let noRules = "No rules yet."
    public static func ruleEditor(isNew: Bool) -> AtGroupSheet {
        AtGroupSheet(isNew ? "New rule" : "Edit the rule", go: isNew ? "Add the rule" : "Save")
    }
    public static let ruleTitleLabel = "Title"
    public static let ruleTextLabel = "What it means (optional)"
    public static let removeRule = (label: "Remove this rule", busy: "Removing")
    /// Its title is also the button that opens it.
    public static let ruleOrder = AtGroupSheet("Change the order")
    /// Where a rule stands among them, as an area's trackers are read.
    public static func place(_ n: Int, of total: Int) -> String { "\(n) of \(total)" }
    public static func moved(_ title: String, to place: String) -> String { "\(title) moved to \(place)." }

    /// What the rule editor opens on. Its place isn't edited here.
    public static func ruleDraft(_ rule: AtGroupRule?) -> AtGroupRuleDraft {
        AtGroupRuleDraft(title: rule?.title ?? "", text: rule?.text ?? "")
    }

    // MARK: Inviting people

    public static func invite(_ name: String, people: Int) -> AtGroupSheet {
        AtGroupSheet("Invite people to \(name)", "An invite lets them in whoever the group lets join. They see it in an app that supports groups.",
                     go: people > 1 ? "Invite \(people) people" : "Invite", busy: "Inviting")
    }
    public static let inviteLabel = "Who to invite"

    /// `sent`: how many were written before one failed, or all of them; nil for
    /// none.
    public static func invited(_ sent: Int, of people: [PickedPerson]) -> String? {
        guard sent > 0, let first = people.first else { return nil }
        return sent == 1 ? "\(AtGroupPage.personName(displayName: first.displayName, handle: first.handle)) is invited."
            : "\(sent) people are invited."
    }

    // MARK: Invites still out

    public static let invitesOutTitle = "Invites waiting"
    public static let invitesOutLoading = "Loading the invites"
    public static let invitesOutFailed = ReadFailure(online: "Couldn’t load the invites.", offline: "Invites need a connection.")
    public static let invitesOutRefused = "Its host doesn’t list the invites it has out, or your roles don’t show them."
    public static let noInvitesOut = "No invites waiting."
    public static let takeBack = (label: "Take back", busy: "Taking back")

    public static func inviteOutRow(message: String?, displayName: String?, handle: String?) -> (title: String, subtitle: String) {
        (AtGroupPage.personName(displayName: displayName, handle: handle, nobody: "Someone"),
         message.flatMap { $0.isEmpty ? nil : $0 } ?? AtGroupPage.underName(displayName: displayName, handle: handle))
    }
    public static func takeBackSpoken(_ name: String) -> String { "Take back the invite to \(name)" }
    public static func takenBack(_ name: String) -> String { "The invite to \(name) is taken back." }
}

extension AtGroupRoleDraft {
    /// Tick or untick something it can do.
    public mutating func set(_ capability: AtGroupCapability.ID, on: Bool) {
        capabilities.removeAll { $0 == capability }
        if on { capabilities.append(capability) }
    }

    /// Let it give a role, or not; `*` for every one.
    public mutating func setGives(_ role: String, on: Bool) {
        canAssign.removeAll { $0 == role }
        if on { canAssign.append(role) }
    }

    /// It gives every role, so the rest needn't be listed.
    public var givesEvery: Bool { canAssign.contains("*") }
}
