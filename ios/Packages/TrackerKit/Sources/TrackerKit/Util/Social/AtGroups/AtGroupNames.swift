// Atmosphere Groups' names and words (`src/constants/groups.js`,
// docs/GROUPS.md): a group is an account of its own on a group host, with
// spaces under it, so every app that supports the spec shows the same one.
// These are the spec's `org.atgrp.*` names, the ids it leans on, and the words
// the screens use.

import Foundation

/// `ATGRP` and the ids beside it.
public enum AtGrp {
    // The spaces a group has, and the one each person has for invites.
    public static let meta = "org.atgrp.meta"
    public static let members = "org.atgrp.members"
    public static let inbox = "org.atgrp.inbox"

    // The records.
    public static let about = "org.atgrp.about"
    public static let config = "org.atgrp.config"
    public static let rule = "org.atgrp.rule"
    public static let labeler = "org.atgrp.labeler"
    public static let space = "org.atgrp.space"
    public static let role = "org.atgrp.role"
    public static let membership = "org.atgrp.membership"
    public static let confirmation = "org.atgrp.confirmation"
    public static let invite = "org.atgrp.invite"
    public static let declaration = "org.atgrp.declaration"

    /// The space policy a group host implements.
    public static let policy = "org.atgrp.policy"

    // The spec's methods.
    public static let requestJoin = "org.atgrp.requestJoin"
    public static let cancelJoinRequest = "org.atgrp.cancelJoinRequest"
    public static let leaveGroup = "org.atgrp.leaveGroup"
    public static let listJoinRequests = "org.atgrp.listJoinRequests"
    public static let denyJoinRequest = "org.atgrp.denyJoinRequest"

    // group-host's own, outside the spec: another host may not have them.
    public static let createGroup = "org.atgrp.internal.createGroup"
    public static let getJoinRequest = "org.atgrp.internal.getJoinRequest"
    public static let getGroup = "org.atgrp.internal.getGroup"
    public static let listInvites = "org.atgrp.internal.listInvites"
    public static let declineInvite = "org.atgrp.internal.declineInvite"
    public static let deleteGroup = "org.atgrp.internal.deleteGroup"
    public static let getActorInvites = "org.atgrp.internal.getActorInvites"

    /// `PERMISSION_SETS`: the spec's sets, as a role's permissions name them.
    public enum PermissionSet {
        public static let admin = "include:org.atgrp.authManageAdmin"
        public static let basic = "include:org.atgrp.authManageBasic"
        public static let members = "include:org.atgrp.authManageMembers"
        public static let moderate = "include:org.atgrp.authModerate"
    }

    /// The two roles every host makes (spec §7).
    public static let adminRole = "admin"
    public static let memberRole = "member"

    /// `TRACKER_SPACE_TYPE`: the app's space inside a group is the type a
    /// circle's is, under the group's DID.
    public static var trackerSpaceType: String { SpaceType.group.nsid }

    public static let nameMax = 64
    public static let descriptionMax = 2000
    public static let messageMax = 2000

    /// `ROLE_ID_RE`, `/^[a-z-]{3,64}$/`.
    public static func isRoleId(_ s: String) -> Bool {
        (3...64).contains(s.utf8.count) && s.utf8.allSatisfy { isLower($0) || $0 == UInt8(ascii: "-") }
    }

    /// `ADDRESS_RE`, `/^[a-z0-9]([a-z0-9-]{1,61}[a-z0-9])?$/`: one label under
    /// the host's domain.
    public static func isAddress(_ s: String) -> Bool {
        func ends(_ b: UInt8?) -> Bool { b.map { isLower($0) || isDigit($0) } ?? false }
        let bytes = Array(s.utf8)
        guard bytes.count == 1 || (3...63).contains(bytes.count) else { return false }
        return ends(bytes.first) && ends(bytes.last) && bytes.allSatisfy { ends($0) || $0 == UInt8(ascii: "-") }
    }

    static func isLower(_ b: UInt8) -> Bool { (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(b) }
    static func isUpper(_ b: UInt8) -> Bool { (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(b) }
    static func isDigit(_ b: UInt8) -> Bool { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(b) }
}

/// `JOIN_POLICIES` and `GROUP_COPY.joinPolicy`. One the app doesn't know is
/// kept as text (`AtGroupProfile.Config`).
public enum AtGroupJoinPolicy: String, CaseIterable, Sendable, Hashable {
    case open, approval, invite

    public var label: String {
        switch self {
        case .open: "Anyone can join"
        case .approval: "People ask, and an admin lets them in"
        case .invite: "Only people it invites"
        }
    }

    public var short: String {
        switch self {
        case .open: "Open to join"
        case .approval: "Ask to join"
        case .invite: "Invite only"
        }
    }
}

/// `GROUP_COPY`: what New group makes, a group or a circle, and the beta line.
public enum AtGroupCopy {
    public static let kindAsk = "What are you making?"
    public static let kindGroup = "A group"
    public static let kindGroupSub =
        "Has its own name, members and roles. Other apps that support Atmosphere Groups show it too."
    public static let kindPrivate = "A circle"
    public static let kindPrivateSub = "Just the people you add. Other group apps don’t show it."
    public static let beta = "Atmosphere Groups is still in beta, and parts of it may change."
}
