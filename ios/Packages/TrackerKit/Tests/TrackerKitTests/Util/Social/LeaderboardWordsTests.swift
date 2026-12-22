// 13-screens-social-you.md §9.3: the leaderboard's words, as
// `Leaderboard.jsx` writes them.

import Foundation
import Testing
@testable import TrackerKit

struct LeaderboardWordsTests {
    private let gb = Locale(identifier: "en_GB")

    private func row(_ n: Int, you: Bool = false) -> LeaderboardRow {
        LeaderboardRow(rank: n, did: "did:plc:\(n)", xp: 10, level: 1, title: "Sprout", flair: "", name: "A", handle: "a.test", avatar: "", you: you)
    }

    @Test func aRow() {
        #expect(LeaderboardWords.rank(1) == "1st, " && LeaderboardWords.rank(12) == "12th, ")
        #expect(LeaderboardWords.level(9, "Committed") == "Level 9 · Committed")
        #expect(LeaderboardWords.xp(4160, locale: gb) == "4,160" && LeaderboardWords.xp(0, locale: gb) == "0")
    }

    @Test func whereYouAreWhenYouAreNotInIt() {
        let rows = (1 ... 20).map { row($0) }
        #expect(LeaderboardWords.notInTop(rows: rows, xp: 1240, level: 7, locale: gb)
            == "You’re not in the top 20 yet. You have 1,240 XP, level 7.")
        // The rows shown now, not a page's 20.
        #expect(LeaderboardWords.notInTop(rows: Array(rows.prefix(3)), xp: 5, level: 1, locale: gb)
            == "You’re not in the top 3 yet. You have 5 XP, level 1.")
        #expect(LeaderboardWords.notInTop(rows: rows, xp: 0, level: 1, locale: gb) == nil)
        #expect(LeaderboardWords.notInTop(rows: [], xp: 5, level: 1, locale: gb) == nil)
        #expect(LeaderboardWords.notInTop(rows: rows + [row(21, you: true)], xp: 5, level: 1, locale: gb) == nil)
    }

    @Test func noBoard() {
        let soon = LeaderboardWords.empty(online: true, failed: false, configured: false)
        #expect(soon.title == "The leaderboard comes online soon" && !soon.isFailure && !soon.canRetry)
        #expect(soon.text == "Everyone’s levels show here once it’s running. Your own level is below.")
        let failed = LeaderboardWords.empty(online: true, failed: true, configured: true)
        #expect(failed.title == "Couldn’t load the leaderboard" && failed.isFailure && failed.canRetry)
        #expect(failed.text == "The social feed didn’t answer just now. Your own level is below.")
        // Offline a read that failed is only the connection.
        let offline = LeaderboardWords.empty(online: false, failed: true, configured: true)
        #expect(offline.title == "The leaderboard needs a connection" && !offline.isFailure && !offline.canRetry)
        #expect(offline.text == "It loads once you’re back online. Your own level is below.")
    }

    @Test func yourName() {
        #expect(LeaderboardWords.myName("Sam Reed", handle: "sam.test") == "Sam Reed")
        #expect(LeaderboardWords.myName("", handle: "sam.test") == "sam.test" && LeaderboardWords.myName(nil, handle: nil) == "You")
    }
}
