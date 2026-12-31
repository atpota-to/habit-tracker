// The records the app writes, as a person and as a group
// (`src/utils/atgroups.js`).
//
// One is written whole, so each of the group's takes the `others` of the one it
// goes over: the fields this app doesn't know, which another may have put there
// (C-299). The web drops them.

import Foundation

/// What to change in a group's profile. nil leaves a field as it was; ""
/// clears it.
public struct AtGroupAboutPatch: Sendable, Hashable {
    public var displayName: String?
    public var description: String?
    public var website: String?
    /// A new picture's blob.
    public var avatar: JSONValue?

    public init(displayName: String? = nil, description: String? = nil, website: String? = nil,
                avatar: JSONValue? = nil) {
        self.displayName = displayName
        self.description = description
        self.website = website
        self.avatar = avatar
    }
}

extension AtGroups {
    /// Your side of a membership.
    public static func confirmationRecord(now: Date) -> JSONObject {
        ["$type": .string(AtGrp.confirmation), "createdAt": .string(ISOTime.string(now))]
    }

    /// What a record has beside the fields the app reads.
    static func others(in record: JSONObject, but known: String...) -> JSONObject {
        record.filter { $0.key != "$type" && !known.contains($0.key) }
    }

    private static func record(_ type: String, _ fields: JSONObject, others: JSONObject) -> JSONObject {
        others.merging(fields) { $1 }.merging(["$type": .string(type)]) { $1 }
    }

    /// `member` first, then each valid role once.
    public static func membershipRecord(roles: [String], createdAt: String, others: JSONObject = [:]) -> JSONObject {
        let list = unique([AtGrp.memberRole] + roles).filter(AtGrp.isRoleId)
        return record(AtGrp.membership, ["roles": strings(list), "createdAt": .string(createdAt)], others: others)
    }

    public static func inviteRecord(message: String?, expiresAt: String? = nil, now: Date) -> JSONObject {
        var out: JSONObject = ["$type": .string(AtGrp.invite), "createdAt": .string(ISOTime.string(now))]
        let message = JSText.trim(message ?? "")
        if !message.isEmpty { out["message"] = .string(JSText.utf16Prefix(message, AtGrp.messageMax)) }
        if let expiresAt, !expiresAt.isEmpty { out["expiresAt"] = .string(expiresAt) }
        return out
    }

    /// The profile with the patch applied. A blank description or website is
    /// left out, and its picture stays unless there is a new one. So does a
    /// website the app doesn't show, since it is no web address.
    public static func aboutRecord(_ prev: AtGroupProfile.About?, _ patch: AtGroupAboutPatch) -> JSONObject {
        var out: JSONObject = ["displayName": .string(JSText.trim(patch.displayName ?? prev?.displayName ?? ""))]
        let description = JSText.trim(patch.description ?? prev?.description ?? "")
        if !description.isEmpty { out["description"] = .string(description) }
        let website = JSText.trim(patch.website ?? prev.map { $0.website.isEmpty ? $0.otherWebsite : $0.website } ?? "")
        if !website.isEmpty { out["website"] = .string(website) }
        if let avatar = patch.avatar ?? prev?.avatar, jsTruthy(avatar) { out["avatar"] = avatar }
        return record(AtGrp.about, out, others: prev?.others ?? [:])
    }

    public static func configRecord(_ policy: AtGroupJoinPolicy, others: JSONObject = [:]) -> JSONObject {
        record(AtGrp.config, ["joinPolicy": .string(policy.rawValue)], others: others)
    }

    /// The capabilities ticked and every permission the app doesn't name, then
    /// the roles it may give (`*` for every one).
    public static func roleRecord(_ draft: AtGroupRoleDraft, others: JSONObject = [:]) -> JSONObject {
        var out: JSONObject = [:]
        let name = JSText.trim(draft.displayName), description = JSText.trim(draft.description)
        if !name.isEmpty { out["displayName"] = .string(JSText.utf16Prefix(name, AtGrp.nameMax)) }
        if !description.isEmpty { out["description"] = .string(JSText.utf16Prefix(description, AtGrp.descriptionMax)) }
        if draft.isDefault { out["default"] = true }
        let ticked = AtGroupCapability.all.filter { draft.capabilities.contains($0.id) }.map(\.permission)
        out["permissions"] = strings(unique(ticked + draft.other).prefix(100))
        out["canAssign"] = strings(draft.canAssign.contains("*") ? ["*"]
            : unique(draft.canAssign).filter(AtGrp.isRoleId).prefix(100))
        return record(AtGrp.role, out, others: others)
    }

    /// A rule's title, its text (always, blank or not), and where it sits.
    public static func ruleRecord(_ draft: AtGroupRuleDraft, others: JSONObject = [:]) -> JSONObject {
        var out: JSONObject = ["title": .string(JSText.utf16Prefix(JSText.trim(draft.title), AtGrp.nameMax)),
                               "text": .string(JSText.utf16Prefix(JSText.trim(draft.text), AtGrp.descriptionMax))]
        if let order = draft.order, order >= 0 { out["order"] = .int(order) }
        return record(AtGrp.rule, out, others: others)
    }

    private static func strings(_ list: some Sequence<String>) -> JSONValue {
        .array(list.map(JSONValue.string))
    }
}
