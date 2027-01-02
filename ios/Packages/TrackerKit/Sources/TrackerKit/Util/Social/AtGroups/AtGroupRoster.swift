// A group's roster out of a read of its members space
// (`src/utils/atgroups.js#buildRoster`): its roles, who is in it, the spaces it
// lists and its rules.
//
// What a record counts for depends on whose repo it is in. Roles, memberships,
// the list of spaces and rules count only from the group's own; a confirmation
// only from its member's own, and only beside a membership. Anyone could write
// any of them in theirs.

import Foundation

public struct AtGroupRole: Sendable, Hashable, Identifiable {
    public var id: String
    public var displayName: String
    public var description: String
    public var permissions: [String]
    /// The roles its holders may give or take: ids, or `*`.
    public var canAssign: [String]
    /// New members get it.
    public var isDefault: Bool
    /// What its record has that this app doesn't read, for a save to leave as
    /// it is. A member and a rule have the same.
    var others: JSONObject = [:]

    public init(id: String, displayName: String = "", description: String = "", permissions: [String] = [],
                canAssign: [String] = [], isDefault: Bool = false) {
        self.id = id
        self.displayName = displayName
        self.description = description
        self.permissions = permissions
        self.canAssign = canAssign
        self.isDefault = isDefault
    }

    init(id: String, read o: JSONObject) {
        self.init(id: id, displayName: AtGroups.tidy(o["displayName"]), description: AtGroups.tidy(o["description"]),
                  permissions: AtGroups.texts(o["permissions"]), canAssign: AtGroups.texts(o["canAssign"]), isDefault: o["default"] == .bool(true))
        others = AtGroups.others(in: o, but: "displayName", "description", "permissions", "canAssign", "default")
    }

    /// `roleName`.
    public var name: String { Self.name(id: id, displayName: displayName) }

    /// The name it has, else its id made readable: "pace-setter" is "Pace setter".
    public static func name(id: String, displayName: String? = nil) -> String {
        let name = JSText.trim(displayName ?? "")
        guard name.isEmpty, let first = id.unicodeScalars.first else { return name }
        // JS upper-cases one code unit, so a letter outside the BMP stays as it is.
        let initial = first.value > 0xFFFF ? String(first) : first.properties.uppercaseMapping
        return initial + String(String.UnicodeScalarView(id.unicodeScalars.dropFirst().map { $0 == "-" ? " " : $0 }))
    }
}

public struct AtGroupMember: Sendable, Hashable, Identifiable {
    public var did: String
    public var roles: [String]
    public var createdAt: String?
    /// They wrote their side of it, in their own repo. False: the group let them
    /// in and they haven't said yes. nil: nobody has asked their host, or it
    /// didn't answer, which is never told as not confirmed.
    public var isConfirmed: Bool?
    var others: JSONObject = [:]

    public var id: String { did }

    public init(did: String, roles: [String] = [AtGrp.memberRole], createdAt: String? = nil,
                isConfirmed: Bool? = false) {
        self.did = did
        self.roles = roles
        self.createdAt = createdAt
        self.isConfirmed = isConfirmed
    }
}

/// A space the group's own list names.
public struct AtGroupSpace: Sendable, Hashable {
    public var space: String
    public var type: String
    public var createdAt: String?

    public init(space: String, type: String, createdAt: String? = nil) {
        self.space = space
        self.type = type
        self.createdAt = createdAt
    }
}

public struct AtGroupRule: Sendable, Hashable, Identifiable {
    public var uri: String
    public var rkey: String
    public var title: String
    public var text: String
    public var order: Int?
    var others: JSONObject = [:]

    public var id: String { rkey }

    public init(uri: String = "", rkey: String, title: String, text: String = "", order: Int? = nil) {
        self.uri = uri
        self.rkey = rkey
        self.title = title
        self.text = text
        self.order = order
    }

    init(uri: String, rkey: String, read o: JSONObject) {
        self.init(uri: uri, rkey: rkey, title: AtGroups.tidy(o["title"]), text: AtGroups.tidy(o["text"]), order: o["order"]?.intValue)
        others = AtGroups.others(in: o, but: "title", "text", "order")
    }
}

public struct AtGroupRoster: Sendable, Hashable {
    /// `admin` first, `member` last.
    public var roles: [AtGroupRole]
    /// The confirmed first.
    public var members: [AtGroupMember]
    /// The oldest first.
    public var spaces: [AtGroupSpace]
    public var rules: [AtGroupRule]
    /// Someone's host didn't answer, so this isn't everyone.
    public var isPartial: Bool
    /// Every member was asked whether they confirmed (`membersRead`). That is
    /// one more host for each, so only a screen that shows them asks.
    public var hasAskedAll = true

    public init(roles: [AtGroupRole] = [], members: [AtGroupMember] = [], spaces: [AtGroupSpace] = [],
                rules: [AtGroupRule] = [], isPartial: Bool = false) {
        self.roles = roles
        self.members = members
        self.spaces = spaces
        self.rules = rules
        self.isPartial = isPartial
    }

    /// `buildRoster`. A DID is told by its bytes: Swift's `==` takes a letter
    /// that only looks like another for the same.
    ///
    /// - Parameters:
    ///   - asked: who was asked whether they confirmed; nil for everyone.
    ///   - unread: whose host didn't answer that.
    public init(records: [SpaceReadRecord], group: String, isPartial: Bool = false, asked: Set<String>? = nil, unread: Set<String> = []) {
        func own(_ collection: String) -> [(rkey: String, uri: String, value: JSONObject)] {
            records.filter { JSText.utf8Equal($0.did, group) && $0.collection == collection }
                .map { ($0.rkey, $0.uri, $0.value?.objectValue ?? [:]) }
        }
        func place(_ id: String) -> Int { id == AtGrp.adminRole ? 0 : id == AtGrp.memberRole ? 2 : 1 }

        let roles = own(AtGrp.role).filter { AtGrp.isRoleId($0.rkey) }.map { AtGroupRole(id: $0.rkey, read: $0.value) }.stableSorted { a, b in
            place(a.id) != place(b.id) ? place(a.id) < place(b.id) : jsLocaleCompare(a.id, b.id) < 0
        }

        let confirmed = Set(records.lazy.filter {
            $0.collection == AtGrp.confirmation && $0.rkey == "self" && AtGroups.isDID($0.did) && !JSText.utf8Equal($0.did, group)
        }.map(\.did))
        // As a JS Map: one written twice keeps its first place and its last value.
        var order: [String] = []
        var memberships: [String: AtGroupMember] = [:]
        for r in own(AtGrp.membership) where AtGroups.isDID(r.rkey) {
            if memberships[r.rkey] == nil { order.append(r.rkey) }
            let isHeard = asked?.contains(r.rkey) != false && !unread.contains(r.rkey)
            var member = AtGroupMember(did: r.rkey, roles: AtGroups.texts(r.value["roles"]), createdAt: r.value["createdAt"]?.stringValue,
                                       isConfirmed: confirmed.contains(r.rkey) ? true : isHeard ? false : nil)
            member.others = AtGroups.others(in: r.value, but: "roles", "createdAt")
            memberships[r.rkey] = member
        }
        let members = Self.confirmedFirst(order.compactMap { memberships[$0] })

        let spaces = own(AtGrp.space).compactMap { r -> AtGroupSpace? in
            guard let uri = r.value["space"]?.stringValue, let parsed = SpaceURI.parse(uri),
                  JSText.utf8Equal(parsed.authority, group) else { return nil }
            return AtGroupSpace(space: uri, type: parsed.type, createdAt: Analytics.truthyString(r.value["createdAt"]))
        }.stableSorted { jsLocaleCompare($0.createdAt ?? "", $1.createdAt ?? "") < 0 }

        let rules = own(AtGrp.rule).compactMap { r -> AtGroupRule? in
            let rule = AtGroupRule(uri: r.uri, rkey: r.rkey, read: r.value)
            return rule.title.isEmpty ? nil : rule
        }.stableSorted { a, b in
            let x = a.order ?? .max, y = b.order ?? .max
            return x != y ? x < y : jsLocaleCompare(a.rkey, b.rkey) < 0
        }
        self.init(roles: roles, members: members, spaces: spaces, rules: rules, isPartial: isPartial)
        hasAskedAll = asked == nil
    }

    private static func confirmedFirst(_ members: [AtGroupMember]) -> [AtGroupMember] {
        members.stableSorted { $0.isConfirmed == true && $1.isConfirmed != true }
    }

    /// With what was heard before (`held`) of whoever this read can't say it of.
    /// Someone who was asked and whose host didn't answer stays confirmed if
    /// they were; that they weren't may be just what changed. Where nobody, or
    /// only this account, was asked, the rest are as `held` has them, and it is
    /// partial where `held` is, or doesn't have everyone.
    func confirmed(asIn held: AtGroupRoster?) -> AtGroupRoster {
        guard let held else { return self }
        var roster = self
        for i in members.indices where members[i].isConfirmed == nil {
            let was = held.member(members[i].did)?.isConfirmed
            roster.members[i].isConfirmed = hasAskedAll && was == false ? nil : was
        }
        roster.members = Self.confirmedFirst(roster.members)
        guard !hasAskedAll, held.hasAskedAll else { return roster }
        roster.hasAskedAll = true
        roster.isPartial = held.isPartial || members.contains { held.member($0.did) == nil }
        return roster
    }

    /// `trackerSpaceOf`: the oldest of the app's own type.
    public var trackerSpace: String? {
        spaces.first { $0.type == AtGrp.trackerSpaceType }?.space
    }

    /// `memberOf`.
    public func member(_ did: String?) -> AtGroupMember? {
        did.flatMap { did in members.first { JSText.utf8Equal($0.did, did) } }
    }

    public func role(_ id: String) -> AtGroupRole? {
        roles.first { $0.id == id }
    }

    /// `rolesWords`: "Admin, Pace setter". `member` alone says nothing, so a
    /// plain member's are "".
    public func rolesWords(_ member: AtGroupMember?) -> String {
        (member?.roles ?? []).filter { $0 != AtGrp.memberRole }.map(roleName).joined(separator: ", ")
    }

    /// A role's name by its id, whether or not the group still has it.
    public func roleName(_ id: String) -> String {
        role(id)?.name ?? AtGroupRole.name(id: id)
    }

    /// Those known to have confirmed.
    public var confirmedCount: Int { members.count { $0.isConfirmed == true } }
}
