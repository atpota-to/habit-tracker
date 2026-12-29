// An Atmosphere Group's page in words, against `AtGroupPage.jsx` and
// `AtGroupsSection.jsx`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupPageTests {
    private typealias B = AtGroupsBench
    private typealias Page = AtGroupPage

    // MARK: How you stand with it

    private func standing(_ did: String? = "did:plc:stranger", mine: Bool = false, roster: AtGroupRoster? = B.roster, pending: Bool = false,
                          invited: Bool = false, _ policy: String? = "approval") -> Page.Standing {
        Page.Standing(mine: mine, roster: roster, did: did, pending: pending, invited: invited, joinPolicy: policy)
    }

    @Test func standings() {
        #expect(standing(B.ME) == .known(.member) && standing(B.MIRA, mine: true) == .known(.member))
        #expect(standing(B.JONAS, mine: true) == .known(.confirm), "let in, not confirmed")
        #expect(standing(B.JONAS, pending: true, invited: true, "open") == .known(.confirm))
        #expect(standing(pending: true, invited: true, "open") == .known(.pending))
        #expect(standing(invited: true, "invite") == .known(.invited))
        #expect(["open", "approval", "invite", nil].map { standing("did:plc:stranger", $0) } == [.known(.open), .known(.approval), .known(.closed), .known(.unknown)])
        #expect(standing(nil) == .known(.approval))
    }

    /// Yours, before its members were read or where they couldn't be: nothing
    /// is offered on a guess.
    @Test func beforeTheRoster() {
        let mine = standing(B.ME, mine: true, roster: nil, "open")
        #expect(mine == .reading)
        #expect(mine.action == nil && mine.press == nil && mine.line() == "" && !mine.isMember && !mine.canTurnDown && !mine.isQuiet)
        #expect(standing(roster: nil, "open") == .known(.open), "not yours: its own policy says how to join")
        #expect(standing(roster: nil, pending: true) == .known(.pending))
        #expect(standing(B.ME, mine: true, roster: AtGroupRoster()) == .known(.approval), "read, and you aren't in it")
    }

    @Test(arguments: [
        (.member, nil, nil, "Asking", ""),
        (.confirm, "Confirm", .confirm, "Confirming", "The group let you in. Confirm, and you show in its member list."),
        (.pending, "Withdraw the request", .withdraw, "Withdrawing", "You asked to join. An admin lets you in."),
        (.invited, "Join", .join, "Asking", "The group invited you."), (.open, "Join", .join, "Asking", ""),
        (.approval, "Ask to join", .ask, "Asking", "An admin lets people in."),
        (.closed, nil, nil, "Asking", "Only people it invites can join."), (.unknown, "Ask to join", .ask, "Asking", ""),
    ] as [(AtGroupJoinState, String?, AtGroupPage.Press?, String, String)])
    func buttons(_ state: AtGroupJoinState, _ label: String?, _ press: AtGroupPage.Press?, _ busy: String, _ line: String) {
        let s = Page.Standing.known(state)
        #expect(s.action == label && s.press == press && s.line() == line)
        #expect(label == nil || s.busyLabel == busy)
        #expect(s.isMember == (state == .member) && s.canTurnDown == (state == .invited) && s.isQuiet == (state == .pending))
        #expect(s.line(invite: "Sunday?") == (state == .invited ? "The group invited you: “Sunday?”" : line))
        #expect(s.line(invite: "") == line)
    }

    @Test func said() {
        #expect(Page.said(.admitted, name: "Crew") == ("You’re in Crew.", false))
        #expect(Page.said(.pending, name: "Crew") == ("Asked. An admin lets you in.", false))
        #expect(Page.said(.unknown, name: "Crew") == ("Couldn’t ask to join.", true), "never a yes that wasn't heard")
    }

    // MARK: The head

    @Test func head() {
        #expect(Page.kicker(members: 12, joinPolicy: "open") == "Group · 12 members")
        #expect(Page.kicker(members: 1, joinPolicy: nil) == "Group · 1 member")
        #expect(Page.kicker(members: nil, joinPolicy: "approval") == "Group · Ask to join")
        #expect(Page.kicker(members: nil, joinPolicy: nil) == "Group" && Page.kicker(members: nil, joinPolicy: "lottery") == "Group")
        #expect(Page.handle("crew.test", ref: B.G) == "crew.test" && Page.handle(nil, ref: B.G) == nil)
        #expect(Page.handle("", ref: "@crew.test") == "crew.test" && Page.handle(nil, ref: "crew.test") == "crew.test")
        #expect(Page.handle(nil, ref: "") == nil)
        #expect(Page.site("https://crew.test/") == "crew.test" && Page.site("http://crew.test/a/") == "crew.test/a")
        #expect(Page.site("https://crew.test/a//") == "crew.test/a/" && Page.site("HTTPS://crew.test") == "HTTPS://crew.test")
    }

    @Test func offAndMissing() {
        #expect(Page.off(hostLacksSpaces: true) == ("Groups don’t work on this account yet",
            "A group keeps what’s in it in private spaces, and the server that hosts your account doesn’t serve them yet."))
        #expect(Page.off(hostLacksSpaces: false).text == "This app isn’t set up for Atmosphere Groups yet.")
        #expect(Page.missing.text == "Check the group’s handle, or ask whoever shared it for its link.")
    }

    // MARK: Members and requests

    /// This app's own item in More (C-298).
    @Test func reporting() {
        #expect(AtGroupPage.reportLabel == "Report the group")
        #expect(AtGroupPage.moreLabel == "More: report the group")
    }

    @Test func people() {
        #expect(Page.personName(displayName: "Mira", handle: "mira.test") == "Mira")
        #expect(Page.personName(displayName: "", handle: "mira.test") == "@mira.test")
        #expect(Page.personName(displayName: nil, handle: nil) == "A member")
        #expect(Page.memberRow(roles: "Pace setter", displayName: "Mira", handle: "mira.test", you: false) == ("Mira", "Pace setter"))
        #expect(Page.memberRow(roles: "", displayName: "Mira", handle: "mira.test", you: false) == ("Mira", "@mira.test"))
        #expect(Page.memberRow(roles: "", displayName: nil, handle: "mira.test", you: false) == ("@mira.test", ""))
        #expect(Page.memberRow(roles: "Admin", displayName: "Me", handle: "me.test", you: true) == ("You", "Admin"))
        #expect(Page.memberRow(roles: "", displayName: "Me", handle: "me.test", you: true) == ("You", ""))
        #expect(Page.requestRow(message: "Hello", displayName: "Mira", handle: "mira.test") == ("Mira", "Hello"))
        #expect(Page.requestRow(message: "", displayName: "Mira", handle: "mira.test") == ("Mira", "@mira.test"))
        #expect(Page.requestRow(message: nil, displayName: nil, handle: "mira.test") == ("@mira.test", ""))
        #expect(Page.unconfirmed(0) == nil && Page.unconfirmed(1) == "One person it let in hasn’t confirmed yet.")
        #expect(Page.unconfirmed(2) == "2 people it let in haven’t confirmed yet.")
        #expect(Page.turnDownSpoken("Mira") == "Turn down Mira’s request" && Page.letInSpoken("Mira") == "Let in Mira")
        #expect(Page.isIn("Mira") == "Mira is in." && Page.requestTurnedDown("Mira") == "Mira’s request is turned down.")
    }

    @Test func memberActions() {
        let me = AtGroupAbilities(roster: B.roster, did: B.ME, group: B.G)
        let jonas = B.roster.member(B.JONAS)!
        #expect(Page.memberActions(jonas, abilities: me, signedIn: true, you: false) == (true, true))
        #expect(Page.memberActions(jonas, abilities: me, signedIn: false, you: false) == (false, false), "done as the group")
        #expect(Page.memberActions(jonas, abilities: me, signedIn: true, you: true) == (false, false), "yours is Leave")
        #expect(Page.memberActions(jonas, abilities: .nothing, signedIn: true, you: false) == (false, false))
    }

    // MARK: Run the group

    private func rows(_ a: AtGroupAbilities, publicRead: Bool? = nil, isListed: Bool? = nil, tracking: Bool = true) -> [String] {
        Page.runRows(a, roster: B.roster, joinPolicy: "approval", publicRead: publicRead, isListed: isListed, hasTrackerSpace: tracking)
            .map { [$0.title, $0.subtitle, $0.value].filter { !$0.isEmpty }.joined(separator: " | ") }
    }

    @Test func runRows() {
        #expect(rows(.everything, publicRead: true, isListed: false) == [
            "Details | Name, picture and about", "Who can join | Ask to join", "Who can see it | Anyone", "Who can find it | Not listed",
            "Roles | 3", "Rules | 2", "Who takes part in tracking", "Invite people", "Invites waiting",
        ])
        #expect(rows(.everything, tracking: false).contains("Set up tracking | So the group can start challenges together"))
        #expect(!rows(.everything, tracking: false).contains("Who takes part in tracking"))
        #expect(rows(AtGroupAbilities(editVisibility: true)) == ["Who can see it", "Who can find it"], "not read: no value")
        #expect(rows(AtGroupAbilities(editVisibility: true), publicRead: false, isListed: true) == ["Who can see it | Members", "Who can find it | Listed"])
        #expect(rows(AtGroupAbilities(assignRoles: true)) == ["Roles | 3"] && rows(.nothing) == [])
        #expect(rows(AtGroupAbilities(roster: B.roster, did: B.MIRA, group: B.G)) == ["Invite people", "Invites waiting"])
        let unread = Page.runRows(.everything, roster: nil, joinPolicy: nil, publicRead: nil, isListed: nil, hasTrackerSpace: false)
        #expect(unread.allSatisfy { $0.value.isEmpty })
    }

    @Test func session() {
        #expect(Page.signInLine("Crew") == "To change Crew, sign in as it. Its host asks you to approve this app, and the app can then do only what your roles let you.")
        #expect(Page.signInRefused("Not a member.") == "Couldn’t sign in as the group: Not a member.")
        #expect(Page.signInRefused(nil) == "Couldn’t sign in as the group." && Page.signInRefused("") == "Couldn’t sign in as the group.")
        #expect(Page.sessionFailed.offline == "This needs a connection.")
    }

    // MARK: The foot

    @Test func tracking() {
        #expect(Page.noTracking(canSetUp: true) == "Set up tracking, and the group can start challenges together.")
        #expect(Page.noTracking(canSetUp: false) == "Nothing to track here yet. Someone who runs the group sets up tracking first.")
        #expect(Page.ruleText(B.roster.rules[1]) == ". Only miles you ran." && Page.ruleText(B.roster.rules[0]) == "")
        #expect(Page.note(member: true) == "Only the group’s members can open what’s in it.")
        #expect(Page.note(member: false) == "What’s in the group is for its members.")
    }

    @Test func confirms() {
        let leave = Page.Confirm.leave.ask("Crew")
        #expect([leave.title, leave.keep, leave.go, leave.busy] == ["Leave Crew?", "Stay", "Leave", "Leaving"])
        #expect(leave.message == "You stop seeing what’s in the group. What you logged in it stays in your own repo there. To come back, you ask again.")
        #expect(Page.Confirm.leave.done("Crew") == "You left Crew." && Page.Confirm.leave.offline == "Leaving needs a connection.")
        let remove = Page.Confirm.remove(did: B.MIRA, name: "Mira")
        #expect(remove.ask("Crew").title == "Remove Mira from Crew?" && remove.ask("Crew").keep == "Keep them" && remove.ask("Crew").busy == "Removing")
        #expect(remove.ask("Crew").message == "They can’t open the group any more. What their apps have already synced can’t be recalled.")
        #expect(remove.done("Crew") == "Mira is out of Crew." && remove.offline == "This needs a connection.")
        let delete = Page.Confirm.delete.ask("Crew")
        #expect([delete.title, delete.keep, delete.go, delete.busy] == ["Delete Crew?", "Keep it", "Delete the group", "Deleting"])
        #expect(Page.Confirm.delete.done("Crew") == "Crew is deleted.")
        let ask = Page.ask("Crew")
        #expect(ask.title == "Ask to join Crew" && ask.go == "Ask to join" && ask.busy == "Asking")
    }

    // MARK: The Groups section

    @Test func list() {
        #expect(AtGroupsList.inviteLine("Come along") == "Invited you: Come along" && AtGroupsList.inviteLine("") == "Invited you")
        // A row's worth of a long one, which can be 2,000 characters.
        let long = "Come along.\nWe run at eight, " + String(repeating: "again ", count: 100)
        let line = AtGroupsList.inviteLine(long)
        #expect(line.hasPrefix("Invited you: Come along. We run at eight, again") && line.hasSuffix("again…") && line.count < 105)
        #expect(AtGroupsList.failed == ReadFailure(online: "Couldn’t load your groups.", offline: "Your groups need a connection."))
        #expect(AtGroupsList.findMax == 8)
        for blank in ["", "  ", " @ "] { #expect(AtGroupsList.handleProblem(blank) == "Type the group’s handle.") }
        for wrong in ["crew", "crew test", "did:x"] {
            #expect(AtGroupsList.handleProblem(wrong) == "A handle looks like crew.groups.example.com.")
        }
        for right in ["crew.groups.test", " @Crew.Groups.Test ", B.G, "https://app.test/friends/groups?group=crew.groups.test"] {
            #expect(AtGroupsList.handleProblem(right) == nil)
        }
    }
}
