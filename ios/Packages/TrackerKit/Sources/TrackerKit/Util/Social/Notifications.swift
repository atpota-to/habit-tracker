// Notifications (docs/ios/port/06-utils-social.md §2.12, §3.9;
// `src/utils/notifications.js`): the words a row prints, where it leads, and
// the days the list reads in. `NotificationStore` holds the rows and how far
// this device has read.

import Foundation

/// A row of the AppView's `trackerapp_notifications`, or one of the app's own
/// about a group (`AtGroups.notificationRows`), shaped the same. Every key is
/// optional: a row the app can't read whole still shows as what it does say.
public struct NotificationRow: Sendable, Hashable, Codable {
    public var id: JSONValue?
    public var key: String?
    /// `challenge_invite`, `challenge_join`, `comment`, `follow`, `like`,
    /// `referral`, one of `AtGroups.noticeTypes`, or a type this app doesn't
    /// know.
    public var type: String?
    public var actorDid: String?
    public var actorHandle: String?
    /// The group's name, on a row about one: its actor is the group.
    public var groupName: String?
    public var subjectUri: String?
    public var subjectCollection: String?
    /// The record that caused it, or the parts of it the AppView kept.
    public var record: JSONObject?
    public var indexedAt: String?
    public var createdAt: String?

    public init(id: JSONValue? = nil, key: String? = nil, type: String? = nil, actorDid: String? = nil,
                actorHandle: String? = nil, groupName: String? = nil, subjectUri: String? = nil,
                subjectCollection: String? = nil, record: JSONObject? = nil, indexedAt: String? = nil,
                createdAt: String? = nil) {
        self.id = id
        self.key = key
        self.type = type
        self.actorDid = actorDid
        self.actorHandle = actorHandle
        self.groupName = groupName
        self.subjectUri = subjectUri
        self.subjectCollection = subjectCollection
        self.record = record
        self.indexedAt = indexedAt
        self.createdAt = createdAt
    }

    /// The row as the AppView gives it (`NotificationStore.items`); a key that
    /// isn't the type it should be reads as missing.
    public init(json row: JSONObject) {
        self.init(id: row["id"] == .null ? nil : row["id"], key: row["key"]?.stringValue,
                  type: row["type"]?.stringValue, actorDid: row["actor_did"]?.stringValue,
                  actorHandle: row["actor_handle"]?.stringValue, groupName: row["group_name"]?.stringValue,
                  subjectUri: row["subject_uri"]?.stringValue,
                  subjectCollection: row["subject_collection"]?.stringValue, record: row["record"]?.objectValue,
                  indexedAt: row["indexed_at"]?.stringValue, createdAt: row["created_at"]?.stringValue)
    }

    /// `{ id, key, type, actor_did, … }`, its missing keys left out.
    public var json: JSONObject {
        let pairs: [(String, JSONValue?)] = [
            ("id", id), ("key", key.map(JSONValue.string)), ("type", type.map(JSONValue.string)),
            ("actor_did", actorDid.map(JSONValue.string)), ("actor_handle", actorHandle.map(JSONValue.string)),
            ("group_name", groupName.map(JSONValue.string)), ("subject_uri", subjectUri.map(JSONValue.string)),
            ("subject_collection", subjectCollection.map(JSONValue.string)), ("record", record.map(JSONValue.object)),
            ("indexed_at", indexedAt.map(JSONValue.string)), ("created_at", createdAt.map(JSONValue.string)),
        ]
        return JSONObject(uniqueKeysWithValues: pairs.compactMap { name, value in value.map { (name, $0) } })
    }

    public init(from decoder: any Decoder) throws {
        self.init(json: try JSONObject(from: decoder))
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}

/// Where a row leads.
public enum NotificationTarget: Sendable, Hashable {
    /// A person: a follow or a referral.
    case profile(did: String, handle: String?)
    case challenge(String)
    /// An entry and its replies.
    case activity(String)
    /// A group's page, by its handle or its DID.
    case group(ref: String)
    /// Any other record's own page.
    case record(String)
}

/// A row and when it happened (nil when the row doesn't say).
public struct NotificationLine: Sendable, Hashable {
    public var n: NotificationRow
    public var at: Date?

    public init(n: NotificationRow, at: Date?) {
        self.n = n
        self.at = at
    }
}

/// One day of the list.
public struct NotificationDay: Sendable, Hashable, Identifiable {
    /// The local day, or "unknown".
    public var key: String
    /// "Today", "Yesterday", the long date, or "Earlier" for the rows with no
    /// time.
    public var label: String
    public var today: Bool
    public var count: Int
    /// "3 notifications".
    public var countText: String
    public var rows: [NotificationLine]

    public var id: String { key }

    public init(key: String, label: String, today: Bool, count: Int, countText: String, rows: [NotificationLine]) {
        self.key = key
        self.label = label
        self.today = today
        self.count = count
        self.countText = countText
        self.rows = rows
    }
}

public enum Notifications {
    /// A row's type in one word.
    public static let typeWord = [
        "challenge_invite": "Invite", "challenge_join": "Join", "follow": "Follow", "like": "Like",
        "comment": "Reply", "referral": "Referral",
        "group_invite": "Invite", "group_admitted": "Group", "group_requests": "Group",
    ]

    /// When it happened, in ms since 1970: 0 for a row with no time, NaN for
    /// one that isn't a date. The rule `NotificationStore` compares with the
    /// read mark.
    public static func time(_ n: NotificationRow?) -> Double {
        n.map { NotificationStore.ts(of: $0.json) } ?? 0
    }

    /// The row's sentence.
    public static func text(_ n: NotificationRow?) -> String {
        if let words = AtGroups.noticeText(type: n?.type, name: n?.groupName, count: n?.record?["count"]?.intValue) { return words }
        let who = n?.actorHandle.flatMap { $0.isEmpty ? nil : "@\($0)" } ?? "Someone"
        func recordWords(_ key: String) -> String? {
            guard let value = n?.record?[key], jsTruthy(value) else { return nil }
            return jsString(value)
        }
        return switch n?.type {
        case "challenge_invite": "\(who) invited you to “\(recordWords("name") ?? "a challenge")”"
        case "challenge_join": "\(who) joined your challenge"
        case "follow": "\(who) followed you"
        case "like": "\(who) liked your entry"
        case "comment": "\(who) replied: \(recordWords("text") ?? "")"
        case "referral": "\(who) joined through your invite"
        default: "\(who) sent you a notification"
        }
    }

    /// Where the row leads; nil when it leads nowhere. An entry is known by the
    /// row's own collection, never read off the subject's address.
    public static func target(_ n: NotificationRow?) -> NotificationTarget? {
        guard let n else { return nil }
        if let type = n.type, AtGroups.noticeTypes.contains(type) {
            return [n.actorHandle, n.actorDid].compactMap(\.self).first { !$0.isEmpty }.map { .group(ref: $0) }
        }
        if n.type == "follow" || n.type == "referral" {
            guard let did = n.actorDid, !did.isEmpty else { return nil }
            return .profile(did: did, handle: n.actorHandle?.isEmpty == false ? n.actorHandle : nil)
        }
        guard let uri = n.subjectUri, !uri.isEmpty else { return nil }
        if n.type == "challenge_invite" || n.type == "challenge_join"
            || n.subjectCollection == TrackerCollection.challenge.nsid { return .challenge(uri) }
        if n.type == "like" || n.subjectCollection == TrackerCollection.entry.nsid { return .activity(uri) }
        return .record(uri)
    }

    /// "08:20"; "" for a row with no time.
    public static func clock(_ n: NotificationRow?, cal: JSCalendar) -> String {
        guard let at = date(n) else { return "" }
        let p = cal.parts(of: at)
        return "\(JSEpoch.pad2(p.hour)):\(JSEpoch.pad2(p.minute))"
    }

    /// The rows by local day, the newest day first and each day's rows in the
    /// order given; those with no time come last, under "Earlier".
    public static func groupByDay(_ rows: [NotificationRow], now: Date, cal: JSCalendar,
                                  words: DateWords) -> [NotificationDay] {
        let unknown = "unknown"
        var order: [String] = []
        var days: [String: [NotificationLine]] = [:]
        for n in rows {
            let at = date(n)
            let key = at.map(cal.dayKey) ?? unknown
            if days[key] == nil { order.append(key) }
            days[key, default: []].append(NotificationLine(n: n, at: at))
        }
        let today = cal.dayKey(now), yesterday = cal.dayKey(cal.addingDays(-1, to: now))
        func label(_ key: String) -> String {
            switch key {
            case unknown: "Earlier"
            case today: "Today"
            case yesterday: "Yesterday"
            default: cal.parseLocal(day: key).map { words.string($0, .weekdayDayMonth) } ?? key
            }
        }
        let sorted = order.stableSorted { a, b in
            a == unknown ? false : b == unknown || jsLocaleCompare(b, a) < 0
        }
        return sorted.map { key in
            let lines = days[key] ?? []
            return NotificationDay(key: key, label: label(key), today: key == today, count: lines.count,
                                   countText: "\(lines.count) \(lines.count == 1 ? "notification" : "notifications")",
                                   rows: lines)
        }
    }

    private static func date(_ n: NotificationRow?) -> Date? {
        let ms = time(n)
        return ms == 0 || ms.isNaN ? nil : Date(timeIntervalSince1970: ms / 1000)
    }
}
