// How someone stands with a group, and the invites in their inbox
// (`src/utils/atgroups.js`).

import Foundation

/// `joinState`.
public enum AtGroupJoinState: String, Sendable, Hashable, CaseIterable {
    case member
    /// The group let them in, and their side of it isn't written yet.
    case confirm
    /// They asked, and are waiting.
    case pending
    case invited
    // Not in it: how they could join.
    case open, approval
    /// Invite only.
    case closed
    /// Its join policy couldn't be read, or isn't one the app knows.
    case unknown

    public init(member: Bool = false, isConfirmed: Bool? = nil, pending: Bool = false, invited: Bool = false,
                joinPolicy: String? = nil) {
        self = if member { isConfirmed == false ? .confirm : .member }
            else if pending { .pending }
            else if invited { .invited }
            else {
                switch joinPolicy.flatMap(AtGroupJoinPolicy.init) {
                case .open?: .open
                case .approval?: .approval
                case .invite?: .closed
                case nil: .unknown
                }
            }
    }

    /// `joinWords`: the button; nil where there is nothing to press.
    public var action: String? {
        switch self {
        case .member, .closed: nil
        case .confirm: "Confirm"
        case .pending: "Withdraw the request"
        case .invited, .open: "Join"
        case .approval, .unknown: "Ask to join"
        }
    }

    /// `joinWords`: the line under it.
    public var line: String {
        switch self {
        case .confirm: "The group let you in. Confirm, and you show in its member list."
        case .pending: "You asked to join. An admin lets you in."
        case .invited: "The group invited you."
        case .approval: "An admin lets people in."
        case .closed: "Only people it invites can join."
        case .member, .open, .unknown: ""
        }
    }
}

/// `joinOutcome`: what asking to join did, as the host answered.
public enum AtGroupJoinOutcome: String, Sendable, Hashable {
    case admitted, pending
    /// An answer the app can't read. It is neither a yes nor a no.
    case unknown

    public init(_ answer: JSONValue?) {
        self = answer?.objectValue?["status"]?.stringValue.flatMap(Self.init) ?? .unknown
    }
}

/// An invite from a group, out of your inbox or its host's own list.
public struct AtGroupInvite: Sendable, Hashable, Identifiable {
    public var group: String
    /// nil for one only the host listed.
    public var uri: String?
    public var message: String
    public var createdAt: String?
    public var expiresAt: String?
    // Only the host's list has these two.
    public var handle: String?
    public var name: String?

    public var id: String { group }

    public init(group: String, uri: String? = nil, message: String = "", createdAt: String? = nil,
                expiresAt: String? = nil, handle: String? = nil, name: String? = nil) {
        self.group = group
        self.uri = uri
        self.message = message
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.handle = handle
        self.name = name
    }
}

extension AtGroups {
    /// `invitesFrom`: each group's newest invite that hasn't run out, newest
    /// first. One counts only from the group whose repo it is in. An end nobody
    /// can read has come, where the web says it never does: a record's time has
    /// one form, and an invite out of date can't be used.
    public static func invites(from records: [SpaceReadRecord], now: Date) -> [AtGroupInvite] {
        var order: [String] = []
        var newest: [String: AtGroupInvite] = [:]
        for r in records where r.collection == AtGrp.invite && isDID(r.did) {
            let v = r.value?.objectValue ?? [:]
            let invite = AtGroupInvite(group: r.did, uri: r.uri, message: tidy(v["message"]),
                                       createdAt: Analytics.truthyString(v["createdAt"]),
                                       expiresAt: Analytics.truthyString(v["expiresAt"]))
            if let ends = invite.expiresAt, (time(ends) ?? 0) <= Double(JSEpoch.ms(now)) { continue }
            if let kept = newest[r.did] {
                guard Analytics.precedes(kept.createdAt ?? "", invite.createdAt ?? "") else { continue }
            } else {
                order.append(r.did)
            }
            newest[r.did] = invite
        }
        return newestFirst(order.compactMap { newest[$0] })
    }

    /// `String(b.createdAt || '').localeCompare(String(a.createdAt || ''))`.
    public static func newestFirst(_ invites: [AtGroupInvite]) -> [AtGroupInvite] {
        invites.stableSorted { jsLocaleCompare($1.createdAt ?? "", $0.createdAt ?? "") < 0 }
    }

    /// `Date.parse`, nil where that gives NaN and for its rarer forms. The
    /// spec's times carry their offset; one without reads as UTC. Other apps
    /// write these, so the two other forms in use are read too.
    static func time(_ s: String?) -> Double? {
        JSDate.parseMs(s, cal: JSCalendar(timeZone: .gmt), forms: .gpx)
    }
}
