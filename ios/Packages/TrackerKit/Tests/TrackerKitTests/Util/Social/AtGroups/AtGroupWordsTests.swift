// The words of a group's rows, its form and a refusal: check 13 of
// `scripts/check-atgroups.mjs`, and every code `groupErrorWords` knows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupWordsTests {
    @Test func words() {
        #expect(AtGroups.rowLine(roles: "Admin", count: 12) == "Admin · 12 members")
        #expect(AtGroups.rowLine(roles: "", count: 1) == "1 member")
        #expect(AtGroups.rowLine(roles: "Admin", count: 3, state: .pending) == "Asked to join")
        #expect(AtGroups.rowLine(roles: "", count: nil, state: .invited) == "Invited you")
        #expect(AtGroups.rowLine(roles: "", count: 2, state: .confirm) == "Let you in: confirm it")
        #expect(AtGroups.rowLine(roles: "Admin", count: nil) == "Admin")
        #expect(AtGroups.rowLine(roles: "", count: nil) == "")
        #expect(AtGroups.rowLine(roles: "", count: 3, state: .open) == "3 members")
        #expect(AtGroups.memberCount(nil) == "" && AtGroups.memberCount(0) == "0 members")
    }

    @Test(arguments: [
        ("open", "Anyone can join", "Open to join"), ("approval", "People ask, and an admin lets them in", "Ask to join"),
        ("invite", "Only people it invites", "Invite only"), ("lottery", "", ""), (nil, "", ""),
    ]) func joinPolicy(_ policy: String?, _ label: String, _ short: String) {
        #expect(AtGroups.joinPolicyLabel(policy) == label && AtGroups.joinPolicyShort(policy) == short)
    }

    @Test(arguments: [
        ("", "Give the group an address."), (nil, "Give the group an address."), ("ab", "At least 3 letters or numbers."),
        ("😀", "At least 3 letters or numbers."),
        ("-crew", "Lowercase letters, numbers and hyphens only, not at either end."),
        ("crew-", "Lowercase letters, numbers and hyphens only, not at either end."),
        ("Crew", "Lowercase letters, numbers and hyphens only, not at either end."),
        ("ab c", "Lowercase letters, numbers and hyphens only, not at either end."),
        ("日本語", "Lowercase letters, numbers and hyphens only, not at either end."),
        (String(repeating: "a", count: 64), "Lowercase letters, numbers and hyphens only, not at either end."),
        (String(repeating: "a", count: 63), nil), ("morning-crew", nil), (" crew ", nil), ("a-b", nil),
    ] as [(String?, String?)]) func address(_ typed: String?, _ problem: String?) {
        #expect(AtGroups.addressProblem(typed) == problem)
    }

    @Test(arguments: [
        ("Morning Run Crew! (Café)", "morning-run-crew-cafe"), ("100 Mile Club", "100-mile-club"), ("ﬁt ½ Club", "fit-1-2-club"),
        ("Ⅷ laps", "viii-laps"), ("日本", ""), (nil, ""),
        (String(repeating: "a", count: 39) + " bcd", String(repeating: "a", count: 39)),
    ] as [(String?, String)]) func suggested(_ name: String?, _ address: String) {
        #expect(AtGroups.suggestAddress(name) == address)
    }

    @Test(arguments: [
        ("GROUP_SESSION_MISSING", "Sign in as the group first."),
        ("Forbidden", "Your roles in the group don’t allow that."), ("NotAuthorized", "Your roles in the group don’t allow that."),
        ("ScopeMissing", "Your roles in the group don’t allow that."), ("ScopeMissingError", "Your roles in the group don’t allow that."),
        ("NotAssignable", "Your roles in the group don’t allow that."), ("ScopeNotHeld", "Your roles in the group don’t allow that."),
        ("LastConfigurer", "The group needs someone who can run it. Make someone else an admin first."),
        ("MemberRole", "Everyone in the group keeps the member role."), ("JoinClosed", "Only people it invites can join this group."),
        ("GroupNotFound", "That group couldn’t be found."), ("HandleTaken", "That address is taken. Try another."),
        ("InvalidHandle", "That address can’t be used here. Try another."), ("NameNotAllowed", "That name can’t be used here. Try another."),
        ("RateLimitExceeded", "That’s too many for now. Try again later."), ("NotAllowed", "This group host doesn’t let you start groups."),
        ("NoGroupHost", "This app has no group host to start groups on."), ("GroupsDisabled", "Groups are off on this server."),
        ("JoinRequestNotFound", "That request is gone."), ("InvalidInvite", "That invite isn’t valid any more."),
        ("Whatever", "Couldn’t."),
    ]) func refusals(_ code: String, _ words: String) {
        #expect(AtGroups.errorWords(XRPCError(status: 400, code: code, message: "its own words"), fallback: "Couldn’t.") == words)
        #expect(AtGroups.errorWords(code: code, fallback: "Couldn’t.") == words)
    }

    /// Who may start a group (D-73): the server's words, which say how far along they are.
    @Test func noRoom() {
        let words = "You can start a group here once you’ve logged on 7 different days in Ethogram. So far that’s 4."
        #expect(AtGroups.errorWords(XRPCError(status: 403, code: "NoGroupRoom", message: words)) == words)
        #expect(AtGroups.errorWords(XRPCError(status: 403, code: "NoGroupRoom", message: "")) == "You can’t start a group here.")
        #expect(AtGroups.errorWords(XRPCError(status: 503, code: "GROUP_ROOM_READ_FAILED", message: "Supabase unavailable"))
            == "Couldn’t check whether you can start a group. Try again in a minute.")
    }

    @Test func noCode() {
        #expect(AtGroups.errorWords(code: nil) == "That didn’t work.")
        #expect(AtGroups.errorWords(URLError(.notConnectedToInternet)) == "That didn’t work.")
        #expect(AtGroups.errorWords(URLError(.timedOut), fallback: "Couldn’t save the role.") == "Couldn’t save the role.")
    }

    @Test func kinds() {
        #expect(AtGroupKind.own.title == "A group")
        #expect(AtGroupKind.own.subtitle == "Has its own name, members and roles. Other apps that support Atmosphere Groups show it too.")
        #expect(AtGroupKind.private.title == "A circle" && AtGroupKind.private.subtitle == "Just the people you add. Other group apps don’t show it.")
        #expect(AtGroupKind.legend == "What are you making?")
        #expect(AtGroupCopy.beta == "Atmosphere Groups is still in beta, and parts of it may change.")
    }
}
