import Foundation

// utils/notifications.js (06 §2.12, §3.9): the words a notification row
// prints, where it leads, and the day groups the list reads in. Pure: the
// rows come from the AppView (03's NotificationService) and the read mark
// is the store's.
//
// The JS compares strings by code unit (`===`), so a type and a collection
// are compared on bytes here too (`JSText.utf8Equal`), as everywhere a JS
// `===` is ported.

/// A `trackerapp_notifications` row, as the AppView returns it. Every
/// column but `record` is text or a timestamp, read as the string it is;
/// `record` is the record the notification is about, any JSON object.
///
/// As JSON it is the row itself, under the table's own column names
/// (`actor_did`, `indexed_at`), and reading is lenient: a column that is
/// missing, `null` or not the kind of value its column holds is nil.
public struct NotificationRow: Sendable, Hashable, Codable {
    /// The row's id, whatever the table makes it (a number today).
    public var id: JSONValue?
    /// The consumer's own key for the row, made from the URI of the record it came from.
    public var key: String?
    /// One of `NotificationType`'s raw values, or a type this build does not know.
    public var type: String?
    public var actorDid: String?
    public var actorHandle: String?
    public var subjectUri: String?
    public var subjectCollection: String?
    public var record: JSONObject?
    /// When the consumer indexed it: the row's time.
    public var indexedAt: String?
    /// The record's own `createdAt`: the row's time when it was never indexed.
    public var createdAt: String?

    public init(id: JSONValue? = nil, key: String? = nil, type: String? = nil, actorDid: String? = nil, actorHandle: String? = nil,
                subjectUri: String? = nil, subjectCollection: String? = nil, record: JSONObject? = nil,
                indexedAt: String? = nil, createdAt: String? = nil) {
        self.id = id
        self.key = key
        self.type = type
        self.actorDid = actorDid
        self.actorHandle = actorHandle
        self.subjectUri = subjectUri
        self.subjectCollection = subjectCollection
        self.record = record
        self.indexedAt = indexedAt
        self.createdAt = createdAt
    }

    /// A row as the service hands it over (03's `[JSONObject]`).
    public init(row: JSONObject) {
        self.init(
            id: row["id"].flatMap { $0.isNull ? nil : $0 },
            key: row["key"]?.stringValue,
            type: row["type"]?.stringValue,
            actorDid: row["actor_did"]?.stringValue,
            actorHandle: row["actor_handle"]?.stringValue,
            subjectUri: row["subject_uri"]?.stringValue,
            subjectCollection: row["subject_collection"]?.stringValue,
            record: row["record"]?.objectValue,
            indexedAt: row["indexed_at"]?.stringValue,
            createdAt: row["created_at"]?.stringValue)
    }

    /// The row under the table's column names, a column that is nil left
    /// out. Only the columns this type names: `recipient_did` (always the
    /// reader) and `reason_uri` are not kept.
    public var row: JSONObject {
        var out: JSONObject = [:]
        out["id"] = id
        out["key"] = key.map(JSONValue.string)
        out["type"] = type.map(JSONValue.string)
        out["actor_did"] = actorDid.map(JSONValue.string)
        out["actor_handle"] = actorHandle.map(JSONValue.string)
        out["subject_uri"] = subjectUri.map(JSONValue.string)
        out["subject_collection"] = subjectCollection.map(JSONValue.string)
        out["record"] = record.map(JSONValue.object)
        out["indexed_at"] = indexedAt.map(JSONValue.string)
        out["created_at"] = createdAt.map(JSONValue.string)
        return out
    }

    /// Decodes the row object itself, as one value: a decoder set to rewrite
    /// keys leaves the keys of a dictionary it is asked for alone.
    public init(from decoder: any Decoder) throws {
        self.init(row: try decoder.singleValueContainer().decode(JSONObject.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(row)
    }
}

/// The notification types the app has words for, in TYPE_WORD's order. A
/// row of any other type still shows ("sent you a notification").
public enum NotificationType: String, CaseIterable, Sendable, Codable {
    case challengeInvite = "challenge_invite"
    case challengeJoin = "challenge_join"
    case follow, like, comment, referral

    /// TYPE_WORD: the type as one word. Invite, Join, Follow, Like, Reply, Referral.
    public var word: String {
        switch self {
        case .challengeInvite: "Invite"
        case .challengeJoin: "Join"
        case .follow: "Follow"
        case .like: "Like"
        case .comment: "Reply"
        case .referral: "Referral"
        }
    }

    /// The type a row's `type` names, spelled exactly; nil for any other.
    static func named(_ raw: String?) -> NotificationType? {
        guard let raw else { return nil }
        return allCases.first { JSText.utf8Equal($0.rawValue, raw) }
    }
}

/// Where a row leads. The router decides how to get there.
public enum NotificationTarget: Sendable, Hashable {
    /// A follow or a referral: a person, not a record.
    case profile(did: String, handle: String?)
    /// An invite, a join, or any challenge subject: the challenge's URI.
    case challenge(String)
    /// A like or any entry subject: the entry's URI, whose thread it opens.
    case activity(String)
    /// Anything else: the record's own page, by its URI.
    case record(String)
}

/// One row of a day: the row, and its time (nil where it has no readable one).
public struct NotificationLine: Sendable, Hashable {
    public var n: NotificationRow
    public var at: Date?

    public init(n: NotificationRow, at: Date?) {
        self.n = n
        self.at = at
    }
}

/// One local day of the list. `key` is the day key, or `unknown` for the
/// rows with no readable time; `label` is "Today", "Yesterday", the
/// locale's long date, or "Earlier" for `unknown`.
public struct NotificationDay: Sendable, Hashable {
    public var key: String
    public var label: String
    public var today: Bool
    public var count: Int
    /// "3 notifications": read with the heading, never drawn.
    public var countText: String
    public var rows: [NotificationLine]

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
    /// The key of the group that holds the rows with no readable time.
    public static let unknownDay = "unknown"

    /// TYPE_WORD, by a row's `type`.
    public static let typeWord: [String: String] = Dictionary(
        uniqueKeysWithValues: NotificationType.allCases.map { ($0.rawValue, $0.word) })

    /// notificationTime: when a row happened, in milliseconds since 1970.
    /// Its `indexed_at`, else its `created_at`. 0 when both are missing or
    /// empty, and NaN when the one that is there does not parse (the other
    /// is not tried). The same rule as the notification store's read mark.
    ///
    /// `cal` is for a timestamp with no offset, which is local time, as in
    /// JS; the AppView's all carry one.
    public static func time(_ n: NotificationRow?, cal: JSCalendar) -> Double {
        moment(n, cal: cal).ms
    }

    /// textFor: the row's sentence. "@mira.test invited you to “Autumn kilometres”".
    public static func text(_ n: NotificationRow?) -> String {
        let who = nonEmpty(n?.actorHandle).map { "@" + $0 } ?? "Someone"
        guard let type = NotificationType.named(n?.type) else { return who + " sent you a notification" }
        switch type {
        case .challengeInvite: return "\(who) invited you to “\(word(n?.record?["name"], or: "a challenge"))”"
        case .challengeJoin: return who + " joined your challenge"
        case .follow: return who + " followed you"
        case .like: return who + " liked your entry"
        case .comment: return "\(who) replied: \(word(n?.record?["text"], or: ""))"
        case .referral: return who + " joined through your invite"
        }
    }

    /// targetFor: where a row leads, or nil when it leads nowhere.
    ///
    /// A follow or a referral leads to the person (nil with no `actor_did`).
    /// Anything else needs a `subject_uri`: an invite, a join or a challenge
    /// subject leads to the challenge; a like or an entry subject to the
    /// entry's thread; the rest to the record's own page. The collection is
    /// the row's `subject_collection`, never read out of the URI, so a reply
    /// with no collection leads to the record.
    public static func target(_ n: NotificationRow?) -> NotificationTarget? {
        guard let n else { return nil }
        let type = NotificationType.named(n.type)
        if type == .follow || type == .referral {
            return nonEmpty(n.actorDid).map { .profile(did: $0, handle: nonEmpty(n.actorHandle)) }
        }
        guard let uri = nonEmpty(n.subjectUri) else { return nil }
        if type == .challengeInvite || type == .challengeJoin || subject(n, is: .challenge) { return .challenge(uri) }
        if type == .like || subject(n, is: .entry) { return .activity(uri) }
        return .record(uri)
    }

    /// clockFor: "08:20", the row's local clock, or "" where it has no
    /// readable time. Always 24-hour, whatever the locale.
    public static func clock(_ n: NotificationRow?, cal: JSCalendar) -> String {
        guard let date = moment(n, cal: cal).date else { return "" }
        let parts = cal.parts(of: date)
        return JSTime.padded(parts.hour, 2) + ":" + JSTime.padded(parts.minute, 2)
    }

    /// groupByDay: the rows in local days, newest day first, each day's rows
    /// in the order they were given. A row with no readable time goes in a
    /// last group, `unknown`, labelled "Earlier".
    ///
    /// "Today", "Yesterday" and "Earlier" are English, as on the web; an
    /// older day is the long weekday, day and month in the locale of
    /// `words`. Only that locale is read: a day is worded in `cal`'s zone,
    /// the one its key was made in, whatever zone `words` was made for, so
    /// a heading never names another day than its key.
    ///
    /// The days come newest first by their keys read as plain text, in
    /// every locale. That is the web's order for any key of the shape
    /// YYYY-MM-DD; a year outside 1000...9999 writes a key of another
    /// length, which the web sorts by the device's locale (06 §2.12).
    public static func groupByDay(_ rows: [NotificationRow], now: Date, cal: JSCalendar, words: DateWords) -> [NotificationDay] {
        let today = cal.dayKey(now)
        let yesterday = cal.dayKey(cal.addingDays(-1, to: now))
        let words = DateWords(locale: words.locale, cal: cal)
        var order: [String] = []
        var lines: [String: [NotificationLine]] = [:]
        for n in rows {
            let date = moment(n, cal: cal).date
            let key = date.map(cal.dayKey) ?? unknownDay
            if lines[key] == nil { order.append(key) }
            lines[key, default: []].append(NotificationLine(n: n, at: date))
        }
        // `unknown` would sort above every date key; it belongs at the end.
        let sorted = order.stableSorted { a, b in
            if a == unknownDay { return false }
            if b == unknownDay { return true }
            return jsLocaleCompare(b, a) < 0
        }
        return sorted.map { key in
            let rows = lines[key] ?? []
            let label: String
            if key == unknownDay {
                label = "Earlier"
            } else if key == today {
                label = "Today"
            } else if key == yesterday {
                label = "Yesterday"
            } else {
                // A year outside 1000...9999 writes a key JS cannot read back, and says so.
                label = cal.parseLocal(day: key).map { words.string($0, .weekdayDayMonth) } ?? "Invalid Date"
            }
            return NotificationDay(key: key, label: label, today: key == today, count: rows.count,
                                   countText: "\(rows.count) \(rows.count == 1 ? "notification" : "notifications")", rows: rows)
        }
    }

    // MARK: Private

    /// `new Date(n?.indexed_at || n?.created_at || 0)`: its time value, and
    /// the date where that is truthy (not 0 and not NaN).
    private static func moment(_ n: NotificationRow?, cal: JSCalendar) -> (ms: Double, date: Date?) {
        guard let text = nonEmpty(n?.indexedAt) ?? nonEmpty(n?.createdAt) else { return (0, nil) }
        guard let date = JSDate.parse(text, cal: cal) else { return (.nan, nil) }
        let ms = JSTime.ms(date)
        return (ms, ms == 0 ? nil : date)
    }

    private static func nonEmpty(_ s: String?) -> String? {
        s.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `` `${v || fallback}` ``: a value of the record in a sentence.
    private static func word(_ value: JSONValue?, or fallback: String) -> String {
        jsTruthy(value) ? jsString(value) : fallback
    }

    private static func subject(_ n: NotificationRow, is collection: TrackerCollection) -> Bool {
        n.subjectCollection.map { JSText.utf8Equal($0, collection.nsid) } ?? false
    }
}
