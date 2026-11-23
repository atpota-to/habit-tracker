import Foundation

// utils/youNotifications.js (05 §2.31.5): how a notification row reads on
// the Notifications page. Who did what as the title, a reply's own words
// under it, then just when ("New · 18:50"). The one-line sentence for other
// surfaces is `Notifications.text`.

public enum YouNotifications {
    /// notificationTitle: "Sam Lee replied", "Mira Okafor invited you to
    /// “Autumn kilometres”". `name` is the actor's display name when the
    /// screen has it; without one the row names them by handle
    /// ("@sam replied"), and with neither as "Someone".
    public static func title(_ n: NotificationRow?, name: String = "") -> String {
        let who = self.who(n, name)
        switch NotificationType.named(n?.type) {
        case .challengeInvite?:
            let challenge = n?.record?["name"]
            return "\(who) invited you to “\(jsTruthy(challenge) ? jsString(challenge) : "a challenge")”"
        case .challengeJoin?: return who + " joined your challenge"
        case .follow?: return who + " followed you"
        case .like?: return who + " liked your entry"
        case .comment?: return who + " replied"
        case .referral?: return who + " joined through your invite"
        case nil: return who + " sent you a notification"
        }
    }

    /// notificationQuote: a reply's own words, on one line and trimmed.
    /// Empty for anything that is not a reply.
    public static func quote(_ n: NotificationRow?) -> String {
        guard NotificationType.named(n?.type) == .comment else { return "" }
        let text = n?.record?["text"]
        return JSText.trim(JSText.collapseWS(jsTruthy(text) ? jsString(text) : ""))
    }

    /// notificationMeta: "New · 18:50", "18:50", "New" or "". The time is
    /// the row's local clock (`Notifications.clock`).
    public static func meta(_ n: NotificationRow?, isNew: Bool, cal: JSCalendar) -> String {
        [isNew ? "New" : "", Notifications.clock(n, cal: cal)].filter { !$0.isEmpty }.joined(separator: " \u{B7} ")
    }

    /// actorInitials: the avatar's letters when no name resolves. The first
    /// two UTF-16 units of the handle (without its "@"), upper-cased; else
    /// of the DID's own part, after its last colon; else "?".
    public static func actorInitials(_ n: NotificationRow?) -> String {
        let handle = droppingAt(n?.actorHandle ?? "")
        if !handle.isEmpty { return upper(JSText.utf16Prefix(handle, 2)) }
        let did = n?.actorDid ?? ""
        let own = did.unicodeScalars.split(separator: ":", omittingEmptySubsequences: false).last.map { String(String.UnicodeScalarView($0)) } ?? ""
        let initials = upper(JSText.utf16Prefix(own, 2))
        return initials.isEmpty ? "?" : initials
    }

    // MARK: Private

    private static func who(_ n: NotificationRow?, _ name: String) -> String {
        let named = JSText.trim(name)
        if !named.isEmpty { return named }
        guard let handle = n?.actorHandle, !handle.isEmpty else { return "Someone" }
        return "@" + handle
    }

    /// `s.replace(/^@/, '')`: one leading "@" dropped. By scalar: an accent
    /// typed after the "@" would join it into one Character.
    private static func droppingAt(_ s: String) -> String {
        guard s.unicodeScalars.first == "@" else { return s }
        return String(s.unicodeScalars.dropFirst())
    }

    /// `String#toUpperCase()`: each code point's own mapping (`ß` is `SS`).
    private static func upper(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in s.unicodeScalars { out.append(contentsOf: scalar.properties.uppercaseMapping.unicodeScalars) }
        return String(out)
    }
}
