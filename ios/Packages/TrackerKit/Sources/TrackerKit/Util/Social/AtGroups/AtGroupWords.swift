// The words a group's rows, its form and a refusal use
// (`src/utils/atgroups.js`).

import Foundation

extension AtGroups {
    /// "12 members"; "" where nobody could count them.
    public static func memberCount(_ n: Int?) -> String {
        n.map { "\($0) \($0 == 1 ? "member" : "members")" } ?? ""
    }

    /// `groupRowLine`: your role, then how many are in it: "Admin · 12 members".
    public static func rowLine(roles: String, count: Int?, state: AtGroupJoinState = .member) -> String {
        switch state {
        case .pending: "Asked to join"
        case .invited: "Invited you"
        case .confirm: "Let you in: confirm it"
        default: [roles, memberCount(count)].filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    /// `joinPolicyWords`: "" for a policy the app doesn't know.
    public static func joinPolicyLabel(_ policy: String?) -> String {
        policy.flatMap(AtGroupJoinPolicy.init)?.label ?? ""
    }

    /// The same policy in a few words.
    public static func joinPolicyShort(_ policy: String?) -> String {
        policy.flatMap(AtGroupJoinPolicy.init)?.short ?? ""
    }

    /// `addressProblem`: what is wrong with the address New group asks for.
    public static func addressProblem(_ address: String?) -> String? {
        let v = JSText.trim(address ?? "")
        if v.isEmpty { return "Give the group an address." }
        if JSText.utf16Count(v) < 3 { return "At least 3 letters or numbers." }
        return AtGrp.isAddress(v) ? nil : "Lowercase letters, numbers and hyphens only, not at either end."
    }

    /// `suggestAddress`: "Morning Run Crew!" is "morning-run-crew".
    public static func suggestAddress(_ name: String?) -> String {
        slug(name, max: 40, keepsDigits: true)
    }

    /// `groupErrorWords`: a refusal by the host or the backend, by its code.
    public static func errorWords(_ error: any Error, fallback: String = "That didn’t work.") -> String {
        let error = XRPCError(error)
        // Who may start a group is the server's rule, and its words say where they stand (D-73).
        if error.code == "NoGroupRoom", !error.message.isEmpty { return error.message }
        return errorWords(code: error.code, fallback: fallback)
    }

    /// The same, for a refusal known only by its code (the sign-in's return).
    public static func errorWords(code: String?, fallback: String = "That didn’t work.") -> String {
        switch code {
        case "GROUP_SESSION_MISSING": "Sign in as the group first."
        case "Forbidden", "NotAuthorized", "ScopeMissing", "ScopeMissingError", "NotAssignable", "ScopeNotHeld":
            "Your roles in the group don’t allow that."
        case "LastConfigurer": "The group needs someone who can run it. Make someone else an admin first."
        case "MemberRole": "Everyone in the group keeps the member role."
        case "JoinClosed": "Only people it invites can join this group."
        case "GroupNotFound": "That group couldn’t be found."
        case "HandleTaken": "That address is taken. Try another."
        case "InvalidHandle": "That address can’t be used here. Try another."
        case "NameNotAllowed": "That name can’t be used here. Try another."
        case "RateLimitExceeded": "That’s too many for now. Try again later."
        case "NotAllowed": "This group host doesn’t let you start groups."
        case "NoGroupRoom": "You can’t start a group here."
        case "GROUP_ROOM_READ_FAILED": "Couldn’t check whether you can start a group. Try again in a minute."
        case "NoGroupHost": "This app has no group host to start groups on."
        case "GroupsDisabled": "Groups are off on this server."
        case "JoinRequestNotFound": requestGone
        case "InvalidInvite": "That invite isn’t valid any more."
        default: fallback
        }
    }
}
