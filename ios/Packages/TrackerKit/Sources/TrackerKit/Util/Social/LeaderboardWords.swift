// What the leaderboard says (docs/ios/port/13-screens-social-you.md §9.3;
// `src/screens/leaderboard/Leaderboard.jsx`): a row's level and XP, where you
// are when you aren't in the rows shown, and what stands in an empty board's
// place. `LeaderboardModel` has the rows.

import Foundation

public enum LeaderboardWords {
    public static let title = "Leaderboard"
    public static let rows = "Accounts by XP"
    public static let mine = "Your level"
    public static let loading = "Loading the leaderboard"

    /// "1st, ", read before the name where the row draws "1".
    public static func rank(_ n: Int) -> String { "\(Groups.ordinal(Double(n))), " }

    /// "Level 9 · Committed".
    public static func level(_ level: Int, _ title: String) -> String { "Level \(level) · \(title)" }

    /// "4,160", drawn heavy, before " XP".
    public static func xp(_ xp: Int, locale: Locale) -> String { JSFormat.formatNum(Double(xp), locale: locale) }

    /// Nil where your row shows, or with nothing logged to rank.
    public static func notInTop(rows: [LeaderboardRow], xp: Int, level: Int, locale: Locale) -> String? {
        guard !rows.isEmpty, xp > 0, !rows.contains(where: \.you) else { return nil }
        return "You’re not in the top \(rows.count) yet. You have \(self.xp(xp, locale: locale)) XP, level \(level)."
    }

    /// Over the board when private spaces earned some of your XP: its figures
    /// are the public ones.
    public static let privateXpNote = "What you keep in private spaces doesn’t count here."

    /// Why there is no board, and whether asking again could help.
    public struct Empty: Sendable, Hashable {
        public var title: String
        public var text: String
        /// The read failed, which is an alert; else it is only not here yet.
        public var isFailure: Bool
        public var canRetry: Bool
    }

    public static func empty(online: Bool, failed: Bool, configured: Bool) -> Empty {
        let own = "Your own level is below."
        let (title, text) = !online ? ("The leaderboard needs a connection", "It loads once you’re back online.")
            : failed ? ("Couldn’t load the leaderboard", "The social feed didn’t answer just now.")
            : ("The leaderboard comes online soon", "Everyone’s levels show here once it’s running.")
        return Empty(title: title, text: "\(text) \(own)", isFailure: online && failed, canRetry: online && configured)
    }

    /// Your own name on the row under it: your profile's, else your handle, else "You".
    public static func myName(_ displayName: String?, handle: String?) -> String {
        [displayName, handle].lazy.compactMap(\.self).first { !$0.isEmpty } ?? "You"
    }
}
