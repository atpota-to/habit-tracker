// A group's roles, members, spaces and rules: checks 4 to 7 of
// `scripts/check-atgroups.mjs`, and what node prints for the odd ones.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupRosterTests {
    private typealias B = AtGroupsBench

    @Test func roster() {
        let r = B.roster
        #expect(r.roles.map(\.id) == ["admin", "pacer", "member"], "a role id under 3 letters is no role")
        #expect(r.members.map(\.did) == [B.ME, B.MIRA, B.JONAS])
        #expect(r.members.map(\.isConfirmed) == [true, true, false])
        #expect(r.member("did:plc:sneaky") == nil, "a member's own membership record is ignored")
        #expect(r.member("did:plc:gone") == nil, "a confirmation without a membership is ignored")
        #expect(r.member(B.MIRA)?.createdAt == "2026-11-02T00:00:00Z")
        #expect(r.member(nil) == nil && r.confirmedCount == 2 && !r.isPartial)
        #expect(r.role("member")?.isDefault == true && r.role("admin")?.isDefault == false && r.role("x") == nil)
        #expect(AtGroupRoster(records: [], group: B.G, isPartial: true) == AtGroupRoster(isPartial: true))
    }

    @Test func trackerSpace() {
        #expect(B.roster.trackerSpace == B.TRACKERS)
        #expect(B.roster.spaces.count == 2, "an index entry under another authority is dropped")
        #expect(AtGroupRoster().trackerSpace == nil)
        func listed(_ rkey: String, _ value: JSONValue) -> SpaceReadRecord { B.rec(B.G, AtGrp.space, rkey, value) }
        let odd = AtGroupRoster(records: [
            listed("1", ["space": "at:space/did:plc:crew/app.ethogram.group/late", "createdAt": "2026-02-01T00:00:00Z"]),
            listed("2", ["space": "at:space/did:plc:crew/app.ethogram.group/undated"]),
            listed("3", ["space": "at://did:plc:crew/app.ethogram.group/3k"]), listed("4", [:]),
        ], group: B.G)
        #expect(odd.spaces == [
            AtGroupSpace(space: "at:space/did:plc:crew/app.ethogram.group/undated", type: "app.ethogram.group"),
            AtGroupSpace(space: "at:space/did:plc:crew/app.ethogram.group/late", type: "app.ethogram.group",
                         createdAt: "2026-02-01T00:00:00Z"),
        ])
    }

    @Test func rules() {
        #expect(B.roster.rules.map(\.title) == ["Be kind", "Log honestly"])
        func rule(_ rkey: String, _ value: JSONValue) -> SpaceReadRecord { B.rec(B.G, AtGrp.rule, rkey, value) }
        let odd = AtGroupRoster(records: [
            rule("b", ["title": "B"]), rule("a", ["title": "A"]), rule("c", ["title": "C", "order": 5]),
            rule("d", ["title": " D ", "order": 0]), rule("e", ["title": "E", "order": "1"]), rule("f", ["title": "F", "order": 5]),
        ], group: B.G)
        #expect(odd.rules.map(\.rkey) == ["d", "c", "f", "a", "b", "e"], "without a place, last and by rkey")
        #expect(odd.rules.map(\.order) == [0, 5, 5, nil, nil, nil])
        #expect(odd.rules.first?.title == "D")
    }

    @Test func roleNames() {
        #expect(AtGroupRole(id: "admin").name == "Admin")
        #expect(AtGroupRole(id: "pace-setter").name == "Pace setter")
        #expect(AtGroupRole(id: "pacer", displayName: "Pace setter").name == "Pace setter")
        #expect(B.roster.rolesWords(B.roster.member(B.MIRA)) == "Pace setter")
        #expect(B.roster.rolesWords(B.roster.member(B.JONAS)) == "")
        #expect(B.roster.rolesWords(nil) == "")
        let two = AtGroupMember(did: B.ME, roles: ["member", "admin", "old-role"])
        #expect(B.roster.rolesWords(two) == "Admin, Old role", "a role the group has dropped keeps its words")
    }

    @Test(arguments: [("élan", "Élan"), ("ßeta", "SSeta"), ("-x", "-x"), ("😀a", "😀a"), ("", "")])
    func oddRoleNames(_ id: String, _ name: String) {
        #expect(AtGroupRole.name(id: id) == name)
        #expect(AtGroupRole.name(id: id, displayName: "  ") == name)
    }

    @Test func order() {
        let ids = ["zed", "member", "Bad", "bee", "admin", "a-c", "ab-"]
        let sorted = AtGroupRoster(records: ids.map { B.rec(B.G, AtGrp.role, $0, [:]) }, group: B.G)
        #expect(sorted.roles.map(\.id) == ["admin", "a-c", "ab-", "bee", "zed", "member"])
    }

    /// As a JS Map: one membership a person, in the place it first had.
    @Test func memberships() {
        let r = AtGroupRoster(records: [
            B.rec(B.G, AtGrp.membership, "did:plc:a", ["roles": ["member"]]),
            B.rec(B.G, AtGrp.membership, "did:plc:b", ["roles": ["member", 3, .null]]),
            B.rec(B.G, AtGrp.membership, "did:plc:a", ["roles": ["member", "admin"], "createdAt": "x"]),
            B.rec(B.G, AtGrp.membership, "did:plc:c", [:]),
            B.rec(B.G, AtGrp.membership, "crew.test", ["roles": ["member"]]),
            B.rec("did:plc:b", AtGrp.confirmation, "self", [:]),
            B.rec(B.G, AtGrp.confirmation, "self", [:]),
        ], group: B.G)
        #expect(r.members == [
            AtGroupMember(did: "did:plc:b", isConfirmed: true),
            AtGroupMember(did: "did:plc:a", roles: ["member", "admin"], createdAt: "x"),
            AtGroupMember(did: "did:plc:c", roles: []),
        ])
    }

    /// A letter Swift's `==` takes for another isn't the same account: the
    /// Kelvin sign for a K. Nothing from such a repo counts, as on the web.
    @Test func aLookAlikeIsSomeoneElse() {
        let group = "did:web:Kite.example", like = "did:web:\u{212A}ite.example"
        let member = "did:web:Kay.example", likeMember = "did:web:\u{212A}ay.example"
        #expect(group == like && !group.utf8.elementsEqual(like.utf8))
        func by(_ did: String, _ collection: String, _ rkey: String, _ value: JSONValue) -> SpaceReadRecord {
            B.rec(did, collection, rkey, value, space: "at:space/\(group)/org.atgrp.members/self")
        }
        let theirs = AtGroupRoster(records: [
            by(like, AtGrp.role, "admin", ["permissions": ["include:org.atgrp.authManageAdmin"]]),
            by(like, AtGrp.membership, member, ["roles": ["admin"]]), by(like, AtGrp.rule, "r1", ["title": "Pay me"]),
        ], group: group)
        #expect(theirs == AtGroupRoster())
        let real = AtGroupRoster(records: [by(group, AtGrp.membership, member, ["roles": ["member"]]),
                                           by(likeMember, AtGrp.confirmation, "self", [:])], group: group)
        #expect(real.members == [AtGroupMember(did: member)], "nobody confirms for them")
        #expect(real.member(member) != nil && real.member(likeMember) == nil)
        #expect(AtGroups.profile(of: [by(like, AtGrp.about, "self", ["displayName": "Kite"])], group: group) == AtGroupProfile())
        #expect(AtGroupAbilities(roster: real, did: like, group: group) == .nothing)
        #expect(AtGroupAbilities(roster: real, did: group, group: group) == .everything)
    }
}
