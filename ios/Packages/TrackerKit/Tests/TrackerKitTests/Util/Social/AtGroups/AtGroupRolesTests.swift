// Editing a group's roles and rules: checks 18 to 21 of
// `scripts/check-atgroups.mjs`, and what node prints for the odd ones.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupRolesTests {
    private typealias B = AtGroupsBench
    private static let admit = "space:org.atgrp.members?action=create&collection=org.atgrp.membership&skey=self"

    @Test func capabilities() {
        let permissions = ["include:org.atgrp.authManageBasic", Self.admit, "rpc:com.example.thing"]
        let (ids, other) = AtGroups.capabilities(in: permissions)
        #expect(ids == [.basic, .admit], "params in any order still name the grant")
        #expect(other == ["rpc:com.example.thing"])
        #expect(AtGroups.roleSummary(permissions) == "Edit its profile and rules, let people in and one more permission")
        #expect(AtGroups.roleSummary(["include:org.atgrp.authManageAdmin"]) == "Runs the group")
        #expect(AtGroups.roleSummary([]) == "Takes part")
        let rec = AtGroups.roleRecord(AtGroupRoleDraft(displayName: " Pace setter ", capabilities: [.admit, .invite], other: other,
                                                       canAssign: ["member", "Bad Id"]))
        #expect(rec["displayName"] == "Pace setter")
        #expect(rec["permissions"]?.arrayValue?.contains("rpc:com.example.thing") == true, "a permission the app doesn't name survives an edit")
        #expect(rec["canAssign"] == ["member"], "only valid role ids")
    }

    @Test func oddCapabilities() {
        let basic = AtGrp.PermissionSet.basic
        let twice = AtGroups.capabilities(in: [basic, basic, "a:b", "a:b", "space:*?manage=delete&manage=create", "space:*", "x"])
        #expect(twice.ids == [.basic, .spaces] && twice.other == ["a:b", "a:b", "space:*", "x"])
        let encoded = AtGroups.capabilities(in: ["space:*?manage=update", "space:org.atgrp.inbox?authority=%2A&skey=self"
            + "&collection=org.atgrp.invite&action=read_self&action=create&action=update&action=delete"])
        #expect(encoded.ids == [.configure, .invite] && encoded.other.isEmpty)
    }

    @Test(arguments: [
        (["x"], "One more permission"), (["x", "y"], "2 more permissions"),
        (["space:*?manage=update"], "Change who can use each space"),
        (["include:org.atgrp.authManageMembers", "include:org.atgrp.authManageBasic", "space:*?manage=update"],
         "Edit its profile and rules, manage members and change who can use each space"),
        (["include:org.atgrp.authManageBasic", "x", "y"], "Edit its profile and rules and 2 more permissions"),
    ]) func summaries(_ permissions: [String], _ words: String) {
        #expect(AtGroups.roleSummary(permissions) == words)
    }

    /// Every capability, as `ROLE_CAPABILITIES` has it.
    @Test func offered() {
        #expect(AtGroupCapability.all.map(\.id) == AtGroupCapability.ID.allCases)
        #expect(AtGroupCapability.all.map(\.label) == [
            "Run the group", "Edit its profile and rules", "Manage members", "Moderate", "Let people in", "Invite people",
            "Set up and remove spaces", "Change who can use each space",
        ])
        #expect(AtGroupCapability.all.compactMap(\.sub) == [
            "Everything below that the group’s own records hold: its settings, roles, rules and who can join.",
            "Let people in, invite them, change their roles and remove them.",
            "Label content, remove members and review reports, in the group host’s own tools.",
            "Tracking in this app, and spaces other apps use.",
        ])
        #expect(AtGroups.capabilities(in: AtGroupCapability.all.map(\.permission)).ids == AtGroupCapability.ID.allCases)
    }

    @Test func roles() {
        let roster = AtGroupRoster(roles: ["admin", "member", "pace-setter"].map { AtGroupRole(id: $0) },
                                   members: [AtGroupMember(did: B.MIRA, roles: ["member", "pace-setter"])])
        #expect(AtGroups.roleId(from: "Pace setter") == "pace-setter" && AtGroups.roleId(from: "Café crew!") == "cafe-crew")
        func problem(_ name: String, isNew: Bool = true) -> AtGroupProblem? {
            AtGroups.roleProblem(AtGroupRoleDraft(displayName: name), roster: roster, isNew: isNew)
        }
        #expect(problem("Pace setter") == AtGroupProblem(field: "name", message: "There’s a role with that name already."))
        #expect(problem("Ok") == AtGroupProblem(field: "name", message: "A role’s name needs at least 3 letters."))
        #expect(problem(" ") == AtGroupProblem(field: "name", message: "Give the role a name."))
        #expect(problem("Lead") == nil)
        #expect(problem("Ok", isNew: false) == nil, "an old one keeps its id")
        #expect(AtGroups.roleDeleteProblem(roster, role: "member") == "Everyone in the group has the member role, so it stays.")
        #expect(AtGroups.roleDeleteProblem(roster, role: "pace-setter") == "One person has this role. Take it off them first.")
        #expect(AtGroups.roleDeleteProblem(roster, role: "admin") == nil && AtGroups.roleDeleteProblem(nil, role: "admin") == nil)
        let two = AtGroupRoster(members: [B.ME, B.MIRA].map { AtGroupMember(did: $0, roles: ["pacer"]) })
        #expect(AtGroups.roleDeleteProblem(two, role: "pacer") == "2 people have this role. Take it off them first.")
    }

    @Test(arguments: [
        ("ﬁt Club", "fit-club"), ("Ünïcode ÇA", "unicode-ca"), ("12 Mile", "mile"), ("  --a--b--", "a-b"), ("日本語", ""),
        ("İstanbul", "istanbul"), (String(repeating: "A", count: 70), String(repeating: "a", count: 64)),
        (String(repeating: "a", count: 63) + " b", String(repeating: "a", count: 63)),
    ]) func ids(_ name: String, _ id: String) {
        #expect(AtGroups.roleId(from: name) == id)
    }

    @Test func grantable() {
        func mine(_ permissions: [String], did: String = B.ME, hostSays: [String]? = nil) -> [AtGroupCapability.ID] {
            AtGroups.grantable(roster: B.holding(permissions), did: did, hostSays: hostSays)
        }
        let admin = AtGrp.PermissionSet.admin
        #expect(mine([admin]) == [.admin, .basic, .members, .moderate, .admit, .invite],
                "the admin set covers what is inside it, not space management")
        #expect(mine([admin, "space:*?manage=delete&manage=create"]) == [.admin, .basic, .members, .moderate, .admit, .invite, .spaces])
        #expect(mine([AtGrp.PermissionSet.basic]) == [.basic])
        #expect(mine([admin], hostSays: [AtGrp.PermissionSet.basic, "space:*?manage=update"]) == [.basic, .configure], "the host's word settles it")
        #expect(mine([admin], hostSays: []) == [])
        #expect(mine([], hostSays: [admin]) == [.admin])
        #expect(mine([admin], did: B.MIRA) == [], "not a member: nothing")
        #expect(AtGroups.grantable(roster: nil, did: B.ME, hostSays: nil) == [])
    }

    @Test func rules() {
        #expect(AtGroups.ruleProblem(AtGroupRuleDraft(title: " ")) == AtGroupProblem(field: "title", message: "Give the rule a title."))
        #expect(AtGroups.ruleProblem(AtGroupRuleDraft(title: "Be kind")) == nil)
    }

    @Test func theirOrder() {
        func order(_ orders: [Int?], _ rkeys: [String]) -> (list: [String], writes: [String]) {
            let rules = zip(["a", "b", "c"], orders).map { AtGroupRule(rkey: $0, title: $0, order: $1) }
            return (AtGroups.inOrder(rules, by: rkeys).map(\.rkey), AtGroups.order(rules, by: rkeys).map { "\($0.rule.rkey)\($0.order)" })
        }
        #expect(order([0, 1, 2], ["c", "a", "b"]) == (["c", "a", "b"], ["c0", "a1", "b2"]))
        #expect(order([0, 1, 2], ["b", "a", "c"]) == (["b", "a", "c"], ["b0", "a1"]), "only those whose place changes")
        #expect(order([0, 1, 2], ["a", "b", "c"]) == (["a", "b", "c"], []) && order([0, 1, 2], []) == (["a", "b", "c"], []))
        #expect(order([0, 1, 2], ["c"]) == (["c", "a", "b"], ["c0", "a1", "b2"]), "one it doesn’t name comes after, as it stood")
        #expect(order([0, 1, 2], ["x", "b", "x", "a", "b", "c"]) == (["b", "a", "c"], ["b0", "a1"]), "no rule’s key, and one twice")
        #expect(order([nil, nil], ["b", "a"]) == (["b", "a"], ["b0", "a1"]), "rules without a place get one")
        #expect(order([5, 6, 7], ["b", "a", "c"]) == (["b", "a", "c"], ["b0", "a1", "c2"]))

        func stand(_ orders: [Int?], _ rkeys: [String]) -> Bool {
            AtGroups.stand(zip(["a", "b", "c"], orders).map { AtGroupRule(rkey: $0, title: $0, order: $1) }, in: rkeys)
        }
        #expect(stand([0, 1, 2], ["a", "b", "c"]) && stand([5, 7, nil], ["a", "x"]) && stand([nil, nil, nil], []))
        #expect(!stand([0, 1, 2], ["b"]) && !stand([0, 0, 2], ["a", "b", "c"]), "two with one number stand by their keys alone")
    }
}
