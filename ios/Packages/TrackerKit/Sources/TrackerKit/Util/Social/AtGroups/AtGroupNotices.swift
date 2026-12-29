// What Notifications lists for groups, and the rows of Find a group
// (`src/utils/atgroups.js#groupNotifications`, `findGroupRows`). Nothing here
// comes from the AppView: a group's records are in spaces, off the firehose.

import Foundation

/// Being let in, kept until it is dismissed.
public struct AtGroupEvent: Sendable, Hashable, Codable {
    public static let admitted = "group_admitted"

    public var type: String
    public var group: String
    /// When, as an ISO time; "" where that wasn't kept.
    public var at: String

    public init(type: String = AtGroupEvent.admitted, group: String, at: String) {
        self.type = type
        self.group = group
        self.at = at
    }
}

/// Someone waiting to be let in (`listJoinRequests`).
public struct AtGroupRequest: Sendable, Hashable, Identifiable {
    public var member: String
    public var createdAt: String?
    public var message: String?
    /// The row as its host gave it.
    public var raw: JSONObject

    public var id: String { member }

    public init(member: String, createdAt: String? = nil, message: String? = nil, raw: JSONObject = [:]) {
        self.member = member
        self.createdAt = createdAt
        self.message = message
        self.raw = raw
    }

    /// nil for a row that names nobody.
    public init?(json: JSONValue?) {
        guard let raw = json?.objectValue, let member = Analytics.truthyString(raw["member"]) else { return nil }
        self.init(member: member, createdAt: Analytics.truthyString(raw["createdAt"]),
                  message: Analytics.truthyString(raw["message"]), raw: raw)
    }
}

/// What a group's rows are made of, so none of this sees the store.
public struct AtGroupNoticeSource: Sendable, Hashable {
    public var handle: String?
    public var profile: AtGroupProfile?
    /// nil where they weren't read.
    public var requests: [AtGroupRequest]?

    public init(handle: String? = nil, profile: AtGroupProfile? = nil, requests: [AtGroupRequest]? = nil) {
        self.handle = handle
        self.profile = profile
        self.requests = requests
    }
}

public struct AtGroupFindSource: Sendable, Hashable {
    public var handle: String?
    public var profile: AtGroupProfile?
    /// Its profile came back: a group whose profile only members read stays out.
    public var isReadable: Bool

    public init(handle: String? = nil, profile: AtGroupProfile? = nil, isReadable: Bool = false) {
        self.handle = handle
        self.profile = profile
        self.isReadable = isReadable
    }
}

public struct AtGroupFindRow: Sendable, Hashable, Identifiable {
    public var did: String
    public var handle: String?
    public var name: String
    public var avatar: JSONValue?
    /// "Ask to join · We run on Saturdays, slowly".
    public var line: String

    public var id: String { did }

    public init(did: String, handle: String? = nil, name: String, avatar: JSONValue? = nil, line: String) {
        self.did = did
        self.handle = handle
        self.name = name
        self.avatar = avatar
        self.line = line
    }
}

extension AtGroups {
    /// The types a group's rows have.
    public static let noticeTypes: Set<String> = ["group_invite", AtGroupEvent.admitted, "group_requests"]

    /// `groupNotifications`, newest first, as the AppView's rows are shaped
    /// (`NotificationStore.items`): a missing value is a missing key.
    /// `actor_did` is the group's, so the row's picture and link are.
    public static func notificationRows(invites: [AtGroupInvite], events: [AtGroupEvent],
                                        groups: [String: AtGroupNoticeSource], mine: [String]) -> [JSONObject] {
        func row(_ type: String, _ did: String, at: String?, key: String, record: JSONObject?) -> JSONObject {
            let source = groups[did]
            var row: JSONObject = ["type": .string(type), "key": .string("\(type):\(did):\(key)"), "actor_did": .string(did),
                                   "group_name": .string(name(source?.profile, handle: source?.handle))]
            if let handle = source?.handle, !handle.isEmpty { row["actor_handle"] = .string(handle) }
            if let at, !at.isEmpty { row["created_at"] = .string(at) }
            if let record { row["record"] = .object(record) }
            return row
        }
        var rows = invites.filter { !$0.group.isEmpty }.map {
            row("group_invite", $0.group, at: $0.createdAt, key: $0.createdAt ?? "", record: ["message": .string($0.message)])
        }
        rows += events.filter { $0.type == AtGroupEvent.admitted && !$0.group.isEmpty }.map {
            row($0.type, $0.group, at: $0.at, key: $0.at, record: nil)
        }
        for did in mine {
            guard let waiting = groups[did]?.requests, !waiting.isEmpty else { continue }
            // As JS sorts text, by code unit, whatever the times' offsets.
            let newest = waiting.map { $0.createdAt ?? "" }.max(by: Analytics.precedes) ?? ""
            rows.append(row("group_requests", did, at: newest, key: "\(waiting.count):\(newest)",
                            record: ["count": .int(waiting.count)]))
        }
        func at(_ row: JSONObject) -> Double { time(row["created_at"]?.stringValue) ?? 0 }
        return rows.stableSorted { at($0) > at($1) }
    }

    /// `waitingWords`; nobody could count them is 0.
    public static func waitingWords(_ count: Int?) -> String {
        count == 1 ? "One person is waiting" : "\(count ?? 0) people are waiting"
    }

    /// A row's sentence (`notifications.js#textFor`); nil for any other type.
    /// `name` is the row's `group_name`, `count` its `record.count`.
    public static func noticeText(type: String?, name: String?, count: Int? = nil) -> String? {
        let name = name.flatMap { $0.isEmpty ? nil : $0 }
        return switch type {
        case "group_invite": "\(name ?? "A group") invited you to join"
        case "group_admitted": "You’re in \(name ?? "the group")"
        case "group_requests": "\(waitingWords(count)) to join \(name ?? "your group")"
        default: nil
        }
    }

    /// `findGroupRows`: `list` less the groups you're in, those that invited
    /// you and the accounts you blocked, in its order.
    public static func findRows(list: [String], groups: [String: AtGroupFindSource], mine: [String],
                                invites: [String], blocked: Set<String>) -> [AtGroupFindRow] {
        let skip = blocked.union(mine).union(invites)
        return list.compactMap { did in
            guard !skip.contains(did), let source = groups[did], source.isReadable, let about = source.profile?.about
            else { return nil }
            let name = JSText.trim(about.displayName)
            guard !name.isEmpty else { return nil }
            let line = [joinPolicyShort(source.profile?.config?.joinPolicy), start(of: about.description)]
            return AtGroupFindRow(did: did, handle: source.handle.flatMap { $0.isEmpty ? nil : $0 }, name: name,
                                  avatar: about.avatar, line: line.filter { !$0.isEmpty }.joined(separator: " · "))
        }
    }

    /// The first 90 characters of what a stranger wrote, on one line, cut at a
    /// word: a row's worth of an about, or of an invite's message.
    static func start(of text: String) -> String {
        let about = JSText.trim(JSText.collapseWS(text))
        guard JSText.utf16Count(about) > 90 else { return about }
        var cut = Array(JSText.utf16Prefix(about, 90).unicodeScalars)
        if let space = cut.lastIndex(of: " ") { cut.removeSubrange(space...) }
        while let last = cut.last, ",.;:·-".unicodeScalars.contains(last) { cut.removeLast() }
        return String(String.UnicodeScalarView(cut)) + "…"
    }
}
