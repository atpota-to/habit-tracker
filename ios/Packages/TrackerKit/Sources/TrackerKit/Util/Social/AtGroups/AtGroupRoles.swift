// A group's roles and rules, as they are edited (`src/utils/atgroups.js`): what
// a role can let its holders do, in words; what may be given away; and what a
// draft lacks before it can be saved.

import Foundation

/// `ROLE_CAPABILITIES`: the things a role can allow, each one permission as
/// group-host reads it, or one of the spec's sets. The role editor offers
/// these; any other permission a role has is kept as it is.
public struct AtGroupCapability: Sendable, Hashable, Identifiable {
    public enum ID: String, CaseIterable, Sendable, Hashable {
        case admin, basic, members, moderate, admit, invite, spaces, configure
    }

    public let id: ID
    public let permission: String
    public let label: String
    public let sub: String?

    public static let all = [
        AtGroupCapability(.admin, AtGrp.PermissionSet.admin, "Run the group",
                          "Everything below that the group’s own records hold: its settings, roles, rules and who can join."),
        AtGroupCapability(.basic, AtGrp.PermissionSet.basic, "Edit its profile and rules"),
        AtGroupCapability(.members, AtGrp.PermissionSet.members, "Manage members",
                          "Let people in, invite them, change their roles and remove them."),
        AtGroupCapability(.moderate, AtGrp.PermissionSet.moderate, "Moderate",
                          "Label content, remove members and review reports, in the group host’s own tools."),
        AtGroupCapability(.admit,
                          "space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create",
                          "Let people in"),
        AtGroupCapability(.invite,
                          "space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete",
                          "Invite people"),
        AtGroupCapability(.spaces, "space:*?manage=create&manage=delete", "Set up and remove spaces",
                          "Tracking in this app, and spaces other apps use."),
        AtGroupCapability(.configure, "space:*?manage=update", "Change who can use each space"),
    ]

    private init(_ id: ID, _ permission: String, _ label: String, _ sub: String? = nil) {
        self.id = id
        self.permission = permission
        self.label = label
        self.sub = sub
    }
}

public struct AtGroupRoleDraft: Sendable, Hashable {
    public var displayName: String
    public var description: String
    public var isDefault: Bool
    public var capabilities: [AtGroupCapability.ID]
    /// The permissions it has that the app doesn't name.
    public var other: [String]
    /// The roles its holders may give: ids, or `*`.
    public var canAssign: [String]

    public init(displayName: String = "", description: String = "", isDefault: Bool = false,
                capabilities: [AtGroupCapability.ID] = [], other: [String] = [], canAssign: [String] = []) {
        self.displayName = displayName
        self.description = description
        self.isDefault = isDefault
        self.capabilities = capabilities
        self.other = other
        self.canAssign = canAssign
    }
}

public struct AtGroupRuleDraft: Sendable, Hashable {
    public var title: String
    public var text: String
    public var order: Int?

    public init(title: String = "", text: String = "", order: Int? = nil) {
        self.title = title
        self.text = text
        self.order = order
    }
}

/// What a draft lacks, and the field to go to.
public struct AtGroupProblem: Sendable, Hashable {
    public var field: String
    public var message: String

    public init(field: String, message: String) {
        self.field = field
        self.message = message
    }
}

extension AtGroups {
    // MARK: What a role allows

    /// `capabilitiesOf`: those the app names, in the order the role has them,
    /// and the rest as they are.
    public static func capabilities(in permissions: [String]) -> (ids: [AtGroupCapability.ID], other: [String]) {
        var ids: [AtGroupCapability.ID] = [], other: [String] = []
        for permission in permissions {
            let normal = AtGroupPermission.normal(permission)
            if let known = AtGroupCapability.all.first(where: { JSText.utf8Equal(AtGroupPermission.normal($0.permission), normal) }) {
                if !ids.contains(known.id) { ids.append(known.id) }
            } else {
                other.append(permission)
            }
        }
        return (ids, other)
    }

    /// `grantableCapabilities`: what this person may put on a role. `hostSays`
    /// is the host's own list (`viewer.grantable`), which settles it. Without
    /// one it is what their roles hold as written, and for an admin what is
    /// inside the admin set.
    public static func grantable(roster: AtGroupRoster?, did: String?,
                                 hostSays: [String]?) -> [AtGroupCapability.ID] {
        let permissions = hostSays ?? (roster?.held(by: did) ?? []).flatMap(\.permissions)
        let held = permissions.map(AtGroupPermission.normal)
        let admin = hostSays == nil && AtGroupPermission.has(AtGrp.PermissionSet.admin, in: permissions)
        let inside: Set<AtGroupCapability.ID> = [.admin, .basic, .members, .moderate, .admit, .invite]
        return AtGroupCapability.all.filter { capability in
            let normal = AtGroupPermission.normal(capability.permission)
            return held.contains { JSText.utf8Equal($0, normal) } || admin && inside.contains(capability.id)
        }.map(\.id)
    }

    /// `roleSummary`: "Edit its profile and rules, let people in and one more permission".
    public static func roleSummary(_ permissions: [String]) -> String {
        let (ids, other) = capabilities(in: permissions)
        if ids.contains(.admin) { return "Runs the group" }
        var words = AtGroupCapability.all.filter { ids.contains($0.id) }.map(\.label)
        for i in words.indices.dropFirst() { words[i] = initial(words[i]) { $0.lowercased() } }
        if !other.isEmpty { words.append(other.count == 1 ? "one more permission" : "\(other.count) more permissions") }
        guard let last = words.popLast() else { return "Takes part" }
        return words.isEmpty ? initial(last) { $0.uppercased() } : "\(words.joined(separator: ", ")) and \(last)"
    }

    private static func initial(_ s: String, _ change: (String) -> String) -> String {
        change(String(s.prefix(1))) + s.dropFirst()
    }

    // MARK: Drafts

    /// `roleDeleteProblem`: why a role can't go, or nil: nobody may still have
    /// it, and `member` stays.
    public static func roleDeleteProblem(_ roster: AtGroupRoster?, role: String) -> String? {
        if role == AtGrp.memberRole { return "Everyone in the group has the member role, so it stays." }
        switch (roster?.members ?? []).count(where: { $0.roles.contains(role) }) {
        case 0: return nil
        case 1: return "One person has this role. Take it off them first."
        case let n: return "\(n) people have this role. Take it off them first."
        }
    }

    /// `roleIdFrom`: "Pace setter" is "pace-setter".
    public static func roleId(from name: String?) -> String {
        slug(name, max: 64, keepsDigits: false)
    }

    /// `roleProblem`. `isNew`: the id its name makes must be free, and long enough.
    public static func roleProblem(_ draft: AtGroupRoleDraft, roster: AtGroupRoster?, isNew: Bool) -> AtGroupProblem? {
        func name(_ message: String) -> AtGroupProblem { AtGroupProblem(field: "name", message: message) }
        let typed = JSText.trim(draft.displayName)
        if typed.isEmpty { return name("Give the role a name.") }
        guard isNew else { return nil }
        let id = roleId(from: typed)
        if !AtGrp.isRoleId(id) { return name("A role’s name needs at least 3 letters.") }
        return roster?.role(id) == nil ? nil : name(roleTaken)
    }

    static let roleTaken = "There’s a role with that name already."
    static let requestGone = "That request is gone."

    /// `ruleProblem`.
    public static func ruleProblem(_ draft: AtGroupRuleDraft) -> AtGroupProblem? {
        JSText.trim(draft.title).isEmpty ? AtGroupProblem(field: "title", message: "Give the rule a title.") : nil
    }

    /// `rulesInOrder`: the rules as `rkeys` order them. Those they don't name
    /// come after the others, as they stood; a key of no rule is passed over.
    static func inOrder(_ rules: [AtGroupRule], by rkeys: [String]) -> [AtGroupRule] {
        let places = Dictionary(zip(rkeys, rkeys.indices)) { first, _ in first }
        return rules.stableSorted { places[$0.rkey] ?? .max < places[$1.rkey] ?? .max }
    }

    /// They stand in that order already, whatever their numbers. Not where two
    /// have the same one, as an order stopped half way may leave them: only
    /// their keys put those in order, and no other app has to go by them.
    static func stand(_ rules: [AtGroupRule], in rkeys: [String]) -> Bool {
        inOrder(rules, by: rkeys).map(\.rkey) == rules.map(\.rkey)
            && zip(rules, rules.dropFirst()).allSatisfy { $0.order == nil || $0.order != $1.order }
    }

    /// `orderRules`: the rules that order makes to write again, only those whose
    /// number changes.
    public static func order(_ rules: [AtGroupRule], by rkeys: [String]) -> [(rule: AtGroupRule, order: Int)] {
        inOrder(rules, by: rkeys).enumerated().filter { $0.element.order != $0.offset }.map { (rule: $0.element, order: $0.offset) }
    }

    // MARK: Over what someone else changed

    /// A list as it is now, with what was changed here of it: `before` as it was
    /// shown, `after` as it was left.
    static func merged<T: Equatable>(_ now: [T], from before: [T], to after: [T]) -> [T] {
        now.filter { !before.contains($0) || after.contains($0) } + after.filter { !before.contains($0) && !now.contains($0) }
    }

    /// A role as it is now, with what its editor changed: `opened` is the draft
    /// it started from.
    static func merged(_ draft: AtGroupRoleDraft, over role: AtGroupRole, from opened: AtGroupRoleDraft) -> AtGroupRoleDraft {
        let now = AtGroupAdmin.roleDraft(role)
        return AtGroupRoleDraft(
            // One with no name of its own is shown by its id, which isn't its name.
            displayName: changed(draft.displayName, from: opened.displayName) ?? role.displayName,
            description: changed(draft.description, from: opened.description) ?? role.description,
            isDefault: draft.isDefault == opened.isDefault ? role.isDefault : draft.isDefault,
            capabilities: merged(now.capabilities, from: opened.capabilities, to: draft.capabilities),
            other: now.other, canAssign: merged(now.canAssign, from: opened.canAssign, to: draft.canAssign))
    }

    /// The same of a rule, which stays where it is now unless the draft says a
    /// place. No `opened`: its words are the draft's.
    static func merged(_ draft: AtGroupRuleDraft, over rule: AtGroupRule, from opened: AtGroupRuleDraft?) -> AtGroupRuleDraft {
        AtGroupRuleDraft(title: opened.map { changed(draft.title, from: $0.title) ?? rule.title } ?? draft.title,
                         text: opened.map { changed(draft.text, from: $0.text) ?? rule.text } ?? draft.text,
                         order: draft.order ?? rule.order)
    }

    /// What was typed, or nil where that is what was there.
    static func changed(_ typed: String, from before: String) -> String? {
        JSText.utf8Equal(typed, before) ? nil : typed
    }

    /// A new rule's draft, after all the others: their places may have gaps.
    static func atTheEnd(_ draft: AtGroupRuleDraft, of rules: [AtGroupRule]) -> AtGroupRuleDraft {
        let last = rules.compactMap(\.order).max() ?? -1
        var draft = draft
        draft.order = draft.order ?? max(rules.count, last < Int.max ? last + 1 : last)
        return draft
    }

    /// The fold `roleIdFrom` and `suggestAddress` share: no accents, lower
    /// case, each run of anything else one hyphen, none at either end.
    static func slug(_ name: String?, max: Int, keepsDigits: Bool) -> String {
        var plain = String.UnicodeScalarView()
        for scalar in (name ?? "").decomposedStringWithCompatibilityMapping.unicodeScalars
        where !(0x300...0x36F).contains(scalar.value) { plain.append(scalar) }
        var out: [UInt8] = []
        for byte in GoalText.jsLowerCase(String(plain)).utf8 {
            if AtGrp.isLower(byte) || keepsDigits && AtGrp.isDigit(byte) {
                out.append(byte)
            } else if let last = out.last, last != UInt8(ascii: "-") {
                out.append(UInt8(ascii: "-"))
            }
        }
        out = Array(out.prefix(max))
        while out.last == UInt8(ascii: "-") { out.removeLast() }
        return String(decoding: out, as: UTF8.self)
    }
}
