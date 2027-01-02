// The sheets that run an Atmosphere Group, against `GroupAdminSheets.jsx` and
// `AtGroupPage.jsx`'s own.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupAdminTests {
    private typealias B = AtGroupsBench
    private typealias Admin = AtGroupAdmin

    @Test func details() {
        let about = AtGroupProfile.About(displayName: "Crew", description: "Early miles.", website: "https://crew.test", avatar: ["ref": "bafy"])
        let opened = Admin.DetailsDraft(about)
        var draft = opened
        #expect(draft == Admin.DetailsDraft(displayName: "Crew", description: "Early miles.", website: "https://crew.test"))
        #expect(draft.problem == nil && Admin.DetailsDraft(nil) == Admin.DetailsDraft())
        draft.displayName = "  "
        draft.website = "crew.test"
        #expect(draft.problem == AtGroupProblem(field: "name", message: "Give the circle a name."), "the name first")
        #expect(draft.websiteProblem == "A web address starting with http:// or https://.")
        draft.displayName = " " + String(repeating: "n", count: 70)
        draft.description = " as typed "
        draft.website = " https://crew.test "
        #expect(draft.patch(from: opened) == AtGroupAboutPatch(displayName: String(repeating: "n", count: 64), description: " as typed ", website: "https://crew.test"))
        #expect(opened.patch(from: opened) == AtGroupAboutPatch(), "nothing typed, nothing saved")
        draft = opened
        draft.website = ""
        #expect(draft.patch(from: opened) == AtGroupAboutPatch(website: ""), "one field cleared is saved as cleared")
        #expect(Admin.pictureLabel(has: true) == "Change the picture" && Admin.pictureLabel(has: false) == "Add a picture")
    }

    /// `/^https?:\/\/\S+$/i`, or nothing.
    @Test(arguments: [
        ("", true), ("  ", true), ("https://x", true), ("HTTP://X.test", true), ("https://", false), ("http://", false),
        ("https://a b", false), ("ftp://x", false), ("x.test", false), ("https:/x", false), ("http://\u{a0}x", false),
    ]) func websites(_ typed: String, _ ok: Bool) {
        #expect((Admin.DetailsDraft(displayName: "Crew", website: typed).problem == nil) == ok)
    }

    @Test func joining() {
        #expect(Admin.startPolicy(nil) == .approval && Admin.startPolicy("") == .approval && Admin.startPolicy("open") == .open)
        #expect(Admin.startPolicy("lottery") == nil, "a way from later ticks no card")
        #expect(Admin.canSave(.approval, over: nil), "it isn't set yet")
        #expect(!Admin.canSave(.open, over: "open") && !Admin.canSave(nil, over: "lottery") && Admin.canSave(.open, over: "lottery"))
        #expect(Admin.policySaved(.approval) == "People ask, and an admin lets them in.")
        #expect(Admin.joinPolicy.title == "Who can join")
    }

    @Test func seeing() {
        #expect(Admin.Visibility(publicRead: true) == .anyone && Admin.Visibility(publicRead: false) == .members)
        #expect(Admin.Visibility.allCases.map(\.title) == ["Anyone, in any app", "Only its members"])
        #expect(Admin.Visibility.allCases.map(\.publicRead) == [true, false])
        #expect(Admin.Visibility.members.saved == "Only members see its name and about now.")
        #expect(Admin.Listing(isListed: true) == .listed && Admin.Listing(isListed: false) == .unlisted)
        #expect(Admin.Listing.allCases.map(\.title) == ["Listed for finding", "Not listed"])
        #expect(Admin.Listing.listed.note(publicRead: false)
            == "Only its members can see its name and about, so apps won’t show it until Who can see it is Anyone.")
        #expect(Admin.Listing.listed.note(publicRead: true) == nil && Admin.Listing.unlisted.note(publicRead: false) == nil)
        #expect(Admin.Listing.listed.note(publicRead: nil) == nil, "not read isn't members only")
    }

    @Test func tracking() {
        #expect(Admin.trackingRoleNote("member") == "Everyone in the group" && Admin.trackingRoleNote("admin") == "")
        #expect(!Admin.trackingChanged(["admin", "member"], from: ["member", "admin"]))
        #expect(Admin.trackingChanged([], from: ["member"]) && Admin.trackingChanged(["admin"], from: ["member"]))
    }

    // MARK: A member's roles

    @Test func memberRoles() throws {
        let me = AtGroupAbilities(roster: B.roster, did: B.ME, group: B.G).assignable
        #expect(Admin.MemberRolesDraft.offered(B.roster).map(\.id) == ["admin", "pacer"])
        var draft = Admin.MemberRolesDraft(try #require(B.roster.member(B.JONAS)))
        #expect(draft.canSave(in: B.roster, assignable: me), "the web's Save is on before a change too")
        draft.set("pacer", on: true)
        draft.set("admin", on: true)
        #expect(draft.roles(in: B.roster) == ["member", "admin", "pacer"], "in the group's order")
        draft.set("admin", on: false)
        #expect(draft.roles(in: B.roster) == ["member", "pacer"])
        #expect(draft.canSave(in: B.roster, assignable: .ids(["pacer"])) && !draft.canSave(in: B.roster, assignable: .ids(["admin"])))
        #expect(Admin.MemberRolesDraft.isLimited(B.roster, assignable: .ids(["pacer"])))
        #expect(!Admin.MemberRolesDraft.isLimited(B.roster, assignable: .all))
        let old = Admin.MemberRolesDraft(AtGroupMember(did: B.MIRA, roles: ["member", "ghost"]))
        #expect(old.roles(in: B.roster) == ["member"])
        #expect(!old.canSave(in: B.roster, assignable: .ids(["pacer"])), "a role the group dropped counts as taken away")
        #expect(Admin.memberRoles("Mira").title == "Mira’s roles" && Admin.memberRolesSaved("Mira") == "Mira’s roles are saved.")
    }

    // MARK: Roles

    @Test func roleRows() {
        let rows = Admin.roleRows(B.roster, abilities: AtGroupAbilities(editRoles: true, assignable: .ids(["pacer"])))
        #expect(rows == [
            .init(id: "admin", title: "Admin", subtitle: "Runs the group", value: "1 person", isEditable: false),
            .init(id: "pacer", title: "Pace setter", subtitle: "Let people in and one more permission", value: "1 person", isEditable: true),
            .init(id: "member", title: "Member", subtitle: "Takes part", value: "2 people", isEditable: false),
        ], "only the confirmed are counted")
        let empty = AtGroupRoster(roles: [AtGroupRole(id: "lead")])
        #expect(Admin.roleRows(empty, abilities: .nothing).map(\.value) == ["Nobody"] && Admin.roleRows(nil, abilities: .everything) == [])
    }

    @Test func roleEditor() throws {
        #expect(Admin.roleDraft(nil) == AtGroupRoleDraft())
        #expect(Admin.roleEditor(nil) == AtGroupSheet("New role", go: "Make the role"))
        let pacer = try #require(B.roster.role("pacer"))
        #expect(Admin.roleEditor(pacer) == AtGroupSheet("Pace setter", go: "Save"))
        // Its invites are narrower than Invite people, so that one stays as it is.
        #expect(Admin.roleDraft(pacer) == AtGroupRoleDraft(displayName: "Pace setter", capabilities: [.admit], other: [pacer.permissions[1]],
                                                           canAssign: ["member"]))
        #expect(Admin.roleDraft(AtGroupRole(id: "lead", permissions: ["x"], canAssign: ["*"]))
            == AtGroupRoleDraft(displayName: "Lead", other: ["x"], canAssign: ["*"]), "named by its id")
        #expect(Admin.roleHint("Pace setter") == "Its id: pace-setter" && Admin.roleHint(" ") == nil)
        #expect(Admin.otherPermissions(0) == nil)
        #expect(Admin.otherPermissions(1) == "It has one more permission this app doesn’t name. It stays as it is.")
        #expect(Admin.otherPermissions(3) == "It has 3 more permissions this app doesn’t name. They stay as they are.")
        #expect(Admin.giveable(B.roster, assignable: .all, role: "pacer").map(\.id) == ["admin", "member"])
        #expect(Admin.giveable(B.roster, assignable: .ids(["pacer"]), role: nil).map(\.id) == ["pacer"])
        #expect(Admin.roleSaved(" Lead ", isNew: true) == "Lead is a role now." && Admin.roleSaved("Lead", isNew: false) == "Lead is saved.")
        #expect(Admin.gone("Lead") == "Lead is gone.")
    }

    @Test func ticking() {
        var draft = AtGroupRoleDraft()
        draft.set(.admit, on: true)
        draft.set(.admit, on: true)
        draft.set(.basic, on: true)
        #expect(draft.capabilities == [.admit, .basic])
        draft.set(.admit, on: false)
        draft.setGives("pacer", on: true)
        draft.setGives("pacer", on: true)
        #expect(draft.capabilities == [.basic] && draft.canAssign == ["pacer"] && !draft.givesEvery)
        draft.setGives("*", on: true)
        #expect(draft.givesEvery && AtGroups.roleRecord(draft)["canAssign"] == ["*"])
        draft.setGives("*", on: false)
        #expect(draft.canAssign == ["pacer"], "the ones ticked before come back")
    }

    // MARK: Rules

    @Test func rules() {
        #expect(Admin.ruleEditor(isNew: true) == AtGroupSheet("New rule", go: "Add the rule"))
        #expect(Admin.ruleEditor(isNew: false) == AtGroupSheet("Edit the rule", go: "Save"))
        #expect(Admin.ruleOrder == AtGroupSheet("Change the order", go: "Save", busy: "Saving"))
        #expect(Admin.removeRule == ("Remove this rule", "Removing"))
        #expect(Admin.moved("Be kind", to: Admin.place(2, of: 5)) == "Be kind moved to 2 of 5.")
        #expect(Admin.ruleDraft(B.roster.rules[1]) == AtGroupRuleDraft(title: "Log honestly", text: "Only miles you ran."))
        #expect(Admin.ruleDraft(nil) == AtGroupRuleDraft())
    }

    // MARK: Inviting

    @Test func inviting() {
        #expect(Admin.invite("Crew", people: 0).go == "Invite" && Admin.invite("Crew", people: 1).go == "Invite")
        #expect(Admin.invite("Crew", people: 3).go == "Invite 3 people" && Admin.invite("Crew", people: 3).title == "Invite people to Crew")
        let two = [PickedPerson(did: B.MIRA, handle: "mira.test", displayName: "Mira"), PickedPerson(did: B.JONAS, handle: "jonas.test", displayName: "")]
        #expect(Admin.invited(1, of: two) == "Mira is invited." && Admin.invited(2, of: two) == "2 people are invited.")
        #expect(Admin.invited(1, of: [two[1]]) == "@jonas.test is invited." && Admin.invited(0, of: two) == nil)
        #expect(Admin.inviteOutRow(message: "Sunday?", displayName: "Mira", handle: "mira.test") == ("Mira", "Sunday?"))
        #expect(Admin.inviteOutRow(message: "", displayName: "Mira", handle: "mira.test") == ("Mira", "@mira.test"))
        #expect(Admin.inviteOutRow(message: nil, displayName: nil, handle: nil) == ("Someone", ""))
        #expect(Admin.takeBackSpoken("Mira") == "Take back the invite to Mira" && Admin.takenBack("Mira") == "The invite to Mira is taken back.")
    }
}
