// What someone's roles let them do: checks 8 and 9 of
// `scripts/check-atgroups.mjs`, and what node prints permission by permission.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupAbilitiesTests {
    private typealias B = AtGroupsBench

    @Test func abilities() {
        let me = AtGroupAbilities(roster: B.roster, did: B.ME, group: B.G)
        #expect(me == AtGroupAbilities(admin: true, editProfile: true, editJoinPolicy: true, editRules: true, editRoles: true,
                                       editVisibility: true, configureTracking: false, deleteGroup: true, admit: true, invite: true,
                                       assignRoles: true, remove: true, createSpace: true, assignable: .all))
        let mira = AtGroupAbilities(roster: B.roster, did: B.MIRA, group: B.G)
        #expect(mira == AtGroupAbilities(admit: true, invite: true, assignable: .ids(["member"])))
        #expect(mira.managesAnything, "a pace setter can let people in")
        #expect(!AtGroupAbilities(roster: B.roster, did: B.JONAS, group: B.G).managesAnything, "a plain member manages nothing")
        #expect(AtGroupAbilities(roster: B.roster, did: B.G, group: B.G) == .everything, "the group itself may do everything")
        #expect(AtGroupAbilities(roster: B.roster, did: "did:plc:stranger", group: B.G) == .nothing)
        #expect(AtGroupAbilities(roster: nil, did: B.ME, group: B.G) == .nothing)
        #expect(AtGroupAbilities(roster: B.roster, did: nil, group: nil) == .nothing)
        #expect(!AtGroupAbilities.nothing.managesAnything && AtGroupAbilities.everything.managesAnything)
    }

    /// The names of what is allowed, in the web's order.
    private func allowed(_ a: AtGroupAbilities) -> String {
        let all: [(String, Bool)] = [
            ("admin", a.admin), ("editProfile", a.editProfile), ("editJoinPolicy", a.editJoinPolicy), ("editRules", a.editRules),
            ("editRoles", a.editRoles), ("editVisibility", a.editVisibility), ("configureTracking", a.configureTracking),
            ("deleteGroup", a.deleteGroup), ("admit", a.admit), ("invite", a.invite), ("assignRoles", a.assignRoles),
            ("remove", a.remove), ("createSpace", a.createSpace),
        ]
        return all.filter(\.1).map(\.0).joined(separator: ",")
    }

    @Test(arguments: [
        ("include:org.atgrp.authManageAdmin", "admin,editProfile,editJoinPolicy,editRules,editRoles,editVisibility,deleteGroup,admit,invite,remove"),
        ("include:org.atgrp.authManageBasic", "editProfile,editRules"),
        ("include:org.atgrp.authManageBasic?x=1", "editProfile,editRules"),
        ("include:org.atgrp.authManageMembers", "admit,invite,remove"),
        ("include:org.atgrp.authModerate", "remove"),
        ("space:*", "editProfile,editJoinPolicy,editRules,editRoles,admit,remove"),
        ("space:org.atgrp.meta?skey=self", "editProfile,editJoinPolicy"),
        ("space:org.atgrp.members?collection=*&action=create", "editRules,admit"),
        ("space:*?manage=update&manage=create", "editProfile,editJoinPolicy,editRules,editRoles,editVisibility,configureTracking,admit,remove,createSpace"),
        ("space:app.ethogram.group?manage=create", "createSpace"),
        ("space:org.atgrp.meta?manage=update", "editProfile,editJoinPolicy,editVisibility"),
        ("space:org.atgrp.inbox?collection=org.atgrp.invite&action=delete", ""),
        ("space:org.atgrp.inbox?action=create", ""),
        ("space:org.atgrp.members?collection=org.atgrp.role&action=up%64ate", "editRoles"),
        ("nope", ""), ("", ""), (":", ""), ("space:", ""),
    ]) func permissions(_ permission: String, _ expected: String) {
        #expect(allowed(AtGroupAbilities(roster: B.holding([permission]), did: B.ME, group: B.G)) == expected)
    }

    /// Changing someone's roles takes both the right and a role to give.
    @Test func assigning() {
        let members = AtGrp.PermissionSet.members
        let two = AtGroupAbilities(roster: B.holding([members], canAssign: ["pacer", "pacer"]), did: B.ME, group: B.G)
        #expect(two.assignRoles && two.assignable == .ids(["pacer"]))
        #expect(!AtGroupAbilities(roster: B.holding([members]), did: B.ME, group: B.G).assignRoles)
        let update = B.holding(["space:org.atgrp.members?action=update"], canAssign: ["member"])
        #expect(allowed(AtGroupAbilities(roster: update, did: B.ME, group: B.G)) == "editRoles,assignRoles")
        let every = AtGroupAbilities(roster: B.holding([members], canAssign: ["pacer", "*"]), did: B.ME, group: B.G)
        #expect(every.assignable == .all && every.assignable.contains("later"))
    }

    @Test func changes() {
        #expect(AtGroups.canChangeRoles(.all, from: ["member"], to: ["member", "admin"]))
        #expect(!AtGroups.canChangeRoles(.ids(["member"]), from: ["member"], to: ["member", "admin"]), "pacer may not give admin")
        #expect(!AtGroups.canChangeRoles(.all, from: ["member", "admin"], to: ["admin"]), "member stays")
        #expect(AtGroups.canChangeRoles(.ids(["pacer"]), from: ["member"], to: ["member", "pacer"]))
        #expect(AtGroups.canChangeRoles(.ids([]), from: ["member"], to: ["member"]), "nothing changes")
        #expect(AtGroups.canChangeRoles(.ids(["a"]), from: ["member", "a"], to: ["member"]))
        #expect(!AtGroups.canChangeRoles(.ids(["a"]), from: ["member"], to: ["member", "a", "b"]))
        let me = AtGroupAbilities(roster: B.roster, did: B.ME, group: B.G)
        #expect(me.canRemove(B.roster.member(B.MIRA)))
        func removes(_ ids: [String], _ member: AtGroupMember?) -> Bool {
            AtGroupAbilities(remove: true, assignable: .ids(ids)).canRemove(member)
        }
        let pacer = AtGroupMember(did: B.MIRA, roles: ["member", "pacer"])
        #expect(!removes(["member"], pacer), "removing a pacer needs pacer in canAssign")
        #expect(!removes(["pacer"], pacer), "and member, as the web asks")
        #expect(removes(["pacer", "member"], pacer) && removes([], AtGroupMember(did: B.MIRA, roles: [])))
        #expect(!AtGroupAbilities(assignable: .all).canRemove(pacer) && !me.canRemove(nil))
    }

    @Test func editingARole() {
        #expect(AtGroupAbilities(editRoles: true, assignable: .all).canEditRole("admin"))
        #expect(!AtGroupAbilities(editRoles: true, assignable: .ids(["member"])).canEditRole("admin"), "only roles you can give")
        #expect(!AtGroupAbilities(assignable: .all).canEditRole("admin"))
    }
}
