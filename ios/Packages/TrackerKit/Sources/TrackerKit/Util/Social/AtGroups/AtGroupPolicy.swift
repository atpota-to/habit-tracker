// A space's `org.atgrp.policy` (`src/utils/atgroups.js`): which roles read and
// write in it, and whether anyone may read it.

import Foundation

/// The policy whole: what this app doesn't read goes back as it was.
public struct AtGroupPolicy: Sendable, Hashable {
    public var json: JSONObject

    public init(json: JSONObject) {
        self.json = json
    }

    /// What a missing one counts as.
    public static let empty = AtGroupPolicy(json: ["$type": .string(AtGrp.policy), "grants": []])

    /// `trackerSpacePolicy`: every member reads the space and writes to it as
    /// themselves.
    public static let trackerSpace = AtGroupPolicy(json: [
        "$type": .string(AtGrp.policy), "grants": [["role": .string(AtGrp.memberRole), "read": true, "write": true]],
    ])

    public var publicRead: Bool { json["publicRead"] == .bool(true) }

    private var grants: [JSONObject] { json["grants"]?.arrayValue?.compactMap(\.objectValue) ?? [] }

    /// The roles that read and write in it.
    public var rolesTakingPart: [String] {
        grants.filter { jsTruthy($0["read"]) && jsTruthy($0["write"]) }.compactMap { $0["role"]?.stringValue }
    }

    /// `withPublicRead`.
    public func with(publicRead: Bool) -> AtGroupPolicy {
        var next = json
        next["$type"] = .string(AtGrp.policy)
        next["publicRead"] = .bool(publicRead)
        return AtGroupPolicy(json: next)
    }

    /// `withRolesTakingPart`: these roles read and write, from `before`, those
    /// shown as doing so (the policy's own, where nobody says). Only a role put
    /// in or taken out is changed: one another app lets only read stays so. One
    /// taken out that may act as the group there keeps that, its reading and
    /// writing off; one with nothing else goes.
    public func with(rolesTakingPart roles: [String], from before: [String]? = nil) -> AtGroupPolicy {
        let before = before ?? rolesTakingPart
        let added = AtGroups.unique(roles).filter { !before.contains($0) }
        var next: [JSONValue] = [], seen: [String] = []
        for var grant in grants {
            if let role = grant["role"]?.stringValue {
                seen.append(role)
                let isAdded = added.contains(role)
                if isAdded || before.contains(role) && !roles.contains(role) {
                    guard isAdded || grant["permissions"]?.arrayValue?.isEmpty == false else { continue }
                    grant["read"] = .bool(isAdded)
                    grant["write"] = .bool(isAdded)
                }
            }
            next.append(.object(grant))
        }
        for role in added where !seen.contains(role) {
            next.append(["role": .string(role), "read": true, "write": true])
        }
        var json = json
        json["$type"] = .string(AtGrp.policy)
        json["grants"] = .array(next)
        return AtGroupPolicy(json: json)
    }
}
