// How a notification reads on its page
// (docs/ios/port/05-utils-trackers.md §2.31.5;
// `src/utils/youNotifications.js`; vectors §5.14): who did what, a reply's
// own words under it, then when. The one sentence other surfaces say is 06's
// `Notifications.text`.

import Foundation

public enum YouNotifications {
    /// `notificationTitle(n, name)`: "Sam Lee replied". `name` is the
    /// person's display name when the screen has it, else they are named by
    /// handle.
    public static func title(_ n: NotificationRow?, name: String? = nil) -> String {
        let who = who(n, name)
        switch n?.type {
        case "challenge_invite":
            let challenge = n?.record?["name"]
            return "\(who) invited you to “\(jsTruthy(challenge) ? jsString(challenge) : "a challenge")”"
        case "challenge_join": return "\(who) joined your challenge"
        case "follow": return "\(who) followed you"
        case "like": return "\(who) liked your entry"
        case "comment": return "\(who) replied"
        case "referral": return "\(who) joined through your invite"
        default: return "\(who) sent you a notification"
        }
    }

    /// `notificationQuote(n)`: a reply's words on one line, "" for anything else.
    public static func quote(_ n: NotificationRow?) -> String {
        guard n?.type == "comment", let text = n?.record?["text"], jsTruthy(text) else { return "" }
        return JSText.trim(JSText.collapseWS(jsString(text)))
    }

    /// `notificationMeta(n, isNew)`: "New · 18:50", "18:50", "New" or "".
    public static func meta(_ n: NotificationRow?, isNew: Bool, cal: JSCalendar) -> String {
        [isNew ? "New" : "", Notifications.clock(n, cal: cal)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// `actorInitials(n)`: from the handle, else the DID's own part, else "?".
    public static func actorInitials(_ n: NotificationRow?) -> String {
        var handle = n?.actorHandle ?? ""
        if handle.unicodeScalars.first == "@" { handle.unicodeScalars.removeFirst() }
        if !handle.isEmpty { return JSText.utf16Prefix(handle, 2).uppercased() }
        let own = (n?.actorDid ?? "").split(separator: ":", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        return own.isEmpty ? "?" : JSText.utf16Prefix(own, 2).uppercased()
    }

    private static func who(_ n: NotificationRow?, _ name: String?) -> String {
        let named = JSText.trim(name ?? "")
        if !named.isEmpty { return named }
        guard let handle = n?.actorHandle, !handle.isEmpty else { return "Someone" }
        return "@\(handle)"
    }
}
