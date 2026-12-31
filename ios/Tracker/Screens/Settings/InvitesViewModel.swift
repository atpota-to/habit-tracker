// Invite friends' count, and Count again (docs/ios/port/
// 13-screens-social-you.md §14.2; `Invites.jsx#useCountAgain`): while one is
// under way the page goes on saying what the last count did.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class InvitesViewModel {
    enum Reading: Equatable {
        case counting
        /// It couldn't be read.
        case failed(String)
        /// "3 people", and what they have earned.
        case figure(String, noun: String, xp: String)
        case line(String)
    }

    let stats: ReferralStatsModel
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let store: TrackerStore
    /// The read a press came after: it is busy until the next one lands.
    private var asked: Int?

    init(_ social: SocialContext, sync: SyncStatus) {
        stats = ReferralStatsModel(social)
        self.sync = sync
        store = social.store
    }

    var isCounting: Bool { asked == stats.settled && sync.online }

    func countAgain() {
        asked = stats.settled
        stats.refresh()
    }

    /// The ladder with where you are on it.
    var ladder: InvitesModel {
        Referrals.invitesModel(count: Double(stats.count), state: stats.state, online: sync.online, loading: isFirstCount,
                               failed: stats.hasFailed, locale: store.locale)
    }

    private var isFirstCount: Bool { stats.isLoading && !isCounting }
    private var hasFailed: Bool { stats.hasFailed && sync.online && !isFirstCount }

    func reading(_ ladder: InvitesModel) -> Reading {
        if isFirstCount, stats.state != .dark { return .counting }
        if hasFailed { return .failed(ladder.reading.line) }
        guard !ladder.reading.figure.isEmpty else { return .line(ladder.reading.line) }
        return .figure(ladder.reading.figure, noun: ladder.reading.noun,
                       xp: "\(JSFormat.formatNum(Double(ladder.xp), locale: store.locale)) XP toward your level so far.")
    }

    /// A count that failed, or a 0 the AppView hasn't proved.
    func offersCount(_ reading: Reading) -> Bool {
        switch reading {
        case .failed: true
        case .line: stats.state == .unknown && sync.online
        case .counting, .figure: false
        }
    }
}
