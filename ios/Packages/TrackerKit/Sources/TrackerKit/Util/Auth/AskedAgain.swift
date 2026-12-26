// The words that ask for a press again before something only this device holds
// is lost: a clock, changes that were never sent, a deletion that isn't
// finished (`src/screens/accounts/useForget.js`, `useSignOutOther.js`).

/// What was said of which account, and since when. Instants, not dates: a
/// clock somebody sets is no part of it.
public struct AskedAgain: Sendable, Equatable {
    /// How long the words hold.
    public static let window: Duration = .seconds(60)
    /// How long words that ask are up before a press answers them. A double
    /// press on what brought them up ends on them, unread
    /// (`src/utils/readFirst.js#READ_MS`).
    public static let reading: Duration = .milliseconds(600)

    private let did: String
    private let since: ContinuousClock.Instant

    /// - Parameter last: the words that were up. The same ones have been there
    ///   since they came.
    init(_ did: String, at now: ContinuousClock.Instant, after last: AskedAgain? = nil) {
        self.did = did
        since = if let last, last.did == did, last.since.duration(to: now) < Self.window { last.since } else { now }
    }

    /// Whether a press at `now` answers them.
    func isAnswered(for did: String, at now: ContinuousClock.Instant) -> Bool {
        did == self.did && Self.wasRead(since: since, at: now) && since.duration(to: now) < Self.window
    }

    /// Whether a press at `now` was made for words that came up at `since`.
    public static func wasRead(since: ContinuousClock.Instant, at now: ContinuousClock.Instant) -> Bool {
        since.duration(to: now) >= reading
    }
}
