// Groups and challenges' "Groups" in words (`src/screens/groups/AtGroupsSection.jsx`):
// your groups and invites, Join a group by its handle, and Find a group, which
// is shown only once its list came back with groups in it: it is a way in,
// never a claim that there are none.

import Foundation

public enum AtGroupsList {
    public static let title = "Groups"
    /// The section's action: New group, on a group of its own.
    public static let newGroup = "New group"
    public static let loading = "Loading your groups"
    public static let invitesLabel = "Invites"
    public static let groupsLabel = "Your groups"
    public static let failed = ReadFailure(online: "Couldn’t load your groups.", offline: "Your groups need a connection.")
    /// Only once a whole read came back with none.
    public static let none = "No groups yet. Start one, or join one by its handle."
    /// This sign-in is from before groups: its permissions don't cover them.
    public static let needsGrant = "Sign out and back in to let this app take part in groups for you."

    /// A row's name, for a group that has said none.
    public static let nameless = "A group"

    /// How the message begins: the group's page has it whole. The web's row
    /// runs on to its end.
    public static func inviteLine(_ message: String) -> String {
        let start = AtGroups.start(of: message)
        return start.isEmpty ? "Invited you" : "Invited you: \(start)"
    }

    // MARK: Find a group

    public static let findTitle = "Find a group"
    public static let findLabel = "Groups to join"
    /// The most it lists.
    public static let findMax = 8

    // MARK: Join a group

    public static let join = AtGroupSheet("Join a group", "Open a group by its handle, then join it there.", go: "Open it")
    public static let handleLabel = "The group’s handle"

    /// What is wrong with a typed handle, address or link; nil once a group's
    /// page can be opened by it (`AtGroups.cleanRef`).
    public static func handleProblem(_ typed: String) -> String? {
        let ref = AtGroups.cleanRef(typed)
        if ref.isEmpty { return "Type the group’s handle." }
        return AtGroups.isRef(ref) ? nil : "A handle looks like crew.groups.example.com."
    }
}
