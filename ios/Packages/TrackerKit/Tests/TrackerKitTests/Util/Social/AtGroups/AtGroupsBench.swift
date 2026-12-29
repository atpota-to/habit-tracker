// The Atmosphere Group suites' fixtures: `scripts/check-atgroups.mjs`' group,
// its four roles and its roster's records, as they are there. A helper, not a
// suite.

import Foundation
import Testing
@testable import TrackerKit

enum AtGroupsBench {
    static let G = "did:plc:crew"
    static let ME = "did:plc:me"
    static let MIRA = "did:plc:mira"
    static let JONAS = "did:plc:jonas"
    static let MEMBERS = "at:space/did:plc:crew/org.atgrp.members/self"
    static let META = "at:space/did:plc:crew/org.atgrp.meta/self"
    static let INBOX = "at:space/did:plc:me/org.atgrp.inbox/self"
    static let TRACKERS = "at:space/did:plc:crew/app.ethogram.group/3k1"

    static func rec(_ did: String, _ collection: String, _ rkey: String, _ value: JSONValue?, space: String = MEMBERS) -> SpaceReadRecord {
        SpaceReadRecord(did: did, collection: collection, rkey: rkey, uri: "\(space)/\(did)/\(collection)/\(rkey)", value: value)
    }

    static func at(_ iso: String) -> Date { JSDate.parse(iso, cal: JSCalendar(timeZone: .gmt))! }

    static let ROLES = [
        rec(G, AtGrp.role, "admin", ["permissions": ["include:org.atgrp.authManageAdmin", "space:*?manage=create&manage=delete"], "canAssign": ["*"]]),
        rec(G, AtGrp.role, "member", ["default": true, "permissions": []]),
        rec(G, AtGrp.role, "pacer", ["displayName": "Pace setter", "permissions": [
            "space:org.atgrp.members?skey=self&collection=org.atgrp.membership&action=create",
            "space:org.atgrp.inbox?authority=*&skey=self&collection=org.atgrp.invite&action=read_self&action=create",
        ], "canAssign": ["member"]]),
        rec(G, AtGrp.role, "x", ["permissions": ["include:org.atgrp.authManageAdmin"]]),
    ]

    static let roster = AtGroupRoster(records: ROLES + [
        rec(G, AtGrp.membership, ME, ["roles": ["member", "admin"], "createdAt": "2026-11-01T00:00:00Z"]),
        rec(G, AtGrp.membership, MIRA, ["roles": ["member", "pacer"], "createdAt": "2026-11-02T00:00:00Z"]),
        rec(G, AtGrp.membership, JONAS, ["roles": ["member"], "createdAt": "2026-11-03T00:00:00Z"]),
        rec(MIRA, AtGrp.membership, "did:plc:sneaky", ["roles": ["admin"]]),
        rec(ME, AtGrp.confirmation, "self", ["createdAt": "2026-11-01T00:00:00Z"]),
        rec(MIRA, AtGrp.confirmation, "self", ["createdAt": "2026-11-02T00:00:00Z"]),
        rec("did:plc:gone", AtGrp.confirmation, "self", ["createdAt": "2026-10-01T00:00:00Z"]),
        rec(G, AtGrp.space, "3k1", ["space": "at:space/did:plc:crew/app.ethogram.group/3k1", "createdAt": "2026-11-01T00:00:00Z"]),
        rec(G, AtGrp.space, "3k0", ["space": "at:space/did:plc:crew/com.example.forum/general", "createdAt": "2026-10-01T00:00:00Z"]),
        rec(G, AtGrp.space, "3k2", ["space": "at:space/did:plc:other/app.ethogram.group/3k2", "createdAt": "2026-09-01T00:00:00Z"]),
        rec(G, AtGrp.rule, "r2", ["title": "Log honestly", "text": "Only miles you ran.", "order": 2]),
        rec(G, AtGrp.rule, "r1", ["title": "Be kind", "text": "", "order": 1]),
        rec(G, AtGrp.rule, "r3", ["title": "  ", "text": "no title"]),
    ], group: G)

    /// A roster of one member, whose only role has these.
    static func holding(_ permissions: [String], canAssign: [String] = []) -> AtGroupRoster {
        AtGroupRoster(roles: [AtGroupRole(id: "runner", permissions: permissions, canAssign: canAssign)],
                      members: [AtGroupMember(did: ME, roles: ["runner", "ghost"])])
    }
}
