// What someone's roles let them do in a group
// (`src/utils/atgroups.js#abilitiesOf`), read the way the group's host reads
// them: a union over their roles, with nothing that takes away. It is a guess
// at what to offer: the host checks each write against the roles they have
// then, and has the last word.

import Foundation

/// One permission on a role, `resource:target?params` (`parsePermission`).
struct AtGroupPermission: Sendable {
    let resource: String
    let target: String
    let params: [(name: String, value: String)]

    init?(_ text: String) {
        let bytes = Substring(text).utf8
        guard let colon = bytes.firstIndex(of: UInt8(ascii: ":")) else { return nil }
        let rest = bytes[bytes.index(after: colon)...]
        let query = rest.firstIndex(of: UInt8(ascii: "?"))
        resource = String(decoding: bytes[..<colon], as: UTF8.self)
        target = String(decoding: rest[..<(query ?? rest.endIndex)], as: UTF8.self)
        params = query.map {
            FormURLEncoding.decodeForm(String(decoding: rest[rest.index(after: $0)...], as: UTF8.self))
        }?.map { (name: $0.0, value: $0.1) } ?? []
    }

    private func all(_ name: String) -> [String] {
        params.filter { $0.name == name }.map(\.value)
    }

    private func isSpace(_ type: String) -> Bool {
        resource == "space" && (target == type || target == "*")
    }

    /// `DEFAULT_COLLECTIONS`: what a permission that names no collection covers.
    private static let defaults = [
        AtGrp.meta: [AtGrp.about, AtGrp.config],
        AtGrp.members: [AtGrp.membership, AtGrp.role, AtGrp.rule, AtGrp.labeler],
    ]

    /// `grantsWrite`: no `action` is every action.
    func writes(_ collection: String, in type: String, _ action: String) -> Bool {
        guard isSpace(type) else { return false }
        let collections = all("collection"), actions = all("action")
        return (collections.isEmpty ? Self.defaults[type, default: []].contains(collection)
                                    : collections.contains(collection) || collections.contains("*"))
            && (actions.isEmpty || actions.contains(action))
    }

    /// `grantsManage`: `op` on spaces of `type` themselves.
    func manages(_ op: String, _ type: String) -> Bool {
        isSpace(type) && all("manage").contains(op)
    }

    /// `normalPermission`: its params in one order, so two spellings of one
    /// grant are the same text.
    static func normal(_ text: String?) -> String {
        guard let text, let p = AtGroupPermission(text) else { return text ?? "" }
        let params = p.params.map { "\($0.name)=\($0.value)" }.stableSorted { jsLocaleCompare($0, $1) < 0 }
        return "\(p.resource):\(p.target)" + (params.isEmpty ? "" : "?" + params.joined(separator: "&"))
    }

    /// `hasSet`: one of the spec's sets, with or without params.
    static func has(_ set: String, in permissions: [String]) -> Bool {
        permissions.contains { JSText.utf8Equal($0, set) || $0.utf8.starts(with: "\(set)?".utf8) }
    }
}

/// The roles someone may give or take away.
public enum AtGroupAssignable: Sendable, Hashable {
    /// `*`: every role, those made later too.
    case all
    case ids([String])

    public func contains(_ role: String) -> Bool {
        switch self {
        case .all: true
        case .ids(let ids): ids.contains(role)
        }
    }

    var isEmpty: Bool { self == .ids([]) }
}

public struct AtGroupAbilities: Sendable, Hashable {
    public var admin: Bool
    public var editProfile: Bool
    public var editJoinPolicy: Bool
    public var editRules: Bool
    public var editRoles: Bool
    /// Who reads its profile: the meta space's policy.
    public var editVisibility: Bool
    /// Which roles take part in its tracking. Not part of being an admin.
    public var configureTracking: Bool
    public var deleteGroup: Bool
    public var admit: Bool
    public var invite: Bool
    public var assignRoles: Bool
    public var remove: Bool
    /// Set tracking up. Not part of being an admin either.
    public var createSpace: Bool
    public var assignable: AtGroupAssignable

    public init(admin: Bool = false, editProfile: Bool = false, editJoinPolicy: Bool = false, editRules: Bool = false,
                editRoles: Bool = false, editVisibility: Bool = false, configureTracking: Bool = false,
                deleteGroup: Bool = false, admit: Bool = false, invite: Bool = false, assignRoles: Bool = false,
                remove: Bool = false, createSpace: Bool = false, assignable: AtGroupAssignable = .ids([])) {
        self.admin = admin
        self.editProfile = editProfile
        self.editJoinPolicy = editJoinPolicy
        self.editRules = editRules
        self.editRoles = editRoles
        self.editVisibility = editVisibility
        self.configureTracking = configureTracking
        self.deleteGroup = deleteGroup
        self.admit = admit
        self.invite = invite
        self.assignRoles = assignRoles
        self.remove = remove
        self.createSpace = createSpace
        self.assignable = assignable
    }

    public static let nothing = AtGroupAbilities()

    /// The group's own account may do everything.
    public static let everything = AtGroupAbilities(
        admin: true, editProfile: true, editJoinPolicy: true, editRules: true, editRoles: true, editVisibility: true,
        configureTracking: true, deleteGroup: true, admit: true, invite: true, assignRoles: true, remove: true,
        createSpace: true, assignable: .all)

    /// `abilitiesOf`.
    public init(roster: AtGroupRoster?, did: String?, group: String?) {
        if let did, let group, !did.isEmpty, JSText.utf8Equal(did, group) {
            self = .everything
            return
        }
        let roles = roster?.held(by: did) ?? []
        let permissions = roles.flatMap(\.permissions)
        let parsed = permissions.compactMap(AtGroupPermission.init)
        func has(_ set: String) -> Bool { AtGroupPermission.has(set, in: permissions) }
        func write(_ collection: String, in type: String, _ action: String) -> Bool {
            parsed.contains { $0.writes(collection, in: type, action) }
        }
        func manage(_ op: String, _ type: String) -> Bool { parsed.contains { $0.manages(op, type) } }

        let admin = has(AtGrp.PermissionSet.admin)
        let basic = admin || has(AtGrp.PermissionSet.basic)
        let members = admin || has(AtGrp.PermissionSet.members)
        let canAssign = roles.flatMap(\.canAssign)
        let assignable: AtGroupAssignable = canAssign.contains("*") ? .all : .ids(AtGroups.unique(canAssign))
        self.init(
            admin: admin,
            editProfile: basic || write(AtGrp.about, in: AtGrp.meta, "update"),
            editJoinPolicy: admin || write(AtGrp.config, in: AtGrp.meta, "update"),
            editRules: basic || write(AtGrp.rule, in: AtGrp.members, "create"),
            editRoles: admin || write(AtGrp.role, in: AtGrp.members, "update"),
            editVisibility: admin || manage("update", AtGrp.meta),
            configureTracking: manage("update", AtGrp.trackerSpaceType),
            deleteGroup: admin,
            admit: members || write(AtGrp.membership, in: AtGrp.members, "create"),
            invite: members || write(AtGrp.invite, in: AtGrp.inbox, "create"),
            assignRoles: (members || write(AtGrp.membership, in: AtGrp.members, "update")) && !assignable.isEmpty,
            remove: members || has(AtGrp.PermissionSet.moderate)
                || write(AtGrp.membership, in: AtGrp.members, "delete"),
            createSpace: manage("create", AtGrp.trackerSpaceType),
            assignable: assignable)
    }

    /// `managesAnything`: something here calls for signing in as the group.
    public var managesAnything: Bool {
        admin || editProfile || editJoinPolicy || editRules || editRoles || editVisibility || configureTracking
            || admit || invite || assignRoles || remove || createSpace
    }

    /// `canEditRole`: changing what a role allows takes the right to give it.
    public func canEditRole(_ id: String) -> Bool {
        editRoles && assignable.contains(id)
    }

    /// `canRemove`: putting someone out takes the right to take away every role
    /// they hold.
    public func canRemove(_ member: AtGroupMember?) -> Bool {
        guard remove, let member else { return false }
        return member.roles.allSatisfy(assignable.contains)
    }
}

extension AtGroupRoster {
    /// `heldRoles`: the roles this member has, those the group still has.
    func held(by did: String?) -> [AtGroupRole] {
        (member(did)?.roles ?? []).compactMap(role)
    }
}

extension AtGroups {
    /// `canChangeRoles`: every role given or taken away is one they may
    /// assign, and `member` never comes off.
    public static func canChangeRoles(_ assignable: AtGroupAssignable, from: [String], to: [String]) -> Bool {
        if from.contains(AtGrp.memberRole), !to.contains(AtGrp.memberRole) { return false }
        return (from.filter { !to.contains($0) } + to.filter { !from.contains($0) }).allSatisfy(assignable.contains)
    }

    /// `[...new Set(list)]`.
    static func unique(_ list: [String]) -> [String] {
        var seen = Set<Data>()
        return list.filter { seen.insert(Data($0.utf8)).inserted }
    }
}
