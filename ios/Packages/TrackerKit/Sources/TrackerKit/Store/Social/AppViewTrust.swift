// How far a screen may trust an empty answer from the AppView
// (docs/ios/port/13-screens-social-you.md §1.3, §20; `src/hooks/
// useFriendsAppView.js`). Until the consumer runs every table is empty, which
// reads exactly like "nobody has done anything yet", so a count of 0 is a fact
// only once some read this session has come back with something.

import Observation

@MainActor @Observable public final class AppViewTrust {
    public static let shared = AppViewTrust()

    /// The build names an AppView.
    public private(set) var configured: Bool
    private var seen = false

    public init(configured: Bool = false) {
        self.configured = configured
    }

    /// For `shared`, once the configuration is read.
    public func configure(_ configured: Bool) {
        if configured != self.configured { self.configured = configured }
    }

    /// A read this session came back with something: an empty answer is true.
    public var live: Bool { configured && seen }

    /// `.offline` is only ever a profile screen's own (13 §5.1).
    public var state: AppViewState { !configured ? .dark : live ? .live : .unknown }

    /// `markAppViewLive`: a read returned rows. Again is no change.
    public func markLive() {
        if !seen { seen = true }
    }

    /// At an account change: the next account hedges until its own first
    /// answer with something in it.
    public func reset() {
        if seen { seen = false }
    }
}
